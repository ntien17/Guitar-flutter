# Database Alignment v4 — Review ba blocker thực tế

Trạng thái: **chưa đủ bằng chứng để áp dụng migration**. Kết quả dưới đây dựa trên preflight Development do bạn gửi, cấu hình Dashboard bạn xác nhận và tài liệu/mã nguồn chính thức. Agent không chạy SQL trên Supabase, không thực thi DDL ở bất kỳ database kiểm thử nào trong lượt này, không sửa Flutter, không commit/push. Migration v4 và preflight hiện có được giữ nguyên; chỉ thêm SQL thu thập và báo cáo này.

## PASS/FAIL theo từng blocker

FAIL trong bảng nghĩa là **review chưa hoàn tất**, không tự chứng minh object độc hại.

| Blocker | Kết luận hiện tại | Bằng chứng đã có | Bằng chứng còn thiếu để chốt |
|---|---|---|---|
| `function_fingerprints.reviewed_sources` | **FAIL — chưa duyệt source** | Hai function tồn tại, owner postgres, SECURITY DEFINER, plpgsql; hash quan sát bên dưới. Placeholder expected chưa điền | Định nghĩa hiện tại đầy đủ, đối chiếu body/search_path/dependencies và xác nhận source đã đọc khớp MD5; không tự lấy observed làm approved |
| `event_triggers.reviewed_functions` | **FAIL — chưa duyệt đầy đủ thân hàm**; **PASS phân loại metadata của sáu platform candidates** | Sáu binding/owner/tags phù hợp nhóm Supabase; `ensure_rls` thuộc ứng dụng. Các function platform là SECURITY INVOKER, owner supabase_admin, search_path rỗng | Thân bảy event functions, extension/build provenance, dynamic SQL/side effects của các hook có thể chạy với DDL v4 |
| `views.reviewed_routes` | **FAIL — chưa xác minh định nghĩa/membership/dependency**; **PASS phát hiện selector quá rộng so với direct REST exposure** | Hai view thống kê trong extensions, owner postgres, PUBLIC SELECT; extensions không nằm trong Exposed schemas | Membership `pg_stat_statements`/version, định nghĩa + native functions, rule/trigger/write capability và không có đường app wrapper/GraphQL gây rò rỉ hoặc bypass |

Hai source hashes được **ghi nhận làm bằng chứng quan sát**, không chép vào expected/allowlist:

| Function | Observed `md5(prosrc)` |
|---|---|
| `public.handle_new_user()` | `f1a23724d4ad5e4c8596772299569ca5` |
| `public.rls_auto_enable()` | `c44fb229ea8a6b0afd04a0a33261c16c` |

Các nhóm metadata khác đã PASS theo kết quả bạn gửi: defaults, functions identity/language, identity, keys, readonly, RLS, roles, RPC trong phạm vi cũ, tables/schema, triggers và version/encoding. `grants.current_client_acl` là finding quyền rộng mà migration dự định thu hồi; `grants.revoke_restrict_feasibility` đã PASS. `manual_review` và `integration` chưa được hoàn tất. RPC PASS cũ chỉ có phạm vi `public` giả định, chưa chứng minh đầy đủ API thực tế.

## Kết quả kiểm tra API Settings

**PASS — bạn đã xác nhận trực tiếp trên Dashboard Development:**

- Exposed schemas: `graphql_public`, `public`.
- Extra search path: `public`, `extensions`.

Agent không có browser/connector Supabase đang kết nối để tự đọc UI; bằng chứng này là xác nhận của bạn, không phải UI inspection của agent. Danh sách `public` trong preflight cũ là cfg ban đầu, không phải cấu hình lấy từ Dashboard.

Extra search path hỗ trợ tra cứu tên object trong lời gọi; nó không tự tạo endpoint REST cho schema đó. Vì vậy PUBLIC SELECT trên extensions views không đồng nghĩa có endpoint REST trực tiếp. Các wrapper trong exposed schema vẫn có thể gọi object ngoài exposed schemas. [PostgREST configuration](https://docs.postgrest.org/en/v12/references/configuration.html#db-extra-search-path).

**Khoảng trống cần sửa sau review:** selector RPC của migration/preflight đang dùng `array['public']`. Cần review cả routine trong `graphql_public`, chữ ký/owner/ACL và đường gọi resolver; nếu có wrapper `graphql`, không tự cho phép chỉ vì tên quen thuộc. SQL thu thập mới đã gồm các routine client-visible của cả hai schema, cùng các overload `graphql.resolve` nếu có. Chưa sửa cfg trong migration hay preflight để giữ nguyên v4 theo yêu cầu. Không suy từ REST exposed schemas rằng GraphQL/nested calls đã an toàn.

## Phân loại bảy event triggers

| Event trigger | Owner hiện tại / loại | Event/tags | Phạm vi cần review |
|---|---|---|---|
| `issue_graphql_placeholder` | supabase_admin / platform candidate | sql_drop, DROP EXTENSION | Bootstrap/placeholder khi extension thay đổi |
| `issue_pg_cron_access` | supabase_admin / platform candidate | ddl_command_end, CREATE EXTENSION | Quyền extension |
| `issue_pg_graphql_access` | supabase_admin / platform candidate | ddl_command_end, CREATE EXTENSION | Quyền/wrapper GraphQL |
| `issue_pg_net_access` | supabase_admin / platform candidate | ddl_command_end, CREATE EXTENSION | Quyền extension/network helpers |
| `pgrst_ddl_watch` | supabase_admin / platform candidate | ddl_command_end, không giới hạn tags | **Có thể chạy khi v4 ALTER/CREATE object; cần đọc body thực tế** |
| `pgrst_drop_watch` | supabase_admin / platform candidate | sql_drop, không giới hạn tags | v4 không trực tiếp DROP object |
| `ensure_rls` | postgres / application automation | ddl_command_end, CREATE TABLE/CREATE TABLE AS/SELECT INTO | Body rls_auto_enable; v4 không trực tiếp tạo bảng |

Sáu tên/binding này có trong [Supabase bootstrap schema-17.sql](https://raw.githubusercontent.com/supabase/postgres/develop/migrations/schema-17.sql). Nguồn upstream hiện tại là bằng chứng nguồn gốc tham khảo, không thay thế source/build của project. Live metadata của bạn dùng search_path rỗng cho sáu hàm, khác cấu hình đường dẫn trong bản upstream vừa đọc: **không phê duyệt body chỉ bằng đối chiếu tên/owner**.

Tag filter cho thấy các hook CREATE/DROP EXTENSION và ensure_rls không giao với DDL trực tiếp của v4. Vẫn cần xem body watcher và mọi DDL gián tiếp để kết luận tác động. Không xóa, disable, re-own, sửa body, sửa search_path hoặc ACL của đối tượng Supabase để làm preflight xanh. Các function trả event_trigger/trigger không phải RPC nghiệp vụ gọi trực tiếp, dù ACL có EXECUTE. Function SECURITY INVOKER ở hook DDL chạy trong ngữ cảnh người phát DDL, nên vẫn cần review lệnh bên trong.

## Hai views thống kê và phạm vi preflight

| View | Observed fingerprint v4 | Metadata đã biết |
|---|---|---|
| `extensions.pg_stat_statements_info` | `b8d020eed6075959f713946cefebaede` | owner postgres, PUBLIC SELECT, reloptions null |
| `extensions.pg_stat_statements` | `345c0912d9105b5b37a3aeae7a781880` | owner postgres, PUBLIC SELECT, reloptions null |

PostgreSQL định nghĩa hai view qua các function thống kê và cấp SELECT cho PUBLIC trong scripts extension. Vì vậy grant này phù hợp baseline extension, chưa phải bằng chứng view ứng dụng đọc profiles/reminders. [Extension SQL chính thức](https://raw.githubusercontent.com/postgres/postgres/REL_17_STABLE/contrib/pg_stat_statements/pg_stat_statements--1.8--1.9.sql), [script baseline](https://raw.githubusercontent.com/postgres/postgres/REL_17_STABLE/contrib/pg_stat_statements/pg_stat_statements--1.4.sql).

Selector hiện tại tìm mọi view non-system mà client có schema USAGE và ACL, không xét direct exposure hoặc extension provenance. Điều đó hữu ích cho inventory nhưng **quá rộng nếu mọi object như vậy đều trở thành blocker của profiles/reminders**. Không loại cả schema extensions: schema đó không tự chứng minh object do extension quản lý. Phải kiểm tra `pg_depend.deptype='e'` tới đúng pg_extension, version, định nghĩa/rules/triggers và dependencies.

Cũng không được coi view thống kê luôn vô hại. PostgreSQL giới hạn SQL text/queryid của role khác theo SUPERUSER/pg_read_all_stats; các thống kê khác vẫn có thể đọc được. Nhiều JWT người dùng Supabase dùng chung DB role authenticated, nên bộ lọc theo DB role **không tương đương lọc theo auth.uid()**; đây là suy luận từ mô hình quyền, chưa phải kết quả thử endpoint. [pg_stat_statements security](https://www.postgresql.org/docs/17/pgstatstatements.html).

`reloptions=null` chỉ cho biết không có tùy chọn security_invoker được đặt. Không suy rằng mọi function trong view chạy bằng owner postgres: quyền thực thi function phụ thuộc SECURITY INVOKER/DEFINER của function đó. SQL mới thu cả các native symbol/library và ACL liên quan; catalog không chứa toàn bộ implementation C. [PostgreSQL view/function privileges](https://www.postgresql.org/docs/17/sql-createview.html).

## Đề xuất phạm vi/allowlist — chưa triển khai

Có hai hướng để bạn quyết định sau khi đủ định nghĩa:

1. **Giữ selector v4, thêm allowlist chính xác sau review:** hai source MD5 đã duyệt; sáu event-function definition fingerprints đã duyệt; hai v4 view fingerprints đã duyệt nếu thực sự là extension monitoring baseline; và mọi exposed RPC cần thiết. Cách này giữ guard hiện tại nhưng các thay đổi hợp lệ của platform/extension có thể yêu cầu review lại. Không đưa hash quan sát vào mã trong lượt này.
2. **Tách application blockers và platform inventory:** tiếp tục xuất tất cả object, nhưng object extension/hạ tầng đã xác minh baseline được phân nhóm inventory; app-owned objects, dependencies tới profiles/reminders, object trong exposed schemas hoặc đường wrapper/dynamic SQL liên quan vẫn là blocker cần review. Platform event classification phải ràng buộc đủ name, owner, function binding, event/tags, version/provenance và body đã xem, không bỏ qua theo tên/owner đơn lẻ. Thay đổi baseline cần cảnh báo/review; thay đổi mở rộng tác động có thể thành blocker.

Nếu chọn giới hạn scope, **sau khi bạn duyệt phải chỉnh đồng bộ selector preflight và guard migration**, không chỉ làm preflight PASS rồi bỏ qua guard v4. Không blanket-ignore `extensions` hoặc mọi object owner supabase_admin; không sửa các object hệ thống. Dù chọn hướng nào cũng phải dùng đủ exposed schemas thực tế và xét GraphQL/indirect paths.

Ba loại hash khác nhau, không được đổi chỗ:

- Source function: `md5(prosrc)` cho hai hàm của ứng dụng.
- Event function: `md5(pg_get_functiondef(...))` cho map event functions hiện tại.
- View: fingerprint v4 gồm definition + owner + ACL + options + column ACL, không phải chỉ MD5 câu SELECT.

`pg_depend` không ghi đầy đủ PL/pgSQL/string/dynamic SQL. Không có edge tới profiles/reminders **không chứng minh không có đường truy cập**; phải đọc thân hàm và wrapper. [PostgreSQL dependencies](https://www.postgresql.org/docs/17/catalog-pg-depend.html).

## SQL cần chạy để hoàn tất bằng chứng

File: [profiles_alignment.blockers.review.readonly.sql](../supabase/review/profiles_alignment.blockers.review.readonly.sql).

1. Chọn đúng Development, mở SQL Editor query mới với role postgres, dán **toàn bộ file** rồi Run. Script chỉ READ ONLY và ROLLBACK, không có DDL, không có function/RPC call nghiệp vụ hoặc SELECT từ view thống kê.
2. Xuất **toàn bộ ô JSON `blocker_evidence`**, không chỉ một section. Kiểm tra `capture_matches_reported_counts`: phải tìm đủ 2 known functions, 7 event triggers, 2 reported views; nếu khác thì review drift, không cắt LIMIT để ép đủ số.
3. Các section chính: `functions_complete_definitions`, `event_triggers_complete_bindings`, `views_complete_definitions`, `catalog_dependencies`, `relation_dependency_closure`, `exposed_nontrigger_routines_collected`, `api_settings_evidence`. CREATE strings chỉ là output text để review, không được thực thi.
4. SQL có source hints về EXECUTE/format/external calls, raw/effective ACL, client USAGE/EXECUTE/SELECT/write privileges, pg_read_all_stats, extension membership/version và rules/triggers. Token hints có thể khớp comments/strings, không tự phân tích hay phê duyệt dynamic SQL.
5. Đọc body tại máy trước khi chia sẻ; nếu có private constants/secrets thì che phần nhạy cảm, không gửi JWT/key/password. Không đọc/gửi các hàng pg_stat_statements có SQL query text thật.

## Chính xác những gì còn cần xác nhận thủ công

- **Chưa có:** kết quả SQL mới với source/binding/ACL/dependencies đầy đủ, cùng xác nhận nguồn chưa drift so với hai MD5 và hai view fingerprints đã báo.
- **Chưa có:** kết luận review của hai app functions về mọi SQL động/định danh/search_path và hai INSERT signup; giữ nguyên logic profiles/reminders, basic, enabled, 20:00, ngày 1–5.
- **Chưa có:** body watcher và các event functions của platform, đối chiếu bản platform/extension đang dùng. Nếu Dashboard không hiện build chi tiết, review source thực tế; không yêu cầu sửa hệ thống để lấy build.
- **Chưa có:** bằng chứng extension membership/version của hai view và helper native functions, rule/trigger/updatability, paths qua application wrappers/GraphQL và quyền thực tế của anon/authenticated.
- **Chưa có:** định nghĩa/ACL/provenance của các routine trong graphql_public và resolver liên quan. RPC PASS cũ không bao phủ phần này.
- **Chưa chốt:** bạn chọn curated allowlist hay chỉnh scope, rồi duyệt cụ thể các entries/scope cùng bản diff tương ứng. Không tự nâng trạng thái review_approved.
- **Trước lúc áp dụng sau này:** xác nhận lại project ref Development, kết nối mới/không outer transaction, quiet window và nguyên transaction. Thử signup/runtime và hai JWT vẫn cần làm sau áp dụng đã duyệt; chưa có kết quả integration.
- **Đã đủ, không cần hỏi lại:** Dashboard Exposed schemas `graphql_public, public` và Extra search path `public, extensions` do bạn xác nhận trong lượt này; role/table/key/default/RLS metadata PASS đã được ghi nhận.

## Kiểm tra artifact trong lượt này

- SQL parser: 6 statement; chỉ TransactionStmt, VariableSetStmt và SelectStmt. UTF-8 hợp lệ.
- 11 read-only catalog smoke checks đạt trên PostgreSQL 18.6/PGlite, chỉ đọc catalog sẵn có và thử missing-object paths. Không tạo fixture bằng DDL, không chạy migration. Đây không phải review source thực tế của Supabase 17.11.
- Migration v4 SHA-256 giữ nguyên: `CCCB5BA71A544805C24DF93E83187CEE5A5D69234720036CD1B7F30BD6122FB8`.
