# Architecture

JiffyCRM is a microservice-based CRM. Each service lives in its own repository under the `JiffyCRM` organization and is cloned together by `scripts/clone-all.sh`.

## Layout

```
jiffy/
├── overview/        # this repo: orchestration, docs, docker-compose
├── ui/              # Next.js frontend
├── identity-link/   # Go + gRPC identity mapping service
├── membership/      # Go + gRPC organizations, roles, permissions
├── user/            # Go + gRPC user profiles
├── entity/          # Go + gRPC entity and field definitions (DDL)
├── record/          # Go + gRPC record data (DML)
├── agent/           # Go + gRPC read-only AI agent gateway and MCP discovery
├── log/             # Go + gRPC append-only audit log
├── mcp-proto/       # shared MCP protobuf definitions (Go module)
├── auth-service/    # (planned) authentication & authorization
├── contact-service/ # (planned) contacts & accounts
└── deal-service/    # (planned) deals & pipelines
```

## Communication

- The `ui` service owns the Google/Microsoft OAuth flow and calls `identity-link` over gRPC from server-side code only.
- The `ui` server calls `user` over gRPC at `user:50053` for profile reads and writes, forwarding the session user as `x-user-id`.
- The `ui` server will call `membership` over gRPC at `membership:50052` for organization and role management, forwarding the session user as `x-user-id`.
- The `ui` server will call `entity` over gRPC at `entity:50054` for entity and field definitions, forwarding the session user as `x-user-id`.
- The `ui` server will call `record` over gRPC at `record-server:50055` for record data, forwarding the session user as `x-user-id`.
- The `ui` server calls `agent` over gRPC at `agent:50057` for read-only AI agent operations and MCP discovery, forwarding the session user as `x-user-id` and the tenant as `organization_id` in scoped requests.
- The `ui` server calls `log` over gRPC at `log:50056` for the audit log page, forwarding the session user as `x-user-id`.
- Other backend services call `membership` for `CheckPermission` / `CheckPermissions` and `identity-link` for identity resolution.
- Services that expose MCP tools import the shared `mcp-proto` contract instead of redefining tool discovery messages.
- The `record` service consumes entity definitions from `entity` and uses `membership` for permission checks.
- The `agent` service proxies reads to `entity`, `record`, and `membership`, enforces permissions, and strips sensitive field values.
- `entity`, `record`, and `membership` append audit entries to `log` over gRPC after successful mutations (best-effort, async); `ui` calls `log` for the audit log page.
- The browser never calls `identity-link`, `membership`, `user`, `entity`, `record`, `agent`, or `log` directly.
- Planned services will follow the same rule: service-to-service communication over APIs, never direct database access.

## Data

Each service owns its data:

- `ui` uses the shared `jiffycrm` PostgreSQL database (`postgres` container).
- `identity-link` has a dedicated `identity_link` database in its own `identity-postgres` container. It stores provider mappings and HMAC-hashed emails only.
- `membership` has a dedicated `membership` database in its own `membership-postgres` container. It stores organizations, memberships, roles, permissions, and invitation token/email hashes only.
- `user` has a dedicated `user` database in its own `user-postgres` container. It stores opaque `internal_id` values plus profile `name`, `avatar_url`, soft-delete metadata, and timestamps only.
- `entity` has a dedicated `entity` database in its own `entity-postgres` container. It stores entity and field definitions (DDL) only.
- `record` has a dedicated `record` database in its own `record-postgres` container. It stores generic CRM records (DML) under RLS.
- `agent` has a dedicated `agent` database in its own `agent-postgres` container, reserved for future agent configuration. Runtime reads are proxied through gRPC.
- `log` has a dedicated `log` database in its own `log-postgres` container. It stores append-only audit entries as IDs plus event types only.
- No service reads or writes another service's tables.

## Running

- Local: `make clone` then `make up` (or `docker compose up --build`).
- Set `IDENTITY_LINK_HMAC_SECRET` and `MEMBERSHIP_INVITATION_HMAC_SECRET` in the Infisical `jiffycrm` / `dev` environment before starting the stack. Both values must be at least 32 random bytes and must remain stable.
- On first start, the `identity-link-migrate`, `membership-migrate`, `user-migrate`, `entity-migrate`, `record-migrate`, `agent-migrate`, and `log-migrate` one-shot services apply their schemas before the gRPC servers start.
- Dev: run individual services with their own tooling (see each repo's README).
