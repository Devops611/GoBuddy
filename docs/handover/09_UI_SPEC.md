# Frontend product and design specification

English UI. Visual direction: professional dark navy dashboard with restrained blue/violet glow; use glass only when contrast remains readable. Current CSS is baseline, not final design. Proposed tokens: bg #080C19, surface #10192B, border #29344B, text #F1F5F9, muted #A1AEC4, accent #A5B4FC; validate WCAG AA contrast and color-independent status. Typography: system sans, 14–16px body, 24–32px page titles, mono IDs; spacing 4/8/12/16/24/32; visible focus. Desktop sidebar + top bar + content; mobile drawer and single-column forms, touch targets >=44px. Reduce motion preference; no animated avatar required for MVP.

| Screen / proposed route | Content and actions | States and permission |
|---|---|---|
| /login | email/password, MFA and recovery entry | invalid, throttled, unavailable, busy; no token in storage |
| /onboarding | org and first workspace, invitation | validation, duplicate, retry-safe success; authenticated |
| /w/:id/overview | workspace switcher, measured run/agent metrics, tasks/approvals | empty/loading/error; never fabricated data |
| /w/:id/agents | search/filter, agent cards, create/edit/clone/history, status | viewer read, manager edit; stale 409 refresh diff |
| /w/:id/teams | team list, leader, members, hierarchy graph + accessible list | reject cycles/cross-scope; explicit empty |
| /w/:id/projects | project list, tasks, dependencies and artifacts | permission-aware create/assign, pagination |
| /w/:id/workflows | visual DAG, node inspector, validation, publish versions | keyboard-accessible alternative to canvas; invalid cycles shown |
| /w/:id/runs | run list, timeline, steps, logs, budget, cancel/pause | stream reconnect, stale data label, actual vs requested state |
| /w/:id/approvals | action details, normalized parameters, risk, policy, expiry | recent MFA, approve/reject, changed/expired lockout |
| /w/:id/knowledge | document ingest, source preview, search, ACL, deletion | upload/processing/failure, source access denied |
| /w/:id/chat | scoped conversation, coworker picker, attachments, citations | streaming, cancel, consent, pending tool approval |
| /w/:id/integrations | provider/MCP catalog, secret references, test | no raw key reveal, disabled until authorized |
| /w/:id/settings | profile, security, membership, policies, usage/audit | owner/admin scopes; confirmation for destructive operations |

Use React Router, typed API client and TanStack Query cache keys containing tenant/workspace/user; cancel outstanding requests and clear caches on scope/logout. Never accept stale responses into new workspace. Server authority controls every action; UI hides/disables based on permissions but handles 403. Standard loading skeleton, empty CTA, recoverable error, success toast, form field errors. Preserve unsaved edits with explicit confirmation. Accessibility: semantic landmarks, labels, keyboard navigation, focus trap and return, live regions for run events without flooding, text alternatives to graphs, contrast and reduced motion. E2E at mobile/desktop widths; screenshots only after actual browser render.

Agent wizard steps: identity/template -> instructions -> provider/model -> capabilities and memory -> budget/timeout -> review and save disabled. Team wizard: name/mission -> leader/members -> reporting graph -> permission review. Workflow wizard: objective -> nodes/dependencies -> input/output -> limits/approval -> validate/publish. High-risk approval must show exact effect and scope, not generic OK. Use honest operational indicators, timestamps and provenance.
