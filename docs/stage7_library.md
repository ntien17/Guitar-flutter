# Stage 7 library implementation

Status: **PARTIAL — application code and isolated checks; hosted schema approval/runtime acceptance pending**.

## Data and endpoints

Existing `public.chords` identities and legacy default diagrams are reused. New normalized voicings link by chord UUID; song-specific selections link voicing IDs rather than copy diagram JSON. Standard enharmonic names share a pitch/quality/bass key. `chord_aliases` is reserved for curated aliases; arbitrary custom alias editing is not implemented.

Authenticated active users:

- `GET /api/v1/chords`, `/chords/:id`: existing defaults work before Stage 7 schema. Missing voicing relation is reported with `extensions_available=false`; invalid diagrams are never painted.
- `GET /api/v1/songs`, `/songs/:id`: published only, current user-context client/RLS.
- `GET /api/v1/library/genres`, `/rhythms`: managed active taxonomy.

Active Admin, through existing RBAC, feature gates and server client:

- `GET/POST /api/v1/admin/chords`; `GET/PATCH /chords/:id`.
- `POST /chords/:id/voicings`, `PATCH /chords/:id/voicings/:voicingId`.
- `GET/POST /api/v1/admin/songs`; `GET/PATCH /songs/:id`.
- `POST /songs/:id/publish` requires `{ "rights_confirmed": true }`; `POST /archive`, `/restore`; DELETE archives only.
- `GET/POST /api/v1/admin/genres`, `/rhythms`; `PATCH /genres/:id`, `/rhythms/:id`.

Song paging uses `page`, `page_size`, `q`, `genre_id`, `rhythm_id`, `key`, `difficulty`, comma-separated `chords`, `sort=title|updated`. Accent/case normalization, filtering, count and pagination execute on the server/database. Tone filter accepts equivalent sharp/flat spellings. List response is `{data,meta}`; item/write responses `{data}`. Unknown schema returns 503 `LIBRARY_SCHEMA_UNAVAILABLE`; no mock fallback. Before approved schema, Song APIs and song-favorite hydration fail closed rather than expose legacy unclassified lyrics. Chord list is bounded to 500 identity rows.

The normalized default is edited via the atomic voicing RPC, which also updates the legacy diagram fields. Legacy PATCH cannot silently overwrite an established normalized default or rename a chord to invalidate its alternatives.

## Theory, parser and UI

`shared/music.mjs` is the Backend/Admin contract. `tool/generate_music_contract.mjs` generates Dart constants and shared fixture cases; `--check` detects drift. Dart implements the same identity, transpose and token rules, verified against this fixture.

Support: twelve roots, major/minor/7/maj7/m7/dim/dim7/aug/sus2/sus4/5/6/m6/add9/9, enharmonics and slash bass. Voicings are checked against real standard-tuning pitches, fingers, five-fret window, barre endpoints/span and lowest sounding slash bass. Omitted-note jazz voicings are deliberately rejected until an explicit omission model exists; theoretical support does not fabricate playable shapes. No voicings or lyrics have been seeded on Development.

Music references used for interval spelling and bass/inversion terminology: [Open Music Theory: seventh chords](https://viva.pressbooks.pub/openmusictheory/chapter/seventh-chords/) and [inversion](https://viva.pressbooks.pub/openmusictheory/chapter/inversion/). Guitar voicings are validated from MIDI pitches, not copied from these sources.

The song parser preserves raw Unicode, CR/LF endings, whitespace, section lines and UTF-16 offsets. Unknown or unbalanced bracket tokens produce line/column errors. Rendering uses inert tokens, never HTML. UTF-8 file import is bounded to 200,000 bytes and content to 100,000 UTF-16 code units. Admin song requests have a scoped 768 KiB transport budget to fit Unicode/JSON escaping; DTO limits still apply. Transposition changes only displayed chord tokens, preserving quality/slash bass, source lyrics and capo; state resets on a different song/reopening. Only one arrangement per song is currently stored.

Flutter uses one ChordDiagram painter wrapper in Library, Song lookup/panel, Lesson Player and Practice. Library selections include order, valid voicing, BPM and beats and route into the existing Metronome/Practice engine. Song selection uses that same engine (minimum two chords for switching). Existing completion/offline queue/Progress flow is retained; no separate session engine. Admin uses the existing SVG preview for its fretboard editor and content preview. No reference image was attached for Stage 7, so layout follows existing design tokens rather than claiming screenshot fidelity.

## Development approval boundary

Readonly OpenAPI metadata on the expected Development project confirmed only the existing chord/song columns, and did not expose Stage 7 relations. This is **not** an SQL grants/constraints preflight. No hosted write was performed.

1. Operator runs `supabase/review/stage7_library.readonly.sql` on the confirmed Development project and supplies metadata.
2. Review that baseline, especially old song/chord constraints, column/table ACL and existing policies, before approving a separate execution artifact.
3. `supabase/review/stage7_library.proposed.sql` stays `review_approved=false`, target placeholder and final `ROLLBACK`. It must not be run as a deployment file. No release has been prepared.

The proposal adds normalized voicings/aliases, managed genres/rhythms, song columns and junctions, search indexes, atomic server-only RPCs and active/published SELECT restrictions. Existing song rows remain with old lyric JSON, gain draft/unknown-rights defaults, and are **not** automatically parsed or published. Existing PKs remain. No explicit old-row UPDATE/backfill/seed occurs. Proposed ACL changes revoke frontend song mutations and restrict new RPC EXECUTE to service_role. Auth/Lessons/Progress policies are not changed. Schema changes remain subject to fresh metadata review.

After schema approval/application, use authorized Admin and student test sessions to create a self-written song, attach real verified voicings, save/reload, confirm rights and publish; verify student search/detail and Practice sync. Do not use copyrighted lyrics as fixtures. No browser/credentials were available to claim this hosted workflow passed.

## Verification and files

Final local verification: SQL RAM 14/14; Backend targeted 18 distinct tests; Admin targeted 31 distinct tests; Flutter targeted 32 distinct tests. Flutter analyze, Web build, Backend build/typecheck and Admin build/typecheck passed. These totals combine the affected regression groups and added tests, not the full suites. Local HTTP checks: Backend Health 200, Admin 5173 HTTP 200, Flutter 8080 HTTP 200; anonymous chord/song requests 401. Edge hot restart completed. No connected browser surface was available for visual/audio acceptance and no authorized live test session was available for hosted CRUD/publish acceptance.

Commands: `node tool/generate_music_contract.mjs --check`; `node supabase/review/testing/stage7_library.localtest.mjs`; Backend `node --import tsx --test tests/library.test.ts tests/mvp.test.ts`; Admin targeted library/content-editor/lesson tests and build; Flutter targeted music/library/lesson-player/metronome tests, analyze and Web build. Local PostgreSQL test uses PGlite RAM only; the gate is enabled in RAM, never in the proposal on disk. No hosted SQL client is used.

New files: `shared/music.mjs`, `shared/music.d.mts`, `tool/generate_music_contract.mjs`; Backend `src/modules/library/{library.routes,library.schemas}.ts`, `src/controllers/library.controller.ts`, `src/services/library.service.ts`, `tests/library.test.ts`; Admin `src/pages/{Chords,Songs}.tsx`, `tests/library.test.tsx`; Flutter `chords/models/{chord_identity,music_constants}.dart`, `chords/widgets/{chord_diagram,chord_lookup}.dart`, `songs/models/song_document.dart`, `songs/services/song_service.dart`; `test/{music_contract_test,library_widgets_test}.dart`, `test/fixtures/music_contract.json`; SQL `stage7_library.{proposed,readonly}.sql`, `testing/stage7_library.localtest.mjs`; this document.

Modified files: Backend `src/app.ts`, `src/routes/index.ts`, `src/modules/mvp/mvp.routes.ts`, `src/services/mvp.service.ts`; Admin `src/App.tsx`, `src/components/{AdminShell,ConfirmDialog,LessonPreview}.tsx`, `src/lib/api.ts`, `src/styles.css`; Flutter `core/router/app_router.dart`, `core/network/api_client.dart`, `chords/screens/chord_library_screen.dart`, `chords/widgets/chord_diagram_painter.dart`, `songs/screens/song_catalog_screen.dart`, `learning/screens/{lesson_player_screen,lesson_visuals}.dart`, `practice/screens/{metronome_screen,guided_practice_screen}.dart`, `practice/widgets/chord_switching_practice.dart` (Flutter feature paths relative to `lib/features/` unless starting core).
