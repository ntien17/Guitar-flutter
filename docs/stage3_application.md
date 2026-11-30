# Giai đoạn 3 — mã nguồn Lessons, Media, React Admin và Flutter

Đã triển khai code có thể chạy và kiểm thử bằng mock. Schema Development, bucket, Admin thật và SQL review **chưa được áp dụng/kích hoạt**. Không đọc secret từ `.env`, không gửi request tới Supabase thật, không xóa/reset dữ liệu thật và không commit/push. Các SQL trong supabase/review được giữ nguyên theo hash trước/sau.

Yêu cầu giữ Flutter được hiểu là giữ Auth, theme, shell/navigation và các feature cũ; mục Flutter Lessons cho phép hoàn thiện riêng Lessons cùng phần nối router/API ảnh. Không sửa Tuner/Metronome, Profile/Reminders controllers/services hoặc Notification scheduler.

## Cấu trúc và hành vi

Giữ Routes → Middleware → Controllers → Services → Supabase. `AccessService.resolve(user)` giữ interface cũ. Provider thật được tạo theo request bằng user-context client, chỉ đọc `user_access(user_id,role,status)` đúng UUID đã xác minh. Không suy role từ email, metadata hoặc input. Không cache role giữa request/tài khoản. Row thiếu/sai trả ACCESS_NOT_READY (403); bảng/quyền/nguồn lỗi trả ACCESS_SOURCE_UNAVAILABLE (503). blocked bị chặn ở middleware trước mọi route nghiệp vụ, bao gồm Profile/Reminders và Auth me.

Trong development/test khi ACCESS_SOURCE=disabled, các API cũ giữ hành vi unconfigured của giai đoạn 1–2; Admin và Lessons/Media yêu cầu trusted active role nên không được mở quyền. **Production với nguồn disabled luôn fail-closed cho các request được xác thực**, kể cả giai đoạn 1–2. Health vẫn là public liveness, không chứng minh schema/RLS sẵn sàng. Khi ACCESS_SOURCE=user_access, thiếu bảng/row/quyền không có fallback active/Admin.

Lessons dùng đúng 11 cột cũ và ba cột được đề xuất: description, status, cover_media_id. Không thêm trường database, không dùng updated_at. topic/level giữ TEXT; duration/order vẫn bắt buộc khi tạo, không giả định defaults mới. Danh sách chỉ lấy summary; chi tiết lấy đủ nội dung. Phân trang page/page_size (1–50), tìm tiêu đề bằng một ilike filter được escape wildcard; User không được tự chọn status. User route luôn published-only, kể cả khi Admin gọi route User. Có kiểm tra lại status trước khi trả DTO.

Create luôn draft; PATCH chỉ các cột nội dung và status draft/archived. Chỉ endpoint publish chuyển published, kiểm tra hướng dẫn và ảnh được gắn có thể tải. Lúc publish dùng điều kiện snapshot title/content/status/cover để báo conflict nếu các giá trị đó đổi sau validation; không tạo thêm version/timestamp. Đây không phải cơ chế versioning toàn bộ bản ghi hoặc transaction liên dịch vụ. Save & publish trong Admin luôn lưu nội dung trước, rồi publish; nếu publish lỗi, bản nháp đã lưu vẫn tồn tại.

DELETE Lessons chỉ UPDATE status=archived. Không đếm progress rồi xóa cứng, không gọi SQL DELETE Lessons. Giữ FK/progress/dữ liệu cũ. Với ảnh, FK RESTRICT là điều kiện cần đã nằm trong SQL review: metadata phải được xóa trước; chỉ sau khi DELETE metadata thành công mới gọi Storage remove. Ảnh gắn cả bài archived vẫn bị giữ. Schema/grants thật phải được duyệt trước khi sử dụng các thao tác này.

## Endpoint

`id` là UUID. Tất cả endpoint dưới đây cần Bearer JWT được Supabase Auth xác minh, access active từ nguồn tin cậy và cổng đọc giai đoạn 3. Admin paths kiểm tra role Admin. Mọi mutation còn cần cổng ghi, schema acknowledgement, key server và read-only schema probes.

| Method | Path | Hành vi |
| --- | --- | --- |
| GET | /api/v1/lessons | Published list, page/page_size/q |
| GET | /api/v1/lessons/:id | Published detail hoặc 404 |
| GET | /api/v1/admin/dashboard | Đếm draft/published/archived và writes_enabled |
| GET | /api/v1/admin/lessons | Tìm/lọc status/phân trang |
| GET | /api/v1/admin/lessons/:id | Detail để sửa |
| POST | /api/v1/admin/lessons | Tạo draft, HTTP 201 |
| PATCH | /api/v1/admin/lessons/:id | Sửa cột allowlist; không nhận id/timestamp/role/published |
| DELETE | /api/v1/admin/lessons/:id | Archive, HTTP 200 |
| POST | /api/v1/admin/lessons/:id/publish | Publish đã kiểm tra; archived phải lưu lại draft trước |
| GET | /api/v1/admin/media | Thư viện metadata phân trang |
| POST | /api/v1/admin/media | Multipart đúng một field file, HTTP 201 |
| DELETE | /api/v1/admin/media/:id | Chỉ ảnh chưa được tham chiếu; thành công 204, đang dùng 409 |
| GET | /api/v1/media/:id/content | Nội dung ảnh private, JWT bắt buộc, User chỉ ảnh gắn published |

DTO list `{data: [...], meta: {page,page_size,total}}`; detail/create/patch/publish `{data: {...}}`. Content ảnh trả binary image/jpeg/png/webp, Cache-Control no-store, nosniff và CSP sandbox. Không có public URL hoặc URL chứa JWT. Legacy thumbnail_url/video_url vẫn được đọc/giữ ở DTO detail nhưng không dùng để tải ảnh ở các UI mới.

Lỗi theo envelope giai đoạn 1–2, không lộ stack/SQL/key. Các code chính: STAGE3_DISABLED, STAGE3_WRITES_DISABLED, STAGE3_SCHEMA_UNAVAILABLE, STAGE3_DATA_UNAVAILABLE, ACCESS_SOURCE_UNAVAILABLE (503); ACCOUNT_BLOCKED/FORBIDDEN (403); LESSON_NOT_FOUND/MEDIA_NOT_FOUND (404); DATA_CONFLICT/LESSON_ARCHIVED/MEDIA_IN_USE (409); VALIDATION_ERROR/INVALID_IMAGE/INVALID_UPLOAD (422); IMAGE_TOO_LARGE (413).

## Media và xử lý lỗi

Upload chỉ qua route Admin sau kiểm tra quyền và write gate; multipart giới hạn 5 MiB, một file, không có fields tự chọn bucket/path/owner. Magic bytes phải khớp JPEG/PNG/WebP và MIME khai báo. Sharp kiểm tra format, giới hạn 20 triệu pixel, từ chối nhiều frame được nhận diện rồi decode/re-encode toàn bộ thành ảnh tĩnh, bỏ embedded metadata. Header đúng nhưng nội dung hỏng vẫn bị từ chối. Output cũng không được quá 5 MiB. Path `lessons/<server UUID>.<extension>` do backend tạo, upsert=false; file_name loại path/control characters.

Trước upload, backend kiểm tra qua Storage API rằng lesson-images tồn tại, private, giới hạn dương <=5 MiB và có đúng ba MIME được duyệt. Không tạo/sửa bucket khi thiếu hoặc sai cấu hình. Metadata chỉ dùng các cột đã đề xuất trong stage3_core.

- Storage upload lỗi: báo MEDIA_UPLOAD_FAILED; không tạo metadata. Nếu trạng thái object không rõ do mạng, không xóa mù.
- Metadata lỗi nhưng đọc lại thấy đúng row đã commit: trả row đó, không xóa ảnh.
- Lỗi ràng buộc/quyền chắc chắn khiến INSERT thất bại, đọc lại không có metadata/tham chiếu đường dẫn: thử dọn đúng object mới tạo; thành công báo MEDIA_METADATA_FAILED.
- Lỗi commit không rõ hoặc cleanup lỗi: MEDIA_RECONCILE_REQUIRED; giữ object private để operator đối soát. Không thêm bảng job/queue hoặc tự chạy SQL sửa trạng thái.
- Metadata DELETE bị FK chặn: MEDIA_IN_USE, không gọi Storage. Storage remove lỗi sau metadata DELETE: MEDIA_CLEANUP_REQUIRED; object private không còn metadata cần được đối soát. Không tự rollback bằng một row thiếu thông tin hoặc xóa object khác.

Postgres và Storage không phải một transaction nguyên tử. Lỗi đối soát cần operator kiểm tra request/row/object qua công cụ server có quyền; không đưa key/JWT vào log, chat hoặc URL. Không hứa rằng mọi orphan được tự dọn khi mạng/commit không rõ.

## Chạy mock

Từ hai terminal riêng:

```powershell
cd backend
npm ci
npm run dev:mock
```

```powershell
cd admin
npm ci
npm run dev:mock
```

Mở **http://localhost:5173**. Dùng admin@mock.invalid / mật khẩu bất kỳ không rỗng. Thử user@mock.invalid và blocked@mock.invalid để xem guard từ chối. Không có account thật được tạo. Mock backend bind localhost:3001, dữ liệu chỉ trong RAM và transport từ chối mọi origin ngoài mock.invalid; không bao giờ gọi mạng tới mock.invalid, mọi request SDK được xử lý trong bộ nhớ. Restart reset dữ liệu. `__mock/session` chỉ được mount ở entry point mock; NODE_ENV=production không cho chạy mock server. Auth mock frontend chỉ bật trong Vite DEV; production build không dùng mock auth.

Admin có Login, sidebar/header, dashboard, danh sách tìm/lọc/phân trang, form soạn/sửa, save draft/publish/archive, upload/chọn ảnh và thư viện. Read-only capability khóa nút ghi; backend vẫn bắt buộc kiểm tra lại. Session đổi trong request khiến kết quả cũ bị bỏ, blob URL được thu hồi khi unmount/đổi ảnh. Nội dung không render HTML.

Flutter Lessons đã nối router và API: list/search/page, chi tiết/instructions, loading/error/empty/retry, login prompt khi chưa đăng nhập và ảnh binary có JWT. Giữ theme/back/navigation. Model giữ các cột legacy nullable, không dùng public thumbnail URL. User UI lọc published và từ chối detail draft thêm một lớp phòng vệ. Nội dung content_markdown hiện được hiển thị nguyên dạng văn bản chọn được, không phải trình render Markdown đầy đủ. Không thêm ghi tiến độ hoặc bài tập.

Flutter mock được kiểm tra bằng MockClient/FakeAuthService trong unit/widget tests; **chưa có một app Flutter mock login tương tác riêng**. Flutter chạy bằng Supabase Auth SDK thật sẽ tích hợp khi Development được phê duyệt, dùng API_BASE_URL/dart-defines như giai đoạn 2. Không trộn JWT thật với endpoint mock chỉ chấp nhận token giả lập đã định nghĩa.

## Cổng Development — mặc định đóng

Trong backend/.env.example, vẫn giữ:

```dotenv
ACCESS_SOURCE=disabled
STAGE3_READ_ENABLED=false
STAGE3_WRITE_ENABLED=false
STAGE3_SCHEMA_APPROVED=false
```

Các flags true chỉ có sẵn trong cấu hình **in-memory mock**, không ghi vào backend/.env. Production không cấu hình nguồn quyền sẽ fail-closed. Key backend secret/service_role chỉ dùng cho mutation đã qua role guard; User đọc Lessons/Media bằng user-context + RLS. Không gắn admin client vào request User.

Khi bật write, parseEnv yêu cầu đồng thời READ=true, SCHEMA_APPROVED=true, ACCESS_SOURCE=user_access và key Admin server hợp lệ. Mỗi mutation còn SELECT limit=0 đúng cột của lessons/media_assets/user_access; lỗi schema/quyền đọc thì dừng trước mutation. **Probes không chứng minh write grants/RLS/bucket đã an toàn**: SCHEMA_APPROVED chỉ là xác nhận thủ công của operator, không phải tự phát hiện/phê duyệt database. Quyền ghi thật phải được kiểm tra riêng trước khi operator bật flags. API upload tự kiểm tra cấu hình bucket nữa.

Các bước thủ công tối thiểu, theo đúng thứ tự và có phê duyệt riêng:

1. Review/apply stage3_core.proposed.sql trên Development: tác động bài cũ thành draft, backfill user/active, trigger provisioning riêng, FK và least privilege. Không chạy A/v4 hoặc tự gỡ gate trong file review.
2. Tạo lesson-images private Standard, versioning DISABLED, đúng MIME/limit qua Dashboard; review/apply stage3_storage_policy.proposed.sql. Không sửa platform triggers hoặc dùng SQL DML trực tiếp Storage.
3. Chạy stage3_verify.readonly.sql, kiểm tra table **và column** grants. Service_role phải có đúng INSERT/UPDATE nội dung Lessons, INSERT/DELETE media, không DELETE/TRUNCATE Lessons; clients không sửa role/status và các cột quản trị. Xác minh signup vẫn tạo profile/reminders/access.
4. Operator chọn UUID tài khoản Development đã kiểm tra và cấp Admin thủ công. Chưa có UUID/role nào được agent seed hoặc promote. Chuẩn bị User A/B và blocked riêng cho integration.
5. Cấu hình ACCESS_SOURCE=user_access, READ=true nhưng WRITE=false; restart backend. Xác minh role/blocked, User chỉ published và draft denial qua REST, Data API/GraphQL và Storage bằng JWT thật. Kiểm tra trực tiếp bằng postgres/service_role không thay được test RLS.
6. Chỉ sau phê duyệt quyền/schema tương ứng, operator mới đặt SCHEMA_APPROVED=true, WRITE=true với secret key server; restart. Thử Admin upload/create/edit/publish/archive trên fixtures riêng, User bị chặn Admin, ảnh đang dùng không xóa được. Không xóa dữ liệu cũ để tạo test fixture.
7. Cấu hình admin/.env bằng public key và URL API; CORS có origin Admin. Flutter dùng Supabase public config và API_BASE_URL theo Web/emulator/thiết bị thật; release dùng HTTPS. Không bật ghi hoặc thay production trong lượt triển khai này.

## Kiểm thử và giới hạn

| Kiểm tra | Kết quả |
| --- | --- |
| Backend npm run check | 40 tests pass, typecheck và build pass; SDK thật + transport in-memory, không Supabase thật |
| Admin npm run check | 12 tests pass; typecheck và production build pass |
| Flutter analyze --no-pub | No issues found |
| Flutter test --no-pub | 84 pass, 1 Web-only skip; gồm regression Auth/Profile/Reminders/navigation |
| Flutter build web --no-pub | Pass, gồm Wasm dry run; không có cấu hình Supabase thật trong build |
| HTTP localhost smoke | Published list 200, User→Admin 403, blocked 403, upload/create 201, publish/image/archive 200, User đọc archived 404; Vite HTML 200 |
| SQL review | Hash giữ nguyên, không execute hoặc đổi gate/ROLLBACK |
| Supabase/JWT/RLS/Storage integration thật | CHƯA CHẠY; schema/bucket/Admin chưa được phê duyệt |
| Browser visual/E2E | CHƯA CHẠY: không có browser khả dụng trong session; đã kiểm DOM bằng React Testing Library và HTTP smoke |
| Android/iOS build/hardware | CHƯA CHẠY trong lượt này |

Tests backend bao gồm missing/invalid/rejected JWT, real AccessService với row giả lập, user/admin/blocked, missing role source, validation/allowlist, publish/archive, simultaneous user contexts, signature/decode/size upload, bucket sai, metadata compensation/uncertain commit, in-use FK và race publish. Mock DB mô phỏng một phần RLS để test code; **không chứng minh RLS Development** hoặc mọi race PostgreSQL/Storage.

Các rủi ro database đã ghi nhận ở giai đoạn 2/3 (grants Profile/Reminders quá rộng, exercises answer key đang đọc rộng) chưa được sửa bằng code này. Backend filter không đóng được quyền trực tiếp Data API; SQL review và JWT integration thật vẫn cần phê duyệt. Không mở rộng audit v4.

## File tạo/sửa

| Nhóm | File |
| --- | --- |
| Backend mới | src/modules/lessons/lesson.schemas.ts, lesson.routes.ts; src/controllers/lesson.controller.ts; src/services/lesson.service.ts, media.service.ts, stage3-gate.service.ts; src/lib/stage3-error.ts; src/middleware/image-upload.ts |
| Access/config nối thêm | backend/src/services/access.service.ts; src/middleware/authenticate.ts; src/config/env.ts; src/app.ts; src/routes/index.ts; src/server.ts (log source/flag) |
| Mock/tests backend mới | src/testing/mock-supabase.ts; src/mock-server.ts; tests/learning.test.ts |
| Backend package/docs | package.json/package-lock.json (multer, sharp, types, dev:mock); .env.example; README.md; docs/api.md |
| Admin mới | admin/package.json/package-lock.json, tsconfig.json, vite.config.ts, index.html, .gitignore/.nvmrc/.env.example/.env.mock, README.md; src/types.ts, src/lib/api.ts/auth.ts, src/auth/AuthProvider.tsx, components/common.tsx/AdminShell.tsx, pages/Login.tsx/Dashboard.tsx/LessonList.tsx/LessonEditor.tsx/MediaLibrary.tsx, App.tsx/main.tsx/styles.css; tests/setup.ts/admin.test.tsx |
| Flutter hoàn thiện | lib/features/learning/models/lesson_model.dart; services/lesson_service.dart; screens/lesson_list_screen.dart, lesson_detail_screen.dart |
| Flutter mới/nối thêm | lib/features/learning/screens/lesson_image.dart; lib/core/network/api_client.dart (binary image + message); lib/core/router/app_router.dart (Lessons routes) |
| Flutter tests | test/lessons_test.dart mới; test/widget_test.dart cập nhật danh sách các route còn placeholder |
| Báo cáo | docs/stage3_application.md mới; README.md, docs/stage3_database_review.md, docs/stage3_schema_discovery.md liên kết trạng thái mới |

Tham khảo API đã dùng: [Supabase getUser](https://supabase.com/docs/reference/javascript/auth-getuser), [Sharp constructor/pixel limits](https://sharp.pixelplumbing.com/api-constructor/), [Multer](https://expressjs.com/en/resources/middleware/multer/), [Vite](https://vite.dev/guide/). Các tài liệu này không thay thế bằng chứng integration thực tế của project.
