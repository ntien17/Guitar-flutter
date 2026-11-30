# Stage 3 Core — review Development → Production

Cập nhật 13/11/2026. Đây là review SQL/tài liệu, **chưa áp dụng lên Supabase**. Không tạo bucket/Admin, không đổi flags, Flutter/Backend/Admin code, không chạy A/v4 hoặc commit/push. Các kết quả backend/UI trước đây nằm trong `mvp_development.md`, không chứng minh database đã triển khai.

Cập nhật kiểm thử 14/11/2026: sau khi được cho phép mở gate chỉ trong RAM, **toàn bộ Core 39 lệnh đã chạy đạt trên PostgreSQL 17.5 cô lập**, đủ postcondition và final ROLLBACK; tổng cộng 25 kiểm tra đạt, gồm 375 ô ACL và rollback khi chèn lỗi. Xem [báo cáo PostgreSQL 17](../supabase/review/testing/stage3_core.pg17.local.review.md) và [kết quả JSON](../supabase/review/testing/stage3_core.pg17.local.result.json). Đây là engine WASM, operator postgres vẫn superuser; không tương đương hoàn toàn Supabase 17.11. Source/pending không đổi, vẫn false/ROLLBACK; chưa có phê duyệt triển khai Supabase.

Người vận hành xác nhận Preflight bản trước **11/11 PASS**, postgres database/operator, PostgreSQL 17.11/170011, system_identifier 7692130048193495360, UTF8/origin. Đây là kết quả được cung cấp, không phải agent tự chạy lại trên Supabase. Project ref vẫn phải xác nhận thủ công. Bản preflight hiện đã sửa cách kiểm tra quyền tối thiểu; cần dùng bản hiện tại trước lần review áp dụng, không coi PASS cũ là approval.

## Kết luận và các sửa đổi

| Mục | Kết luận review |
|---|---|
| `user_access.status` | Core cấp **UPDATE(status)** cho service_role bên cạnh SELECT ba cột. Không có table UPDATE, INSERT/DELETE/TRUNCATE, UPDATE(role/user_id) hoặc client write. Postcondition so ma trận đầy đủ cả quyền thừa/thiếu, inherited/PUBLIC và grant option |
| Backend khóa/mở khóa | Đã đọc code: JWT được xác minh; AccessService đọc chính row bằng user-context trên mỗi request; `forAdmin` đòi Admin active; controller từ chối self/Admin target, UPDATE chỉ status và `.eq(role,user)`. Gate ghi hiện vẫn yêu cầu MVP schema. Không thay code hoặc bật config. Service key không mang danh tính Admin nên SQL grant không tự xác minh người thao tác; không được gọi thao tác này bằng key từ frontend |
| Published/draft | Mọi bài cũ mặc định draft, giữ 11 cột/dữ liệu cũ. authenticated active đọc published; Admin active đọc mọi trạng thái. anon không đọc Lessons. Không tự xuất bản. Một SELECT policy thay thế policy đọc true cũ, không thêm policy permissive thứ hai |
| Media private | RLS metadata: Admin active hoặc ảnh được ít nhất một bài published tham chiếu. Storage policy chỉ SELECT đúng bucket/path có metadata được đọc qua RLS; không cấp client upload/delete. Ảnh dùng chung cho draft và published được xem là đã công bố qua bài published |
| PK/FK | Giữ PK Lessons/progress FK ON DELETE CASCADE; service_role không DELETE Lessons, HTTP xóa là archive. FK cover → media dùng RESTRICT; xóa creator chỉ SET NULL; access → auth.users CASCADE. FK mới cover có tên rõ `stage3_lessons_cover_media_fkey` |
| Signup | Giữ nguyên source/binding `on_auth_user_created → handle_new_user`. Thêm AFTER INSERT ROW riêng, chỉ tạo user/active từ NEW.id, không đọc metadata, không phụ thuộc profile/reminders. Helper SECURITY DEFINER owner postgres, path pg_catalog, không EXECUTE cho client/service role, kiểm tra đúng bảng/sự kiện/binding |
| Transaction | Gate false và cuối ROLLBACK giữ nguyên. Transaction READ COMMITTED; khóa Lessons tường minh, FK user_access lấy khóa auth.users SHARE ROW EXCLUSIVE ngầm rồi giữ đến cuối transaction. **Bỏ LOCK Auth tường minh**, không đòi Auth MAINTAIN/UPDATE/DELETE/TRUNCATE. Snapshot trước CREATE và recheck sau khóa FK; giới hạn lock/statement/idle timeout. Lỗi abort toàn transaction |
| Bảo toàn metadata | Chụp/so sánh source signup, binding trigger cũ, cột/default/nullability cũ của Lessons/Profile/Reminders và PK/FK liên quan Lessons trước/sau. Assertion phát hiện thay default đã được thử ở fixture. Đây không phải checksum mọi row trong database |
| Môi trường | Core và Storage không chứa cluster/ref/version Development cố định. Có tham số môi trường/identity đích, vẫn fail-closed. File identity Development tách riêng, không dùng trên Production |

Quyền hẹp UPDATE(status) được lặp idempotent trong `mvp_completion.proposed.sql` để tương thích bản Core cũ. Không chuyển nó thành UPDATE toàn bảng. Nếu Core đã được COMMIT phiên bản cũ, **không chạy lại CREATE Core**: lấy metadata và review một delta status riêng, hoặc dùng đúng compatibility grant của MVP đã được phê duyệt; không giả định toàn bộ MVP là cần thiết chỉ để thêm một grant.

## Quyền tối thiểu để thực thi

Candidate yêu cầu operator/owner `postgres` theo hợp đồng Supabase đã xác nhận, không yêu cầu SUPERUSER và không phát lệnh GRANT cho operator/platform roles.

| Đối tượng | Quyền thực sự cần | Lý do |
|---|---|---|
| public | USAGE, CREATE | Resolve đối tượng và tạo bảng/function mới |
| auth | USAGE | Resolve auth.users và FK/trigger |
| plpgsql | USAGE | DO blocks và helper trigger |
| public.lessons | Ownership; với LOCK tường minh, có **một trong** MAINTAIN/UPDATE/DELETE/TRUNCATE mức bảng | ALTER TABLE/POLICY/ACL/index; `has_table_privilege` với chuỗi nhiều quyền mang nghĩa ANY, không phải ALL. Không cấp thêm các quyền này |
| auth.users | TRIGGER và SELECT(id), REFERENCES(id) | Cài trigger; backfill chỉ đọc id; hai FK tham chiếu id. Quyền theo cột đủ, không cần SELECT toàn bảng, INSERT/UPDATE/DELETE/TRUNCATE/MAINTAIN hoặc ownership Auth |
| pg_control_system() | EXECUTE | Probe identity; nếu thiếu, dừng để thống nhất phương án xác nhận, không tự cấp quyền |
| Helper mới | EXECUTE của owner khi CREATE TRIGGER | Function do operator tạo, không cấp EXECUTE cho client/service role. Runtime signup được thử riêng trong fixture |

CREATE TABLE user_access (FK tới auth.users) được đặt sau snapshot và trước recheck schema/signup; FK lấy khóa ShareRowExclusive mà không đòi quyền DML Auth. Backfill chạy sau khi cài trigger, dưới READ COMMITTED: signup đã commit trước khi lấy khóa được đưa vào backfill; signup sau COMMIT đi qua trigger. Không thử đồng thời thực tế trên Supabase nên vẫn cần cửa sổ yên tĩnh và test signup thật.

Fixture dùng role không superuser chỉ có SELECT(id)/REFERENCES(id)/TRIGGER trên Auth: tạo FK/trigger và backfill đạt, không có table SELECT hoặc Auth write/admin privileges; LOCK Auth tường minh bị từ chối. Thu hồi REFERENCES(id) làm CREATE FK thất bại, thu hồi SELECT(id) làm backfill-read thất bại. Đây là lý do thay yêu cầu quyền cũ, không phải yêu cầu cấp thêm quyền từ kết quả preflight PASS.

## Ma trận quyền sau Core

Tất cả ô cho phép dưới đây **không có grant option**. Những quyền không liệt kê bị từ chối, kể cả REFERENCES/TRIGGER/MAINTAIN/TRUNCATE. Không cấp table SELECT trừ khi nêu rõ; read theo cột không tự mở cột mới trong tương lai.

| Role | lessons | user_access | media_assets |
|---|---|---|---|
| anon | Không có quyền | Không có quyền | Không có quyền |
| authenticated (kể cả Admin JWT) | SELECT 14 cột; row visibility theo RLS | SELECT user_id/role/status, chỉ row của mình | SELECT 7 cột metadata, không created_by; row visibility theo RLS |
| service_role (backend) | SELECT 14 cột; INSERT/UPDATE 9 cột nội dung cho phép | SELECT user_id/role/status; UPDATE(status) | SELECT 7 cột metadata; INSERT 7 cột gồm created_by, không created_at; DELETE mức bảng |

- Chín cột Lessons được ghi: title, topic, level, duration_minutes, order_index, content_markdown, description, status, cover_media_id. Không ghi id/timestamp/thumbnail_url/video_url/is_locked_by_default từ backend Core hiện tại.
- Bảy cột Media được đọc: id, bucket_id, object_path, file_name, mime_type, size_bytes, created_at, đúng `mediaColumns` đang dùng. **Đã bỏ SELECT toàn bảng của service_role**; created_by chỉ ghi khi INSERT, không được đọc. Fixture xác nhận INSERT có created_by + RETURNING bảy cột vẫn thành công.
- Bảy cột Media được INSERT: id, bucket_id, object_path, file_name, mime_type, size_bytes, created_by. Không UPDATE metadata; FK RESTRICT vẫn chặn xóa ảnh đang dùng.
- Backend block/unblock lọc user_id + role=user và RETURNING user_id/role/status: SELECT cả ba + UPDATE(status) là đủ. Fixture đã thử block rồi unblock giữ nguyên id/role. Quy tắc Admin active/self/Admin target vẫn do middleware/controller thực thi; service key không chứa danh tính người thao tác.

Core inline assertion và hai truy vấn postflight dùng cùng ma trận **375 ô** (schema/cột, table privileges và column privileges), mỗi ô quyền kiểm tra thêm grant option. `has_table_privilege`/`has_column_privilege` xét cả PUBLIC và quyền hiện được kế thừa. Sai một ô sẽ RAISE EXCEPTION có role/object/column/privilege/expected/actual/grant_option, abort transaction. Quyền SELECT toàn bảng cũng bị xem là thừa dù tất cả cột hiện tại đang được đọc.

Ngoài ma trận: kiểm tra lại role attributes, mọi outgoing membership của anon/authenticated (kể cả NOINHERIT nhưng SET được), runtime USAGE/auth.uid EXECUTE và service EXECUTE gen_random_uuid()/now() cần cho default INSERT. Không tự sửa memberships, không GRANT thêm để làm assertion qua. NOINHERIT/SET paths không được suy ra chỉ từ kết quả has_* privilege.

## File và thứ tự

| File | Mục đích |
|---|---|
| `supabase/review/stage3_development.identity.readonly.sql` | Chỉ đọc, so identity với snapshot Development; không cấp quyền/phê duyệt |
| `supabase/review/stage3_preflight.readonly.sql` | Chỉ đọc các điều kiện Core trước migration, PASS/FAIL kèm lý do; có source signup và PK/FK để review |
| `supabase/review/stage3_schema.readonly.sql` | Inventory schema mục tiêu và dependent app views, không chạy audit v4 |
| `supabase/review/stage3_core.proposed.sql` | Candidate một lần, có approval gate đóng và ROLLBACK |
| `supabase/review/stage3_storage_buckets.readonly.sql` | Đọc cấu hình bucket, không tạo Storage |
| `supabase/review/stage3_storage_policy.proposed.sql` | Candidate policy sau Core + bucket private, gate đóng/ROLLBACK |
| `supabase/review/stage3_verify.readonly.sql` | Inventory trước/sau và các post-contract checks có PASS/FAIL. Trước Core, FAIL vì thiếu đối tượng là bình thường; không dùng postflight để bỏ qua preflight |
| `supabase/review/stage3_acl_contract.readonly.sql` | Chỉ đọc, so đúng 375 ô quyền kỳ vọng/thực tế, grant options và runtime/membership; liệt kê mọi ô sai, không gọi RPC hoặc đọc dữ liệu người dùng |
| `supabase/review/mvp_completion.proposed.sql` | Phụ thuộc riêng cho Exercises/Progress/RPC Users; chỉ bổ sung comment tương thích status, không mở gate |

Development:

1. Chọn đúng project Dashboard. Chạy riêng identity, preflight và inventory schema ở trên. Lưu kết quả trước thay đổi. Quyền SQL Editor phải đủ; lỗi permission/catalog là blocker, không phải lý do bỏ probe.
2. Đối chiếu project ref với URL cấu hình. Snapshot Development từng được xác nhận: ref `tegpwgotenoqisbwigqv`, database/operator postgres, system_identifier `7692130048193495360`, PostgreSQL 17.11/170011, UTF8/origin. Đây là snapshot lịch sử; **nếu version/cluster đổi, ghi identity mới sau review**, không tự sao chép hoặc bỏ guard. Preflight chỉ kiểm tra điều kiện kỹ thuật, không phê duyệt DDL.
3. Review tác động bài cũ thành draft và backfill access user/active. Chuẩn bị cửa sổ yên tĩnh: tạm ngưng signup/ghi ứng dụng và administrative DDL; estimate số users/lessons, backup phù hợp trước khi áp dụng. Index/backfill không CONCURRENTLY nên có thể vượt timeout ở database lớn; đo ở staging, không tăng timeout vô hạn ở Production.
4. Sau **phê duyệt rõ ràng**, trong bản query Core riêng điền `target_environment`, `confirmed_project_ref`, `expected_database`, `expected_operator`, `expected_server_version_num`, `expected_system_identifier`. Operator owner hiện yêu cầu postgres; version family yêu cầu 17. Không sửa cấu trúc phần payload khi chỉ thay target. Chỉ người vận hành được bật gate và quyết định đổi ROLLBACK cuối thành COMMIT trong bản thực thi. Không đổi file review đang đóng.
5. Chạy toàn bộ file trong connection mới, không outer transaction. Timeout/error thì ROLLBACK rồi dừng; không chạy riêng các đoạn sau để lách assertion. Rollback-only không phải dry-run vô hại: DDL vẫn khóa và có thể kích hoạt event trigger trong quá trình chạy, nên cũng cần phê duyệt.
6. Chạy postflight Core và `stage3_acl_contract.readonly.sql`, lưu kết quả; quyền table SELECT=false không có nghĩa thiếu SELECT nếu grant theo cột hợp lệ, đọc kết luận từ ma trận. Tạo bucket **manually khi được phép**: lesson-images, Standard/private, 5,242,880 bytes, chỉ JPEG/PNG/WebP, versioning disabled, không lifecycle. Global limit phải cho phép kích thước này.
7. Chạy bucket metadata. Review Storage policy với identity đích tương tự Core; chỉ áp dụng sau approval riêng. Nếu có bất kỳ policy objects nào ngoài snapshot rỗng, dừng review overlap; không tự DROP/allowlist policy. Production có policy khác không đồng nghĩa không an toàn, nhưng candidate hiện chưa được phép đoán phạm vi policy đó.
8. Sau xác nhận đã áp dụng mới cấp Admin đầu tiên thủ công bằng UUID, áp dụng các phần MVP/guided đã được duyệt nếu cần, bật flags backend trong cửa sổ nghiệm thu và chạy JWT thật. Danh sách Users/khóa tài khoản trên giao diện còn phụ thuộc `mvp_admin_users` và MVP write gate; Core không tự tạo RPC đó. Không bật mock hoặc tự seed giáo trình.

## Tách Development và Production

Core/Storage dùng cùng payload và bộ tham số target, không tự nhận diện dev/prod từ tên database postgres. `confirmed_project_ref`/`target_environment` là xác nhận Dashboard của người vận hành; SQL thực sự so operator/database/version/cluster/UTF8/origin với expected input. Bản copy Production phải có ref/cluster/version Production được thu độc lập, người review khác và bản payload đã kiểm thử trên staging. Không copy identity Development sang Production hoặc điền expected bằng observed tự động.

Truy vấn thu identity cho target bất kỳ, chỉ đọc, chạy riêng sau khi chọn đúng Dashboard project:

```sql
BEGIN READ ONLY;
SELECT current_database(), current_user, current_setting('server_version_num') AS version_num,
       current_setting('server_encoding') AS server_encoding,
       current_setting('client_encoding') AS client_encoding,
       current_setting('session_replication_role') AS replication_role,
       system_identifier::text
FROM pg_catalog.pg_control_system();
ROLLBACK;
```

Candidate hiện giới hạn **PostgreSQL 17**; exact version vẫn phải khớp input đã review. Không cố định mọi Production vào 17.11. Khi nâng major cần nghiệm thu lại runtime: fixture PostgreSQL 18.6 trả `23001` cho FK RESTRICT; backend Media hiện chỉ ánh xạ `23503` thành MEDIA_IN_USE/409. PostgreSQL 17 dùng lỗi foreign_key_violation cho nhánh này. Không đổi RESTRICT thành CASCADE/NO ACTION chỉ để che lỗi ứng dụng. Nâng lên 18 cần một lượt sửa backend + test riêng, ngoài phạm vi SQL/tài liệu này.

Không coi các file `mvp_completion`, `practice_guided`, `mvp_first_admin` và SQL Stage 2 hiện tại là migration Production tự động: chúng vẫn có identity/gate Development riêng. Không áp dụng chúng nguyên xi lên Production. Stage 3 Core là bước chuẩn hóa đầu tiên; không có Production release đã được phê duyệt trong lượt này.

## Phục hồi khi triển khai lỗi

**Trước COMMIT:** lỗi bất kỳ/lock timeout/postcondition thất bại → ROLLBACK cùng connection (hoặc đóng connection), xác nhận các đối tượng/ACL về baseline qua inventory. Không COMMIT transaction lỗi, không chạy các đoạn còn lại hoặc tự tăng quyền để bỏ qua lỗi. Trong local fixture đã thử exception → transaction abort → rollback DDL. Whole-file contract đòi connection mới; SQL không bảo đảm phát hiện mọi outer transaction do client mở sẵn.

**Sau COMMIT, trước mở traffic:** giữ ingress/backend ở maintenance, tắt đường ghi, giữ policy private/draft hiện có. So metadata trước/sau và xác định file nào đã COMMIT. File Storage/MVP lỗi không rollback Core đã COMMIT. Ưu tiên forward fix nhỏ đã review; không rerun Core, DROP bảng mới, phục hồi public-read true hoặc rộng hóa service_role. Không có reverse SQL tự động phá dữ liệu trong bộ này.

**Sau đã có traffic:** dừng ghi, giữ lại user_access/media/lesson mới và các bài đang draft; lưu lỗi, version/hash bản thực thi và backup. Chọn forward fix hoặc restore sang **project phục hồi riêng** từ backup đã kiểm chứng, xác minh cutover và kế hoạch hợp nhất các ghi phát sinh. Chỉ restore Production tại chỗ sau kế hoạch và approval riêng, vì có thể mất các ghi mới. Database backup/rollback không tự phục hồi bytes Storage; snapshot/backup object và metadata cần đồng bộ theo quy trình Storage. Không xóa bucket/objects để rollback schema.

**Signup lỗi:** tạm ngưng signup, so original function/bindings và helper mới với source review, sửa forward có kiểm chứng rồi thử tài khoản Development. Không xóa profile/reminders hoặc nuốt exception để bỏ row access. Emergency disable/drop helper trigger cũng là DDL cần review/approval riêng; nếu phải làm sẽ cần kế hoạch provisioning các signup xảy ra trong khoảng gián đoạn.

## Nghiệm thu JWT thật bắt buộc

Dùng Admin active, User A, User B và User blocked của Development. Người vận hành tự đăng nhập ứng dụng hoặc runner local; không dán token/password/service key vào báo cáo. Các thao tác tạo nội dung/block/role chỉ chạy sau approval. `SET ROLE` + claim giả trong fixture **không** chứng minh Supabase JWT được xác minh.

| Kiểm thử | Kết quả phải đạt |
|---|---|
| Auth/role | JWT thiếu/sai/hết hạn 401. A/B gọi Admin 403. Blocked bị chặn API nghiệp vụ 403; vẫn đọc được row access của chính mình để backend xác định trạng thái |
| Status | Admin khóa/mở khóa đúng UUID User bằng backend API; request tiếp theo của User phản ánh trạng thái. Không đổi role. Self/Admin target bị từ chối. User/Admin JWT trực tiếp Data API UPDATE status/role/user_id thất bại |
| Server grant | Trong test server có kiểm soát: status update thành công, UPDATE role/user_id, INSERT/DELETE access thất bại. Không đưa secret vào DevTools/Flutter/React. Không dùng service key để kiểm thử RLS |
| Lessons | Admin tạo draft, A/B/anon không đọc draft bằng REST hoặc Data API. Publish → A/B active đọc được, blocked không đọc. Admin JWT đọc mọi trạng thái nhưng không ghi bảng trực tiếp. Archive giữ progress và nội dung |
| Ảnh | Bucket private; upload chỉ backend Admin. Draft/unlinked image không tải bởi A/B; ảnh bài published tải được. Đổi/đoán path không bypass. Ảnh đang được tham chiếu không bị xóa; lỗi API phải phù hợp version. URL public cũ không được biến private bởi migration |
| Signup | Signup thật và email confirmation; đủ profile/reminders/access, level basic, reminder true/20:00/ngày 1–5, access user/active. Original trigger source/binding không đổi |
| Tách tài khoản | A không thấy row access của B; logout/đổi tài khoản không lẫn context. Bị block không thể tiếp tục đọc Lessons/Media qua Data API với JWT cũ |

Lưu ý: blocking không thu hồi ngay bytes đã tải, signed URL còn hạn hoặc request đang xử lý sau khi authorization đã chạy. Backend cần private authenticated download, không public URL cho ảnh private. RLS Profile/Reminders/Favorites ngoài Core vẫn giữ policy cũ; blocked qua các đường trực tiếp đó không được tuyên bố đã chặn bởi Stage 3. JWT/data-isolation các module MVP phải được nghiệm thu theo migration riêng, không mở audit v4.

## Đã kiểm chứng và còn thiếu

- PostgreSQL 17 parser cục bộ kiểm tra SQL + PL/pgSQL; không kết nối Supabase, không execute file migration toàn bộ, không mở approval gate.
- PGlite 0.5.16 / PostgreSQL **18.6**, in-memory dữ liệu giả: **66 kiểm tra hợp đồng đạt** trên các đoạn DDL/ACL/RLS/trigger/assertion trích từ candidate. Bộ 31 kiểm tra trước được mở rộng bằng ma trận 375 ô, fault injection quyền thiếu/thừa/PUBLIC/inherited/NOINHERIT-SET/grant options, thiếu runtime EXECUTE, operator Auth tối thiểu, block/unblock RETURNING và Media INSERT với creator nhưng không SELECT creator. Standalone report và inline assertion đều phát hiện các fault đã thử. Đây là semantic fixture khác major, không thay PG17 Development hoặc JWT integration.
- Rollback đã thử: lỗi SQL → transaction abort → DDL biến mất; thay default cũ → preservation assertion thất bại → rollback khôi phục; mỗi fault ACL/role → assertion thất bại → rollback khôi phục toàn ma trận; thí nghiệm FK/trigger/operator role rollback không để lại đối tượng. Không kiểm thử rollback trên database Supabase thật hoặc diễn tập restore Production trong lượt này.
- Source PostgreSQL 17 và docs chính thức được đối chiếu cho REVOKE theo cột, thứ tự trigger và Storage RLS. Table REVOKE cũng thu hồi corresponding column grants; column-only REVOKE không trừ quyền cấp trên toàn bảng. Giữ explicit column REVOKE để hợp đồng dễ review, RESTRICT thay vì CASCADE.
- Chưa trực tiếp chạy lại preflight mới trên Supabase; kết quả 11/11 và identity ở đầu báo cáo do người vận hành xác nhận. Chưa có JWT thật, Auth signup thật, Storage upload/download thật hoặc Production backup/restore rehearsal. Không đánh dấu triển khai/Production-ready chỉ từ parser/fixture.
- Metadata snapshot trước đây: Lessons 11 cột và read-true policy; user_access/media_assets và bucket chưa có. Nếu trạng thái mới khác, dừng và review delta, không CREATE lại bảng đã tồn tại.

## File thay đổi trong lượt review quyền

1. `stage3_core.proposed.sql`: bỏ explicit Auth lock, yêu cầu SELECT(id)/REFERENCES(id)/TRIGGER, kiểm tra schema/language/lesson-lock; di chuyển CREATE user_access để dựa vào khóa FK; thu hẹp Media SELECT và thêm exact ACL/runtime postcondition.
2. `stage3_preflight.readonly.sql`: cập nhật điều kiện operator tối thiểu, không đòi Auth table SELECT hoặc Auth DML/MAINTAIN.
3. `stage3_verify.readonly.sql`: thêm ma trận quyền kỳ vọng/thực tế, grant options, runtime checks và danh sách mọi sai lệch.
4. `stage3_acl_contract.readonly.sql`: file mới, standalone ACL/runtime report dùng cùng ma trận với Core/postflight.
5. `docs/stage3_database_review.md`: báo cáo này, quyền tối thiểu, ma trận, kết quả/giới hạn kiểm thử và các điều kiện còn thiếu.

Không sửa Storage policy, các migration MVP/Stage 2/v4, source ứng dụng hay cấu hình thực thi trong lượt review này. Không chạy lại Flutter/Backend/Admin builds vì không đổi source ứng dụng. Kiểm tra cần cho thay đổi SQL là parser PostgreSQL 17 và fixture database, không thay bằng application mock tests.

Nguồn: [PostgreSQL 17 REVOKE](https://www.postgresql.org/docs/17/sql-revoke.html), [Privilege inquiry functions](https://www.postgresql.org/docs/17/functions-info.html), [CREATE TABLE/FK privileges](https://www.postgresql.org/docs/17/sql-createtable.html), [LOCK privileges](https://www.postgresql.org/docs/17/sql-lock.html), [Trigger behavior](https://www.postgresql.org/docs/17/trigger-definition.html), [Supabase Storage access control](https://supabase.com/docs/guides/storage/security/access-control), [PostgreSQL 17 FK implementation](https://github.com/postgres/postgres/blob/REL_17_STABLE/src/backend/utils/adt/ri_triggers.c).
