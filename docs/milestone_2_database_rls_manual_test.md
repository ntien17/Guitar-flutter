# Kiểm thử RLS bằng hai JWT Development

Chuẩn bị để **bạn chạy thủ công sau khi migration đã được review và áp dụng**. Agent chưa chạy các lệnh này với backend thật. Dùng Node có built-in fetch (Node 20+), hai tài khoản Development chuyên kiểm thử; không dùng service_role/secret key. Không đưa token/password vào file, ảnh chụp, source control hoặc chat.

## Chuẩn bị

1. Chạy SQL hậu kiểm `supabase/review/profiles_alignment.verify.readonly.sql`. Mọi check phải true. Xuất/lưu audit trước và sau ở nơi riêng; đối chiếu PK/FK, policies, defaults, body_md5 và auth/event trigger bindings. Không dùng postgres SQL Editor để thay thế test JWT.
2. Tạo hai tài khoản test A/B qua luồng signup thật trên Development, xác nhận email nếu dự án yêu cầu rồi đăng nhập từng tài khoản. Không tạo fixture bằng INSERT auth.users hoặc xóa hồ sơ user thật. Signup cần tạo cả profile và reminders (enabled, 20:00, ngày 1–5); level basic. Dùng hai trình duyệt/profile riêng để lấy hai access JWT khác nhau qua công cụ Development ở máy bạn, không lấy refresh token. Nếu token hết hạn, lấy access token mới.
3. Kiểm tra project URL/reference là Development. Script yêu cầu hostname `<project-ref>.supabase.co` và marker xác nhận; custom domain chưa được hỗ trợ. Marker chỉ là xác nhận của người chạy, không tự chứng minh đây không phải production.
4. Chạy terminal PowerShell mới, đứng ở thư mục dự án. Không dán literal JWT vào câu lệnh (tránh lưu history). Nhập token qua Read-Host -AsSecureString như dưới. JWT sống tạm trong environment của process, không được script in ra hoặc lưu file; luôn đóng terminal sau khi xong.

## Chạy mặc định chỉ đọc

```powershell
$guitarRlsEnvNames = @(
  'SUPABASE_DEV_URL', 'SUPABASE_DEV_PROJECT_REF', 'SUPABASE_DEV_PUBLIC_KEY',
  'GUITAR_RLS_JWT_A', 'GUITAR_RLS_JWT_B', 'GUITAR_RLS_DEV_CONFIRMED',
  'GUITAR_RLS_WRITE_TESTS', 'GUITAR_RLS_EXPECT_SIGNUP_DEFAULTS'
)
try {
  $env:SUPABASE_DEV_URL = Read-Host 'Development URL (https://...supabase.co)'
  $env:SUPABASE_DEV_PROJECT_REF = Read-Host 'Confirm Development project ref'
  $env:SUPABASE_DEV_PUBLIC_KEY = Read-Host 'Publishable key or legacy anon key'
  foreach ($guitarRlsTokenName in @('GUITAR_RLS_JWT_A', 'GUITAR_RLS_JWT_B')) {
    $guitarRlsSecureToken = Read-Host "$guitarRlsTokenName access JWT" -AsSecureString
    $guitarRlsCredential = [System.Management.Automation.PSCredential]::new('jwt', $guitarRlsSecureToken)
    [Environment]::SetEnvironmentVariable(
      $guitarRlsTokenName, $guitarRlsCredential.GetNetworkCredential().Password, 'Process')
    $guitarRlsCredential = $null
    $guitarRlsSecureToken = $null
  }
  $env:GUITAR_RLS_DEV_CONFIRMED = 'yes'
  $env:GUITAR_RLS_WRITE_TESTS = ''
  # Only for newly signed-up test accounts with untouched reminder settings:
  $env:GUITAR_RLS_EXPECT_SIGNUP_DEFAULTS = 'yes'
  node supabase/tests/manual/profiles_two_user_rls.mjs
} finally {
  foreach ($guitarRlsEnvName in $guitarRlsEnvNames) {
    [Environment]::SetEnvironmentVariable($guitarRlsEnvName, $null, 'Process')
  }
}
```

Nếu dùng hai tài khoản test cũ đã đổi lịch/level, bỏ marker EXPECT_SIGNUP_DEFAULTS (đặt chuỗi rỗng) và xác minh signup mới riêng. Chế độ mặc định chỉ có GET: xác thực hai JWT qua Auth user endpoint, yêu cầu role authenticated và hai id khác nhau, đọc danh sách chỉ thấy hàng chính mình, đọc id đối phương trả mảng rỗng, anon bị từ chối. Nếu own row không tồn tại hoặc token sai/hết hạn, setup fail; không âm thầm tính là test cross-user pass.

## Chạy các phép ghi sau khi đọc pass

Chỉ với **hai tài khoản test chuyên dụng**, dùng lại block trên nhưng thay dòng WRITE_TESTS bằng:

```powershell
$env:GUITAR_RLS_WRITE_TESTS = 'approved-test-accounts-only'
```

Runner kiểm tra cả A→B và B→A:

| Thao tác | Kết quả cần có |
|---|---|
| UPDATE own full_name/avatar_url bằng giá trị đang có | 200, đúng một hàng; id/level/created_at giữ nguyên, updated_at có giá trị từ server |
| UPDATE own is_enabled/reminder_time/days_of_week bằng giá trị đang có | 200, đúng một hàng; user_id giữ nguyên, updated_at có giá trị từ server |
| UPDATE cài đặt/tên của người kia | 200 + mảng rỗng, không có hàng bị cập nhật |
| UPDATE profiles.id/level/created_at/updated_at | 403 + 42501 |
| INSERT profiles kèm level/created_at/updated_at | 403 + 42501, không được bỏ qua vì hàng đã tồn tại |
| INSERT profiles/reminders cho id đối phương | 403 + 42501; unique/FK error không được tính là pass |
| UPDATE reminders.user_id/updated_at hoặc INSERT reminders.updated_at | 403 + 42501 |
| DELETE vào UUID không tồn tại trên cả hai bảng | 403 + 42501; chỉ thử quyền, không nhắm hàng có thật |
| Anon đọc profiles/reminders | 401/403 + 42501 |

Runner không gửi TRUNCATE, không gọi RPC trigger, không DELETE hàng người dùng. Các PATCH hợp lệ gửi lại giá trị hiện có. Phép cross-user PATCH cũng dùng snapshot giá trị từ JWT chủ sở hữu. **Timestamp vẫn có thể tăng**, và nếu boundary quyền đang sai, phép thử bảo vệ level/timestamp có thể ghi vào tài khoản test; REST không có rollback chung. Vì vậy không dùng tài khoản có dữ liệu cần giữ. Nếu có FAIL, dừng quy trình áp dụng rộng hơn và điều tra tại máy; không chia sẻ JWT/raw response chứa dữ liệu cá nhân. Script chỉ in nhãn PASS/FAIL, không in response body.

## Phần cần kiểm tra riêng

- Signup trigger: xác minh cả hai hàng mặc định vừa được tạo trước mọi PATCH. Runner chỉ kiểm tra các hàng có thể đọc và defaults khi bật marker, không quan sát trực tiếp thời điểm trigger chạy.
- Missing profile: unit test Flutter đã bao phủ INSERT chỉ id và race 23505. Hai user signup thật thường đã có profile; không xóa hàng để ép nhánh thiếu. Muốn integration nhánh này, dùng user fixture thiếu hồ sơ đã được chuẩn bị độc lập trong môi trường disposable. Nếu chưa có fixture, ghi **chưa kiểm thử integration**; không giả lập pass.
- Missing reminders: quyền INSERT allowlist được xác minh bằng metadata, signup tạo mặc định bằng SECURITY DEFINER. Test tạo lại hàng thiếu cần fixture riêng, không xóa cài đặt của user hiện có để tạo tình huống.
- Không dùng thao tác DELETE profile để thử FK CASCADE trên Development có dữ liệu. Đối chiếu metadata FK; thử cascade hành vi chỉ trong database disposable có fixture đã được duyệt.
- SQL hậu kiểm quyền EXECUTE, function search_path, PK/FK và policies phải pass; runner JWT không thay thế kiểm tra các đường RPC/view khác. Kiểm tra Flutter login/profile retry và signup email thực sau đó.

Ghi kết quả mỗi lượt: thời điểm, project Development (không key), read-only/write mode, PASS/FAIL từng nhãn, các nhánh chưa chạy. Chỉ khi JWT hai người dùng thật đã chạy đạt mới ghi nhận owner/cross-user RLS đã được kiểm thử trong phạm vi các endpoint đó; không suy rộng thành chứng nhận mọi đường truy cập đều an toàn.
