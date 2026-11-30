# Giai đoạn 3 — khảo sát và điểm dừng schema

**Trạng thái mới nhất:** đã có code và test mock của Backend/React Admin/Flutter Lessons tại [stage3_application.md](stage3_application.md); SQL Development vẫn chưa áp dụng. Các mục khảo sát bên dưới là lịch sử trước bước triển khai mã nguồn.

**Cập nhật sau kết quả Development:** đã nhận đủ metadata schema và bucket (`buckets: []`). `lessons`/`exercises` tồn tại; chưa có `user_access`/`media_assets`, Lessons thiếu trạng thái xuất bản. Đã soạn SQL đề xuất riêng, chưa áp dụng. Xem [kết luận và bản review database hiện tại](stage3_database_review.md). Các mục khảo sát/chờ metadata bên dưới ghi lại trạng thái ban đầu, được thay thế bởi kết luận trong báo cáo mới. Chưa triển khai React Admin, Lessons/Media API hoặc Flutter Lessons.

Không có connector Supabase khả dụng trong phiên này. Không đọc `.env`, không kết nối database bằng thông tin bí mật và không tự chạy SQL trên Supabase. Không sửa mã runtime giai đoạn 1–2, Flutter, A/v4, RLS/grants, tài khoản hoặc dữ liệu. Không commit/push.

## Những gì đã xác minh từ repository

| Phần | Bằng chứng và kết luận |
| --- | --- |
| Express/Auth | app.ts dùng UnconfiguredAccessService; JWT được xác minh bằng AuthService, mỗi request có user-context Supabase client |
| Role/status | access.service.ts có hợp đồng nguồn server và assertRole; provider hiện luôn unconfigured/null/unknown. Chưa có truy vấn nguồn role thật. Không kết luận rằng database không có nguồn tương đương |
| Blocked | authenticate.ts đã từ chối khi provider tin cậy trả blocked; provider chưa cấu hình nên chưa có chặn theo trạng thái database thật |
| Admin | routes/index.ts bảo vệ namespace bằng JWT + requireRole('admin'); chưa có endpoint Lessons/Media; chưa có thư mục admin/ |
| Privileged client | SupabaseClientFactory.forAdmin yêu cầu actor đã được kiểm tra Admin; không thể lấy client này để xác định role ban đầu, vì sẽ tạo vòng phụ thuộc xác thực |
| Profile/Reminders | Giai đoạn 2 đã có routes/controllers/services, validation, lỗi an toàn và ApiClient Flutter, có thể tái sử dụng |
| Flutter Lessons | lesson_model.dart, lesson_service.dart, lesson_list_screen.dart, lesson_detail_screen.dart đều chỉ có ký tự xuống dòng; router /lessons vẫn là placeholder |
| Exercises | Model/service rỗng; chỉ khảo sát schema để tránh xung đột, không triển khai Exercises/Progress trong giai đoạn 3 |
| Database | Repository không có DDL Lessons/Exercises/user_access hoặc bằng chứng bucket/policy Storage đủ để map nghiệp vụ |
| Progress FK | Metadata cũ xác nhận bảng user_lesson_progress có FK tới profiles; chưa xác minh quan hệ bài học. Không chọn hard-delete dựa trên giả định lesson_id/FK chưa kiểm tra |

Metadata đã biết của profiles/reminders và các kết quả test giai đoạn 2 được giữ tại [báo cáo giai đoạn 2](stage2_profile_reminders.md). Các kết quả đó không phải kiểm thử của giai đoạn 3.

## Chạy metadata trên Development

Hai file nằm trong `supabase/review/`, ngoài thư mục migrations:

1. `stage3_schema.readonly.sql`: mở đúng Development → SQL Editor, chạy nguyên file trên phiên query riêng. Kết quả là một ô JSON `stage3_schema_metadata`.
2. Chỉ nếu file 1 cho biết `storage.buckets` tồn tại, chạy riêng `stage3_storage_buckets.readonly.sql`. Kết quả là một ô JSON `stage3_bucket_metadata`. Nếu không tồn tại, gửi kết quả file 1, không tạo schema/bucket.

Cả hai có BEGIN READ ONLY và ROLLBACK. File 1 chỉ đọc catalog; file 2 chỉ đọc cấu hình bucket. Không SELECT hàng lessons, exercises, user_access, auth.users, progress hoặc storage.objects; không gọi application RPC. Không có CREATE/ALTER/DROP/GRANT/REVOKE hoặc DML. Không chạy A/v4 hay stage2 access proposal kèm các file này.

File 1 thu thập: tên quan hệ ứng dụng public/private/app; các bảng liên quan lessons/exercises/media/role và các cột role/status/lesson_id/exercise_id; cột/default/enum, PK/FK/CHECK kể cả FK trỏ vào bài học, index, RLS, policies, raw table/column ACL, quyền bảng/schema hiệu lực, role membership trực tiếp, application triggers và hàm được policy/trigger tham chiếu, application views phụ thuộc. Hàm chỉ được lấy định nghĩa, không thực thi. Không kiểm toán platform event triggers, extensions.pg_stat_statements hoặc mở lại v4.

`exact_name_candidates.found=false` nghĩa là **không tìm thấy đúng tên đó**, không tự kết luận thiếu nghiệp vụ tương đương hoặc cho phép tạo bảng. `effective_table_access` không bao gồm mọi quyền cột; phải đọc cùng `columns.raw_column_acl`, membership và policies. Đây là inventory để review, không phải PASS an toàn RLS tự động. Chưa chứng minh mọi đường RPC/view gián tiếp đã kín.

Nếu bảng nghiệp vụ ở schema khác public/private/app, cần tên schema để giới hạn lại truy vấn. Cấu hình Dashboard đã được xác nhận trước đó là Exposed schemas `graphql_public, public`, Extra search path `public, extensions`; nếu đã thay đổi, cần cung cấp cấu hình mới. SQL không tự chứng minh cấu hình Data API Dashboard.

Gửi hai JSON metadata để chốt mapping. Không gửi key/JWT/password hoặc dữ liệu người dùng. Nếu definition cũ chứa giá trị bí mật viết trực tiếp, che giá trị đó trước khi gửi. Nếu truy vấn báo lỗi, gửi thông báo lỗi đã che thông tin bí mật; không tắt READ ONLY hoặc chạy migration để làm truy vấn qua.

## Quyết định schema đang chờ

| Hạng mục | Còn thiếu | Cách quyết định sau metadata |
| --- | --- | --- |
| Nguồn quyền | Bảng/cột, kiểu, grants, RLS, người có quyền ghi, cơ chế tạo row | Tái sử dụng nguồn server tin cậy nếu có; chỉ đề xuất user_access(user_id, role, status) nếu thực sự thiếu |
| Bài học | PK, tiêu đề/mô tả/nội dung/level/status, timestamp, quan hệ ảnh | Map schema có sẵn trước; chỉ thêm bảng/cột cần thiết |
| Trạng thái | Enum/CHECK/default thật, trạng thái publish/archive hiện có | Chốt draft/published/archived và chuyển trạng thái hợp lệ; không ghi chuỗi giả định vào cột enum |
| Tiến độ | FK/quan hệ tới lessons và hành vi ON DELETE | Ưu tiên archive qua DELETE endpoint; có thể archive mọi lesson để giữ dữ liệu, không cần triển khai tính năng Progress |
| Media metadata | Có bảng metadata/liên kết/FK hay chưa, một/nhiều ảnh | Giữ mô hình hiện có; nếu thiếu, đề xuất cấu trúc nhỏ đủ dùng cho thư viện và tham chiếu bài học |
| Storage | Bucket id, public/private, limits/MIME, policies storage.objects và grants | Chọn bucket private phù hợp, không chuyển cả bucket có ảnh công khai cũ thành private mà chưa đánh giá ảnh hưởng |

**Chưa tạo migration CREATE TABLE**: hiện chưa đủ bằng chứng để xác định bảng/cột nào thực sự thiếu. Sau khi có metadata, tạo một SQL đề xuất tối thiểu riêng, nêu tác động tương thích và dừng để người dùng duyệt trước áp dụng. Không tự cấp Admin đầu tiên, tạo account hoặc thêm SQL cấp Admin có user ID giả định.

## Hợp đồng triển khai dự kiến sau khi schema được chốt

Các path bị thiếu tham số trong yêu cầu được hiểu là `:lessonId`; đây là đề xuất hợp đồng, chưa phải route đã hoạt động:

| API | Hành vi dự kiến |
| --- | --- |
| GET /api/v1/lessons | Người dùng active chỉ đọc published, phân trang và DTO allowlist |
| GET /api/v1/lessons/:lessonId | Chỉ published; draft/archived trả 404 với User |
| GET /api/v1/admin/lessons | Admin active, tìm kiếm/lọc trạng thái/phân trang |
| POST /api/v1/admin/lessons | Tạo draft, validate input; không nhận owner/timestamp tùy ý |
| PATCH /api/v1/admin/lessons/:lessonId | Sửa nội dung/trạng thái theo transition đã chốt |
| DELETE /api/v1/admin/lessons/:lessonId | Archive để giữ tiến độ/tham chiếu; không hard-delete dữ liệu cũ |
| POST /api/v1/admin/lessons/:lessonId/publish | Kiểm tra nội dung và ảnh sẵn sàng rồi publish |

Giữ Routes → Middleware → Controllers → Services → Supabase. Role phải đọc từ nguồn chỉ operator/server được ghi; email, user_metadata, request body và frontend không quyết định role. Nếu dùng bảng user_access, hướng đơn giản là user-context được SELECT chính row role/status, không được INSERT/UPDATE/DELETE; middleware nhận client đã xác minh để resolve quyền. forAdmin chỉ được gọi sau khi có quyết định quyền, không dùng nó làm bước bootstrap quyền. Row access thiếu/lỗi nguồn phải fail-closed, không mặc định Admin/active. Tạo row User mới và backfill nếu cần là phần migration phải review; không thay signup trigger trước khi chốt.

Mọi API nghiệp vụ, kể cả Profile/Reminders, phải kiểm tra blocked từ nguồn thật khi bật provider. Admin đầu tiên do operator xác minh UUID tài khoản Development rồi cấp thủ công theo quy trình được duyệt, không qua route frontend. Không thêm quản lý tài khoản nâng cao.

REST filter published là chưa đủ: RLS/grants trên bảng/view liên quan phải chặn User đọc draft qua Data API; kiểm chứng cả REST và GraphQL theo cấu hình exposed schemas thật. Không xác nhận an toàn bằng postgres/service_role hoặc chỉ mock.

Media dùng bucket private; chỉ Admin active upload JPEG/PNG/WebP tối đa 5 MB. Backend xác minh nội dung ảnh thực tế, không tin MIME/extension gửi lên, tạo path ngẫu nhiên và lưu metadata/liên kết. Không dùng public URL cho ảnh draft. Hướng ưu tiên là endpoint nội dung ảnh có JWT, kiểm tra quyền bài học rồi trả ảnh; React dùng fetch có Bearer → blob, Flutter dùng transport có Bearer. Không cache response private thành public. URL/media API cụ thể sẽ chốt theo schema metadata, không tự tạo bucket trước.

Khi upload xong mà metadata chắc chắn thất bại, chỉ xem xét cleanup object mới do chính request tạo và chưa được tham chiếu. Timeout với trạng thái commit không rõ phải đối soát, không xóa mù. Không triển khai xóa vật lý ảnh đang được dùng; FK/trạng thái và race khi gắn ảnh phải được xử lý trước khi có chức năng xóa ảnh. PostgreSQL và Storage không được coi là một transaction nguyên tử.

Bucket private giữ yêu cầu quyền truy cập nội dung; bucket public bỏ qua kiểm soát đọc nội dung công khai, nên không phù hợp chứa draft. Tham khảo [Supabase bucket fundamentals](https://supabase.com/docs/guides/storage/buckets/fundamentals) và [Storage access control](https://supabase.com/docs/guides/storage/security/access-control). Đây là căn cứ thiết kế, không phải bằng chứng cấu hình project hiện tại.

React Admin sẽ có Auth SDK login, guard từ /auth/me, sidebar/header, dashboard, danh sách/tìm/lọc và form draft/publish/archive, media library; REST cho nghiệp vụ. Flutter tái sử dụng ApiClient và theme/router, hoàn thiện bốn file Lessons hiện có, chỉ hiển thị published. Nội dung hướng dẫn ưu tiên text thuần để giữ đơn giản; không tự render HTML không được kiểm soát. Không sửa Tuner/Metronome.

## Nghiệm thu và các xác nhận còn thiếu

Chưa chạy test/build giai đoạn 3 vì chưa thay runtime hoặc tạo admin/. Các test giai đoạn 2 trước đây không được gắn nhãn là test giai đoạn 3. Hai SQL mới đã kiểm tra UTF-8 và đọc soát cấu trúc; chưa chạy parser PostgreSQL cục bộ hoặc SQL Editor, chưa kiểm chứng runtime.

Sau khi chốt schema và triển khai, cần backend tests cho quyền/JWT/blocked, CRUD/publish/archive, User không thấy draft, upload nội dung sai/quá giới hạn, ảnh đang dùng và lỗi metadata; Admin typecheck/build; Flutter analyze/test/build và UI loading/error/empty/retry. Mock tests phải ghi rõ SDK/network giả lập. Development integration dùng ít nhất Admin, User A, User B, blocked và anon; xác minh direct Data API/GraphQL/Storage draft denial bằng JWT thật, không đưa token vào mã nguồn hoặc báo cáo.

Hiện chỉ tạo ba file: hai SQL đọc metadata kể trên và tài liệu này. Endpoint mới hoạt động: **chưa có**. Schema thiếu đã xác nhận: **chưa xác định**, không suy ra từ sự vắng mặt DDL trong repo.

Việc cần người dùng cung cấp/xác nhận tiếp theo:

1. Hai JSON metadata từ đúng Development và tên schema ứng dụng khác nếu có; nếu cấu hình Data API đã đổi, cung cấp danh sách mới.
2. Review SQL tối thiểu sẽ được soạn dựa trên metadata; phê duyệt áp dụng là bước riêng, không suy ra từ việc chạy SELECT.
3. Xác nhận tài khoản Development cụ thể cho Admin đầu tiên khi đến bước bootstrap; không gửi mật khẩu/token. Agent không tự cấp quyền.
4. Sau triển khai, xác nhận chạy integration với các tài khoản test và ảnh test riêng; không xóa dữ liệu hiện có để tạo fixture.
