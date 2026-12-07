# API and data contracts

## Actual routes in backend/src/main.rs
Base /api/v1. Bearer opaque 64 hex characters for authenticated routes. JSON unless status-only. The list is source-derived; verify against actual runtime. Existing error responses use generic status reason.
| Method | Path | Input / result |
|---|---|---|
| GET | /health/live | 200 |
| GET | /health/ready | 200 or 503; schema >=6 and auth query |
| POST | /auth/login | email,password -> token |
| POST | /auth/logout | bearer -> 204 |
| GET | /auth/me | bearer -> user_id |
| GET | /organizations | list id,name,role |
| POST | /organizations | name,workspace -> organization_id,workspace_id; 201 |
| GET | /organizations/{tenant}/workspaces | list id,name |
| GET | /organizations/{tenant}/workspaces/{workspace}/agents | list agent current revision |
| POST | /organizations/{tenant}/workspaces/{workspace}/agents | name,specialization,instructions -> disabled agent; 201 |
| PATCH | /organizations/{tenant}/workspaces/{workspace}/agents/{id} | expected_version,name,specialization,instructions -> revision; 409 stale |
| GET | /organizations/{tenant}/workspaces/{workspace}/agents/{id}/versions | revision list |
| POST | /organizations/{tenant}/workspaces/{workspace}/agents/{id}/clone | name,expected_version -> disabled clone; 201 |

## Current schema
platform_schema(version); users(id,email,created_at); organizations(id,name,created_at); memberships(tenant_id,user_id,role); workspaces(tenant_id,id,name,created_at); identity_private.credentials(user_id,password_hash,credential_version,disabled_at,updated_at); identity_private.sessions(id,user_id,token_digest,credential_version,created_at,expires_at,revoked_at); agents(tenant_id,workspace_id,id,name,enabled,created_at); agent_versions(tenant_id,workspace_id,agent_id,version,specialization,instructions,created_at,name). See SQL for exact constraints/privileges. Auth functions resolve_session, list_organizations, create_organization. No team/queue tables currently.

```mermaid
erDiagram
 USERS ||--o{ MEMBERSHIPS : joins
 ORGANIZATIONS ||--o{ MEMBERSHIPS : grants
 ORGANIZATIONS ||--o{ WORKSPACES : owns
 USERS ||--o| CREDENTIALS : authenticates
 CREDENTIALS ||--o{ SESSIONS : issues
 WORKSPACES ||--o{ AGENTS : contains
 AGENTS ||--o{ AGENT_VERSIONS : revises
```

## Proposed API groups (not implemented)
Use prefix /api/v1/organizations/{tenant}/workspaces/{workspace} for scoped resources. All mutations authorize and audit. Stable cursor pagination; idempotency key on creation/run/approval; expected_version for edits. OpenAPI with examples and schemas before UI integration. Status: 400 invalid, 401 unauthenticated, 403 denied, 404 absent/scoped invisibility policy, 409 conflict, 422 invalid transition, 429 limit, 503 transient unavailable. Standard error {code,message,request_id,field_errors?}; no sensitive detail.
| Group | Proposed operations | Domain tables |
|---|---|---|
| Identity | provision/invite, MFA enroll/verify, session list/revoke, recovery | invitations, mfa_factors, recovery_tokens, workspace_memberships |
| Agents | enable/disable, config/policy revision, paginated list/history | agent_policy_versions, agent_capabilities |
| Teams | GET/POST teams, PATCH team, PUT/DELETE memberships, reporting edges | teams, team_members, team_edges; composite scope; cycle transaction guard |
| Projects/tasks | CRUD projects/tasks, assign, dependencies, artifacts | projects, tasks, task_dependencies |
| Workflows | CRUD draft, validate, publish, list versions | workflows, workflow_versions, workflow_nodes, workflow_edges |
| Runs | POST runs, GET run/steps, pause/resume/cancel, events | runs, run_steps, jobs, job_attempts, outbox, run_events |
| Approvals | list/detail, approve/reject, expire | approvals, approval_consumptions, effect_journal |
| Providers | catalog, create config, test, usage | provider_configs, secret_refs, budget_reservations, usage_events |
| Tools | catalog, grants, invoke through gateway | tool_definitions, tool_grants, tool_invocations |
| Knowledge | upload/ingest/status/search/delete | documents, chunks, embeddings, document_acl, ingestion_jobs |
| Audit | scoped list/export | audit_events, artifacts |

All proposed tenant/workspace tables use matching composite foreign keys, RLS, scoped indexes and restricted service roles; exact DDL designed and tested per migration. Job fencing token and state version bigint; event stream ordered IDs; money as integer minor units with currency or fixed precision decimal; tokens integer; UTC timestamps. Approval digest uses canonical serialization with defined version, not arbitrary JSON ordering. No destructive hard delete without retention decision.
