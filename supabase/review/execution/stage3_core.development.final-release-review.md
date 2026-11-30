# Stage 3 Core Development — Final Release Review

Ngày review: 14/11/2026.

**Status: `READY_FOR_EXPLICIT_APPROVAL`**

Đủ bằng chứng hiện có để xin phê duyệt riêng việc tạo bản release Development. Đây **không phải phê duyệt tạo file có gate mở/COMMIT, chạy migration, bật backend hoặc nghiệm thu MVP thật**. Chưa phát hiện blocker kỹ thuật mới trong artifact đã review. Nguồn và pending vẫn đóng; lượt này chỉ tạo báo cáo này.

## 1. Phạm vi và bằng chứng

Đã đọc Core source, Development pending, preflight, postflight, ACL contract và `docs/stage3_database_review.md`; đối chiếu thêm báo cáo preparation, runner, fixture và kết quả local PG17 hiện có.

| Bằng chứng | Kết luận |
|---|---|
| Development preflight 11/11 PASS | Do người vận hành xác nhận trong yêu cầu; file preflight hiện tại có đúng 11 nhóm. Không tự kết nối hoặc xác nhận lại catalog live trong lượt này |
| Source/pending preparation | Đã tính lại hash và so diff trực tiếp, không chỉ dựa vào báo cáo cũ |
| Local PG17 | JSON ghi `PASS_LOCAL_PG17_ONLY`, 25/25 checks PASS, 39 kết quả top-level, 375 ô ACL và postflight đạt, source/pending hash khớp hiện tại |
| Liên kết Core ↔ lần test | Tái tính được đúng hash bản RAM đã dùng từ source hiện tại và các identity local trong JSON: `f8d00b81ce675ea520080d079714f40138a84941e70e4e2751eb7c8f7b4d5290` |
| Kiểm tra mới trong lượt review | Parse SQL/PLpgSQL, AST transaction, diff byte, hash, ma trận ACL và đối chiếu runner/kết quả; **không chạy lại fixture hoặc thực thi SQL** |

Tài liệu/bằng chứng local: `../testing/stage3_core.pg17.local.result.json`, `../testing/stage3_core.pg17.local.review.md`, `../testing/stage3_core.pg17.localtest.mjs`.

## 2. Hash, identity, diff và trạng thái khóa

SHA-256 **tính lại từ raw bytes**, khớp chính xác yêu cầu và JSON local:

| Artifact | SHA-256 |
|---|---|
| `supabase/review/stage3_core.proposed.sql` | `8f4be87ca7e7ba0f518709e766ba359776f179f01e802a106622bcdfadcec2ea` |
| `supabase/review/execution/stage3_core.development.pending.sql` | `1c28a04020c5a08a0f4579a09f56fd7c8206d9e06254618d936e3e95f9fd5299` |

Chỉ bốn khai báo khác nhau; thay đúng bốn giá trị này vào raw bytes nguồn tái tạo **chính xác toàn bộ bytes pending**. Không có đổi encoding, newline, comment, payload hay thứ tự lệnh ngoài các literal này.

| Dòng | Tham số | Source | Pending |
|---|---|---|---|
| 23 | target_environment | placeholder | development |
| 24 | confirmed_project_ref | placeholder | tegpwgotenoqisbwigqv |
| 27 | expected_server_version_num | 0 | 170011 |
| 28 | expected_system_identifier | placeholder | 7692130048193495360 |

Database/operator ở dòng 25–26 đều là `postgres`, không cần đổi. Guard server/client encoding vẫn UTF8, replication role vẫn origin. Ref/environment là xác nhận thủ công của người vận hành, không phải nhãn môi trường được database tự chứng thực. Cluster/database/operator/version vẫn được SQL kiểm tra độc lập với literal ref.

Gate dòng **22** vẫn `review_approved boolean := false;`. AST có đúng **một BEGIN** tại dòng 14 và **một ROLLBACK cuối** tại dòng **412**; không có COMMIT top-level hoặc PL/pgSQL COMMIT. Source/pending đều parse đạt: **39 câu lệnh top-level, 6 đơn vị PL/pgSQL**, dùng pglast v7.22/grammar PostgreSQL 17.7. Đây là parser major 17, không phải thực thi trên server 17.11.

## 3. Rà soát điều kiện release

| Hạng mục | Kết luận và giới hạn |
|---|---|
| Identity/one-shot | Pending có đúng identity Development đã xác nhận. Guard dừng nếu target/version/encoding/origin lệch, bảng nền thiếu hoặc đối tượng Stage 3 đã tồn tại. Không tự repair/rerun |
| Operator | public USAGE/CREATE, auth USAGE, plpgsql USAGE; Auth TRIGGER + SELECT(id)/REFERENCES(id). Không đòi Auth table SELECT hoặc Auth DML/MAINTAIN. Ownership Lessons là postgres; LOCK Lessons tường minh cần một trong MAINTAIN/UPDATE/DELETE/TRUNCATE. Không tự GRANT platform privilege |
| Transaction | READ COMMITTED, một transaction nguyên file. Yêu cầu connection mới, không outer transaction hoặc chạy từng fragment; SQL không tự chứng minh được điều kiện client này |
| Timeout | lock_timeout 5s, statement_timeout 60s, idle_in_transaction_session_timeout 60s; là giới hạn tương ứng, không phải tổng SLA toàn migration. Không thay timeout để lách lỗi |
| Locking | Lessons ACCESS EXCLUSIVE; FK user_access lấy Auth SHARE ROW EXCLUSIVE ngầm, giữ đến transaction kết thúc. Backfill sau cài trigger dưới READ COMMITTED bao gồm signup đã commit trước khóa. Cần cửa sổ yên tĩnh; multi-connection timing chưa được fixture chứng minh |
| Schema/PK/FK | Chỉ tạo user_access/media_assets, thêm description/status/cover_media_id vào Lessons. Giữ bảng/cột cũ và FK progress CASCADE; FK cover RESTRICT, creator SET NULL, access owner CASCADE. Không có top-level DROP/TRUNCATE/DELETE/UPDATE dữ liệu cũ |
| Draft/backfill | Bài cũ mặc định draft, không tự publish; chỉ backfill bảng access mới với user/active, không cấp Admin. Người vận hành đã chấp nhận tác động này |
| RLS Lessons | authenticated active đọc published, Admin active đọc mọi trạng thái; blocked/anon không được đọc Lessons. Thay policy read-true cũ, không thêm permissive read bypass |
| RLS Access/Media | Access chỉ đọc row của mình, kể cả blocked để resolve trạng thái. Metadata ảnh: active Admin hoặc được bài published tham chiếu. Ảnh dùng chung với published được coi là đã công bố qua bài đó |
| ACL | Ma trận Core/postflight/standalone hiện tại đồng nhất. 375 ô kiểm tra expected/actual, quyền thừa/thiếu, grant options, PUBLIC/inherited; chặn outgoing membership client kể cả NOINHERIT+SET; runtime schema/auth.uid/default functions cũng được kiểm tra |
| Service role | SELECT các cột quy định, Lessons INSERT/UPDATE nội dung nhưng không DELETE; Access UPDATE(status) nhưng không role/user_id; Media SELECT bảy cột, creator chỉ INSERT, DELETE được FK bảo vệ. BYPASSRLS không thay thế ACL hoặc authorization Admin ở backend |
| Signup | Giữ nguyên handle_new_user/source/binding. Thêm helper AFTER INSERT ROW riêng, definer postgres, pg_catalog path, giá trị user/active cố định và kiểm tra binding; không EXECUTE cho client/service. Lỗi signup không bị nuốt |
| Postconditions | Kiểm tra exact ACL/runtime/helper, backfill đầy đủ, không tạo Admin/blocked; so nguồn signup, bindings, cột/default/nullability cũ và PK/FK liên quan Lessons trước/sau. Sai assertion abort transaction |
| Rollback | Local full run với ROLLBACK cuối và run bị chèn lỗi đều khôi phục baseline. Không có cơ chế tự đảo schema sau COMMIT; Storage ngoài transaction Core |

Preflight 11 nhóm được đối chiếu với Core: base tables, one-shot absence, 11 cột Lessons, owner/kind/RLS, PK/progress FK, policy cũ, không rewrite/trigger/inheritance Lessons, client roles, ACL compatibility, operator capabilities và signup binding. PASS preflight không thay postcondition hoặc phê duyệt; một số runtime capabilities được assertion sau DDL kiểm tra và sẽ rollback nếu thiếu.

## 4. Blocker thực sự và rủi ro còn lại

**Không phát hiện blocker kỹ thuật mới để chuyển sang bước xin approval tạo release artifact**, với giả định kết quả preflight do người vận hành xác nhận vẫn mô tả đúng Development. Không có hash lệch, diff ngoài identity, lỗi parse, gate mở, COMMIT lọt vào pending hoặc test local không khớp source.

Các rào cản hiện tại vẫn phải được giữ:

1. **Chưa có phê duyệt tạo bản release mở gate/COMMIT.** Chỉ thị hiện tại chỉ cho review. `READY_FOR_EXPLICIT_APPROVAL` không tháo rào cản này.
2. **Chưa có phê duyệt thực thi trên Supabase Development.** Phê duyệt tạo artifact trong tương lai không tự bao gồm quyền chạy file đó.
3. Trước thực thi phải xác nhận lại target/ref/version/state không drift, thời điểm chạy, connection mới/không outer transaction và phương án phục hồi được chấp nhận cho dữ liệu Development. Nếu không xác nhận được hoặc có drift, dừng và review lại; không đổi guard để chạy qua.

Giới hạn bằng chứng chưa được biến thành kết luận PASS live:

- Local engine là **PostgreSQL 17.5 WASM**, không phải native/hosted 17.11. Operator local postgres vẫn superuser do giới hạn PGlite. Preflight quyền operator thật là bằng chứng do người vận hành cung cấp, không được fixture thay thế.
- Không có bản raw JSON preflight live mới được agent thu trong lượt này; chấp nhận xác nhận 11/11 từ yêu cầu, không nói đã tự kiểm tra server.
- Supabase platform event triggers/services, tải/khóa đồng thời, signup/email confirmation và JWT Admin/A/B/blocked thật chưa được nghiệm thu. Các thử SET ROLE/claim trong fixture không phải JWT verification.
- Bucket private và Storage policy không thuộc Core; thiếu chúng không chặn tạo bản release **Core**, nhưng chặn nghiệm thu upload/private-image flow. Không cấp bucket/Admin hoặc bật API như hệ quả của review này.
- Snapshot/assertion không phải checksum toàn database. Thay đổi sau preflight, timeout, hoặc platform DDL side effects có thể làm migration abort; ưu tiên giữ đóng traffic và forward fix có review nếu đã COMMIT.

Các mục trên là điều kiện vận hành và giới hạn cần chấp nhận/kiểm tra ở đúng bước. Chúng không được giải quyết bằng mở rộng audit v4, cấp quyền dư hoặc tự chạy SQL.

## 5. Thay đổi chính xác cho bản release tương lai — chỉ mô tả

Chỉ **sau approval riêng cho việc tạo artifact**, sao chép pending đã pin hash sang một file release mới, ví dụ `stage3_core.development.release.sql` (file này **chưa được tạo**). Giữ nguyên source và pending.

Chỉ hai thay đổi được đề xuất trong bản release mới:

| Vị trí theo pending hiện tại | Hiện tại | Giá trị tương lai sau approval |
|---|---|---|
| Dòng 22, đúng một khai báo gate | review_approved boolean := false; | review_approved boolean := true; |
| Dòng 412, đúng transaction terminator cuối | ROLLBACK; | COMMIT; |

Không thay bốn identity đã xác nhận, guard, BEGIN/settings/locks, DDL, ACL, RLS, trigger, backfill hoặc assertions. Sau khi được phép tạo: tính hash mới, diff phải chỉ hai dòng trên; parse lại và kiểm tra đúng một BEGIN/một COMMIT cuối, không có ROLLBACK thực thi. Dừng nếu pending/source hash thay đổi. **Không tính hash cho hoặc tạo bản release đó trong lượt này.**

## 6. Các bước cần phê duyệt riêng

1. Người vận hành phê duyệt **tạo file release Core Development chưa chạy**, pin source/pending hash ở trên và chấp nhận đúng hai thay đổi được mô tả.
2. Review diff/hash của file release mới, xác nhận điều kiện target/connection/window/recovery, rồi phê duyệt **thực thi riêng trên Development** nếu muốn. Không gộp approval này với bước 1.
3. Sau thực thi được phép: postflight + ACL contract chỉ đọc; không kết luận thành công chỉ từ COMMIT không báo lỗi. Nếu thất bại trước COMMIT, ROLLBACK và giữ nguyên guard, không chạy fragment còn lại.
4. Cấp approval riêng cho bucket private/Storage policy, Admin đầu tiên bằng UUID và các migration MVP cần thiết; sau đó mới bật cấu hình theo quy trình và phê duyệt thao tác nghiệm thu JWT/ứng dụng thật. Không seed nội dung hoặc thay đổi ứng dụng trong review này.

Trong lượt này: **chỉ báo cáo này được tạo**; không sửa file SQL/tài liệu/bằng chứng hiện có, không tạo bản release, không kết nối Supabase, không chạy SQL/fixture, không deploy/commit/push.
