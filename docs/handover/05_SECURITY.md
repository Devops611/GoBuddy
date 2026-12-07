# Security, privacy and governance

## Threat model and controls
| Threat | Control | Required proof |
|---|---|---|
| Cross-tenant IDOR | Scoped lookup, composite FKs, forced RLS, workspace ACL, no client-asserted roles | Two tenant/two workspace fixture tests on every endpoint and pooled connection |
| Credential theft/brute force | Argon2id cost policy, MFA, account/IP throttling, opaque random sessions, revoke/rotate, no-store | Invalid/expired/revoked/disabled/replay tests; rate-limit abuse test |
| SQL injection | Bound parameters, deny arbitrary SQL, narrow DB roles | Injection and privilege negative tests |
| Prompt injection | Treat retrieved content as data, separate instructions, tool schema and independent policy | Adversarial document/tool result cannot grant permission |
| SSRF/path escape | Approved provider hosts, DNS/IP revalidation, block loopback/private/metadata unless specific authorized local adapter, sandbox path allowlist | Redirect, symlink and egress negative tests |
| Malicious tool/agent | Per-agent capability grants, sandbox nonroot, no host socket, resource limits, approval gate | Denied tool/argument and privilege escalation tests |
| Approval replay/TOCTOU | Bind tenant, actor, run, exact args hash, policy/config revision, expiry, nonce; consume atomically; revalidate at execute | Changed args, expired and replay denied; concurrent consume once |
| Duplicate effects | Idempotency, fencing, effect journal, unknown-effect reconciliation | Kill worker before/after call, duplicate delivery tests |
| Secret leak | Secret manager, encrypted storage, redaction, no public repo secrets, minimal provider context | Log/artifact/browser scan and secret rotation drill |
| Data retention/privacy | ACL-filtered retrieval, consent and classification, export/delete, documented backup retention | Cross-scope retrieval and deletion drill |
| Supply chain | Lockfiles, pin CI/actions/images, SBOM, vulnerability and license review | Reproducible build and approved scan evidence |
| Resource abuse | Tenant quotas, token/cost reservation, max runtime, bounded concurrency/body/stream | Load, budget exhaustion and cancellation tests |

## Human permissions (target, refine with owner)
Owner: org policy, secrets, deployment approval. Admin: membership, providers, scoped administration; no default deployment approval or raw secret access. Manager: scoped agents/teams/projects, workflow authoring; no policy bypass. Operator: run approved workflows/assigned tasks, stop within scope. Viewer: read permitted data. Owner role never overrides tenant scope. Default deny for unknown role/action. Membership, resource and policy checked server-side; UI visibility is not authorization. Sensitive approvals require recent MFA and audit. Current RBAC source does not implement all target actions.

## Agent permissions
Separate principal with no implicit human role. Effective capabilities = tenant policy ∩ workspace policy ∩ agent revision grants ∩ run grant ∩ tool scope. Policy engine returns allow/deny/approval-required with reason; missing config denies. No credential reads, host admin, arbitrary network, deployment, payments or external communications by default. Human approvals cannot grant beyond policy. Use least privilege, revocable capability, separate tool identity. Stop and reconcile when outcome unknown.

## Data and operations
Classify public/internal/confidential/secret. Encrypt transport and storage; secrets via managed references; never log session digest/token or credentials. Production isolated from dev and staging, restricted firewall, private DB, backups encrypted and restore tested. Review jurisdiction/retention with owner before real customer data. Incident playbook: stop affected workflows, revoke tokens/keys, preserve redacted evidence, isolate service, remediate and verify; notify responsible owner under applicable policy. No destructive cleanup before evidence preservation.
