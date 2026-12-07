use super::*;
use sqlx::{Postgres, Transaction};
#[derive(Deserialize)]
pub struct NewAgent {
    name: String,
    specialization: String,
    instructions: String,
}
#[derive(Serialize, sqlx::FromRow)]
pub struct Agent {
    id: Uuid,
    name: String,
    enabled: bool,
    version: i32,
    specialization: String,
    instructions: String,
}
async fn scoped(
    app: &App,
    headers: &HeaderMap,
    tenant: Uuid,
    workspace: Uuid,
    action: Action,
) -> Result<Transaction<'static, Postgres>, ApiError> {
    let uid = user(app, headers).await?;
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
    if !role
        .as_deref()
        .and_then(|r| Role::try_from(r).ok())
        .is_some_and(|r| permits(r, action, true))
    {
        return Err(ApiError(StatusCode::FORBIDDEN));
    }
    let exists: bool =
        sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM workspaces WHERE tenant_id=$1 AND id=$2)")
            .bind(tenant)
            .bind(workspace)
            .fetch_one(&mut *tx)
            .await
            .map_err(unavailable)?;
    if !exists {
        return Err(ApiError(StatusCode::NOT_FOUND));
    }
    Ok(tx)
}
pub async fn list(
    State(app): State<App>,
    Path((tenant, workspace)): Path<(Uuid, Uuid)>,
    headers: HeaderMap,
) -> Result<Json<Vec<Agent>>, ApiError> {
    let mut tx = scoped(&app, &headers, tenant, workspace, Action::ViewProject).await?;
    let rows=sqlx::query_as("SELECT a.id,v.name,a.enabled,v.version,v.specialization,v.instructions FROM agents a JOIN LATERAL (SELECT version,name,specialization,instructions FROM agent_versions WHERE tenant_id=a.tenant_id AND workspace_id=a.workspace_id AND agent_id=a.id ORDER BY version DESC LIMIT 1) v ON true WHERE a.tenant_id=$1 AND a.workspace_id=$2 ORDER BY v.name,a.id LIMIT 100").bind(tenant).bind(workspace).fetch_all(&mut *tx).await.map_err(unavailable)?;
    tx.commit().await.map_err(unavailable)?;
    Ok(Json(rows))
}
pub async fn create(
    State(app): State<App>,
    Path((tenant, workspace)): Path<(Uuid, Uuid)>,
    headers: HeaderMap,
    Json(input): Json<NewAgent>,
) -> Result<impl IntoResponse, ApiError> {
    let mut tx = scoped(&app, &headers, tenant, workspace, Action::ManageAgents).await?;
    let name = input.name.trim();
    let specialization = input.specialization.trim();
    let instructions = input.instructions.trim();
    if !valid(name, 120) || !valid(specialization, 120) || !valid(instructions, 4000) {
        return Err(ApiError(StatusCode::BAD_REQUEST));
    }
    let id = Uuid::new_v4();
    sqlx::query("INSERT INTO agents(tenant_id,workspace_id,id,name) VALUES($1,$2,$3,$4)")
        .bind(tenant)
        .bind(workspace)
        .bind(id)
        .bind(name)
        .execute(&mut *tx)
        .await
        .map_err(unavailable)?;
    sqlx::query("INSERT INTO agent_versions(tenant_id,workspace_id,agent_id,version,specialization,instructions,name) VALUES($1,$2,$3,1,$4,$5,$6)").bind(tenant).bind(workspace).bind(id).bind(specialization).bind(instructions).bind(name).execute(&mut *tx).await.map_err(unavailable)?;
    tx.commit().await.map_err(unavailable)?;
    Ok((
        StatusCode::CREATED,
        Json(Agent {
            id,
            name: name.into(),
            enabled: false,
            version: 1,
            specialization: specialization.into(),
            instructions: instructions.into(),
        }),
    ))
}
fn valid(s: &str, max: usize) -> bool {
    let n = s.chars().count();
    n > 0 && n <= max && !s.contains('\0')
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn validates_bounds() {
        assert!(!valid("", 120));
        assert!(!valid(&"a".repeat(121), 120));
        assert!(valid("Architect", 120));
        assert!(!valid("a\0b", 120));
    }
}

#[derive(Deserialize)]
pub struct EditAgent {
    expected_version: i32,
    name: String,
    specialization: String,
    instructions: String,
}
#[derive(Serialize, sqlx::FromRow)]
pub struct Revision {
    version: i32,
    name: String,
    specialization: String,
    instructions: String,
}
async fn latest(
    tx: &mut Transaction<'static, Postgres>,
    tenant: Uuid,
    workspace: Uuid,
    id: Uuid,
) -> Result<Revision, ApiError> {
    sqlx::query_as("SELECT version,name,specialization,instructions FROM agent_versions WHERE tenant_id=$1 AND workspace_id=$2 AND agent_id=$3 ORDER BY version DESC LIMIT 1").bind(tenant).bind(workspace).bind(id).fetch_optional(&mut **tx).await.map_err(unavailable)?.ok_or(ApiError(StatusCode::NOT_FOUND))
}
pub async fn history(
    State(app): State<App>,
    Path((tenant, workspace, id)): Path<(Uuid, Uuid, Uuid)>,
    headers: HeaderMap,
) -> Result<Json<Vec<Revision>>, ApiError> {
    let mut tx = scoped(&app, &headers, tenant, workspace, Action::ViewProject).await?;
    latest(&mut tx, tenant, workspace, id).await?;
    let rows=sqlx::query_as("SELECT version,name,specialization,instructions FROM agent_versions WHERE tenant_id=$1 AND workspace_id=$2 AND agent_id=$3 ORDER BY version DESC LIMIT 100").bind(tenant).bind(workspace).bind(id).fetch_all(&mut *tx).await.map_err(unavailable)?;
    tx.commit().await.map_err(unavailable)?;
    Ok(Json(rows))
}
pub async fn edit(
    State(app): State<App>,
    Path((tenant, workspace, id)): Path<(Uuid, Uuid, Uuid)>,
    headers: HeaderMap,
    Json(input): Json<EditAgent>,
) -> Result<Json<Revision>, ApiError> {
    let mut tx = scoped(&app, &headers, tenant, workspace, Action::ManageAgents).await?;
    let (name, specialization, instructions) = (
        input.name.trim(),
        input.specialization.trim(),
        input.instructions.trim(),
    );
    if !valid(name, 120) || !valid(specialization, 120) || !valid(instructions, 4000) {
        return Err(ApiError(StatusCode::BAD_REQUEST));
    }
    let old = latest(&mut tx, tenant, workspace, id).await?;
    if old.version != input.expected_version {
        return Err(ApiError(StatusCode::CONFLICT));
    }
    let version = old
        .version
        .checked_add(1)
        .ok_or(ApiError(StatusCode::CONFLICT))?;
    // Unique revision key makes concurrent writes conflict instead of overwriting.
    sqlx::query("INSERT INTO agent_versions(tenant_id,workspace_id,agent_id,version,name,specialization,instructions) VALUES($1,$2,$3,$4,$5,$6,$7)").bind(tenant).bind(workspace).bind(id).bind(version).bind(name).bind(specialization).bind(instructions).execute(&mut *tx).await.map_err(|e|if e.as_database_error().and_then(|d|d.code()).as_deref()==Some("23505"){ApiError(StatusCode::CONFLICT)}else{unavailable(e)})?;
    tx.commit().await.map_err(unavailable)?;
    Ok(Json(Revision {
        version,
        name: name.into(),
        specialization: specialization.into(),
        instructions: instructions.into(),
    }))
}
#[derive(Deserialize)]
pub struct CloneAgent {
    name: String,
    expected_version: i32,
}
pub async fn clone_agent(
    State(app): State<App>,
    Path((tenant, workspace, id)): Path<(Uuid, Uuid, Uuid)>,
    headers: HeaderMap,
    Json(input): Json<CloneAgent>,
) -> Result<impl IntoResponse, ApiError> {
    let mut tx = scoped(&app, &headers, tenant, workspace, Action::ManageAgents).await?;
    let name = input.name.trim();
    if !valid(name, 120) {
        return Err(ApiError(StatusCode::BAD_REQUEST));
    }
    let old = latest(&mut tx, tenant, workspace, id).await?;
    if old.version != input.expected_version {
        return Err(ApiError(StatusCode::CONFLICT));
    }
    let id = Uuid::new_v4();
    sqlx::query("INSERT INTO agents(tenant_id,workspace_id,id,name) VALUES($1,$2,$3,$4)")
        .bind(tenant)
        .bind(workspace)
        .bind(id)
        .bind(name)
        .execute(&mut *tx)
        .await
        .map_err(unavailable)?;
    sqlx::query("INSERT INTO agent_versions(tenant_id,workspace_id,agent_id,version,name,specialization,instructions) VALUES($1,$2,$3,1,$4,$5,$6)").bind(tenant).bind(workspace).bind(id).bind(name).bind(&old.specialization).bind(&old.instructions).execute(&mut *tx).await.map_err(unavailable)?;
    tx.commit().await.map_err(unavailable)?;
    Ok((
        StatusCode::CREATED,
        Json(Agent {
            id,
            name: name.into(),
            enabled: false,
            version: 1,
            specialization: old.specialization,
            instructions: old.instructions,
        }),
    ))
}
