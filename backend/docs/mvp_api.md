# MVP REST API

All routes except `GET /health` require `Authorization: Bearer <Supabase access token>` verified against the configured project. User identity always comes from the verified JWT. Account access is loaded from server-controlled user_access; blocked accounts are rejected before business handlers. No frontend role promotion exists.

| Method | Route (under /api/v1) | Contract |
|---|---|---|
| GET | /auth/me | Verified identity, role and account status |
| GET / POST / PATCH | /me/profile, /me/profile/ensure, /me/profile | Existing Profile API; editable full_name/avatar_url only |
| GET / PATCH | /me/reminders | Existing HH:mm, unique days 1–7, boolean settings |
| GET | /lessons | Published only; page/page_size/q/level; response data + meta |
| GET | /lessons/:id | Published lesson with instructions and cover_media_id |
| GET | /lessons/:id/learning | Lesson, Markdown-derived steps, own progress, referenced catalog chords |
| PATCH | /me/lessons/:id/progress | `{step_index}`; sequential forward progress, completion never reset |
| POST | /me/lessons/:id/complete | Empty object; saved progress must have reached last step |
| GET | /exercises | Published questions with public fields only; optional lesson_id/page/page_size/q; data + pagination |
| POST | /exercises/:id/answer | `{answer,request_id}`; UUID request_id identifies one submission; server returns score/key/explanation after grading |
| GET | /me/overview, /me/progress | Own completed lessons, recent practice, attempts and bounded aggregate metrics |
| GET | /chords, /songs, /songs/:id | Catalog from existing Supabase tables |
| GET / POST | /me/favorites | Read/hydrate own rows; create `{item_type,item_id}` idempotently |
| DELETE | /me/favorites/:id | Remove only own favorite; returns `{data:null}` |
| GET | /me/practice/active | Own active row or null |
| POST | /me/practice/start | `{exercise_type,notes?}`; returns current active session or starts one |
| POST | /me/practice/:id/finish | Empty object; server clock computes duration; repeated finish returns same stored result |
| GET / POST | /admin/lessons | Existing Admin lesson list/create |
| GET / PATCH / DELETE | /admin/lessons/:id | Existing detail/update/archive; no hard lesson deletion |
| POST | /admin/lessons/:id/publish | Existing controlled publication |
| GET / POST / DELETE | /admin/media, /admin/media, /admin/media/:id | Private images; max 10 MiB, JPEG/PNG/WebP decoded on server; referenced media cannot be removed |
| GET | /media/:id/content | Authenticated binary image; no public/signed URL returned |
| GET / POST | /admin/exercises | Admin list/create; full validated MCQ input |
| PATCH / DELETE | /admin/exercises/:id | Full validated edit / hide (is_published=false); attempts preserved |
| GET | /admin/users | page/page_size/q; service-only narrow RPC returns id/email/role/status/created_at/total_count |
| PATCH | /admin/users/:id/status | `{status:active|blocked}`; existing User only, not self or other Admin |

Business writes added for MVP require STAGE3 flags plus MVP_SCHEMA_APPROVED. These switches remain false in `.env.example`; they are manual operator attestations, never an automatic migration. Ordinary profile/reminder/favorite operations use user-context clients. Only validated grading/progress/clock operations use the internal server client for server-owned columns. Admin operations separately require trusted active Admin authorization.

Responses use `{data:...}`; validation rejects unknown properties. Errors use the existing `{error:{code,message},requestId}` shape. Missing schema/upstream failure returns sanitized 503; permission denial 403; malformed input 422; conflicting state 409; missing/invisible content 404. Do not send score, duration, user_id, role or timestamps to User mutation endpoints.

Data API and Storage RLS safety must be tested on Development after approved SQL. Mock/HTTP tests do not prove PostgreSQL RLS. See `docs/mvp_development.md` at repository root for approval order and real two-account acceptance steps.

## Rich lessons and guided practice

- User lesson detail adds `learning_content` with goals, ordered steps, validated chord diagrams and fretboard patterns. Admin detail retains raw Markdown. `GET /me/lesson-progress` returns own completion/current_step rows. `GET /lessons?practice=fretboard` filters published guided fretboard lessons.
- `POST /me/practice/start` optionally accepts `practice_config: {chord_ids: UUID[2..8], target_seconds: 30..1800, interval_seconds: 1..30}` for chord_transition only. IDs must refer to the actual chord catalog. No client score/success_count/duration override is accepted. Finish caps server-computed time at the configured target. Requires the separately approved practice_config column.
- `GET /admin/curriculum` returns the original authoring pack to Admin only. `GET /admin/curriculum/:slug/cover` returns protected PNG bytes from backend/assets/curriculum; no public URL. `GET /admin/chords` reads catalog; `POST /admin/chords` creates a validated diagram, refusing duplicate names without overwriting existing rows.
- Curriculum import in React uses the normal Media, Lessons and Exercises Admin APIs. Lessons remain drafts until explicitly published. The question-ready checkbox controls whether questions become visible after their parent lesson is published. No seed runs at server startup and no migration is executed by application code.
