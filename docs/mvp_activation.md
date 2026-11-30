# Kích hoạt Supabase Development và nghiệm thu

Trạng thái: **chờ kết nối/metadata mới và phê duyệt**, chưa áp dụng SQL, chưa tạo bucket/Admin hoặc nhập bài. Không dùng A/Alignment v4. Tài liệu này bổ sung `mvp_development.md`, không thay lịch sử kết quả kiểm thử.

## Kết nối để đọc

Ưu tiên tích hợp Supabase trong ChatGPT: kết nối đúng tổ chức/project Development, dùng quyền chỉ đọc nếu có. Project trong cấu hình cục bộ là `tegpwgotenoqisbwigqv`; người vận hành phải đối chiếu trên Dashboard. Cả ba ứng dụng đang trỏ cùng URL, nhưng điều đó không tự chứng minh môi trường là Development.

Nếu chưa kết nối được, mở đúng project trên Dashboard → SQL Editor → New query. Chạy **riêng từng file**, chọn toàn bộ nội dung, không chỉ dòng cuối:

1. `supabase/review/stage3_schema.readonly.sql`.
2. `supabase/review/stage3_storage_buckets.readonly.sql`.
3. `supabase/review/mvp_remaining_schema.readonly.sql`.
4. `supabase/review/stage2_profile_reminders.readonly.sql` nếu cần xác nhận lại quyền Profile/Reminders.

Đây là truy vấn chỉ đọc, kết thúc ROLLBACK; gửi các ô JSON kết quả, không gửi dữ liệu người dùng/key/token/password. Ba kết quả đầu dùng xác định core/MVP đã áp dụng một phần hay chưa. Nếu có đối tượng mới, **không chạy lại** migration một lần; đối chiếu metadata trước. Chưa có truy vấn trực tiếp mới thì các snapshot trước đây chỉ là bằng chứng lịch sử.

## Bộ SQL tối thiểu cần duyệt

| Thứ tự | File/thao tác | Loại và tác động |
|---|---|---|
| 1 | `stage3_core.proposed.sql` | Thay đổi: tạo user_access/media_assets; ba cột lessons; quyền đọc draft; trigger access riêng; tạo User/active cho tài khoản cũ. Không cấp Admin. **Bài cũ thành draft**, không mất nội dung |
| 2 | Dashboard → Storage → New bucket | Thay đổi ngoài transaction SQL: `lesson-images`, Standard, **Public tắt**, 5,242,880 bytes, MIME image/jpeg,image/png,image/webp, versioning disabled, không lifecycle |
| 3 | `stage3_storage_policy.proposed.sql` | Thay đổi: policy SELECT ảnh private theo metadata/RLS. Chỉ chạy sau core và bucket; nếu đã có policy khác thì dừng đối chiếu, không xóa policy |
| 4 | `mvp_completion.proposed.sql` | Thay đổi: exercise lesson_id/is_published, progress.current_step, exercise_attempts, index một phiên đang mở, quyền chấm điểm và RPC danh sách tài khoản. Câu hỏi cũ chưa tự xuất bản |
| 5 | `practice_guided.proposed.sql` | Thay đổi: JSONB nullable practice_config, cần base MVP trước |
| 6 | `stage2_profile_reminders_access.proposed.sql` | Thay đổi ACL tối thiểu, sau khi đối chiếu Stage 2: client chỉ sửa tên/avatar/cài đặt; không ghi level hoặc timestamps. Không thêm profiles.updated_at, không thay signup/lịch nhắc |
| 7 | `mvp_first_admin.proposed.sql` | Thay đổi đúng một role cho UUID được người vận hành chọn. Có guard closed; từ chối nếu đã có Admin hoặc thiếu profile/reminders |
| 8 | `stage3_verify.readonly.sql` + ba truy vấn metadata ở trên | **Chỉ đọc** để xác nhận sau triển khai; không thay thế kiểm thử JWT thật |

Không cần chạy bất kỳ `profiles_alignment.*`/audit v4 nào để kích hoạt MVP. `profiles_schema_audit.readonly.sql` là lịch sử kiểm toán, không phải migration. Không áp dụng A hoặc toàn bộ thư mục theo thứ tự tên file. Các SQL `.readonly.sql` khác là công cụ đọc, không phải phần thay đổi schema.

Các proposal hiện giữ `review_approved=false` (nếu có), placeholder và final `ROLLBACK`. Sau khi người vận hành **phê duyệt đúng file**, sao chép file đó vào query riêng, điền ref thực tế, bật gate trong bản query, đổi **duy nhất ROLLBACK cuối** thành COMMIT. Giữ guard identity/version/compatibility. Stage 2 không có boolean approval, vẫn cần phê duyệt trước khi đổi final ROLLBACK. Chạy toàn bộ file trên kết nối mới, không có outer transaction; lỗi thì ROLLBACK rồi dừng, không chạy tiếp các đoạn sau. Không dùng rollback-only như bản dry-run trên database thật trước approval: DDL vẫn lấy khóa và gọi event trigger dù cuối cùng rollback.

Core/Storage đã được cập nhật theo [review Stage 3](stage3_database_review.md): identity là tham số đích, giới hạn PostgreSQL 17, không còn cố định version/cluster Development trong payload. Chạy `stage3_development.identity.readonly.sql` và `stage3_preflight.readonly.sql` trước Core; điền `target_environment`, `confirmed_project_ref`, `expected_database`, `expected_operator` (Core), `expected_server_version_num`, `expected_system_identifier` trong bản query sau approval. Các proposal MVP/guided/Admin/Stage 2 vẫn có guard Development riêng; không dùng nguyên xi cho Production. Ref trong SQL là xác nhận thủ công, không phải SQL tự chứng thực project. Mỗi file là một transaction riêng; file sau lỗi không rollback được file đã COMMIT, và SQL rollback không xóa bucket được tạo qua Dashboard. Giữ nguyên dữ liệu đã có, không dùng reverse DROP để xử lý lỗi.

## Admin đầu tiên

Đăng ký/đăng nhập trước bằng Auth hiện có; Dashboard → Authentication → Users → chọn đúng tài khoản Development → sao chép UUID. Không xác định Admin qua email nhập từ frontend. Sau core, review file `mvp_first_admin.proposed.sql`, điền UUID vào `first_admin_uuid`, ref vào `confirmed_dev_project_ref`; chỉ bật gate/COMMIT khi đã phê duyệt. File yêu cầu tài khoản đang user/active và không có Admin khác, không tạo user mới hoặc tự sửa profile/reminders. UUID không phải password; không gửi JWT/password vào chat.

## Bật backend sau xác nhận đã áp dụng

Chỉ sửa `.env` backend **sau khi** nhận xác nhận cụ thể các file đã COMMIT, bucket đã tạo và Admin UUID đã cấp. Giữ secret chỉ ở backend, không sao chép sang Flutter/React:

```dotenv
ACCESS_SOURCE=user_access
STAGE3_READ_ENABLED=true
STAGE3_SCHEMA_APPROVED=true
STAGE3_WRITE_ENABLED=true
MVP_SCHEMA_APPROVED=true
```

Đây là cờ cho phép nghiệm thu có kiểm soát sau triển khai, không phải chứng nhận tests đã đạt. `VITE_MOCK_AUTH=false`, không chạy `dev:mock`. CORS phải khớp origin thực tế. Khởi động lại cả ba tiến trình bằng lệnh trong `mvp_development.md`. Không commit .env.

`node tool/probe_development.mjs` chỉ GET Auth settings/OpenAPI bằng public key và kiểm tra local URL/flags, không đăng nhập/call RPC/ghi dữ liệu, không in secret. Auth 200 không chứng minh DB/JWT đúng; OpenAPI 401 cũng không chứng minh bảng thiếu. Kết quả đọc API hiện tại: Auth settings 200, OpenAPI anon 401; cần kết nối Supabase/SQL Editor để đọc catalog thay vì thay key/quyền tùy tiện.

## Nghiệm thu thật sau phê duyệt

Dùng Admin và ba tài khoản thử Development riêng A/B/blocked; người vận hành tự đăng nhập trong ứng dụng, không chia sẻ credentials trong chat. Chưa có tài khoản/token thì ghi NOT RUN, không thay bằng mock. Các thao tác tạo nội dung/test và khóa tài khoản chỉ chạy sau khi được phép; không seed hàng loạt và không xóa dữ liệu sau test.

| Luồng | Điều kiện đạt cần ghi bằng chứng |
|---|---|
| Admin/Auth | JWT thật, role từ user_access; User gọi Admin 403, JWT sai/hết hạn 401, blocked 403 ở API nghiệp vụ |
| Draft/ảnh | Admin tạo một bài có tiền tố nghiệm thu và upload PNG hợp lệ; User A/B không đọc được draft qua REST, Data API hoặc ảnh Storage. Sai MIME/quá 5 MiB bị từ chối |
| Publish/học | Admin tạo câu hỏi và xuất bản; Flutter A xem đúng nội dung/ảnh, học từng bước rồi hoàn thành; reload vẫn giữ tiến độ |
| Chấm điểm | Trước submit không có correct_answer/explanation. Submit sai/đúng trả kết quả và giải thích; retry request_id không nhân attempt; reload thống kê khớp |
| Cách ly | B không thấy progress/attempt/favorite/practice của A qua API và Data API trực tiếp. Direct client INSERT/UPDATE score/duration/role/level thất bại; không dùng service key để chứng minh RLS |
| Reminders/practice | Lưu/read lại cài đặt; phiên luyện kết thúc lưu giờ server; logout/đổi user không lẫn dữ liệu/lịch local |
| Ảnh đang dùng | Thử remove ảnh gắn bài bị từ chối 409, nội dung ảnh vẫn tải được; không thử thao tác phá hủy trên dữ liệu cũ |
| Signup | Tài khoản mới có access user/active, profile và reminder mặc định; không thay trigger signup cũ |

Sau luồng thật mới chạy lại Backend/Admin check, Flutter analyze/test/build và sửa các lỗi thực tế. Ghi rõ từng case PASS/FAIL/NOT RUN cùng thời điểm, user vai trò và ID nội dung thử (không ghi token). Flutter UI/microphone/notification thiết bị thật cần bằng chứng riêng, không suy ra từ HTTP tests.
