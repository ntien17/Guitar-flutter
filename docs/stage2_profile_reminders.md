# Giai đoạn 2 — Profile, Reminders và Flutter REST API

Đã triển khai luồng Flutter → Express → Supabase bằng JWT của từng request. Không thay hệ thống Auth, theme, shell bốn tab, Tuner/Metronome; không tạo React Admin, không chạy SQL/Supabase mutation, không commit/push.

## Schema đã đối chiếu

Đối chiếu mã nguồn với metadata Development đã được cung cấp trong phiên trước, không phải truy vấn live mới. Có file metadata chỉ đọc nhỏ `supabase/review/stage2_profile_reminders.readonly.sql` để người vận hành chạy lại nếu cần kiểm tra drift; không mở rộng audit v4.

| Bảng | Hợp đồng được sử dụng |
| --- | --- |
| profiles | id PK/FK auth.users CASCADE; full_name NOT NULL DEFAULT 'Người chơi Guitar'; avatar_url nullable; level DEFAULT basic, hệ thống quản lý; created_at nullable DEFAULT now(); không có updated_at |
| reminders | user_id PK/FK profiles CASCADE; is_enabled nullable DEFAULT true; reminder_time text DEFAULT '20:00'; days_of_week int[] DEFAULT 1..5; updated_at nullable DEFAULT now() |
| Auth/signup | Trigger tạo cả hai row, ON CONFLICT DO NOTHING; giữ nguyên |
| RLS | profiles owner SELECT/INSERT/UPDATE auth.uid()=id; reminders owner ALL auth.uid()=user_id; giữ nguyên |
| Grants | Metadata cũ cho thấy anon/authenticated quá rộng, gồm UPDATE toàn bảng/TRUNCATE. Chưa thu hồi quyền trên Development |

Không cần migration schema để chạy các endpoint trên schema đã xác nhận. Không giả định `profiles.updated_at`. `reminders.updated_at` chưa có UPDATE trigger nên giữ giá trị cũ, không dùng làm dấu hiệu “vừa đồng bộ”. Một thay đổi timestamp tự động nếu cần phải được review riêng.

**Quyền API không thay thế quyền database:** người giữ public key và JWT vẫn có thể gọi Supabase Data API/GraphQL trực tiếp. API chặn id/level/timestamps trong payload nhưng broad grants hiện tại chưa được sửa. Đã tạo đề xuất ACL riêng `supabase/review/stage2_profile_reminders_access.proposed.sql`: thu hồi table và column grants PUBLIC/anon/authenticated, cấp lại SELECT các cột DTO, INSERT profiles chỉ id, UPDATE tên/avatar; reminders INSERT owner+ba field cài đặt, UPDATE chỉ ba field cài đặt. Không sửa defaults, PK/FK, trigger, policy, owner/service_role hoặc dữ liệu. File kết thúc ROLLBACK, không tự áp dụng; cần review quyền thực tế và xác nhận Development trước khi quyết định COMMIT. Cú pháp REVOKE theo cột đối chiếu [PostgreSQL 17](https://www.postgresql.org/docs/17/sql-revoke.html); chưa thực thi SQL để chứng minh tương thích runtime.

## Endpoint và hành vi

Xem hợp đồng đầy đủ ở [API docs](../backend/docs/api.md). Năm endpoint mới:

- GET `/api/v1/me/profile`: row của JWT owner hoặc data=null.
- POST `/api/v1/me/profile/ensure`: giữ row trigger, tạo chỉ id nếu thiếu; xử lý PK race bằng đọc lại, không dùng service_role.
- PATCH `/api/v1/me/profile`: chỉ full_name/avatar_url, tên trim 1–100, avatar HTTPS hoặc null.
- GET `/api/v1/me/reminders`: chỉ đọc; row thiếu trả virtual defaults và meta.persisted=false.
- PATCH `/api/v1/me/reminders`: chỉ boolean enabled, HH:mm và ngày nguyên 1–7 không trùng; row thiếu tạo từ defaults, race retry partial UPDATE. FK thiếu profile trả PROFILE_REQUIRED.

Không có phone scheduler ở backend. Không suy diễn role từ metadata; namespace Admin giữ fail-closed như giai đoạn 1. Lỗi SQL được ánh xạ thành lỗi API an toàn.

## Chạy Flutter với backend

Backend: tạo `backend/.env` từ `.env.example`, điền Supabase Development URL/public key, chạy `npm ci`, `npm run dev`. Không cần admin key cho giai đoạn 2. `.env` của backend không được Flutter đọc.

Flutter dùng `API_BASE_URL` là origin, không thêm `/api/v1`. Các dart-define Supabase hiện tại vẫn được giữ. Chỉ đưa publishable/anon key vào Flutter, tuyệt đối không đưa secret/service_role key.

```powershell
# Web debug; thay public placeholders bằng cấu hình Development hiện tại
flutter run -d edge --web-port 7357 --dart-define=API_BASE_URL=http://localhost:3000 --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLIC_KEY

# Android emulator debug (backend HOST=0.0.0.0 nếu cần)
flutter run -d YOUR_ANDROID_DEVICE --dart-define=API_BASE_URL=http://10.0.2.2:3000 --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLIC_KEY
```

Thiết bị thật dùng HTTPS API hoặc IP LAN của máy chạy Express trong debug; bind HOST phù hợp và cho phép kết nối qua firewall. Android debug cho phép cleartext; release yêu cầu HTTPS. iOS dùng HTTPS API; không mở ATS toàn cục để chạy HTTP. Web HTTPS phải gọi HTTPS API để tránh mixed content. CORS_ORIGINS backend phải chứa chính xác origin Flutter Web, mặc định http://localhost:7357; Android/iOS không dựa vào CORS để phân quyền. Thay dart-define cần khởi động/build lại ứng dụng.

ApiClient lấy access token hiện tại từ SDK trên mỗi request, không lưu token riêng, không retry ghi sau 401, không tự thay refresh/logout. Session thiếu/hết hạn bị báo lỗi an toàn; SDK/AuthController hiện tại tiếp tục quản lý refresh. Kết quả đang chạy bị bỏ khi session đổi; form/provider truyền expected user ID để không lưu dữ liệu form A bằng session B. Không đưa owner ID vào body/query REST. Chỉ gọi endpoint cùng origin, không follow redirect với Bearer.

Profile giữ layout Cá nhân, thêm tên/trình độ/avatar API, tải lại, empty/error/loading và form sửa tên/URL ảnh. Upload ảnh chưa thuộc giai đoạn này. Nhắc nhở dùng theme/router hiện tại, bật/tắt, giờ HH:mm, chọn ngày, lưu/tải lại/retry thông báo. Legacy is_enabled=NULL được hiển thị disabled.

## Thông báo local

NotificationService/native scheduler ở Flutter được giữ và bổ sung cancel; hủy chỉ IDs 1–7 của reminders. Coordinator tuần tự hóa thao tác native, vô hiệu response cũ theo account generation, hủy trước khi cài lịch tài khoản tiếp theo. Sau REST save thành công mới sync local; REST lỗi không sửa lịch. Lỗi local sau lưu được báo “đã lưu trên máy chủ” và có nút retry. GET virtual defaults chưa persist không tự đặt lịch; row signup enabled=true hiện hữu được đồng bộ khi đăng nhập/restore.

Logout chủ động chờ hủy lịch trước signOut; nếu hủy native thất bại, logout báo lỗi và không kết thúc session, có thể thử lại. Logout ngoài ứng dụng/expiry/đổi tài khoản được listener xử lý hủy theo state; SDK Auth semantics không bị thay đổi. Token refresh cùng account không tạo lịch lặp. Việc hủy do sự kiện ngoài là bất đồng bộ; khi ứng dụng không chạy, không thể nhận revocation từ server để xóa lịch ngay.

MVP quy ước giờ Việt Nam `Asia/Ho_Chi_Minh` (UTC+7), ghi rõ trên Settings; không tự đổi theo timezone khi đi nước ngoài. Không thêm cột timezone/package mới. Android dùng inexactAllowWhileIdle, không yêu cầu exact alarm, có notification permission và scheduled/boot receivers. iOS request permission khi lập lịch, đăng ký notification delegate. Web chỉ lưu cài đặt, không đặt lịch. Đối chiếu [plugin 17.2.4](https://pub.dev/packages/flutter_local_notifications/versions/17.2.4); cần thiết bị thật để kiểm chứng quyền, reboot và độ trễ.

## Danh sách file

Các file có sẵn nhưng rỗng được điền nội dung được ghi là “hoàn thiện”.

| Nhóm | File |
| --- | --- |
| Backend mới | src/lib/database-error.ts; src/modules/me/me.schemas.ts; src/modules/me/me.routes.ts; src/controllers/me.controller.ts; src/services/profile.service.ts; src/services/reminder.service.ts; tests/me.test.ts |
| Backend sửa | src/routes/index.ts; README.md; docs/api.md |
| Flutter mới | lib/core/network/api_client.dart; lib/features/reminders/services/reminder_service.dart; reminder_coordinator.dart; reminder_lifecycle.dart |
| Flutter hoàn thiện | lib/features/profile/services/profile_service.dart; screens/edit_profile_screen.dart; lib/features/reminders/models/reminder_config_model.dart; screens/reminder_settings_screen.dart |
| Flutter sửa | lib/features/profile/screens/profile_screen.dart; lib/features/auth/services/auth_service.dart; presentation/auth_controller.dart; domain/auth_links.dart; lib/core/router/app_router.dart; lib/app.dart; lib/core/platform/reminder_scheduler.dart; reminder_native.dart; lib/features/reminders/services/notification_service.dart |
| Native/dependency | android/app/src/main/AndroidManifest.xml; android/app/src/debug/AndroidManifest.xml; ios/Runner/AppDelegate.swift; pubspec.yaml (http từ dev sang runtime); pubspec.lock |
| Tests mới | test/api_services_test.dart; test/reminder_lifecycle_test.dart; test/profile_reminder_widget_test.dart |
| Tests cập nhật | test/profile_schema_alignment_test.dart (ensure từ DB sang API, giữ mapping tests); test/auth_widget_test.dart; test/widget_test.dart (scheduler giả lập, Reminders không còn placeholder) |
| SQL/docs | supabase/review/stage2_profile_reminders.readonly.sql; stage2_profile_reminders_access.proposed.sql; docs/stage2_profile_reminders.md; README.md |

## Kiểm thử và nghiệm thu

Backend `npm run check`: 23/23 tests, typecheck và build đã qua. Test dùng SDK Supabase thật với HTTP transport giả lập; chứng minh middleware, owner filters, validation, error mapping, defaults/races và cách ly context. Không chứng minh RLS Development.

Flutter `flutter analyze --no-pub`: No issues found. `flutter test --no-pub`: **75 pass, 1 Web-only skip**. `flutter build web --no-pub`: thành công, gồm Wasm dry run. Các tests API/UI/local lifecycle dùng MockClient/FakeScheduler, không đọc secret hoặc gửi request Supabase thật. Có coverage tên sửa rồi tải lại, reminders save/read, loading/error/empty, từ chối form sai, session change, hủy lịch/logout, stale response và dữ liệu lịch cũ không hợp lệ.

Chưa chạy: JWT/RLS Development thật, browser gọi backend thật, Android/iOS build và notification hardware/reboot. Web build không có dart-defines thật chỉ chứng minh biên dịch, không chứng minh cấu hình runtime đã kết nối.

Người vận hành cần kiểm tra bằng **hai tài khoản Development dùng riêng cho test**, không ghi key/JWT vào file hoặc log:

1. Signup A/B bằng Auth hiện tại; xác nhận trigger tạo profile và reminders đúng mặc định. POST ensure nhiều lần/song song không đổi tên/avatar đã có.
2. Gọi GET/PATCH bằng JWT A, rồi B; đối chiếu dữ liệu mỗi người. Gửi id/user_id B trong query/body phải 422; path chứa ID không có route. JWT hết hạn/sai project phải 401. Xác nhận sửa tên/giờ ở Flutter và tải lại vẫn giữ dữ liệu.
3. Dùng JWT A/B gọi Supabase trực tiếp để kiểm chứng RLS và grants trên các row test. Trước ACL đề xuất, owner vẫn có thể sửa cột nhạy cảm trực tiếp; đây là finding chưa xử lý, không tuyên bố RLS/grants an toàn. Sau khi được duyệt và áp dụng ACL, lặp lại test protected-column denial bằng JWT thật; không dùng SQL Editor postgres/service_role làm bằng chứng RLS.
4. Với tài khoản test thiếu row thật sự, GET profile=null, ensure dùng DB defaults; reminders GET persisted=false và PATCH tạo defaults không trùng. Không xóa row người dùng hiện có để tạo fixture; chuẩn bị fixture riêng được duyệt. Nếu profile thiếu, ensure trước khi lưu reminders.
5. Thử mất mạng/backend dừng/403 permissions, loading/retry; đảm bảo save thất bại không báo thành công hoặc sửa lịch local. Không vô hiệu RLS để “sửa” lỗi.
6. Android/iOS: cho/từ chối quyền, bật/tắt và ngày rỗng, 20:00 UTC+7, reboot/resume, logout rồi login B, session expiry và race save/logout. Kiểm tra không còn lịch A; native lỗi phải báo rõ để retry. Web lưu API được nhưng không hiện lịch local.

## Giai đoạn 3 đề xuất

Chốt nguồn role/status server tin cậy và cách bootstrap Admin trước; giữ fail-closed đến khi xong. Đối chiếu schema Lessons/Exercises thực tế, thêm API draft/publish có validation/phân quyền, rồi React Admin dùng Auth SDK + REST. Bổ sung Media bằng Storage với giới hạn MIME/kích thước, ownership và cleanup hợp lệ. Chỉ soạn migration tối thiểu nếu use case thiếu schema; không chạy A/v4. Nghiệm thu bằng Admin thật, User bị chặn Admin/draft và Flutter đọc bài đã xuất bản.
