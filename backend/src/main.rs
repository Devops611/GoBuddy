mod agents;
mod authorization;
use argon2::{password_hash::SaltString, Argon2, PasswordHash, PasswordHasher, PasswordVerifier};
use authorization::{permits, Action, Role};
use axum::{
    extract::{DefaultBodyLimit, Path, State},
    http::{HeaderMap, StatusCode},
    response::{IntoResponse, Response},
    routing::{get, post},
    Json, Router,
};
use rand::{rngs::OsRng, RngCore};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use sqlx::{postgres::PgPoolOptions, PgPool};
use std::{
    sync::{Arc, Mutex},
    time::{Duration, Instant},
};
use tokio::sync::Semaphore;
use uuid::Uuid;

#[derive(Clone)]
struct App {
    auth: PgPool,
    data: PgPool,
    login_window: Arc<Mutex<(Instant, u32)>>,
    login_slots: Arc<Semaphore>,
    dummy_hash: Arc<String>,
}
fn admit_login(window: &Mutex<(Instant, u32)>) -> Result<(), ApiError> {
    let mut w = window
        .lock()
        .map_err(|_| ApiError(StatusCode::SERVICE_UNAVAILABLE))?;
    if w.0.elapsed() >= Duration::from_secs(60) {
        *w = (Instant::now(), 0);
    }
    if w.1 >= 30 {
        return Err(ApiError(StatusCode::TOO_MANY_REQUESTS));
    }
    w.1 += 1;
    Ok(())
}
#[derive(Debug)]
struct ApiError(StatusCode);
impl IntoResponse for ApiError {
    fn into_response(self) -> Response {
        (
            self.0,
            Json(
                serde_json::json!({"error": self.0.canonical_reason().unwrap_or("Request failed")}),
            ),
        )
            .into_response()
    }
}
fn unavailable(_: sqlx::Error) -> ApiError {
    ApiError(StatusCode::SERVICE_UNAVAILABLE)
}
fn unauthorized() -> ApiError {
    ApiError(StatusCode::UNAUTHORIZED)
}
#[derive(Deserialize)]
struct Login {
    email: String,
    password: String,
}
#[derive(Serialize)]
struct Token {
    token: String,
}
fn digest(token: &str) -> Vec<u8> {
    Sha256::digest(token.as_bytes()).to_vec()
}
fn bearer(headers: &HeaderMap) -> Result<&str, ApiError> {
    let token = headers
        .get("authorization")
        .and_then(|v| v.to_str().ok())
        .and_then(|v| v.strip_prefix("Bearer "))
        .ok_or_else(unauthorized)?;
    if token.len() != 64 || !token.bytes().all(|b| b.is_ascii_hexdigit()) {
        return Err(unauthorized());
    }
    Ok(token)
}
async fn user(app: &App, headers: &HeaderMap) -> Result<Uuid, ApiError> {
    sqlx::query_scalar("SELECT user_id FROM identity_private.resolve_session($1)")
        .bind(digest(bearer(headers)?))
        .fetch_optional(&app.auth)
        .await
        .map_err(unavailable)?
        .ok_or_else(unauthorized)
}
async fn login(
    State(app): State<App>,
    Json(input): Json<Login>,
) -> Result<impl IntoResponse, ApiError> {
    admit_login(&app.login_window)?;
    let slot = app
        .login_slots
        .clone()
        .try_acquire_owned()
        .map_err(|_| ApiError(StatusCode::TOO_MANY_REQUESTS))?;
    if input.email.len() > 254 || input.password.len() > 1024 || input.password.is_empty() {
        return Err(unauthorized());
    }
    let record: Option<(Uuid,String,i64)> = sqlx::query_as("SELECT u.id,c.password_hash,c.credential_version FROM public.users u JOIN identity_private.credentials c ON c.user_id=u.id WHERE u.email=$1 AND c.disabled_at IS NULL")
        .bind(input.email.trim().to_lowercase()).fetch_optional(&app.auth).await.map_err(unavailable)?;
    let hash = record
        .as_ref()
        .map(|r| r.1.clone())
        .unwrap_or_else(|| (*app.dummy_hash).clone());
    let valid = tokio::task::spawn_blocking(move || {
        let _slot = slot;
        PasswordHash::new(&hash)
            .map(|h| {
                h.algorithm.as_str() == "argon2id"
                    && Argon2::default()
                        .verify_password(input.password.as_bytes(), &h)
                        .is_ok()
            })
            .unwrap_or(false)
    })
    .await
    .map_err(|_| ApiError(StatusCode::SERVICE_UNAVAILABLE))?;
    if !valid {
        return Err(unauthorized());
    }
    let (id, _, version) = record.ok_or_else(unauthorized)?;
    let mut bytes = [0u8; 32];
    OsRng.fill_bytes(&mut bytes);
    let token = hex::encode(bytes);
    let result=sqlx::query("INSERT INTO identity_private.sessions(user_id,token_digest,credential_version,expires_at) SELECT user_id,$2,credential_version,now()+interval '8 hours' FROM identity_private.credentials WHERE user_id=$1 AND credential_version=$3 AND disabled_at IS NULL")
        .bind(id).bind(digest(&token)).bind(version).execute(&app.auth).await.map_err(unavailable)?;
    if result.rows_affected() != 1 {
        return Err(unauthorized());
    }
    Ok(([("cache-control", "no-store")], Json(Token { token })))
}
async fn logout(State(app): State<App>, headers: HeaderMap) -> Result<StatusCode, ApiError> {
    sqlx::query("UPDATE identity_private.sessions SET revoked_at=now() WHERE token_digest=$1 AND revoked_at IS NULL").bind(digest(bearer(&headers)?)).execute(&app.auth).await.map_err(unavailable)?;
    Ok(StatusCode::NO_CONTENT)
}
async fn me(
    State(app): State<App>,
    headers: HeaderMap,
) -> Result<Json<serde_json::Value>, ApiError> {
    Ok(Json(
        serde_json::json!({"user_id":user(&app,&headers).await?}),
    ))
}
#[derive(Serialize, sqlx::FromRow)]
struct Workspace {
    id: Uuid,
    name: String,
}
async fn workspaces(
    State(app): State<App>,
    Path(tenant): Path<Uuid>,
    headers: HeaderMap,
) -> Result<Json<Vec<Workspace>>, ApiError> {
    let uid = user(&app, &headers).await?;
    let mut tx = app.data.begin().await.map_err(unavailable)?;
    sqlx::query("SELECT set_config('app.tenant_id',$1,true)")
        .bind(tenant.to_string())
        .execute(&mut *tx)
        .await
        .map_err(unavailable)?;
    let role: Option<String> =
        sqlx::query_scalar("SELECT role FROM memberships WHERE tenant_id=$1 AND user_id=$2")
            .bind(tenant)
            .bind(uid)
            .fetch_optional(&mut *tx)
            .await
            .map_err(unavailable)?;
    let allowed = role
        .as_deref()
        .and_then(|r| Role::try_from(r).ok())
        .is_some_and(|r| permits(r, Action::ViewProject, true));
    if !allowed {
        return Err(ApiError(StatusCode::FORBIDDEN));
    }
    let result = sqlx::query_as("SELECT id,name FROM workspaces WHERE tenant_id=$1 ORDER BY name")
        .bind(tenant)
        .fetch_all(&mut *tx)
        .await
        .map_err(unavailable)?;
    tx.commit().await.map_err(unavailable)?;
    Ok(Json(result))
}
#[derive(Serialize, sqlx::FromRow)]
struct Organization {
    id: Uuid,
    name: String,
    role: String,
}
#[derive(Deserialize)]
struct Onboarding {
    name: String,
    workspace: String,
}
#[derive(Serialize, sqlx::FromRow)]
struct CreatedOrganization {
    organization_id: Uuid,
    workspace_id: Uuid,
}
fn onboarding_error(e: sqlx::Error) -> ApiError {
    match e.as_database_error().and_then(|d| d.code()).as_deref() {
        Some("28000") => unauthorized(),
        Some("22023") => ApiError(StatusCode::BAD_REQUEST),
        _ => unavailable(e),
    }
}
async fn organizations(
    State(app): State<App>,
    headers: HeaderMap,
) -> Result<impl IntoResponse, ApiError> {
    let rows = sqlx::query_as::<_, Organization>(
        "SELECT id,name,role FROM identity_private.list_organizations($1)",
    )
    .bind(digest(bearer(&headers)?))
    .fetch_all(&app.auth)
    .await
    .map_err(onboarding_error)?;
    Ok(([("cache-control", "no-store")], Json(rows)))
}
async fn create_organization(
    State(app): State<App>,
    headers: HeaderMap,
    Json(input): Json<Onboarding>,
) -> Result<impl IntoResponse, ApiError> {
    let result = sqlx::query_as::<_, CreatedOrganization>(
        "SELECT organization_id,workspace_id FROM identity_private.create_organization($1,$2,$3)",
    )
    .bind(digest(bearer(&headers)?))
    .bind(input.name)
    .bind(input.workspace)
    .fetch_one(&app.auth)
    .await
    .map_err(onboarding_error)?;
    Ok((
        StatusCode::CREATED,
        [("cache-control", "no-store")],
        Json(result),
    ))
}
async fn ready(State(app): State<App>) -> StatusCode {
    let a = sqlx::query_scalar::<_, i32>("SELECT max(version) FROM platform_schema")
        .fetch_one(&app.data)
        .await;
    let b = sqlx::query("SELECT 1 FROM identity_private.resolve_session(NULL::bytea)")
        .fetch_optional(&app.auth)
        .await;
    if matches!(a,Ok(v) if v>=6) && b.is_ok() {
        StatusCode::OK
    } else {
        StatusCode::SERVICE_UNAVAILABLE
    }
}
async fn assert_safe_role(pool: &PgPool, label: &str) -> Result<(), std::io::Error> {
    let elevated: Option<bool> = sqlx::query_scalar(
        "SELECT rolsuper OR rolcreatedb OR rolcreaterole OR rolbypassrls OR rolreplication \
         FROM pg_catalog.pg_roles WHERE rolname = current_user",
    )
    .fetch_optional(pool)
    .await
    .map_err(|e| std::io::Error::other(e.to_string()))?;
    match elevated {
        Some(false) => Ok(()),
        Some(true) => Err(std::io::Error::other(format!(
            "{label} connects as a role with elevated attributes; refusing to start"
        ))),
        None => Err(std::io::Error::other(format!(
            "{label} role is not visible in pg_roles; refusing to start"
        ))),
    }
}
#[tokio::main]
async fn main() -> Result<(), Box<dyn std::error::Error>> {
    let auth = PgPoolOptions::new()
        .max_connections(5)
        .connect(&std::env::var("AUTH_DATABASE_URL")?)
        .await?;
    let data = PgPoolOptions::new()
        .max_connections(5)
        .connect(&std::env::var("DATABASE_URL")?)
        .await?;
    assert_safe_role(&auth, "AUTH_DATABASE_URL").await?;
    assert_safe_role(&data, "DATABASE_URL").await?;
    let dummy_hash = Argon2::default()
        .hash_password(b"local-invalid-account", &SaltString::generate(&mut OsRng))
        .map_err(|_| std::io::Error::other("Password hash initialization failed"))?
        .to_string();
    let app = Router::new()
        .route("/api/v1/health/live", get(|| async { StatusCode::OK }))
        .route("/api/v1/health/ready", get(ready))
        .route("/api/v1/auth/login", post(login))
        .route("/api/v1/auth/logout", post(logout))
        .route("/api/v1/auth/me", get(me))
        .route(
            "/api/v1/organizations",
            get(organizations).post(create_organization),
        )
        .route("/api/v1/organizations/{tenant}/workspaces", get(workspaces))
        .route(
            "/api/v1/organizations/{tenant}/workspaces/{workspace}/agents",
            get(agents::list).post(agents::create),
        )
        .route(
            "/api/v1/organizations/{tenant}/workspaces/{workspace}/agents/{id}",
            axum::routing::patch(agents::edit),
        )
        .route(
            "/api/v1/organizations/{tenant}/workspaces/{workspace}/agents/{id}/versions",
            get(agents::history),
        )
        .route(
            "/api/v1/organizations/{tenant}/workspaces/{workspace}/agents/{id}/clone",
            post(agents::clone_agent),
        )
        .layer(DefaultBodyLimit::max(32768))
        .with_state(App {
            auth,
            data,
            login_window: Arc::new(Mutex::new((Instant::now(), 0))),
            login_slots: Arc::new(Semaphore::new(2)),
            dummy_hash: Arc::new(dummy_hash),
        });
    // Loopback by default; containers opt in to a private-network bind explicitly.
    let bind = std::env::var("BIND_ADDR").unwrap_or_else(|_| "127.0.0.1:8080".to_string());
    let listener = tokio::net::TcpListener::bind(&bind).await?;
    axum::serve(listener, app).await?;
    Ok(())
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn digest_length() {
        assert_eq!(digest("example").len(), 32);
    }
    #[test]
    fn missing_bearer() {
        assert!(bearer(&HeaderMap::new()).is_err());
    }
}

#[cfg(test)]
mod login_limit_tests {
    use super::*;
    #[test]
    fn rejects_after_window_quota() {
        let window = Mutex::new((Instant::now(), 0));
        for _ in 0..30 {
            assert!(admit_login(&window).is_ok());
        }
        assert!(matches!(
            admit_login(&window),
            Err(ApiError(StatusCode::TOO_MANY_REQUESTS))
        ));
    }
    #[test]
    fn resets_expired_window() {
        let window = Mutex::new((Instant::now() - Duration::from_secs(61), 30));
        assert!(admit_login(&window).is_ok());
    }
}
