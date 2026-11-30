> C?p nh?t review b?o m?t cu?i ng?y 12/11/2026: xem [migration review v3](milestone_2_database_security_review.md) v? [ki?m th? hai JWT](milestone_2_database_rls_manual_test.md). B?n SQL m?i bao g?m c? reminders theo audit b? sung; c?c m? t? nh?p b?n d??i l? l?ch s?. Ch?a ?p d?ng SQL.

> Cập nhật 12/11/2026: xem [báo cáo đối chiếu schema](milestone_2_profile_schema_alignment.md). Development dùng full_name; không chạy lại migration CREATE TABLE Phần A. Chưa xác minh schema thực tế hoặc áp dụng SQL.

en/email kiểm thử và không có UI automation session cho Edge. |
| Android/iOS | XML cấu hình deep link đã thêm; chưa chạy thiết bị thật. |

Các lỗi test-container còn expiry timer ở lượt đầu đã sửa bằng ProviderScope sở hữu vòng đời controller, rồi toàn bộ suite chạy lại pass. Không thay lỗi bằng tắt kiểm tra timer.

Chưa có test Auth/email/RLS thật hoặc test thiết bị Android/iOS; không coi một probe HTTP hay SDK init là integration Auth pass.

## Việc cần hoàn tất với Development

1. Đối chiếu `profiles` trên Dashboard: cột id/full_name/avatar_url/level/created_at (updated_at là đề xuất bổ sung); FK tới auth.users; ba policy owner SELECT/INSERT/UPDATE; grant theo cột; signup/update triggers. Table đang tồn tại nên không dán lại nguyên migration CREATE TABLE khi chưa đối chiếu schema. Phiên này không tự sửa database để làm khớp.
2. Có thể xem grant/policy bằng truy vấn chỉ đọc trong SQL Editor:

```sql
select policyname, roles, cmd, qual, with_check
from pg_policies where schemaname = 'public' and tablename = 'profiles';
select grantee, privilege_type
from information_schema.table_privileges
where table_schema = 'public' and table_name = 'profiles';
select grantee, column_name, privilege_type
from information_schema.column_privileges
where table_schema = 'public' and table_name = 'profiles';
```

3. Chốt redirect allowlist và một email Development chuyên dùng nhận confirmation/recovery. Nhập password trực tiếp trên ứng dụng, không cần gửi password qua chat hoặc ghi vào test source.
4. Chạy signup, mở email cùng browser, kiểm tra query code bị xóa, login sai/đúng, favorites redirect, refresh phiên, browser Back/Forward, logout rồi Back tới protected route.
5. Gửi recovery, mở link cùng browser, đổi password, đăng nhập bằng password mới; thử link dùng lại/hết hạn và mở link khác browser. Kiểm tra không có redirect loop hoặc token còn trên URL.
6. Dùng hai tài khoản Development để kiểm tra RLS owner/cross-user theo kế hoạch Phần A. SQL Editor với role postgres có thể bypass RLS, không thay thế test bằng JWT user thật.

## File thay đổi

- Auth: điền services/auth_service.dart, screens/login_screen.dart, screens/register_screen.dart; thêm domain/auth_links.dart, domain/auth_guard.dart, presentation/auth_controller.dart, data/recovery_store.dart, browser cleanup conditional files, form dùng chung, forgot/reset/callback screens.
- Entry/routing: main.dart, core/router/app_router.dart, core/services/supabase_bootstrap.dart; account surface trong features/profile/screens/profile_screen.dart.
- Native links: android/app/src/main/AndroidManifest.xml, ios/Runner/Info.plist.
- Dependency: app_links 7.2.2, shared_preferences 2.5.6 từ transitive thành direct, giữ các phiên bản đang resolve; không nâng hàng loạt.
- Tests: auth_controller_test.dart, auth_widget_test.dart, support/fake_auth_service.dart; test/widget_test.dart dùng session fixture để kiểm tra Foundation với các route nay đã có guard. Các test sở hữu ProviderScope để hủy expiry timer đúng vòng đời widget.
- Tài liệu: README, báo cáo này và ghi chú báo cáo Phần A/Web-first. Không sửa tuner/metronome/notification services, không xóa nền tảng, không sửa migrations, không commit/push.

Nguồn tham khảo: [Supabase PKCE](https://supabase.com/docs/guides/auth/sessions/pkce-flow), [password Auth](https://supabase.com/docs/guides/auth/passwords), [resend email](https://supabase.com/docs/reference/dart/auth-resend). Chi tiết redirectType/exchange đối chiếu mã gotrue 2.27.3 và supabase_flutter 2.18.3 đang cài, không dùng API phiên bản mới thay cho SDK hiện tại.

