# Milestone 2 — Phần A: Supabase Foundation

> Báo cáo Phần A được giữ làm lịch sử. [Phần B](milestone_2_part_b.md) đã bổ sung
> Auth và xử lý callback thủ công qua AuthController; detectSessionInUri vẫn false
> để tránh SDK và controller cùng exchange một mã. Xem Phần B cho trạng thái Development mới nhất.

Phạm vi: cấu hình, khởi tạo SDK và migration `profiles`. Dừng trước Authentication, auth guard, callback UI và Profile repository/screens. Không đọc `.env`, không chạy SQL hay gọi tài khoản Supabase thật trong phiên triển khai này.

## Khảo sát và lựa chọn

- Entry point trước đây chỉ gọi runApp; chưa có Supabase.initialize hoặc migrations.
- `pubspec.lock` và mã SDK trong Pub cache xác nhận supabase_flutter **2.18.3**. Pin đúng phiên bản này trong pubspec, không nâng cấp các dependency khác. API phiên bản này hỗ trợ `publishableKey`; `anonKey` là tham số cũ đã deprecated.
- Giữ Riverpod, router instance, StatefulShellRoute và mọi tab/feature công khai. Không thay đổi logic tuner, metronome, notifications hoặc thư mục nền tảng.

## Cấu hình ứng dụng

`SupabaseConfig.fromEnvironment()` chỉ nhận compile-time dart-define:

| Biến | Ý nghĩa |
|---|---|
| `SUPABASE_URL` | Project URL HTTPS từ Supabase Dashboard; HTTP chỉ cho localhost/loopback khi phát triển local. |
| `SUPABASE_PUBLISHABLE_KEY` | Khóa công khai `sb_publishable_...`, ưu tiên cho cấu hình mới. |
| `SUPABASE_ANON_KEY` | Tên biến tương thích cho legacy anon JWT. Chỉ đặt **một** biến key. |

Không có URL/key mặc định. Validator từ chối secret key, legacy JWT role service_role hoặc role khác anon, URL không hợp lệ, key sai định dạng và hai key cùng lúc. Việc giải mã role JWT **không xác minh chữ ký** và không chứng minh key hợp lệ trên server. Key có định dạng đúng vẫn có thể sai project, hết hạn hoặc không được server chấp nhận.

Ví dụ lệnh bên dưới chỉ là placeholder: thay bằng thông tin project development của bạn trên máy cục bộ, không gửi secret/service_role vào Flutter hoặc cuộc trò chuyện:

```powershell
flutter run -d edge --web-port 7357 --dart-define=SUPABASE_URL=YOUR_PROJECT_URL --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLIC_KEY
```

Nếu dùng legacy anon key, đổi tên biến key thành `SUPABASE_ANON_KEY`. Không đặt cả hai biến key. Phải stop/run lại hoặc build lại sau khi đổi dart-define; hot reload không cập nhật compile-time configuration. Các giá trị public này có thể được đọc từ bundle Web; RLS là lớp bảo vệ dữ liệu, không dựa vào việc giấu public key.

Chạy không kèm dart-define vẫn mở được các tab công khai, nhưng banner báo **dịch vụ tài khoản chưa được cấu hình**. Sai định dạng báo cấu hình không hợp lệ. SDK lỗi sẽ báo khởi tạo thất bại với thông báo đã làm sạch, không in URL/key/token hoặc raw SDK exception. Không tạo client/dữ liệu thay thế khi lỗi.

## Khởi tạo và trạng thái

`main` gọi WidgetsFlutterBinding.ensureInitialized, bootstrap SDK trước runApp, rồi override `supabaseStartupProvider`. `supabaseClientProvider` trả client đã khởi tạo hoặc null; các feature không được gọi Supabase.instance khi chưa khởi tạo.

SDK bật PKCE và persistSession, tắt debug logs. **Riêng Phần A**, detectSessionInUri=false để không tiêu thụ callback xác nhận email/khôi phục mật khẩu trước khi có Auth state, route và UI xử lý callback ở Phần B. Không xem đây là hoàn thiện PKCE, recovery hoặc session persistence của ứng dụng.

Trạng thái `initialized` chỉ khẳng định Supabase.initialize đã hoàn tất, **không** khẳng định đã xác thực user, kết nối/truy vấn database thành công hoặc migration đã áp dụng. Không chạy health-check/query giả trong bootstrap.

Banner nằm ngoài Navigator, dùng Theme hiện có. Cập nhật trạng thái backend không làm tạo lại GoRouter. Home vẫn có số liệu minh họa **được ghi rõ mock**, không đọc/ghi hoặc giả làm dữ liệu backend. Dòng mô tả Home đã đổi thành chưa tải dữ liệu học tập để không mâu thuẫn với việc SDK có thể đã khởi tạo.

## Migration cần review

File: `supabase/migrations/20261109000100_create_profiles.sql`.

- profiles: `id uuid` PK/FK → auth.users.id, `display_name text`, created_at/updated_at timestamptz.
- Một hồ sơ mỗi tài khoản; PK đã có index cho lookup id. Tên tối đa 80 ký tự, không có space đầu/cuối; tên trống hợp lệ khi chưa hoàn thiện hồ sơ.
- Không lưu mật khẩu, email, auth token hoặc role trong bảng này.
- RLS SELECT/INSERT/UPDATE chỉ cho `authenticated` với `(select auth.uid()) = id`; UPDATE có cả USING và WITH CHECK.
- Revoke các table grant mặc định cho PUBLIC/anon/authenticated; chỉ grant SELECT, INSERT(id,display_name), UPDATE(display_name). Không grant DELETE/TRUNCATE hoặc sửa id/timestamps.
- Trigger cập nhật updated_at, giữ created_at. Trigger signup tạo profile từ display_name được trim/cắt tối đa 80 ký tự; metadata khác không ảnh hưởng quyền truy cập.
- Signup trigger function dùng SECURITY DEFINER với search_path rỗng và tên đối tượng có schema; revoke EXECUTE khỏi PUBLIC/anon/authenticated để không thành client RPC.
- Không backfill/ghi đè hồ sơ người dùng cũ. Phần B sẽ xử lý tạo hồ sơ còn thiếu cho chính tài khoản sau khi đăng nhập.
- Xóa auth.users sẽ cascade hồ sơ, đúng vòng đời tài khoản; migration này không xóa tài khoản nào.

Migration chạy một lần, có transaction. Không DROP/TRUNCATE, không CREATE OR REPLACE hoặc CREATE TABLE IF NOT EXISTS để che xung đột schema. Nếu bảng/function/trigger/policy trùng tên, transaction dừng và rollback; cần review migration riêng. Dùng migration history để quản lý phiên bản, không chạy lại tùy ý hoặc reset database.

Kịch bản local: `supabase/tests/database/profiles_rls.test.sql` (pgTAP, 17 assertion), tạo fixture trong transaction rồi rollback; kiểm tra trigger, owner read/write, cross-user deny, anon deny, quyền cột, giới hạn tên, RPC và TRUNCATE/DELETE. **Chưa chạy**; không tìm thấy Supabase CLI hoặc psql trong PATH, chưa thiết lập database kiểm thử local. Không dùng kịch bản fixture này trên production.

## Các bước bạn cần xác nhận trên Supabase Dashboard

1. Chọn/tạo project **development**. Ở Connect/API settings, lấy Project URL và publishable key (hoặc legacy anon key); không lấy secret/service_role key.
2. Kiểm tra Table Editor/Database xem `public.profiles` hoặc các object migration đã tồn tại chưa. Nếu có, dừng để đối chiếu schema trước; không xóa/ghi đè bảng đang có.
3. Review file migration. Chỉ áp dụng khi bạn phê duyệt: dùng một quy trình migration có history (khuyến nghị) hoặc chạy script đã review trong SQL Editor của project development. Không chạy cả hai cách mà chưa đồng bộ history. Phiên này chưa thực hiện thao tác nào trên Dashboard/database.
4. Sau khi áp dụng, xác nhận profiles có RLS, các policy và column grants đúng. SQL Editor với role postgres có thể bypass RLS: việc đọc được bảng ở đó không chứng minh policy cho user đã đúng. Cần kiểm tra hai user JWT riêng khi Phần B sẵn sàng.
5. Chuẩn bị Authentication → URL Configuration: dev Site URL dự kiến `http://localhost:7357/`. Ở Phần B mới chốt và thêm redirect URL tương ứng với callback flow thực tế. Chưa cần đổi email confirmation, SMTP hoặc bật provider OAuth trong Phần A.
6. Xác nhận project development, loại public key và tình trạng áp dụng migration trước khi tiếp tục Phần B. Chỉ cần xác nhận trạng thái, không cần gửi secret hoặc password.

## Kiểm thử

Unit/widget tests mới dùng fixtures/initializer giả **chỉ trong test**, không gọi Supabase thật:

- Thiếu/sai URL/key, secret/service_role bị chặn trước khi gọi initializer.
- Legacy anon, publishable và local URL được phân loại đúng; không lộ input trong thông báo lỗi.
- SDK init thất bại không trả client và không lộ raw error.
- Kết quả init thành công được đưa qua provider; không coi đây là integration test.
- Trạng thái backend thay đổi không tạo lại router.
- Banner trạng thái lỗi hiển thị và bốn tab công khai vẫn hoạt động.
- Giữ bộ test Foundation về điều hướng, Back, scroll và responsive 150%.

Kết quả cuối:

| Lệnh | Kết quả |
|---|---|
| `flutter pub get` | Thành công; Supabase giữ đúng 2.18.3, không nâng hàng loạt dependency. |
| `dart format` (các file Dart thay đổi) | Thành công. |
| `flutter analyze` | No issues found, lần cuối 3,5 giây. |
| `flutter test` | **23 pass, 1 Web-only skip**, toàn bộ test runner thường thành công. Test router bị lỗi thiết lập override ở lượt đầu đã được sửa và chạy lại pass. |
| `flutter build web` | Thành công, 92,1 giây; Wasm dry run cũng thành công. Build dùng cấu hình thiếu để xác minh app không cần key giả. |
| SQL/pgTAP và Supabase integration | Chưa chạy, không có kết quả integration/RLS thật để khẳng định. |

Không chạy lại browser headless trong Phần A; hạn chế tải suite Edge ở báo cáo Web-first vẫn chưa được giải quyết. Không có integration test Supabase/Auth/RLS thật trong Phần A; login/register/logout/recovery/Profile và browser callback sẽ triển khai sau xác nhận của bạn.

## File thay đổi

Tạo: `lib/core/config/supabase_config.dart`, `lib/core/services/supabase_bootstrap.dart`, `lib/shared/widgets/backend_status_banner.dart`, migration SQL, pgTAP test, hai file Dart test và báo cáo này.

Sửa: `main.dart`, `app.dart`, comment trong `app_constants.dart`, mô tả mock trong Home, pin supabase_flutter trong `pubspec.yaml`, tài liệu README/Web-first. Không sửa router hoặc service phần cứng trong Phần A; không xóa file, commit/push, đọc `.env` hoặc chạy SQL.

Tham khảo chính thức: [Flutter Supabase.initialize](https://supabase.com/docs/reference/dart/initializing), [RLS](https://supabase.com/docs/guides/database/postgres/row-level-security), [quyền theo cột](https://supabase.com/docs/guides/database/postgres/column-level-security). API được đối chiếu với mã package 2.18.3 đang cài, không suy từ API phiên bản mới nhất.
