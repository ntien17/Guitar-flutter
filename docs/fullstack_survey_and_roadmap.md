# Guitar Learning — Khảo sát và kế hoạch Flutter + Express + React Admin

Ngày khảo sát: **13/11/2026**, Asia/Saigon. Phạm vi lượt này: đọc mã, kiểm tra baseline, đối chiếu bằng chứng database đã có và lập kế hoạch. Chỉ thêm tài liệu này; không tạo backend/admin skeleton, không sửa Flutter, không chạy SQL/migration, không xóa dữ liệu, không commit/push. Không đọc `.env` hay lấy secret.

**Hướng đề xuất:** giữ Flutter tại root hiện nay, thêm một Express REST API và một React Admin trong cùng repository. Từng feature được triển khai xuyên suốt database → API → UI → test; không di chuyển/viết lại toàn bộ ứng dụng. Dừng mở rộng Alignment v4; các file đó giữ làm lịch sử review, không phải điều kiện phải làm xanh toàn bộ trước mọi công việc mới.

## 1. Hiện trạng thực tế từ mã nguồn

Đã đọc cấu trúc `lib`, router/catalog, bootstrap/config, AuthService/AuthController/callback/forms/guards, profile mapping, Home/Favorites, các service audio/DSP/notifications, platform adapters, cấu hình Android/iOS, tests và tài liệu/migration hiện có. Có **89 file Dart trong lib, 41 file rỗng**; số thư mục không phản ánh số chức năng đã hoàn thành. Không tìm thấy `package.json`, Express app, React app, API client nghiệp vụ hoặc Supabase Storage integration trong repository hiện tại.

| Nhóm | Đã có để tái sử dụng | Chưa có / giới hạn |
|---|---|---|
| UI nền | Material 3 tiếng Việt, theme/colors, PageContent, Home/Explore, 4 tab, responsive, scroll và Back/history | Home là dữ liệu mock có nhãn; không có dashboard học tập thật |
| Auth | Email/password login/signup, resend, quên/đặt mật khẩu, PKCE callback, restore/refresh/logout, route guard, thông báo lỗi an toàn | Chưa xác minh email/Auth thật trong lượt khảo sát; Google/social login chưa có; không có role Admin/User hoặc blocked-account gate |
| Profile | `UserProfileModel` đọc full_name/avatar_url/level/created_at và updated_at tùy chọn; ensureOwnProfile đọc id rồi INSERT chỉ id, xử lý race | Profile UI hiện hiển thị email/session; edit screen và profile service rỗng; ensureOwnProfile vẫn gọi database trực tiếp trong AuthService |
| Lessons | Catalog và route `/lessons` | Model/service/list/detail rỗng; route thực tế đi tới FeaturePlaceholderScreen |
| Exercises | Route `/exercises` | Model/service/interactive screen rỗng; chưa có câu hỏi, chấm điểm hoặc attempts |
| Practice/Progress | Các route và thẻ tiến độ mock | Session/progress models/services/screens rỗng; chưa lưu buổi tập, hoàn thành bài hoặc thống kê thật |
| Reminders | NotificationService facade và native scheduler; conditional import trả unsupported trên Web | Settings screen/model rỗng; không đồng bộ DB/API, chưa có lifecycle theo user/timezone hoàn chỉnh |
| Tuner | DSP YIN, PCM16 input abstraction, Android/iOS recording adapter và 6 tần số dây đàn | Tuner screen/widgets rỗng; Web microphone cố ý unsupported; chưa đo trên thiết bị |
| Metronome | ValueNotifier, BPM 40–240, timer và ClickAudio abstraction | Screen/widgets rỗng; chưa có click assets đăng ký trong pubspec; chưa đo timing thực tế |
| Chords/Songs/Favorites | ChordDiagramPainter có thể tái sử dụng; Favorites có empty-state UI | Chords/Songs models, services và phần lớn screens rỗng; Favorites không tìm/lưu dữ liệu |
| Backend | Supabase SDK bootstrap ở Flutter | Chưa có Express, JWT middleware, validation API, phân quyền hoặc media upload |
| Admin | Chưa có | Login, dashboard, lessons/exercises/media/users/roles đều phải triển khai mới |

Điểm quan trọng: router hiện ánh xạ **tất cả chín feature destinations** tới trang placeholder. Có service chưa đồng nghĩa tính năng đã được nối UI và dùng được. README/tài liệu milestone cũ có các đoạn mô tả cấu trúc dự kiến và lịch sử trước Auth; khi triển khai sẽ cập nhật tài liệu theo trạng thái thật.

### Lỗi, thiếu cấu hình và rủi ro phân biệt riêng

| Mức độ bằng chứng | Phát hiện | Cách xử lý khi tới feature |
|---|---|---|
| Lệch schema đã xác nhận | Migration A dùng display_name, database dùng full_name; không được chạy lại CREATE TABLE | Giữ dữ liệu/current schema; tạo thay đổi tối thiểu riêng nếu cần, không chạy A/v4 |
| Lỗi cấu hình đọc được từ mã/package | NativeReminderScheduler dùng tz.local nhưng không gọi setLocalLocation; timezone 0.9.4 khởi tạo local=UTC | Thiết lập timezone thiết bị/chính sách giờ nhắc; kiểm tra 20:00 Asia/Saigon thật trước mở UI |
| Tích hợp native chưa đủ | Có permission trong Android Manifest nhưng chưa thấy request runtime notification/exact alarm hoặc scheduled receivers như README package yêu cầu | Nghiệm thu quyền, lịch, reboot/resume trên Android; xác minh iOS riêng, không coi khai báo manifest là đã chạy |
| Thiếu tài nguyên đã thấy | Không có click audio assets được đăng ký | Bổ sung tài nguyên có quyền sử dụng và kiểm tra audio trước mở metronome |
| Đường lỗi tĩnh, chưa test input này | Tuner xử lý từng chunk, không guard buffer rỗng trước yinBuffer[0]; chunk ngắn cũng có thể không đủ cửa sổ cho dây trầm | Thêm buffering/input guards và test PCM tổng hợp khi triển khai tuner; chưa kết luận tần suất lỗi trên thiết bị |
| Validation còn thiếu trong service | setTimeSignature nhận beats bất kỳ; giá trị 0 dẫn tới phép modulo không hợp lệ khi timer chạy | Giới hạn tập nhịp hợp lệ, test khi nối UI |
| Chưa triển khai | Lessons/exercises/progress/reminder UI và API chưa có | Đây là phần thiếu, không ghi nhận là một lỗi production đang tái hiện |

Không có lỗi analyzer hoặc test assertion đang tái hiện trong baseline hiện tại. Các nhận định native/DSP trên không thay thế kiểm tra thiết bị.

### Baseline chạy lại ngày 13/11

- `flutter analyze --no-pub`: **No issues found**, 5,7 giây.
- `flutter test --no-pub`: **63 pass, 1 Web-only skip**, 18 giây; dùng fixtures/mocks, không gọi Supabase thật.
- Không chạy lại build Web trong lượt chỉ khảo sát; lần build Web thành công trước đó là kết quả lịch sử. Chưa chạy React/Express tests vì chưa có ứng dụng tương ứng.
- Chưa kiểm thử JWT hai user, Auth email thật, Android/iOS hardware hoặc browser E2E trong lượt này.

## 2. Đối chiếu database — giữ phạm vi thiết yếu

Không có kết nối live Supabase trong lượt khảo sát. Cột “đã biết” dựa trên metadata/preflight Development bạn đã gửi, không phải truy vấn mới của agent.

| Đối tượng | Đã biết | Còn phải lấy trước khi viết mapping/migration |
|---|---|---|
| public.profiles | id UUID PK/FK auth.users(id) CASCADE; full_name text NOT NULL DEFAULT 'Người chơi Guitar'; avatar_url nullable; level nullable DEFAULT basic; created_at DEFAULT now(), nullable; chưa có updated_at | Recheck drift trước release; không thêm updated_at chỉ để làm khớp v4 vì model đã chấp nhận thiếu |
| public.reminders | user_id PK/FK profiles(id) CASCADE; is_enabled boolean nullable DEFAULT true; reminder_time text NOT NULL DEFAULT '20:00'; days_of_week int[] NOT NULL DEFAULT 1..5; updated_at nullable DEFAULT now() | CHECK constraints/time format và lifecycle timezone; không đổi text thành time hoặc backfill lịch khi chưa review |
| Auth/signup | on_auth_user_created → handle_new_user(), tạo profile và reminders mặc định, ON CONFLICT DO NOTHING | Kiểm thử signup thật và profile cũ bị thiếu; giữ trigger/logic mặc định |
| RLS/ACL | profiles có owner SELECT/INSERT/UPDATE; reminders có owner ALL; RLS bật; anon/authenticated grants hiện quá rộng, gồm TRUNCATE và UPDATE toàn bảng | Thu hẹp grant ứng dụng trong review tối thiểu; metadata PASS không chứng minh isolation JWT đã pass |
| practice_sessions | Bảng tồn tại qua FK user_id → profiles(id) | Chưa có đầy đủ cột, PK/unique/index, constraints/RLS/grants; không giả định payload thời gian |
| user_lesson_progress | Bảng tồn tại qua FK user_id → profiles(id) | Cột lesson_id/status/score/unique chưa được xác minh |
| favorites | Bảng tồn tại qua FK user_id → profiles(id) | Chưa xác minh kiểu liên kết bài học/hợp âm/bài hát và RLS |
| Lessons/Exercises/answers | Chưa có DDL đầy đủ trong repository/bằng chứng đã gửi | Xác định tên bảng thật, quan hệ, draft/published, body câu hỏi và vị trí answer key; không mặc định đã có lessons/exercises theo tên đó |
| Admin/roles/blocked state | profiles không có cột role trong schema đã xác nhận | Tìm cơ chế role/status đang tồn tại trước khi đề xuất bảng mới; level là tiến độ hệ thống, không phải role |
| Storage | Chưa có code hoặc bằng chứng buckets/policies | Danh sách bucket, public/private, upload limits/MIME, ownership và policies storage.objects; không cần đọc file người dùng |

Dashboard đã được bạn xác nhận: Exposed schemas = **graphql_public, public**; Extra search path = **public, extensions**. Không đổi các cấu hình này trong lượt khảo sát. Không quay lại mở rộng audit platform event triggers/pg_stat_statements thành dự án riêng. Cần kiểm tra những đường API/GraphQL thực sự có thể đọc draft, answer key, role/status hoặc ghi level/progress; không bỏ qua chúng chỉ vì Flutter đã chuyển sang Express.

### Phương án database tối thiểu cho các giai đoạn sau

1. Chốt danh sách bảng/cột/quan hệ của ứng dụng bằng metadata chỉ đọc; bảo toàn PK/FK và dữ liệu cũ. Không reset Supabase hoặc dùng lịch sử migration A để dựng lại Development đang có dữ liệu.
2. Tách review ACL profiles/reminders cần thiết khỏi v4: giữ owner policies đã đúng; client không được sửa id/user_id, level hoặc timestamps; loại quyền anon/write/DELETE/TRUNCATE không cần thiết. Chưa soạn DDL cuối vì còn phải chốt luồng API và bảng role/status.
3. Nếu chưa có cơ chế tương đương, đề xuất một bảng nhỏ `user_access` cho role user/admin và trạng thái khóa, do server/operator kiểm soát. Không tự thêm cột role vào profiles hoặc dùng user_metadata. Đây là tên đề xuất, chưa phải schema đang có.
4. Dùng bảng lessons/exercises/progress/practice đang tồn tại sau khi đối chiếu. Chỉ thêm field/unique/index hoặc bảng attempt/media khi thiếu cho một use case cụ thể. Kiểm tra dữ liệu trùng trước unique, không xóa dữ liệu để ép constraint pass.
5. Nếu cần cập nhật attempt + progress nhiều bảng nguyên tử, dùng một transaction/RPC hẹp chỉ server được gọi sau review. Nhiều request Supabase riêng lẻ không phải một transaction.

Mỗi thay đổi sau này có file review riêng theo phạm vi, ví dụ `supabase/review/2026xxxx_minimal_app_access.proposed.sql`, kèm kiểm tra trước/sau và tác động dữ liệu. **Lượt này chưa tạo migration mới và không phê duyệt A/v4.** Việc chạy migration Development cần quyết định riêng của bạn.

## 3. Kiến trúc đích và ranh giới trách nhiệm

```mermaid
flowchart LR
  F[Flutter User App] -->|Auth SDK| A[Supabase Auth]
  W[React Admin] -->|Auth SDK| A
  F -->|Bearer access JWT| R[Express Routes]
  W -->|Bearer access JWT| R
  R --> M[Auth / Account status / Role / Validation]
  M --> C[Controllers]
  C --> S[Services]
  S -->|User JWT + RLS| D[Supabase PostgreSQL]
  S -->|Privileged operations only| P[Server-only Supabase admin client]
  P --> D
  P --> A
  P --> B[Supabase Storage]
```

Một backend, một PostgreSQL, một Admin SPA. Đề xuất TypeScript cho backend để thống nhất công cụ với Admin; không thêm microservices, queue, Redis hoặc lớp repository trùng service trong MVP. Phiên bản Node/Express/dependencies sẽ được khóa khi khởi tạo, có lockfile và scripts kiểm tra rõ ràng.

### Authentication, quyền và khóa tài khoản

- Giữ Supabase Auth SDK quản lý password/email/session/refresh/callback ở Flutter; Admin có Auth SDK tương tự. Không tự phát hành JWT ứng dụng hoặc tạo hệ thống password thứ hai.
- Backend nhận Bearer access token. Với quy mô đồ án, chọn xác minh qua `supabase.auth.getUser(token)` trên server để dùng được cấu hình signing hiện tại; không chỉ decode payload hoặc tin getSession từ client. Phân biệt token sai (401) và Auth upstream không sẵn sàng (503). [Supabase getUser](https://supabase.com/docs/reference/javascript/auth-getuser).
- Middleware lấy actor ID từ kết quả xác minh, đọc role/trạng thái từ nguồn server kiểm soát, sau đó mới vào controller/service. Tất cả admin endpoints phải kiểm tra role trên server; route guard React chỉ phục vụ UX.
- Nếu cần bảng user_access: ordinary user có thể được đọc trạng thái/role của mình theo policy phù hợp, không có INSERT/UPDATE/DELETE; chỉ operator/server có quyền ghi. Admin đầu tiên được tạo có kiểm soát, không tự nâng user đầu tiên hoặc nhận role từ signup metadata. Quản lý role phải giữ được ít nhất một admin hoạt động bằng kiểm tra nguyên tử.
- Khóa/mở khóa dùng trạng thái server được kiểm tra trên **mọi protected request**, đồng bộ Auth ban/unban khi triển khai. Không giả định khóa Auth lập tức làm mọi access JWT cũ mất hiệu lực. Kiểm thử bằng chính JWT đã phát trước khi khóa. Nếu client còn được đi thẳng Data API, RLS phải áp dụng trạng thái khóa tương ứng; tránh policy đệ quy trên bảng access. [Auth Admin server-only](https://supabase.com/docs/reference/javascript/auth-admin-updateuserbyid), [session lifecycle](https://supabase.com/docs/guides/auth/sessions).

### Hai client Supabase trên backend

- **User-context client theo từng request:** public key + Authorization của user, không lưu session dùng chung; dùng cho các thao tác sở hữu và đọc nội dung được phép, để RLS tiếp tục kiểm soát. Không thay header của một singleton dùng chung giữa A và B.
- **Admin client server-only:** service_role/secret key trong environment của Express, không có trong React VITE_ variables, Dart defines, bundle, log hoặc Git. Chỉ dùng trong service đã qua authorization cho Auth Admin, role/status, nội dung quản trị, media và các write progress/score thuộc hệ thống. Mọi privileged query có ownership/resource filter rõ ràng; không dựa vào RLS của client này. [Supabase RLS/service keys](https://supabase.com/docs/guides/database/postgres/row-level-security).
- Đi qua Express là luồng ứng dụng, không tự tắt PostgREST/GraphQL. Các invariant như không tự nâng role, không đọc đáp án/draft, không tự gán score/level cần được bảo vệ bằng grants/RLS/constraints/server-only writes trên database và Storage, kể cả khi gọi trực tiếp ngoài app.

### Quy ước API và lỗi

Base `/api/v1`; request body được validate và allowlist theo từng route. Không nhận user_id, role, is_blocked, level hoặc timestamps tùy ý trong PATCH profile/reminder. DTO không trả answer key/service metadata. Controller xử lý HTTP, service giữ nghiệp vụ và truy cập Supabase.

Envelope dự kiến: thành công `{ data, meta? }`; lỗi `{ error: { code, message, fields? }, requestId }`. Dùng 401 token, 403 role/blocked, 404 resource không nhìn thấy, 409 conflict, 422 validation, 429 rate limit, 500 lỗi nội bộ, 503 upstream. Central error middleware không trả raw Postgres/Supabase stack/token. Có CORS allowlist cho Admin/Flutter Web, request-size limit, upload limit, timeout và log requestId; CORS không thay authentication. [Express error handling](https://expressjs.com/en/guide/error-handling/).

| Module | API dự kiến để chốt contract | Nghiệp vụ chính |
|---|---|---|
| Authentication | GET `/auth/me` | Danh tính, role/status sau JWT verification; login vẫn qua Auth SDK |
| Users/Profiles | GET/PATCH `/me/profile`; POST `/me/profile/ensure` | Mapping full_name; tạo thiếu bằng default; không ghi field bảo vệ |
| Lessons | GET `/lessons`, `/lessons/:id` | User chỉ thấy published, phân trang/tìm kiếm; mapping theo schema thật |
| Exercises | GET `/lessons/:id/exercises`; POST `/exercises/:id/attempts` | Không lộ đáp án; server chấm; từ chối exercise không thuộc nội dung được phép |
| Practice/Progress | POST/GET `/me/practice-sessions`; GET `/me/progress` | Sở hữu từ actor JWT; chống gửi lặp; cập nhật completion/score theo quy tắc server |
| Reminders | GET/PATCH `/me/reminders` | Validate HH:mm/ngày 1..7, unique ngày; lưu cài đặt, giữ default 20:00 T2–T6 |
| Admin | `/admin/dashboard`, `/admin/lessons`, `/admin/exercises`, `/admin/users` | CRUD/publish, thống kê thật, tìm kiếm/phân trang tài khoản, role và khóa/mở khóa |
| Media | POST/GET/DELETE `/admin/media`; own-avatar route khi cần | Upload ảnh kiểm tra MIME/nội dung/kích thước; không cho user ghi bucket/path tùy ý |

Danh sách route là đề xuất, không phải endpoint đã tồn tại. Admin user list lấy account/email/status qua Auth Admin API và profile/access metadata ở server; phải chốt cách tìm kiếm qua nhiều trang, không giả định SDK listUsers có sẵn email-search parameter hoặc chỉ tìm trong trang đang hiển thị.

### Media, tiến độ và reminders

Đề xuất bài tập MVP: trắc nghiệm nhận hợp âm bằng text/ảnh và hướng dẫn luyện tập có thời gian. Admin nhập câu hỏi/lựa chọn/đáp án; server chấm và lưu attempt. Chốt loại bài tập trong giai đoạn 0 trước khi thêm trường database.

- Storage giữ file; DB giữ object path/metadata tham chiếu. MVP upload ảnh JPEG/PNG/WebP với giới hạn đề xuất 5 MB, kiểm tra nội dung file thay vì chỉ extension. Server tạo tên/path, không nhận arbitrary bucket/path. Draft assets dùng private access/signed URL theo quyền; không coi URL public là bảo vệ draft. List/delete kiểm tra ảnh đang được tham chiếu, không xóa file đang dùng một cách mù quáng. DB + Storage không chung transaction; cần bù lỗi upload mới nếu bước ghi metadata thất bại. [Storage policies](https://supabase.com/docs/guides/storage/security/access-control).
- Progress/level là kết quả hệ thống, chưa có quy tắc nâng level trong code. MVP ưu tiên completion và tổng thời gian/điểm có căn cứ, giữ level hiện tại cho tới khi chốt công thức; không cho PATCH level. Answer key và dữ liệu chấm điểm đặt ở vùng server-only. Đừng tin client gửi score=100 hoặc duration vô hạn; lesson completion cần submission hợp lệ, duration tự báo được validate nhưng không được mô tả là chứng cứ âm thanh.
- Backend lưu cấu hình reminders, điện thoại lập lịch local notifications. Không cần server cron/push cho MVP. Sau save/load/login phải đồng bộ scheduler cho đúng user; logout/đổi account hủy lịch cũ; thất bại quyền thông báo phải hiện rõ dù DB lưu thành công. Cố định chính sách timezone phù hợp demo trước khi hỗ trợ di chuyển múi giờ. Web hiển thị cài đặt và trạng thái không hỗ trợ notification; Android nghiệm thu thông báo thực, iOS kiểm tra riêng.
- Tuner/metronome xử lý trên thiết bị, không stream PCM hoặc gửi từng beat qua Express. Backend chỉ lưu phiên/tóm tắt nếu tính năng đó được triển khai.

## 4. Cấu trúc thư mục đề xuất — chưa tạo

```text
guitarleaning/
  lib/                         # Flutter giữ tại root
    core/network/              # ApiClient, ApiException, API_BASE_URL
    core/...                   # Giữ theme/router/platform/bootstrap
    features/
      auth/...                 # Giữ SDK/session; chuyển ensure profile sang API
      learning/{models,services,screens}/
      exercises/{models,services,screens}/
      profile/{models,services,screens}/
      practice/...             # Giữ DSP/audio; session_service dùng API
      progress/...             # Điền file đang có
      reminders/...            # Settings API + scheduler local
  test/                        # Flutter tests hiện có + feature tests mới
  android/ ios/ web/...         # Giữ cấu hình/nền tảng hiện tại
  backend/
    package.json tsconfig.json .env.example
    src/
      app.ts server.ts
      config/env.ts
      routes/index.ts
      middleware/              # authenticate, accountStatus, requireAdmin,
                               # validate, notFound, errorHandler, requestId
      lib/                     # supabaseUserClient, supabaseAdminClient
      modules/
        auth/ users/ profiles/ lessons/ exercises/
        practice/ progress/ reminders/ admin/ media/
        # Mỗi module: *.routes.ts, *.controller.ts, *.service.ts, *.schema.ts
    tests/                     # Unit + HTTP integration/authorization
  admin/
    package.json tsconfig.json
    src/
      app/                     # Router, app shell, auth provider
      api/                     # HTTP client + DTO types
      features/
        auth/ dashboard/ lessons/ exercises/ media/ users/
      shared/                  # Form/table/loading/error components
    tests/
  supabase/
    migrations/                # Không chạy lại A
    review/                    # V4 giữ nguyên lịch sử; review tối thiểu riêng khi cần
  docs/
    fullstack_survey_and_roadmap.md
    api/openapi.yaml           # Sẽ thêm khi chốt API contract
```

Không thêm root npm workspace hoặc bộ công cụ monorepo trong MVP. Backend/Admin có package/lockfile độc lập. Hợp đồng REST được mô tả một chỗ trong OpenAPI; mapping Dart và Admin types kiểm tra theo đó. Các service/model Flutter rỗng được điền tại chỗ thay vì tạo hệ thống feature song song. `http` hiện là dev dependency; khi có ApiClient production sẽ chuyển sang dependency runtime qua thay đổi nhỏ có kiểm thử.

Flutter thêm API_BASE_URL và ApiClient đọc access token từ SDK; không lưu thêm bản sao token thủ công. 401 chỉ refresh/retry tối đa một lần phù hợp loại request; request ghi cần idempotency hoặc không replay mù quáng. Riverpod providers nhận service để test bằng fake API, giữ router/theme/widget tree. Mỗi lần chuyển một module, xóa đường truy xuất Supabase nghiệp vụ cũ của module đó sau khi test pass; Auth SDK và scheduler/audio vẫn giữ đúng trách nhiệm.

## 5. Các giai đoạn và tiêu chí nghiệm thu

| Giai đoạn | Phạm vi thực hiện | Tiêu chí nghiệm thu / cổng chuyển tiếp |
|---|---|---|
| **0. Khảo sát + chốt dữ liệu** | Báo cáo này, metadata app tables/Storage/role còn thiếu; đóng băng A/v4 | Ma trận bảng/cột/PK-FK/RLS/grants + contract nghiệp vụ được chốt; không mất dữ liệu; mọi thay đổi DB cần thiết có review riêng. Khảo sát code/baseline đã xong; metadata ngoài profiles/reminders còn chờ |
| **1. API nền + Auth/Access** | Express TS, routes/middleware/controllers/services, config/error/validation; `/auth/me`; nguồn role/status, seed admin có kiểm soát | Missing/expired/wrong-project JWT → 401; ordinary user → 403 trên toàn bộ admin routes; client không nâng admin/đổi blocked; request A/B không lẫn token; 503 upstream không thành lỗi password. Health endpoint, unit/HTTP tests và OpenAPI ban đầu chạy được |
| **2. Profile + Reminders xuyên suốt** | Hai module API, adapters Flutter, UI profile/settings trong shell cũ; chuyển ensureOwnProfile khỏi direct `.from` | Trigger-created/missing/race profile đều xử lý; DEFAULT full_name giữ đúng; không sửa level/id/timestamps; A không đọc/ghi B; lưu/reload cài đặt thật. Android nhắc đúng giờ/ngày, quyền bị từ chối có trạng thái, logout/đổi user không còn lịch cũ. iOS có bằng chứng thiết bị hoặc ghi rõ chưa nghiệm thu |
| **3. Admin nền + Lessons + Media** | React login/route guard, lesson list/editor, draft/publish/archive, upload ảnh; Flutter lesson list/detail | Admin tạo bài có ảnh, sửa/xuất bản; Flutter tải nội dung thật, không thấy draft kể cả gọi thẳng API/Data API. “Xóa” nội dung đã có progress dùng archive/soft delete, không cascade mất lịch sử. Upload sai MIME/quá giới hạn bị chặn, media đang dùng không bị xóa; Admin User đều có loading/empty/error/retry |
| **4. Exercises + Practice + Progress** | Admin bài tập, User trả lời; server grading/attempts; buổi luyện và thống kê thật | Không lộ đáp án qua REST/Data API; client không tự gán điểm/level; gửi lặp không nhân đôi phiên/kết quả; attempt+progress nhất quán; A/B isolation. Home bỏ số mock khi dữ liệu thật đã có; công thức completion/thời gian được ghi rõ |
| **5. Admin Users + Dashboard** | List/search/page, role, khóa/mở khóa, dashboard aggregate | Tìm kiếm đúng qua nhiều trang; thống kê từ DB thay mock; user không gọi admin API; không thể khóa/hạ quyền admin cuối cùng bằng race; khóa chặn JWT cũ trên API và các đường dữ liệu còn được mở; unban phục hồi theo quy trình. Không trả dữ liệu Auth nhạy cảm dư thừa |
| **6. Nối công cụ luyện tập + hoàn thiện UI** | Tái sử dụng tuner/metronome service và chord painter, nối route thật; bổ sung assets/guards/timezone/native config | Metronome start/stop/đổi BPM/nhịp ổn định; PCM test + tuner thật trên Android, Web báo unsupported đúng; mọi route của scope demo có hành vi rõ ràng. Songs/chords/favorites chỉ bổ sung sau core theo ưu tiên đồ án, không kéo chậm luồng học/luyện/tiến độ chính |
| **7. Tích hợp + demo + báo cáo** | E2E 2 users + admin, config Development/deploy, dữ liệu demo được duyệt, hướng dẫn chạy và tài liệu | Admin tạo/xuất bản bài + bài tập/ảnh → User học/làm bài/lưu phiên → progress/dashboard cập nhật → khóa/mở khóa được kiểm chứng. Flutter analyze/test/build web, API tests/build, Admin typecheck/test/build đạt; Android smoke thật, iOS trạng thái xác minh rõ; không có service key trong bundles/logs; có script demo và tài liệu kiến trúc/ERD/API |

Các stage 1–7 là kế hoạch cần được bạn yêu cầu triển khai tiếp, không phải việc đã được làm trong lượt khảo sát. Test fixture/disposable được tách khỏi dữ liệu người dùng; không chạy seed/reset trên Development đang có dữ liệu khi chưa được duyệt. Triển khai/hosting và migration là các bước xác nhận riêng, không tự push/deploy.

## 6. Thông tin tối thiểu cần để kết thúc giai đoạn 0

Không cần gửi secret, JWT, password, dump dữ liệu user hoặc toàn bộ platform schema. Cần metadata của các bảng ứng dụng đang có, đặc biệt lessons/exercises/answers, practice_sessions, user_lesson_progress, favorites và cơ chế roles/status; cùng bucket configuration/policies và xác nhận seed/demo content nào được phép dùng.

Nếu chưa có export, có thể lấy **metadata chỉ đọc** từ Development SQL Editor bằng các SELECT ngắn dưới đây; đây là đoạn hướng dẫn, agent chưa thực thi, không tạo thêm bộ audit v4:

```sql
begin read only;
-- 1. Tên bảng/cột/type/default/nullability thực tế trong public.
select table_name, column_name, data_type, udt_name, is_nullable, column_default
from information_schema.columns where table_schema = 'public'
order by table_name, ordinal_position;
-- 2. PK/FK/CHECK/unique của app; không SELECT hàng người dùng.
select c.conrelid::regclass as table_name, c.conname, c.contype,
       c.convalidated, pg_get_constraintdef(c.oid, true) as definition
from pg_constraint c join pg_namespace n on n.oid = c.connamespace
where n.nspname = 'public';
-- 3. RLS và policies ứng dụng/Storage; không đọc storage.objects.
select n.nspname, c.relname, c.relrowsecurity, c.relforcerowsecurity
from pg_class c join pg_namespace n on n.oid = c.relnamespace
where c.relkind in ('r', 'p') and n.nspname in ('public', 'storage');
select schemaname, tablename, policyname, roles, cmd, qual, with_check
from pg_policies where schemaname in ('public', 'storage');
-- 4. Quyền bảng và cột ứng dụng; cần cả hai khi review least privilege.
select table_name, grantee, privilege_type, is_grantable
from information_schema.table_privileges where table_schema = 'public';
select table_name, column_name, grantee, privilege_type, is_grantable
from information_schema.column_privileges where table_schema = 'public';
rollback;
```

Xuất từng result set nếu SQL Editor chỉ hiển thị result cuối; không cần sửa platform functions hoặc nới quyền để lấy metadata. Xem cấu hình bucket trong Storage Dashboard thay vì lấy nội dung file. Sau khi có metadata, bước triển khai đầu tiên phù hợp là **Express Auth + `/auth/me`, rồi Profile/Reminders**, trước khi mở rộng sang nội dung và Admin CRUD.
