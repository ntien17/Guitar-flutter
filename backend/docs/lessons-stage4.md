# Stage 4.2 — Lesson Management API

All paths require a Supabase Bearer access token verified by Stage 4.1.
Existing authenticate composes requireAuth + requireActiveUser; the Admin
namespace also uses requireAdmin. User-context reads retain RLS. Privileged
writes obtain the server client only after Admin authorization and write gates.
No schema, account, Storage or runtime configuration change is part of this stage.

| Method/path | Access | Result |
|---|---|---|
| GET /api/v1/lessons | Active User/Admin | Published summaries, pagination |
| GET /api/v1/lessons/:id | Active User/Admin | Published detail and learning_content |
| GET /api/v1/admin/lessons | Active Admin | All statuses, optional status filter |
| GET /api/v1/admin/lessons/:id | Active Admin | Raw editable lesson detail |
| POST /api/v1/admin/lessons | Active Admin | Create draft, HTTP 201 |
| PATCH /api/v1/admin/lessons/:id | Active Admin | Edit allowlisted fields |
| POST /api/v1/admin/lessons/:id/publish | Active Admin | Publish validated instructions |
| POST /api/v1/admin/lessons/:id/archive | Active Admin | Archive, no physical delete |
| POST /api/v1/admin/lessons/:id/restore | Active Admin | Archived to draft |
| DELETE /api/v1/admin/lessons/:id | Active Admin | Existing archive alias, HTTP 200 |

DTOs remain unchanged: detail/mutations return `{data: lesson}`, lists return
`{data: lessons, meta: {page, page_size, total}}`. The User detail retains its
existing parsed learning_content; Admin gets original content_markdown. Errors
retain `{error: {code, message, fields?}, requestId}` and X-Request-Id. Draft and
archived details return 404 on User routes, including for Admin using User routes.

Create requires title, topic, level, duration_minutes, order_index and
content_markdown. Description defaults to empty, cover_media_id to null. PATCH
allows those fields plus description, cover_media_id and legacy status=draft or
archived. It cannot set published, id, created_at, role or arbitrary columns.
Empty PATCH, invalid UUID/status, extra query/body fields and invalid values
return 422. Actions take an empty body and no query parameters.

Publish requires nonempty title/instructions with parsed learning steps and a
valid existing cover if referenced. Archived lessons must be restored first
(409 LESSON_ARCHIVED). Restore returns draft, never published; repeating a
restore on draft returns that draft. Restore on published returns 409
INVALID_LESSON_TRANSITION. Legacy PATCH status=draft still supports unpublishing
and restoring for existing React clients. Archive may be repeated. Publish,
archive, restore and legacy status PATCH use conditional updates to reject a
concurrent observed state change with 409 DATA_CONFLICT. No lesson DELETE is
sent to PostgreSQL. These checks do not introduce database version columns or
claim serializable editing of all content fields.

## Gates and acceptance

Reads require STAGE3_READ_ENABLED. Mutations additionally require
STAGE3_WRITE_ENABLED and STAGE3_SCHEMA_APPROVED, plus the existing per-request
lessons/media_assets/user_access shape probes and server Admin key. No gate is
enabled here. Missing approval returns STAGE3_DISABLED or STAGE3_WRITES_DISABLED;
unavailable schema returns STAGE3_SCHEMA_UNAVAILABLE. MVP_SCHEMA_APPROVED is
not required for these Lesson operations. A cover still uses the existing Media
service; no upload or bucket setup was added.

Run `npm run check --prefix backend`. Tests use intercepted Supabase transports
and mock identities only. They cover the lifecycle, aliases/DTOs, published-only
reads, guards, validation, gates and conditional-update conflicts. This does not
prove real JWT/RLS, server-key privileges or Development integration acceptance.
