# Stage 5.1 — Lesson Content Management

## Storage and compatibility

Development was checked with read-only REST probes: `lessons.content` and
`lesson_content_media` do not exist. No migration or application-data write was
performed by this stage. Existing `content_markdown` remains the legacy format;
the new canonical authoring document is proposed as nullable `lessons.content`
JSONB. No old lesson is converted, backfilled, published or deleted automatically.

The proposal is `supabase/review/stage5_1_lesson_content.proposed.sql`, with
`review_approved=false` and final ROLLBACK. It is Development-specific and is
not an execution artifact. It requires the already-reviewed Core and private
Storage SELECT policy. Separate approval is required before applying anything.

The migration adds the private JSON column and a `lesson_content_media` relation.
The relation is necessary for multiple block images: an AFTER INSERT/UPDATE OF
content trigger atomically derives references, and FK RESTRICT prevents removing
images used by draft, published or archived content. It does not touch the Auth,
Profile or Reminders signup triggers. The narrowly scoped SECURITY DEFINER trigger
has a fixed pg_catalog search_path, qualified relations, no dynamic SQL, and no
client EXECUTE grant or user-controlled SQL/object names.

Authenticated users receive NO SELECT/INSERT/UPDATE grant for the JSON column:
quiz keys must not leak through the direct Supabase Data API. Only the Backend
server client reads/writes it. Detail reads first authorize the lesson through
the existing JWT/RLS row query, then read the document server-side (published
filter repeated for User reads) and remove quiz keys/explanations from the User
DTO. An installation without a privileged key can still return existing public
Markdown under RLS; it does not read a private document. New document writes
still require the existing Admin/write gates and server key.

The proposal extends metadata read RLS only as necessary for block images via
the reference relation. Its own RLS allows active Admin or active User with a
published lesson. The existing Storage SELECT policy remains unchanged and
continues to consult metadata RLS. No new Storage bucket, public URLs, frontend
write privileges, or unrestricted image-read policy is introduced.

## Version 1 wire contract

`shared/lesson-content.d.ts` defines the TypeScript contract. Flutter public DTOs
are in `lib/features/learning/models/lesson_content.dart`. Canonical shape:

```json
{
  "version": 1,
  "blocks": [
    {"id":"UUID","type":"text","order":0,"data":{"title":"Tư thế","text":"Ngồi thẳng, thả lỏng vai."}}
  ]
}
```

| Type | Data |
|---|---|
| text | title, text |
| image | media_id, alt, caption; private Media Library reference |
| chord | name, positions[6], fingers[6], base_fret, instructions; string 6 → 1, -1 muted, 0 open, absolute fret numbers |
| quiz | question, options[{id,text}], correct_option_id, explanation; the last two fields are Admin/server-only |
| practice | title, duration_seconds, chords[], target_changes, instructions |

Limits: 1–50 blocks, unique UUIDs, order exactly matching zero-based array order,
64 KiB of normalized UTF-8 JSON. At most 12 chord diagrams for the existing step
player. Text up to 50,000 characters (including the compatibility projection
limit), title 150, image alt 200/caption 1,000, instructions 2,000. Quiz has 2–6
unique IDs/texts and an answer referencing a choice. Practice has 2–12 distinct
chords, duration 5–3,600 seconds, target 1–1,000. Chord arrays contain exactly six
valid values; open/muted strings use finger 0 and fretted strings use fingers 1–4.
Fretted positions must fit the five-fret window starting at base_fret.
Unknown fields/types/version, invalid diagrams/quiz and excessive sizes fail 422.

## Existing API extended, not duplicated

- POST/PATCH `/api/v1/admin/lessons[/:id]` accept optional `content`.
- GET `/api/v1/admin/lessons/:id` returns authoring content when present.
- GET `/api/v1/lessons/:id` returns only published content, with quiz answers and
  explanations omitted. Lists keep the existing summary DTO unchanged.
- Publish validates stored content, image existence and the compatibility
  projection; its conditional update detects even answer-only concurrent edits.
- Content omission preserves existing blocks. Explicit `content:null` clears
  blocks, retains safe Markdown and synchronizes media references. Old clients
  cannot overwrite a block lesson's Markdown without explicitly clearing content.
- Saving content derives safe Markdown for the existing Flutter step player;
  it never embeds quiz keys/explanations in that client-readable column. The
  full Interactive Player and block-quiz submission/grading are future work.

Before migration, new document mutations return 503
`LESSON_CONTENT_SCHEMA_UNAVAILABLE` before creating/updating a lesson. Legacy
create/read/edit/publish still works. Stage 3 gates are unchanged and are not
automatically enabled. Content writes additionally probe both new schema objects.

## Admin editor

The existing lesson form now offers block mode. Converting copies the full old
Markdown into its first text block; changes persist only on Save. Blocks can be
added, edited, moved up/down and deleted; IDs remain stable and order is
renumbered. Images use the existing Media Library and authenticated preview.
Quiz options have stable IDs and a choice selector for the correct answer.
Chord input and timed practice settings are editable with HTML field limits.
Preview shows all five types in order, with answer indicators explicitly
Admin-only. Backend validation field errors identify block numbers. No content
is executed as HTML or JavaScript. Save/publish uses the existing confirmation,
error/toast and Auth flows; no role inference or Auth change was added.

## Validation and release boundary

Run `npm run check --prefix backend`, `npm run check --prefix admin`,
`flutter analyze`, `flutter test` and the existing Flutter Development build.
All application fixtures are test-only (`test/fixtures/lesson_content.v1.json`)
and are not production assets or Development seed data.

`node supabase/review/testing/stage5_1_content.localtest.mjs` tests the DDL payload
in disposable PG17/PGlite RAM, not Supabase. It checks the closed gate, private
column ACL, trigger/FK atomicity, Admin/User/blocked image visibility and rollback.
It never changes the proposal gate or exports an executable release file.

Hosted content persistence, multi-image JWT access and live publish acceptance
remain pending the operator's separate migration approval/application. A mock
save/publish or local PG17 result is not hosted integration acceptance.

## Changed-file manifest

- Shared contract: `shared/lesson-content.d.ts`.
- Backend: `backend/src/lib/lesson-blocks.ts`,
  `backend/src/modules/lessons/lesson.schemas.ts`,
  `backend/src/services/lesson.service.ts`, `backend/src/services/media.service.ts`,
  `backend/src/controllers/lesson.controller.ts`,
  `backend/src/testing/mock-supabase.ts`, `backend/tests/lesson-content.test.ts`,
  `backend/docs/api.md`.
- Admin: `admin/src/components/LessonContentEditor.tsx`,
  `admin/src/components/LessonPreview.tsx`, `admin/src/components/common.tsx`,
  `admin/src/pages/LessonEditor.tsx`, `admin/src/lib/lesson-validation.ts`,
  `admin/src/lib/api.ts`, `admin/src/types.ts`, `admin/src/styles.css`,
  `admin/tsconfig.json`, `admin/tests/content-editor.test.tsx`.
- Flutter contract only: `lib/features/learning/models/lesson_content.dart`,
  `lib/features/learning/models/lesson_model.dart`,
  `test/lesson_content_dto_test.dart`, `test/fixtures/lesson_content.v1.json`.
- Review and documentation: `supabase/review/stage5_1_lesson_content.proposed.sql`,
  `supabase/review/testing/stage5_1_content.localtest.mjs`, this document.

Local verification: Backend check (typecheck, 84 tests, build) passed;
Admin check (34 tests, typecheck, production build) passed;
Flutter analyze passed and Flutter tests reported 105 passed / 1 Web-only test
skipped. The isolated PostgreSQL 17 suite passed 12/12 checks. These results
do not establish Supabase Development content integration acceptance.
Flutter Web Development build also passed:
`flutter build web --debug --dart-define-from-file=.dart_tool/flutter_dev.public.json`.
This is a local build, not a deployment or a live authenticated acceptance test.

## Final migration review — 2026-11-14

Status: READY for separate operator approval; not authorized for execution.
No SQL or application logic defect was reproduced, so the proposal and runtime
code remain unchanged. Only regression tests and this review were updated.

- PG17/PGlite: 16/16 passed. INSERT NULL, INSERT with images, replacement,
  duplicate image references, removal of image blocks and explicit NULL all
  synchronize references correctly. FK rejection preserves the old document
  and references atomically. Full rollback restores the original schema/data.
- Active User sees block metadata/references/private objects only for published
  lessons; draft and archived access is denied. Active Admin retains access,
  blocked and anon are denied. Referenced-image deletion remains prohibited.
- Backend check: typecheck, 85/85 tests and build passed. Invalid image UUIDs
  fail POST/PATCH validation before lesson or Storage mutation. User DTO and
  compatibility Markdown omit quiz keys/explanations; direct JSON column reads
  by clients are denied in PG17.
- No backfill or automatic publishing; legacy CRUD remains covered. The
  existing Storage policy is reused without modification. Local tests use
  fake identities and do not prove hosted JWT integration.

The proposal still has `review_approved=false` and final `ROLLBACK`. This review
did not connect to Supabase. Before actual execution, the operator must confirm
the Development target and prerequisite Core/private Storage policy, approve
deployment separately, then perform live JWT image/read acceptance afterward.
