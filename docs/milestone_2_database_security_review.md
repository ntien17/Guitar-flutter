> Current v4 preflight: [independent read-only preflight and review guide](milestone_2_database_preflight_v4.md). The v3 description below is historical; no SQL has been applied.

# Milestone 2 — Final database security migration review (12/11/2026)

**Trạng thái: bản v3 đã chuẩn bị để review, chưa áp dụng.** Không có kết nối Supabase, không chạy SQL/REST bằng JWT thật, không sửa production, không commit/push. Phiên này chỉ thay SQL/tài liệu và thêm runner kiểm thử thủ công; không đổi Flutter hay Notifications.

## Bằng chứng Development đã nhận

Theo xác nhận và kết quả audit do bạn gửi:

- profiles.id là PK, FK → auth.users.id ON DELETE CASCADE; reminders.user_id là PK, FK → profiles.id ON DELETE CASCADE. Giữ nguyên.
- RLS bật trên cả hai bảng, FORCE RLS=false. profiles có ba permissive owner policies SELECT/INSERT/UPDATE, đúng auth.uid()=id, UPDATE có USING và WITH CHECK. reminders có permissive ALL cho authenticated, USING/WITH CHECK auth.uid()=user_id.
- Audit gửi sau không liệt kê trigger trên profiles/reminders hoặc role inheritance. Không suy từ đó rằng auth.users thiếu trigger: bạn đã xác nhận on_auth_user_created → handle_new_user(). Audit mới truy vấn cả ba bảng và toàn bộ đường role membership để đối chiếu.
- Cả hai bảng đang cấp anon/authenticated đủ SELECT/INSERT/UPDATE/DELETE/TRUNCATE/REFERENCES/TRIGGER. RLS owner policies không làm các table grants đó trở thành least privilege; đặc biệt TRUNCATE không chịu RLS.
- reminders: user_id UUID NOT NULL; is_enabled boolean nullable DEFAULT true; reminder_time text NOT NULL DEFAULT '20:00'; days_of_week integer[] NOT NULL DEFAULT '{1,2,3,4,5}'; updated_at timestamptz nullable DEFAULT now(). Giữ kiểu, nullability, DEFAULT và giá trị lịch hiện tại.
- public.handle_new_user(): RETURNS trigger, owner postgres, SECURITY DEFINER, search_path=public. Thân hàm dùng public.profiles/public.reminders; full_name từ metadata/email/DEFAULT fallback, avatar_url từ metadata, level luôn basic. Cả hai INSERT ON CONFLICT DO NOTHING. Nhắc mặc định TRUE, 20:00, ngày 1–5.
- public.rls_auto_enable(): RETURNS event_trigger, owner postgres, SECURITY DEFINER, search_path=pg_catalog; xử lý DDL tạo bảng và bật RLS, không tạo policy hay thu hẹp grants.
- ACL hai hàm đều cấp EXECUTE cho PUBLIC, anon, authenticated, postgres, service_role. `=X/postgres` chính là PUBLIC. Đây là hàm trả trigger/event_trigger, không nên mô tả chúng như RPC nghiệp vụ gọi trực tiếp thành công. Thu hồi EXECUTE từ client là giảm bề mặt quyền; không có bằng chứng khai thác từ dữ liệu hiện tại.

`information_schema.column_privileges` có thể phản ánh quyền từ table grant, nên danh sách đó không tự chứng minh đã có grant cột riêng. Migration vẫn thu hồi cả hai loại để không để sót ACL; audit mới trả cả attacl gốc và quyền hiệu lực.

## Bản migration v3

File: `supabase/review/profiles_alignment.proposed.sql`, nằm ngoài migrations tự động. Không chạy lại CREATE TABLE Phần A và không đánh dấu migration A đã áp dụng tương đương schema này.

1. Giữ toàn bộ dữ liệu, PK/FK, defaults cũ, policies hiện có, signup trigger và thân hai function. Không DROP/TRUNCATE/DELETE hoặc UPDATE dữ liệu trong migration.
2. ALTER riêng search_path của handle_new_user() thành rỗng, vì bảng đã ghi public. và split_part là built-in pg_catalog. Giữ owner postgres, SECURITY DEFINER, chữ ký, logic profiles/reminders và binding trigger. Giữ search_path=pg_catalog của rls_auto_enable().
3. REVOKE EXECUTE của PUBLIC/anon/authenticated trên cả hai hàm, giữ grants postgres/service_role. Không disable/drop/recreate signup/event trigger. Không cấp EXECUTE trở lại cho client để trigger chạy. Cần xác nhận signup thật sau migration vì parser không kiểm chứng runtime.
4. Thêm profiles.updated_at timestamptz nullable, DEFAULT now() cho INSERT mới. Hàng cũ giữ NULL; không giả lịch sử sửa đổi. Nếu cột hoặc profile/reminders trigger đã tồn tại, dừng để review trước khi thích nghi bản SQL một lần này.
5. Hai BEFORE UPDATE trigger SECURITY INVOKER quản lý updated_at và giữ id/created_at (profiles), user_id (reminders). Không thay đổi is_enabled, reminder_time, days_of_week. Đây là thay đổi metadata thời gian của reminders; không sửa lịch hay code Notifications.
6. Giữ các permissive owner policies và thêm restrictive owner guards trên cả hai bảng, giao với permissive policies. Không bật FORCE RLS để thay đổi đường tạo dữ liệu của signup owner.
7. REVOKE table và từng column grants của PUBLIC/anon/authenticated, rồi cấp đúng allowlist dưới đây; không dùng CASCADE để tự sửa grant dependency ngoài phạm vi.

| Role / bảng | SELECT | INSERT | UPDATE | DELETE / TRUNCATE / REFERENCES / TRIGGER |
|---|---|---|---|---|
| PUBLIC/anon, cả hai bảng | Không | Không | Không | Không |
| authenticated / profiles | id, full_name, avatar_url, level, created_at, updated_at | id | full_name, avatar_url | Không |
| authenticated / reminders | user_id, is_enabled, reminder_time, days_of_week, updated_at | user_id, is_enabled, reminder_time, days_of_week | is_enabled, reminder_time, days_of_week | Không |

Quyền authenticated còn chịu owner RLS. Không cấp grant option. Không cho INSERT/UPDATE level hoặc timestamps. Không UPDATE id/user_id. Reminders cho phép tạo lại cài đặt bị thiếu bằng owner INSERT mà không phụ thuộc client gửi timestamp. Không dùng upsert gửi updated_at/user_id trong UPDATE; client tương lai cần payload allowlist. Không có lời gọi reminders trong Flutter hiện tại; màn hình vẫn ở phạm vi chưa triển khai. Không thêm chức năng Phần C.

Việc bỏ client DELETE reminders là một quyết định cần bạn review: tắt nhắc dùng is_enabled=false, không xóa cài đặt. Policy ALL cũ vẫn giữ nhưng quyền DELETE đã bị thu hồi. Nếu một client ngoài repo đang DELETE cài đặt hoặc gửi select=*, upsert/full-row payload, cần đối chiếu trước khi áp dụng. SELECT nên liệt kê cột, tránh phụ thuộc quyền cột mới được thêm sau này.

Transaction có lock_timeout 5s/statement_timeout 30s, preflight kiểu cột, PK/FK CASCADE, RLS, hàm/owner/type, signup binding và collision. Cuối transaction kiểm tra quyền hiệu lực của cả hai roles trên mọi cột và các table privileges, grant options, EXECUTE; nếu quyền kế thừa/ownership/grant còn sót làm sai allowlist thì RAISE và rollback toàn bộ. Cũng đối chiếu md5(prosrc) hai hàm trước/sau để bảo đảm không thay thân. Không tự thu hồi role membership toàn hệ thống.

## SQL audit và hậu kiểm

- `supabase/review/profiles_schema_audit.readonly.sql`: đã đổi sang **một ô JSON tổng hợp** để xuất CSV không mất các result đầu. Bao gồm cả reminders, 3 bảng có trigger cần xem, event triggers, PK/FK/CHECK/index, RLS/policies, table/column ACL, quyền hiệu lực + grant option, transitive memberships/options, functions public, schema CREATE/USAGE và views cần review. Chỉ metadata, không đọc hàng người dùng.
- `supabase/review/profiles_alignment.verify.readonly.sql`: sau khi bạn áp dụng bản đã duyệt, chạy READ ONLY để lấy danh sách check và all_metadata_checks_passed. Kiểm tra allowlist cả hai bảng, quyền EXECUTE, SECURITY DEFINER/INVOKER, search paths, RLS/guards, signup/touch triggers, PK/FK CASCADE và timestamps. Sau đó chạy lại audit tổng hợp, đối chiếu prosrc body_md5, default lịch, các constraints và event trigger binding với trước. SQL này không chứng minh RLS qua JWT.
- `supabase/tests/manual/profiles_two_user_rls.mjs`: runner Node dùng fetch và hai JWT thực, không có dependency mới trong Flutter. Hướng dẫn trong `docs/milestone_2_database_rls_manual_test.md`. Mặc định chỉ đọc; phép ghi chỉ được bật riêng cho hai tài khoản test Development. Không có thử TRUNCATE hoặc xóa hàng có thật. Runner không in JWT, payload cá nhân hay raw error.

## Điều kiện cần xác minh trước khi áp dụng

1. Chọn đúng Development project/reference, lưu audit trước, xác nhận migration history/baseline. GUC xác nhận trong SQL là bước review của người vận hành, **không tự xác định được môi trường Development**.
2. Kết quả mới nhất về auth.users.on_auth_user_created phải là enabled AFTER INSERT FOR EACH ROW → public.handle_new_user(), không có WHEN khác dự kiến. Kết quả triggers=[] bạn gửi không thay được xác nhận chi tiết binding này. Preflight sẽ dừng nếu khác.
3. Role inheritance trong JSON gửi là []; cần đối chiếu toàn bộ đường membership, INHERIT/SET options, rolsuper/rolbypassrls và quyền hiệu lực. Các check cuối transaction chặn ACL sai, nhưng không chứng minh không có đường khác qua RPC/view/exposed schema khác.
4. Kiểm tra không còn function/RPC/view khác có thể ghi level/timestamps hoặc bypass RLS. Hai hàm bạn gửi được review; audit mới mở rộng cả public invoker functions/views nhưng dependency gián tiếp, dynamic SQL hay schema khác được expose vẫn cần người review.
5. Xác nhận profiles.updated_at chưa tồn tại; hai bảng không có trigger khác; các type/default trong audit không bị drift. Không tự repair constraint, default, tên rỗng hay dữ liệu lịch sai khi chưa review.
6. Metadata full_name có thể là chuỗi rỗng trong handle_new_user() vì COALESCE không bỏ qua chuỗi rỗng. Flutter hiện không gửi tên rỗng; chưa sửa thân hàm để giữ đúng phạm vi bạn yêu cầu. Tên/avatar là dữ liệu hiển thị không đáng tin cậy; level basic không lấy từ metadata.
7. Review quyết định reminders không có client DELETE, server quản lý updated_at và các payload client cũ. Không thêm constraint giờ/ngày trong lần này; không khẳng định dữ liệu lịch đã được validate bởi CHECK khi chưa có định nghĩa CHECK.
8. Sau khi audit/bản SQL được bạn chấp thuận mới thêm hai SET LOCAL theo chú thích migration và thực hiện **toàn bộ transaction** một lần trên Development. Nếu lỗi, ROLLBACK transaction đang lỗi, gửi mã lỗi/metadata; không chạy tiếp từng đoạn để bỏ qua guard. Chưa gỡ gate hoặc áp dụng trong phiên này.
9. Sau migration cần signup hai tài khoản test mới, xác minh profiles và reminders mặc định; kiểm thử JWT hai chiều A/B và anon, error/retry Flutter. Chưa có kết quả này nên chưa khẳng định RLS an toàn.

## Kiểm tra đã thực hiện trong phiên review

| Kiểm tra | Kết quả |
|---|---|
| PostgreSQL SQL parser (pglast 8.7, cài ở thư mục tạm) | Audit, migration, hậu kiểm parse thành công |
| PL/pgSQL parser | 6 đơn vị DO/function của migration parse thành công |
| node --check runner RLS | Thành công |
| SQL thực thi / catalog resolution / privilege runtime / signup / JWT A/B | **Chưa chạy** |
| Flutter analyze/test/build | Không chạy lại vì không đổi Flutter; kết quả phiên trước: analyze sạch, 63 pass + 1 Web-only skip, Web build thành công |

Parse chỉ kiểm tra cú pháp, không xác nhận cột/catalog tồn tại, quyền thao tác, tính tương thích phiên bản PostgreSQL thực hay RLS. Không dùng kết quả parser để bỏ qua audit/runtime tests.

Nguồn đối chiếu: [PostgreSQL REVOKE](https://www.postgresql.org/docs/current/sql-revoke.html), [role membership](https://www.postgresql.org/docs/current/role-membership.html), [CREATE FUNCTION và SECURITY DEFINER](https://www.postgresql.org/docs/current/sql-createfunction.html), [CREATE TRIGGER](https://www.postgresql.org/docs/current/sql-createtrigger.html), [Supabase column privileges](https://supabase.com/docs/guides/database/postgres/column-level-security).
