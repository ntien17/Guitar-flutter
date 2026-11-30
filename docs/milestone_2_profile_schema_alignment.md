> C?p nh?t review b?o m?t cu?i ng?y 12/11/2026: xem [migration review v3](milestone_2_database_security_review.md) v? [ki?m th? hai JWT](milestone_2_database_rls_manual_test.md). B?n SQL m?i bao g?m c? reminders theo audit b? sung; c?c m? t? nh?p b?n d??i l? l?ch s?. Ch?a ?p d?ng SQL.

# Milestone 2 — Đối chiếu schema hồ sơ (12/11/2026)

Chỉ triển khai phần Flutter an toàn của Phần B. Chưa triển khai Phần C, không chạy SQL, không truy cập production, không xóa dữ liệu, không commit/push. Không đọc/ghi secrets. Các mô tả database dưới đây do người dùng cung cấp, chưa được xác minh bằng kết quả truy vấn Development.

## Điểm không khớp và quyết định

| Thành phần | Mã Phần A/B cũ | Development do người dùng mô tả / xử lý |
|---|---|---|
| Tên | `display_name`, mặc định chuỗi rỗng | Giữ `full_name NOT NULL DEFAULT 'Người chơi Guitar'`; không rename/thêm display_name |
| Tạo hồ sơ từ Flutter | INSERT id, display_name rỗng | Chỉ INSERT id, để database điền full_name và các DEFAULT khác |
| Cột bổ sung | Không có avatar_url/level trong migration A | Giữ nguyên avatar_url, level, created_at và dữ liệu hiện có |
| updated_at | A yêu cầu NOT NULL và update trigger | B hiện không cần cột này; model chấp nhận thiếu/null. Nháp bổ sung nullable, DEFAULT now() cho bản ghi mới, touch trigger cho update; không backfill thời gian giả cho dữ liệu cũ |
| created_at | A NOT NULL | Mô tả hiện tại cho phép NULL; mapping giữ NULL, không tự thắt constraint/backfill |
| PK/FK/constraints | A khai báo PK/FK auth.users và constraint display_name | Chưa có bằng chứng cấu hình thực tế; cần audit trước khi đề xuất repair riêng |
| Triggers | A có signup trigger ghi display_name | Nếu trigger này đang tồn tại thì không khớp full_name; cần báo cáo/review function body trước khi sửa. Không tự thay trigger |
| Quyền | Mô tả hiện tại: anon/authenticated quá rộng | Thu hồi cả table và column grants; cấp lại allowlist sau khi audit |
| level | Chưa có nghiệp vụ trong mã | Người dùng xác nhận là **tiến độ do hệ thống quản lý**; không cho client INSERT/UPDATE |

Đã đọc toàn bộ migration profiles, pgTAP cũ, AuthService, AuthController, các file profile model/service/screens và các Auth tests. Model/service/edit screen cũ là file rỗng; ProfileScreen hiện chỉ hiển thị tài khoản và nút thử lại hồ sơ. Không có bằng chứng mã nguồn xác định level trước câu trả lời của người dùng.

## Flutter đã thay đổi

- `lib/features/auth/services/auth_service.dart`: bỏ display_name khỏi INSERT; không gửi full_name rỗng, level hoặc timestamps. SELECT id theo currentUser trước; nếu trigger đã tạo thì không ghi. Nếu chưa có thì INSERT id. Nếu cạnh tranh tạo gây 23505 thì SELECT lại đúng id; chỉ coi thành công khi nhìn thấy hồ sơ. Các lỗi khác truyền lên controller.
- `lib/features/profile/models/user_profile_model.dart`: thêm mapping đọc full_name, avatar_url, level, created_at, updated_at tùy chọn; giữ NULL hợp lệ, parse timezone. Không có serializer ghi để vô tình gửi id/timestamps/level. Mapping này được kiểm thử riêng, chưa nối UI/editor Phần C.
- `test/profile_schema_alignment_test.dart`: 9 tests dùng SupabaseClient thật với HTTP transport giả lập, kiểm tra mapping, trigger đã tạo, tạo thiếu bằng DEFAULT, cạnh tranh tạo, lỗi trùng nhưng hàng chưa thấy, lỗi quyền SELECT/INSERT, và user chưa đăng nhập.
- `pubspec.yaml`, `pubspec.lock`: đưa http 1.6.0 đang resolve thành dev dependency để mock transport; không nâng version.

AuthController không cần sửa: ensureProfile đã giữ phiên đăng nhập khi hồ sơ lỗi, bật profileProblem, hỗ trợ retry và không hiển thị raw database error. Test controller hiện có kiểm tra lỗi 42501, phiên đăng nhập và retry. SDK cài hiện tại bọc lỗi maybeSingle GET thành HTTP 403; INSERT giữ 42501, unit tests xác nhận cả hai.

Không sửa Guitar Tuner, Metronome, Notifications, cấu hình nền tảng hoặc điều hướng. Không thêm dart:io cho mã ứng dụng. Web được build; Android/iOS chưa được kiểm thử trên thiết bị trong phiên này.

## SQL để review, chưa áp dụng

1. `supabase/review/profiles_schema_audit.readonly.sql`: transaction READ ONLY; đọc cột/default/nullability, PK/FK/CHECK (kể cả FK tham chiếu profiles), index, RLS, policies, mọi trigger/function body trên profiles và auth.users, table/column ACL, quyền hiệu lực, role inheritance và public SECURITY DEFINER functions. Không SELECT dữ liệu user.
2. `supabase/review/profiles_alignment.proposed.sql`: bản nháp **ngoài migrations**, không được db push tự động nhặt. Có gate bắt buộc xác nhận audit bằng SET LOCAL; mặc định sẽ báo lỗi và không thay đổi gì. Có preflight PK/FK, type updated_at và dừng khi có trigger profiles để tránh chồng/ghi đè trigger chưa biết. Không CREATE TABLE, DROP, TRUNCATE, DELETE hoặc sửa dữ liệu hồ sơ cũ.

Quyền dự kiến sau review:

| Role | SELECT | INSERT | UPDATE | DELETE/TRUNCATE |
|---|---|---|---|---|
| PUBLIC/anon | Không | Không | Không | Không |
| authenticated, hàng chính mình | id, full_name, avatar_url, level, created_at, updated_at | id | full_name, avatar_url | Không |

Không cấp UPDATE id/created_at/updated_at/level; không cấp INSERT level/timestamps. Các DEFAULT quyết định dữ liệu ban đầu. UPDATE allowlist là chuẩn bị quyền database sau review, chưa thêm editor Flutter. Có thể bỏ luôn grant UPDATE nếu muốn Development chỉ phục vụ Phần B.

Giữ owner policies đã review; thêm restrictive owner guard để giao với các permissive policies, không tự tạo quyền truy cập. Chỉ thu hồi table grant là chưa đủ khi còn grant riêng theo cột; nháp thu hồi cả hai. Cần kiểm tra inheritance/RPC vì ACL trực tiếp không chặn được quyền từ role khác hay đường ghi qua SECURITY DEFINER. Nếu audit phát hiện đường đó hoặc trigger không tương thích, dừng và soạn sửa đổi cụ thể trước khi áp dụng.

Không tự sửa default full_name, constraint tên, FK, signup function hoặc policy cũ khi chưa biết định nghĩa thật. Không chạy lại `20261109000100_create_profiles.sql`. Không tự đánh dấu lịch sử migration A là đã áp dụng: nó không tương đương schema hiện tại. pgTAP `profiles_rls.test.sql` cũ dành riêng cho schema display_name của A, **không dùng làm kiểm chứng cho schema full_name hiện tại và không chạy trên Development có dữ liệu**.

Tham khảo quyền cột: [Supabase Column Level Security](https://supabase.com/docs/guides/database/postgres/column-level-security), [PostgreSQL REVOKE](https://www.postgresql.org/docs/current/sql-revoke.html). Khái niệm quyền được đối chiếu tài liệu; SQL nháp chưa được thực thi/kiểm chứng trên PostgreSQL.

## Các thao tác cần xác nhận trên Dashboard

1. Chọn đúng project **Development**, xác nhận chưa chạy CREATE TABLE Phần A. Tự chạy file audit READ ONLY và gửi kết quả metadata (không gửi JWT, password hay service_role key). Phiên này không tự chạy bất kỳ SQL trên Supabase.
2. Xác minh id có PK và FK hợp lệ tới auth.users(id); xem ON DELETE, constraints/index, default full_name/level/created_at, nullability, RLS và tất cả USING/WITH CHECK. Nếu thiếu FK hoặc có dữ liệu không hợp lệ, cần phương án repair riêng sau review, không tự xóa/backfill.
3. Xem trigger auth.users có ghi display_name hoặc yêu cầu metadata không; xem các trigger profiles và function body, search_path, SECURITY DEFINER, quyền EXECUTE. Nếu không khớp, báo lại trước khi sửa; bản nháp hiện không sửa signup trigger.
4. Review thu hồi quyền, role inheritance và RPC. Chỉ sau khi có kết quả audit mới hoàn thiện bản migration theo môi trường thật, chốt cách quản lý migration history/baseline rồi bạn xác nhận áp dụng Development. Chưa gỡ gate hoặc đưa vào migrations tự động trong phiên này.
5. Sau khi bạn áp dụng bản đã duyệt, chạy lại audit; thử signup có trigger, login user cũ thiếu profile, retry và hai tab cạnh tranh. Không dùng postgres/SQL Editor làm bằng chứng RLS.
6. Dùng JWT của **hai user Development khác nhau**, nhập trực tiếp ở máy bạn: A chỉ đọc/cập nhật tên/avatar của A, không đọc/cập nhật B, không tạo hồ sơ cho B; B kiểm tra đối xứng. Với user đang có profile, sửa id/created_at/updated_at/level phải bị chặn; client INSERT kèm level/timestamps cũng phải bị chặn. Tạo thiếu bằng id dùng tài khoản fixture đã được chuẩn bị riêng, không xóa hồ sơ user thật để tạo tình huống. Kiểm tra anon không truy cập và DELETE bị từ chối; kiểm tra quyền TRUNCATE bằng metadata, không thử lệnh phá dữ liệu. Không ghi JWT vào source/log/chia sẻ qua chat.

## Kết quả kiểm thử

| Lệnh | Kết quả cuối |
|---|---|
| flutter pub get --offline | Thành công, giữ version dependency đang resolve |
| dart format (3 file Dart thay đổi) | Thành công |
| flutter analyze | No issues found, 9,4 giây |
| flutter test | **63 pass, 1 skip**, 19 giây; gồm 9 test mới |
| flutter build web | Thành công, 109,9 giây; Wasm dry run thành công |
| SQL audit/migration, pgTAP, JWT RLS thật | Chưa chạy; không kết luận schema hay RLS đã an toàn |
| Android/iOS thiết bị thật | Chưa chạy |

Lượt test ban đầu lỗi fixture HTTP thiếu response.request; đã bổ sung metadata như transport thật và response GET dạng mảng. Sau đó điều chỉnh assertion theo cách SDK đang cài bọc mã lỗi maybeSingle GET (403); không đổi mã ứng dụng để né lỗi test. Toàn bộ suite được chạy lại thành công sau sửa fixture. Flutter wrapper ban đầu không ghi được cache SDK ngoài sandbox; đã chạy các kiểm tra với quyền cache phù hợp.

Unit tests dùng HTTP giả lập không chứng minh RLS thực tế. Chưa có JWT hai người dùng, chưa xác nhận RLS an toàn.

