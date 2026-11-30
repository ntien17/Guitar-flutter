# Database Alignment v4 — Preflight chỉ đọc

Trạng thái: **đã chuẩn bị, chưa chạy trên Supabase**. Không áp dụng migration, không sửa Flutter, không commit/push. Hai file SQL được lưu UTF-8; literal mặc định đã sửa đúng thành `Người chơi Guitar`, thay cho chuỗi `Ng??i ch?i Guitar` trong bản trước.

## Những điều đã được xác nhận

Các giá trị sau là **kết quả Development do bạn cung cấp**, không phải kết quả agent tự truy vấn:

| Điều kiện | Giá trị đã cung cấp | Cách dùng trong mã |
|---|---|---|
| Database / current_user | postgres / postgres | Preflight so sánh với server đang kết nối |
| PostgreSQL | 17.11 / 170011 | Migration và preflight yêu cầu đúng phiên bản đã audit; upgrade cần review lại |
| system_identifier | 7692130048193495360 | So sánh dạng text để giữ nguyên bigint, không mất độ chính xác |
| profiles.full_name DEFAULT | `'Người chơi Guitar'::text` | So sánh đúng literal UTF-8 |
| Owner policies profiles | SELECT/INSERT/UPDATE: auth.uid() = id | Kiểm tra lại roles, permissive, USING/WITH CHECK và số policy |
| Owner policy reminders | ALL: auth.uid() = user_id | Kiểm tra lại cùng các thuộc tính policy |

PK/FK CASCADE, các cột/default reminders và hai function đã được bạn gửi ở lượt audit trước. Preflight vẫn kiểm tra lại catalog hiện tại để phát hiện drift, không coi xác nhận cũ là bảo đảm trạng thái hiện nay.

## File đã chuẩn bị

- [profiles_alignment.preflight.readonly.sql](../supabase/review/profiles_alignment.preflight.readonly.sql): kiểm tra độc lập trước migration, chạy trong READ ONLY, trả một result set PASS/FAIL theo nhóm và kết thúc bằng ROLLBACK. Không tạo function/bảng tạm, không đọc hàng user, không gọi RPC hay function nghiệp vụ.
- [profiles_alignment.proposed.sql](../supabase/review/profiles_alignment.proposed.sql): sửa literal UTF-8, điền system identifier đã được cung cấp, ràng buộc phiên bản 170011 và dẫn tới preflight mới. `review_approved=false`, project ref/source hashes chưa điền, RPC/view allowlists vẫn `{}`. Không thay DDL/grants/triggers dự kiến hoặc triển khai chúng trong lượt này.

Preflight kiểm tra identity, encoding/version, operator và roles, PK/FK, owner/type/cột, defaults, RLS/policies, signup/base triggers, collision của các object v4, function type/owner/language/search_path/source MD5, outgoing/transitive role memberships, public CREATE, quyền INSERT của signup owner, REVOKE RESTRICT grant chains, RPC/view/event-trigger fingerprints và các điều kiện review thủ công.

Khối DO đầu file chỉ quan sát `pg_control_system()`. Nó kiểm tra quyền trước khi SELECT và bắt lỗi probe thành kết quả FAIL; ghi JSON quan sát vào GUC **LOCAL** `guitar_learning.preflight_identity_observed`. Biến này không phải cờ duyệt và bị ROLLBACK xóa/khôi phục. Không có CREATE FUNCTION hoặc sửa catalog. SQL CASE đơn thuần không đủ để tránh mọi kiểm tra EXECUTE ở giai đoạn khởi tạo executor; trường hợp này đã được kiểm thử bằng role không có quyền trong fixture.

## Điều chưa đạt / chưa thể kết luận

- Chưa có hai **source MD5 được duyệt độc lập** cho handle_new_user và rls_auto_enable. Preflight xuất `observed` để bạn đối chiếu thân hàm đã đọc; nó không tự sao chép observed thành expected. Nhóm `function_fingerprints` sẽ FAIL cho đến khi bạn review và điền expected vào cả hai file.
- Chưa có project ref được xác nhận trong cấu hình. Database name hoặc system identifier của một bản sao vật lý không tự chứng minh đây là Development; vẫn phải kiểm tra Dashboard.
- Danh sách API exposed schemas hiện bắt đầu bằng `public`, chưa được xác nhận đầy đủ. Các cờ xác nhận schema, indirect paths và execution window trong preflight vẫn false.
- RPC/view maps vẫn rỗng. Nếu tìm thấy route khác, báo cáo nêu identity, owner/config/ACL, observed fingerprint và matching=false; cần đọc định nghĩa/dependencies/dynamic SQL trước khi quyết định allowlist. Không auto-approve theo hash.
- Event-trigger functions đang bật cũng cần review. rls_auto_enable dùng source MD5 riêng đã duyệt. Các event functions khác có checkpoint `reviewed_event_functions` chỉ trong preflight; map này không sửa hoặc tự cho phép gì trong migration. Nếu cùng function là client-callable route, vẫn phải xét fingerprint RPC của v4 riêng.
- Chưa chạy preflight trên PostgreSQL 17.11 thật. Chưa kiểm tra Auth/signup, timestamp triggers hoặc RLS qua hai JWT thật; chưa khẳng định RLS an toàn.
- Preflight chỉ quan sát trạng thái tại thời điểm chạy, không giữ chỗ lock DDL cho lần áp dụng sau. Giao dịch migration vẫn cần kết nối mới, không có outer transaction, khoảng thời gian Development yên tĩnh và thực thi nguyên file sau khi được duyệt.

## Chạy trên Supabase SQL Editor

1. Chọn đúng project **Development** trên Dashboard, đối chiếu project ref. Mở **SQL Editor → New query**, chọn role **postgres**. Không chạy file `profiles_alignment.proposed.sql`.
2. Mở file **profiles_alignment.preflight.readonly.sql** trong IDE với encoding **UTF-8**, sao chép toàn bộ sang query mới. Lượt đầu có thể giữ nguyên các placeholder/hash/maps để thu thập trạng thái chưa duyệt. Không cần bật review_approved để chạy preflight.
3. Chạy **toàn bộ preflight**, gồm BEGIN READ ONLY, khối probe, SELECT và ROLLBACK. Không bọc nó trong transaction đang mở. Nếu gặp lỗi SQL/permission/timeout, kết quả đó chưa phải PASS: ROLLBACK trước khi kiểm tra lại; không bỏ READ ONLY để né lỗi.
4. Đọc các cột `group_name`, `status`, `reason`, `details`. Mở JSON `details` để xem từng check, scope, expected/observed, hash và route chưa được duyệt. Không có JWT/password hoặc hàng user trong kết quả; không cần gửi key hay token để review.
5. Có thể gửi/xuất **toàn bộ result set** metadata để review tiếp. Không chỉ lấy một ô PASS hoặc một nhóm. Từng FAIL sẽ được xử lý theo scope dưới đây, không tự chạy migration tiếp theo.

| Scope / nhóm | Cách hiểu |
|---|---|
| `precondition` | Điều kiện kỹ thuật bắt buộc; nếu FAIL phải đối chiếu/review trước khi áp dụng |
| `current_security` trong `grants` | Quyền hiện tại nằm ngoài allowlist đích, là vấn đề migration dự kiến thu hồi. FAIL này có thể là finding dự kiến, không tự làm điều kiện cấu trúc thất bại |
| `grants.revoke_restrict_feasibility` | Nếu FAIL có grantor/grant chain khác; cần phương án cụ thể, không tự thêm CASCADE |
| `approval` / `manual_review` | Xác nhận con người còn thiếu; preflight không tự thay các cờ này |
| `integration` | Chưa chạy JWT/runtime thật; FAIL có lý do NOT RUN là chủ đích, không phải chứng minh RLS sai |
| `00_summary` | PASS/FAIL của **technical preconditions**; luôn có `migration_authorized_by_preflight=false` và `actual_supabase_jwt_rls_tested=false` |

Trong lượt đầu, `function_fingerprints` và `manual_review` FAIL là dự kiến do placeholder/cờ chưa duyệt; event_triggers có thể FAIL vì hash chưa được duyệt. `grants` có thể FAIL vì quyền rộng cũ. Không tự bật cờ hoặc tự allowlist để làm bảng kết quả xanh. Sau khi đọc nguồn và chốt review, bạn mới chủ động đồng bộ expected hashes/maps cần thiết giữa preflight và migration, rồi chạy lại preflight. Việc áp dụng migration vẫn là bước xác nhận riêng của bạn.

## Kiểm tra cục bộ đã hoàn tất

- UTF-8 strict decode và kiểm tra đúng code points của tên mặc định trong cả hai SQL.
- SQL/PLpgSQL parser kiểm tra cú pháp migration và preflight.
- **33 kiểm tra đạt** trên PostgreSQL 18.6 / PGlite 0.5.16 với fixture giả, gồm missing table/role/column, sai cluster/version, owner policies/defaults, source hashes chưa duyệt, RPC/view chưa allowlist, role membership, downstream grant chain, quyền pg_control_system bị từ chối và preflight READ ONLY thật.
- Khi thử nhánh technical PASS, harness chỉ thay identity/hash của fixture trong chuỗi SQL ở bộ nhớ riêng; file nguồn, allowlists và approval của dự án không bị sửa. Kết quả này không được coi là test Supabase/PostgreSQL 17.11.
- Đã sửa hai vấn đề ngữ nghĩa phát hiện bằng fixture: ACL rỗng cần được chuẩn hóa trước aclexplode; function probe cần được trì hoãn trong nhánh PLpgSQL có quyền. Toàn bộ kiểm tra được chạy lại đạt sau sửa.
- Không chạy file migration, kể cả trên fixture. Không chạy lại Flutter analyze/test/build vì không sửa Flutter.

Tham khảo: [PostgreSQL read-only transactions](https://www.postgresql.org/docs/17/sql-set-transaction.html), [catalog/privilege information functions](https://www.postgresql.org/docs/17/functions-info.html). Không dùng kết quả parser hoặc metadata PASS để suy ra đã kiểm thử RLS bằng JWT thật.
