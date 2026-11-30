# API — giai đoạn 1–4.1

Người vận hành xác nhận Stage 3 Core đã áp dụng trên Development. Auth dùng nguồn quyền `user_access`; các cờ Lessons/Media và quyền Storage vẫn cần xác nhận riêng. Xem [Auth và phân quyền giai đoạn 4.1](auth-stage4.md) và [endpoint, payload, lỗi và kích hoạt Development](../../docs/stage3_application.md). Kiểm thử mock không thay thế nghiệm thu JWT/RLS thật.

Base URL cục bộ: `http://127.0.0.1:3000`. JSON response, `Cache-Control: no-store`, `X-Request-Id` do server tạo. Token nằm duy nhất trong header `Authorization: Bearer <Supabase access_token>`; không gửi refresh token hoặc service key.

API Lessons giai đoạn 4.2: xem [endpoint, chuyển trạng thái và feature gates](lessons-stage4.md). DTO và các endpoint cũ được giữ tương thích; bổ sung POST archive/restore.

Lesson Content giai đoạn 5.1 mở rộng cùng API bằng `content` tùy chọn; xem [contract, validation và migration đang chờ duyệt](../../docs/lesson_content_stage5_1.md). Không thêm API song song; bài Markdown cũ giữ nguyên DTO. User DTO không chứa đáp án quiz.

## GET /health

Không cần JWT. HTTP 200:

```json
{"data":{"status":"ok"}}
```

Chỉ là liveness; không xác nhận Supabase, schema hoặc RLS đang hoạt động.

## GET /api/auth/me (alias tương thích: /api/v1/auth/me)

Cần JWT Supabase hợp lệ từ project đã cấu hình và row user_access active do server quản lý. Không nhận query, params hoặc body có trường dữ liệu. HTTP 200:

```json
{
  "data": {
    "id": "11111111-1111-4111-8111-111111111111",
    "email": "learner@example.test",
    "role": "user",
    "roleSource": "trusted_server",
    "accountStatus": "active",
    "adminEnabled": false
  }
}
```

`email` có thể null. Đây là danh tính Auth đã xác minh, chưa phải dữ liệu bảng profiles. Client tiếp tục quản lý session bằng Supabase Auth SDK. Backend không đăng nhập bằng password hoặc refresh token ở giai đoạn này.

Admin active nhận role=admin và adminEnabled=true. Blocked (kể cả Admin) trả 403 ACCOUNT_BLOCKED. Access row thiếu/sai trả 403 ACCESS_NOT_READY; nguồn disabled/bảng hoặc quyền lỗi trả 503 ACCESS_SOURCE_UNAVAILABLE. Hai đường dẫn dùng cùng controller và DTO, không trả metadata, token hoặc key. Xem [middleware và React Admin](auth-stage4.md).

## Namespace /api/v1/admin

Đã gắn middleware JWT + Admin active cho toàn bộ namespace. Có Lessons, Dashboard, Media như báo cáo giai đoạn 3. JWT thiếu/sai trả 401. Source disabled trả 503 ACCESS_SOURCE_UNAVAILABLE ở mọi môi trường; User active trả 403 FORBIDDEN. Admin key không tự mở quyền Admin. Route chưa tồn tại vẫn trả 404 sau khi qua guard; gate nghiệp vụ chưa bật vẫn trả 503 sau authorization.

## Lỗi

```json
{
  "error": {"code":"UNAUTHENTICATED","message":"A Bearer access token is required."},
  "requestId":"server-generated-uuid"
}
```

| HTTP | Code | Ý nghĩa |
| --- | --- | --- |
| 400 | INVALID_JSON | JSON không hợp lệ |
| 401 | UNAUTHENTICATED, INVALID_TOKEN | Thiếu/sai/không xác minh được JWT do lỗi xác thực; có `WWW-Authenticate: Bearer` |
| 403 | ROLE_SOURCE_UNAVAILABLE | Chưa có nguồn role server đáng tin cậy |
| 403 | FORBIDDEN, ACCOUNT_BLOCKED | Role không đủ hoặc bị khóa, khi provider tin cậy được triển khai |
| 403 | ORIGIN_NOT_ALLOWED | Origin ngoài CORS allowlist |
| 404 | NOT_FOUND | Route chưa tồn tại |
| 413 | PAYLOAD_TOO_LARGE | JSON vượt 16 KB |
| 422 | VALIDATION_ERROR | Input không khớp schema; `error.fields` chỉ có path/code |
| 500 | INTERNAL_ERROR | Lỗi không dự kiến, không lộ stack/message nội bộ |
| 503 | AUTH_UPSTREAM_UNAVAILABLE | Supabase lỗi mạng, timeout, rate limit hoặc response không hợp lệ |

Thông báo lỗi upstream, metadata, token, key và stack không được trả trong API. HTTP 401 upstream không có error code được coi là token bị từ chối; cần kiểm tra public key/project nếu mọi token đều bị từ chối. Health không phát hiện cấu hình key sai trước khi request Auth được gửi.

CORS hỗ trợ các origin cụ thể từ env, header `Authorization`, `Content-Type`; không bật cookie credentials. OPTIONS hợp lệ trả 204, không yêu cầu JWT. API lỗi do origin không được phép không có CORS allow header, nên browser có thể hiển thị lỗi CORS thay vì đọc JSON.

## Profile và Reminders

Tất cả route sau cần Bearer JWT, lấy owner ID từ kết quả Auth đã xác minh, không nhận ID từ client. Không có route đọc/sửa người dùng khác. Không nhận query parameters. HTTP 200 cho thao tác thành công.

| Method | Path | Payload / kết quả |
| --- | --- | --- |
| GET | `/api/v1/me/profile` | `{data: profile}` hoặc `{data: null}` khi không có row hiển thị |
| POST | `/api/v1/me/profile/ensure` | Không có body hoặc `{}`; trả `{data: profile}` |
| PATCH | `/api/v1/me/profile` | Một hoặc cả hai field `full_name`, `avatar_url`; trả `{data: profile}` |
| GET | `/api/v1/me/reminders` | `{data: reminder, meta: {persisted: boolean}}` |
| PATCH | `/api/v1/me/reminders` | Một hoặc nhiều field `is_enabled`, `reminder_time`, `days_of_week`; trả dạng GET với persisted=true |

Profile DTO chỉ có `id`, `full_name`, `avatar_url`, `level`, `created_at`; không select `updated_at`. Tên được trim, 1–100 ký tự; avatar null để xóa, hoặc URL HTTPS không chứa username/password, tối đa 2048 ký tự. PATCH `{}` hay field lạ bị từ chối 422; `id`, `level`, timestamps và `display_name` không được nhận.

Ensure đọc trước, giữ nguyên hồ sơ signup trigger đã tạo; nếu thiếu chỉ INSERT `id`, tận dụng DEFAULT `full_name`/`level`/`created_at`. Khi trùng PK, đọc lại đúng owner; row vẫn không hiển thị trả 409 `PROFILE_NOT_VISIBLE`. Không upsert hoặc ghi đè giá trị trigger.

Reminder DTO có `user_id`, `is_enabled` (DB cũ có thể null), `reminder_time`, `days_of_week`, `updated_at`. Giờ đúng `HH:mm` 00:00–23:59; ngày là mảng số nguyên 1–7 (thứ Hai–Chủ nhật), không trùng. Cho phép mảng rỗng: không đặt lịch local. `is_enabled` PATCH phải boolean, không null/string. `user_id`, `updated_at` hoặc field lạ đều bị từ chối 422.

GET reminder thiếu row trả mặc định 20:00, `[1,2,3,4,5]`, enabled=true và persisted=false; **GET không ghi database**. PATCH update trước; nếu thiếu row thì INSERT owner ID và các field được gửi, dùng defaults cho field còn lại. Xung đột PK được retry UPDATE chỉ payload hiện tại, giữ field khác của row thắng race. Không tự tạo profile từ Reminder API: FK lỗi trả 409 `PROFILE_REQUIRED`; gọi profile ensure trước.

Lỗi dữ liệu bổ sung: 403 `DATA_ACCESS_DENIED` (SQLSTATE 42501), 404 `PROFILE_NOT_FOUND` (PATCH không có row hiển thị), 409 `DATA_CONFLICT`/`REMINDER_NOT_VISIBLE`, 422 `DATA_CONSTRAINT`, 503 `DATA_UNAVAILABLE`. Không trả lỗi SQL thô. RLS có thể lọc row thành kết quả rỗng thay vì trả lỗi quyền.

Timestamp không được backend/client ghi. `reminders.updated_at` được trả nguyên trạng; do schema đã xác nhận chưa có trigger UPDATE nên timestamp hiện **không tự đổi mỗi lần PATCH**. Stage 2 không thêm trigger/cột để làm khớp timestamp.
