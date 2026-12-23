# All Microservices

This document is the service catalog for JiffyCRM. Each service lives in its own repository under the [JiffyCRM](https://github.com/JiffyCRM) organization and is cloned by `scripts/clone-all.sh`.

## Current services

| Service | Repository | Runtime | Local endpoint | Data ownership |
| --- | --- | --- | --- | --- |
| overview | [JiffyCRM/overview](https://github.com/JiffyCRM/overview) | Orchestration only | - | None |
| ui | [JiffyCRM/ui](https://github.com/JiffyCRM/ui) | Next.js 16 + Auth.js | http://localhost:3000 | No app database yet; encrypted JWT session cookies |
| identity-link | [JiffyCRM/identity-link](https://github.com/JiffyCRM/identity-link) | Go + gRPC + pgx | `localhost:50051` | Dedicated `identity_link` PostgreSQL database |
| membership | [JiffyCRM/membership](https://github.com/JiffyCRM/membership) | Go + gRPC + pgx | `localhost:50052` | Dedicated `membership` PostgreSQL database |
| user | [JiffyCRM/user](https://github.com/JiffyCRM/user) | Go + gRPC + pgx | `localhost:50053` | Dedicated `user` PostgreSQL database |
| entity | [JiffyCRM/entity](https://github.com/JiffyCRM/entity) | Go + gRPC + pgx | `localhost:50054` | Dedicated `entity` PostgreSQL database |
| record | [JiffyCRM/record](https://github.com/JiffyCRM/record) | Go + gRPC + pgx | `localhost:50055` | Dedicated `record` PostgreSQL database |
| agent | [JiffyCRM/agent](https://github.com/JiffyCRM/agent) | Go + gRPC + pgx | `localhost:50057` | Dedicated `agent` PostgreSQL database |
| log | [JiffyCRM/log](https://github.com/JiffyCRM/log) | Go + gRPC + pgx | `localhost:50056` | Dedicated `log` PostgreSQL database |
| email | [JiffyCRM/email](https://github.com/JiffyCRM/email) | Go + gRPC + pgx | planned (`localhost:50058`) | Dedicated `email` PostgreSQL database |
| invitation | [JiffyCRM/invitation](https://github.com/JiffyCRM/invitation) | Go + gRPC + pgx | planned (`localhost:50059`) | Dedicated `invitation` PostgreSQL database |
| wiki | [JiffyCRM/wiki](https://github.com/JiffyCRM/wiki) | Go + gRPC + pgx | planned (`localhost:50060`) | Dedicated `wiki` PostgreSQL database |
| mcp-proto | [JiffyCRM/mcp-proto](https://github.com/JiffyCRM/mcp-proto) | Shared Go protobuf library | - | None |

### overview

Meta repository. Contains the bootstrap and update scripts, service catalog, architecture docs, shared `docker-compose.yml`, and development tooling. It runs no application code and owns no data.

### ui

Next.js App Router frontend using shadcn/ui.

- Owns the Google and Microsoft Entra ID OAuth/OIDC flow through Auth.js.
- Calls `identity-link.GetOrCreate` from server-side code only.
- Calls `user.UpsertUser` / `user.GetUser` from server-side code when the
  profile flow is enabled.
- Stores the internal user ID in an encrypted JWT session cookie. Profile
  fields stay in the `user` service, not in the JWT.
- Never exposes email, provider subject, or OAuth tokens to the browser session.
- Does not currently use a database or Auth.js adapter.
- Is linked to the shared Infisical `jiffycrm` / `dev` environment through `.infisical.yaml`.

### identity-link

Go gRPC service that owns the mapping from external provider identities to internal opaque user IDs.

- Providers are normalized external names such as `google` and `microsoft-entra-id`.
- Microsoft subjects are stored as `${tid}:${oid}` to avoid cross-tenant collisions.
- Emails are stored only as HMAC-SHA256 hashes; no plaintext email column exists.
- Uses a dedicated `identity_link` database and runtime role.
- Exposes its own README and complete documentation under `docs/`.
- Is linked to the shared Infisical `jiffycrm` / `dev` environment through `.infisical.yaml`.

### membership

Go gRPC service that owns organizations, memberships, Discord-style roles, role
hierarchy, effective permissions, and invitations.

- Uses a dedicated `membership` database and runtime role.
- Stores only `internal_id` values from identity-link; no plaintext email,
  name, or avatar.
- Invitations store an HMAC digest of the email using
  `MEMBERSHIP_INVITATION_HMAC_SECRET` and resolve existing users through
  `identity-link.FindByEmail`.
- Enforces role hierarchy and prevents granting permissions the actor does not
  hold.
- Exposes `CheckPermission`, `CheckPermissions`, and
  `GetEffectivePermissions` for other backend services.
- Is linked to the shared Infisical `jiffycrm` / `dev` environment through
  `.infisical.yaml`.

### user

Go gRPC service that owns user profiles.

- Uses a dedicated `user` database and runtime role.
- Stores only `internal_id` from identity-link plus `name`, optional
  `avatar_url`, `deleted_at`, and timestamps; no email, provider subject, or
  other PII.
- `UpsertUser` and `DeleteUser` are self-service and require
  `internal_id == x-user-id`.
- `GetUser` is available to any authenticated caller and is backed by a short
  TTL cache.
- `DeleteUser` is a soft delete; a later upsert restores the profile.
- Verifies that the user exists in `identity-link` before upserting.
- Is linked to the shared Infisical `jiffycrm` / `dev` environment through
  `.infisical.yaml` when it needs the shared dev stack.

### entity

Go gRPC service that owns the DDL (entity and field definitions) for JiffyCRM.

- Uses a dedicated `entity` database and runtime role.
- Stores only `internal_id` values from identity-link; no plaintext email,
  name, or avatar.
- CRUD for `entity_definition` and `field_definition` (text, number, enum,
  boolean, date, datetime, reference, email, phone, url).
- Seeds default entities (Account, Contact, Lead, Deal, Activity, Task) with
  `is_default = true` when a new organization is created.
- Enforces the MCP description lock: default entity/field descriptions cannot
  be changed.
- All mutating operations require the appropriate permission from membership
  (`entity.definition.*`, `entity.field.*`).
- Exposes `CheckPermission`-backed authorization via membership for UI and
  other backend services.
- Is linked to the shared Infisical `jiffycrm` / `dev` environment through
  `.infisical.yaml`.

### agent

Go gRPC service that provides a read-only AI agent gateway for JiffyCRM.

- Uses a dedicated `agent` database and runtime role (minimal schema for future agent config).
- Proxies read operations to entity, record, and membership services.
- Enforces permission checks via membership before every proxied call.
- Filters sensitive data using field-level `is_sensitive` flags from entity service.
- Implements `mcp.v1.MCPService.Describe` for BYOK LLM tool discovery.
- Returns only tools the caller has permission for.
- Does not store or return plaintext email, name, or avatar.
- BYOK LLM keys stored in membership's `llm_provider_keys` table.

### log

Go gRPC service that owns the append-only, per-organization audit log.

- Uses a dedicated `log` database and runtime role.
- Entries store actor, event type, organization, affected subject IDs, and an
  `is_agentic` flag; no display strings, record data, emails, or secrets.
- Callers (entity, record, membership) append best-effort and asynchronously
  after a successful mutation; log failures never fail the user action.
- `ListLogs` requires `log.read` from membership; the Owner `*` expands to it.
- No update or caller-facing delete exists; the 6-month retention purge and
  internal `PurgeOrganizationLogs` are the only deletion paths.
- `entity` and `record` vendor its proto; `ui` loads it via proto-loader.
- Is linked to the shared Infisical `jiffycrm` / `dev` environment through
  `.infisical.yaml`.

### mcp-proto

Shared Go module containing the canonical `mcp.v1` protobuf contract for MCP
tool discovery.

- Defines `MCPService.Describe`, `ToolDefinition`, and the JSON Schema format
  used to advertise tools to AI agents.
- Is a library, not a running service; it owns no data and exposes no port.
- Services that implement MCP import it through the published Go module and
  vendored/generated protobuf stubs.
- `entity` and `agent` will implement it when MCP Describe support is added.

## Local infrastructure

These are development components in `docker-compose.yml`, not independently versioned services.

| Component | Image | Purpose | Local endpoint |
| --- | --- | --- | --- |
| postgres | `postgres:latest` | Existing UI/CRM database container (`jiffycrm`); not used by auth today | `localhost:5432` |
| identity-postgres | `postgres:16-alpine` | Dedicated identity-link database (`identity_link`) | Internal only |
| identity-link-migrate | Built from identity-link | One-shot identity-link migration job | - |
| membership-postgres | `postgres:16-alpine` | Dedicated membership database (`membership`) | Internal only |
| membership-migrate | Built from membership | One-shot membership migration job | - |
| user-postgres | `postgres:16-alpine` | Dedicated user profile database (`user`) | Internal only |
| user-migrate | Built from user | One-shot user migration job | - |
| entity-postgres | `postgres:16-alpine` | Dedicated entity database (`entity`) | Internal only |
| entity-migrate | Built from entity | One-shot entity migration job | - |
| record-postgres | `postgres:16-alpine` | Dedicated record database (`record`) | Internal only |
| record-migrate | Built from record | One-shot record migration job | - |
| agent-postgres | `postgres:16-alpine` | Dedicated agent database (`agent`) | Internal only |
| agent-migrate | Built from agent | One-shot agent migration job | - |
| log-postgres | `postgres:16-alpine` | Dedicated log database (`log`) | Internal only |
| log-migrate | Built from log | One-shot log migration job | - |
| adminer | `adminer:latest` | Optional database UI, enabled with `make db` | http://localhost:8080 |

All containers share the `jiffycrm-network` Compose network.

## Communication rules

- The browser talks only to the UI.
- The UI server calls `identity-link` over gRPC at `identity-link:50051` inside Compose, or `localhost:50051` locally.
- The UI server calls `user` over gRPC at `user:50053` inside Compose, or `localhost:50053` locally, and forwards the session user as `x-user-id`.
- The UI server will call `membership` over gRPC at `membership:50052` inside Compose, or `localhost:50052` locally, and forwards the session user as `x-user-id`.
- The UI server will call `entity` over gRPC at `entity:50054` inside Compose, or `localhost:50054` locally, for entity and field definitions, forwarding the session user as `x-user-id`.
- The UI server will call `record` over gRPC at `record:50055` inside Compose, or `localhost:50055` locally, for record data (DML), forwarding the session user as `x-user-id`.
- The UI server calls `agent` over gRPC at `agent:50057` inside Compose, or `localhost:50057` locally, for AI agent read operations, forwarding the session user as `x-user-id` and the tenant as `organization_id` in each scoped request.
- The UI server calls `log` over gRPC at `log:50056` inside Compose, or `localhost:50056` locally, for the audit log page, forwarding the session user as `x-user-id`.
- Planned services: `email` (`50058`), `invitation` (`50059`), and `wiki` (`50060`).
- Other backend services call `membership` for `CheckPermission` / `CheckPermissions` and `identity-link` for identity resolution.
- Services that expose MCP tools import the shared `mcp-proto` contract instead of redefining tool discovery messages.
- The `record` service consumes entity definitions from `entity` and uses `membership` for `record.*` permission checks.
- The `agent` service proxies reads to `entity`, `record`, and `membership`, and calls `membership` for permission checks.
- `entity`, `record`, and `membership` append audit entries to `log` at `log:50056` inside Compose (best-effort, after successful mutations); `ui` calls `log` over gRPC for the audit log page.
- `log` uses `membership` only for `ListLogs` `log.read` authorization.
- The browser never calls `identity-link`, `membership`, `user`, `entity`, `record`, `agent`, `email`, `log`, `invitation`, or `wiki` directly.
- Services never read or write another service's database.

## Identity flow

```text
Browser -> UI OAuth callback (Google / Microsoft Entra ID)
        -> UI server-side gRPC GetOrCreate
        -> identity-link
        -> identity_link PostgreSQL
        -> internal user_id returned
        -> UI server-side gRPC UpsertUser (profile name/avatar)
        -> user service / user PostgreSQL
        -> UI session cookie contains only user_id
```

## Dev secrets and tooling

- Shared dev secrets are managed in Infisical project `jiffycrm`, environment `dev`.
- Each repository that needs direct secret access contains an `.infisical.yaml` with the project ID only.
- `make up` runs Docker Compose through `infisical secrets-manager run --env=dev`.
- `make secrets-check` verifies the required values are available.
- `make db` starts Adminer; `make db-stop` stops it.
- See the [README](README.md) for the full Makefile command list and database UI credentials.

## Planned

| Service | Description |
| --- | --- |
| auth-service | Future extraction of authentication only if JiffyCRM needs per-customer SSO/SAML/SCIM, token issuance to other services, or centralized session revocation. Current Google/Microsoft OAuth remains in the UI. |
| contact-service | Contact and account management. |
| deal-service | Deals, pipelines, and opportunities. |

## Adding a service

1. Create the repository under the `JiffyCRM` organization.
2. Add it to `scripts/clone-all.sh`.
3. Add its Compose service, network, and dedicated database to `docker-compose.yml`.
4. Add its dev secrets to the Infisical `jiffycrm` project and commit an `.infisical.yaml` containing only the project ID.
5. Update this catalog with its runtime, local endpoint, and data ownership.
6. Update `docs/architecture.md` and the service README.
