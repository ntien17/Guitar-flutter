# Flutter Lessons — Stage 4.5

Reuses Riverpod, Supabase Auth session, ApiClient, LessonService, lesson models,
existing router/theme and learning flow. No Backend, Admin or database changes.

- `/lessons`: REST list, search (maximum 100 characters), level filters,
  pagination, title/description/duration and private cover. Loading, empty,
  safe API error and retry states remain available.
  Reload on list/detail also invalidates the visible cover providers, so a
  previously denied private image is fetched again after access is restored.
- `/lessons/:id`: REST detail, cover, goals, instructions and diagrams, with
  the existing `/lessons/:id/learn` entry point. Practice/progress logic is unchanged.
- LessonService calls `/api/v1/lessons` and `/api/v1/lessons/:id` with the current
  Supabase access token, verifies the expected user locally, and defensively
  excludes every non-published result. Backend remains the authorization boundary.
- LessonImage uses `/api/v1/media/:id/content` with Bearer token, no token in
  URLs, no public Storage URL or service key. An in-flight old-account image is
  discarded. Existing image error/retry states and 10 MiB ceiling are retained.
- 401 offers re-login; ACCOUNT_BLOCKED, 403, gate/503, network and timeout errors
  have separate safe messages. No auto logout or Auth refresh behavior was changed.

## Development

From root, run the existing `tool/run_flutter.ps1` (or VS Code Development
launch configuration). It exports only public root `.env` values to the ignored
`.dart_tool/flutter_dev.public.json`. Current Web API origin is
`http://localhost:3000`; Android emulator uses `-ApiBaseUrl http://10.0.2.2:3000`.
For a physical device, supply the reachable Backend LAN origin and configure the
existing Backend host/CORS intentionally. This stage does not expose the server
on the network or alter CORS. Never embed backend/.env or the service key.

`flutter analyze` and `flutter test` check local code/fixtures. Web Development
build: `flutter build web --debug --dart-define-from-file=.dart_tool/flutter_dev.public.json`.
Debug is intentional for the current HTTP localhost API; a release deployment
must use HTTPS, since ApiClient rejects HTTP in release mode.

Live acceptance still requires a real active User session: list published,
open detail/cover, follow the learning action, then verify draft/archived IDs
are unavailable and blocked accounts receive 403. Private object reads require
the separately approved Storage SELECT policy to have actually been applied.
Local HTTP/widget tests do not establish hosted JWT or RLS acceptance. No live
accounts, test lessons or Storage objects are created by these Flutter tests.
