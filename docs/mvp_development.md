# Guitar Learning — MVP và chạy Development

Mã ứng dụng dùng Supabase thật qua Express. Chỉ tests và entrypoint `dev:mock` riêng dùng dữ liệu giả; không dùng chúng để demo luồng lưu dữ liệu thật. Không có SQL nào được ứng dụng tự áp dụng.

Quy trình kích hoạt và nghiệm thu hiện tại: [mvp_activation.md](mvp_activation.md). Chưa bật flags hoặc áp dụng SQL chỉ từ các kết quả test cục bộ.

## Chạy

**Flutter từ `.env` root (Windows):** chạy `powershell -ExecutionPolicy Bypass -File tool/run_flutter.ps1`, hoặc chọn **Flutter Development (Edge + root .env)** trong VS Code rồi nhấn F5. Helper chỉ xuất URL/key công khai và API_BASE_URL vào `.dart_tool/flutter_dev.public.json` (được gitignore); không đóng gói `.env` hay secret. Chạy `flutter run` không có dart-define sẽ không tự đọc `.env`, nên các ô đăng nhập sẽ bị vô hiệu hóa. Sau khi thay cấu hình cần dừng và chạy lại ứng dụng; hot reload không cập nhật dart-define.

Nếu dùng Android emulator, thêm `-Device <device-id> -ApiBaseUrl http://10.0.2.2:3000` vào lệnh PowerShell. Nếu `.env` đã có API_BASE_URL thì giá trị đó được ưu tiên.

1. Backend: `cd backend`, `npm ci`, sao chép `.env.example` thành `.env` nếu chưa có, điền cấu hình Development, `npm run dev`.
2. Admin: `cd admin`, `npm ci`, tạo `.env.local` từ `.env.example`, điền URL/publishable key Development và API origin, `npm run dev`.
3. Flutter root: `flutter pub get`, rồi:

```powershell
flutter run -d edge --web-port 7357 --dart-define=SUPABASE_URL=https://YOUR_DEV_PROJECT.supabase.co --dart-define=SUPABASE_ANON_KEY=YOUR_PUBLIC_KEY --dart-define=API_BASE_URL=http://localhost:3000
```

Kiểm tra tên biến Supabase trong `lib/core/config/supabase_config.dart` nếu đã dùng file dart-define riêng. Không đưa secret/service_role vào dart-define, Flutter hoặc React. Flutter release chỉ cho API HTTPS. Android emulator dùng API `http://10.0.2.2:3000`; thiết bị thật dùng IP LAN của máy backend và `HOST=0.0.0.0`, chỉ mở firewall trong mạng Development tin cậy. Flutter Web/Admin phải có origin đúng trong `CORS_ORIGINS`. Auth redirect phải khớp cấu hình Supabase. Tuner Web cần HTTPS/localhost và quyền microphone; nhắc lịch local giữ trên Android/iOS.

## Phê duyệt tối thiểu để tích hợp thật

Chưa áp dụng bất kỳ file nào dưới đây. Không chạy migration A/Alignment v4.

1. Xác nhận đúng project Development. Review `supabase/review/stage3_core.proposed.sql` (user_access, media_assets, ba cột lesson) và `stage3_storage_policy.proposed.sql`. Các file giữ gate false và ROLLBACK. Dữ liệu bài học cũ chuyển draft theo DEFAULT, cần Admin kiểm tra rồi xuất bản; không tự xuất bản dữ liệu cũ.
2. Tạo bucket **private** `lesson-images` bằng Dashboard/Storage API theo review Stage 3: giới hạn 5 MiB; JPEG/PNG/WebP. Không sửa trực tiếp bảng Storage hệ thống. Không có bucket được tạo bởi lần triển khai này.
3. Review riêng `supabase/review/mvp_completion.proposed.sql`: thêm exercises.lesson_id/is_published, progress.current_step và exercise_attempts; giữ bảng favorites/practice/progress hiện có; hạn chế client đọc đáp án và ghi điểm/thời lượng. Cho service role cập nhật duy nhất status của user_access, thêm RPC danh sách tài khoản chỉ service_role gọi được. Giữ gate đóng cho đến khi phê duyệt toàn bộ. Nếu có phiên luyện cũ duration=0 trùng user, SQL dừng để phân loại thủ công, không xóa/sửa tự động.
4. Cấp Admin đầu tiên thủ công cho đúng UUID trong user_access theo quy trình Stage 3 đã review; không qua email/user_metadata/frontend. Existing user rows do Stage 3 seed thành User; không ai tự nhận Admin.
5. Sau khi schema/quyền/bucket được duyệt và áp dụng, đặt backend `ACCESS_SOURCE=user_access`, `STAGE3_READ_ENABLED=true`, `STAGE3_SCHEMA_APPROVED=true`, `STAGE3_WRITE_ENABLED=true`, `MVP_SCHEMA_APPROVED=true` và server-only secret key. Không commit `.env`. Các flag là xác nhận của người vận hành, không chứng minh RLS đã được kiểm thử.
6. Review riêng quyền Profile/Reminders đã có trong `stage2_profile_reminders_access.proposed.sql` nếu muốn thu hẹp grants hiện tại. Không gộp với Alignment v4.

## Luồng nghiệm thu thực tế

Admin đăng nhập → tạo bài (dùng tiêu đề Markdown `##` để chia bước), upload/chọn ảnh private → lưu nháp → dùng User và Data API trực tiếp kiểm tra không thấy draft/ảnh → xuất bản → User Flutter mở bài, chuyển từng bước, hoàn thành → làm câu hỏi Admin đã tạo/xuất bản → kiểm tra điểm server và thống kê → lưu/bỏ yêu thích → bắt đầu/kết thúc phiên luyện → logout/đổi tài khoản kiểm tra dữ liệu/lịch nhắc không lẫn.

Hai tài khoản Development A/B phải được dùng với JWT thật: A không thấy/sửa progress/favorites/practice/attempts của B; client không đọc correct_answer/explanation trực tiếp hoặc tự ghi score/duration/role; User không gọi Admin API; blocked bị chặn ở yêu cầu tiếp theo. Kiểm tra lại Data API và Storage trực tiếp sau SQL, không chỉ qua Express. Chưa có kết quả integration thật trong lần triển khai này vì schema chưa được phê duyệt.

## Hợp đồng và giới hạn MVP

- Lessons: 11 cột cũ + description/status/cover_media_id của Stage 3. Xóa HTTP là archive; ảnh có FK tham chiếu không xóa được.
- Bước học suy ra từ Markdown, progress.current_step là chỉ số bước; không tái sử dụng last_position_seconds. Hoàn thành yêu cầu đã đến bước cuối, không phải chứng nhận kỹ năng/giám sát thời gian học.
- Trắc nghiệm: options là mảng 2–6 chuỗi khác nhau, correct_answer là một chuỗi trong mảng. Nội dung JSON cũ khác dạng cần Admin sửa trước khi xuất bản. Mỗi câu đúng 100, sai 0; attempt có request_id UUID để retry không ghi trùng. Chỉ server đọc đáp án và ghi kết quả. Luyện lại tạo attempt mới, điểm trung bình dựa trên attempts đã lưu.
- Phiên luyện: duration_seconds=0 là phiên đang mở, tối đa một/user nhờ unique index đề xuất; kết thúc tính từ timestamp máy chủ và chặn tối đa 4 giờ. Không chấm điểm luyện tự do. Phiên còn mở có thể tiếp tục sau reload; logout hủy lịch nhắc local theo coordinator hiện có.
- Home/Progress thống kê tối đa 1.000 attempts và 1.000 phiên gần nhất, giao diện hiển thị 20 mục lịch sử; thư viện hợp âm/bài hát tối đa 500 mục, câu hỏi mỗi lượt tối đa 50. Đây là giới hạn MVP, không phải thống kê toàn bộ không giới hạn.
- Tài khoản Admin không có nút cấp quyền/xóa tài khoản. Không cho khóa chính mình hoặc Admin khác; chỉ cập nhật active/blocked của User.
- Mọi thao tác ghi MVP cần flag phê duyệt; thiếu schema/quyền trả lỗi, không sinh dữ liệu mock.

## Kiểm tra

`backend: npm run check`; `admin: npm run check`; root: `flutter analyze`, `flutter test`, `flutter build web`.

Unit/HTTP/widget tests dùng transport/fixtures riêng, không thực thi SQL, không chứng minh RLS/JWT Development an toàn. Microphone, âm thanh thiết bị thật, lịch local Android/iOS và luồng Dashboard→Flutter cần kiểm thử thủ công sau khi bật Development.

## Kết quả kiểm tra tại repository

Ngày 13/11/2026, sau khi hoàn thiện và sửa lỗi:

| Kiểm tra | Kết quả |
|---|---|
| Backend `npm run check` | Typecheck + 50/50 unit/HTTP tests + build đạt |
| Admin `npm run check` | 14/14 tests + typecheck + production build đạt |
| `flutter analyze` | Không có lỗi/lint |
| `flutter test` | 84 đạt, 1 bỏ qua vì chỉ chạy trên trình duyệt |
| `flutter build web` | Build đạt, Wasm dry run đạt; chưa thực hiện triển khai Wasm |
| Tiến trình backend bình thường tại localhost | `/health` 200; `/api/v1/auth/me` thiếu JWT 401; không ghi dữ liệu nghiệp vụ |
| SQL review cũ | SHA-256 khớp snapshot trước thay đổi; không sửa các file cũ |
| Supabase thật / JWT A-B / Storage thật | Chưa chạy; cần phê duyệt schema/bucket/Admin và nghiệm thu thủ công |

Test mới kiểm tra chấm điểm từ đáp án server, từ chối score/user_id lạ, thứ tự bước học, completion không bị reset, retry bài tập không nhân đôi attempt, Favorites idempotent, cách ly user-context, clock phiên luyện, Admin/User/blocked, trang Admin bài tập/tài khoản, luồng Flutter học→hoàn thành→làm bài, layout 320/412/1200 ở cỡ chữ 150%, DSP nhận dây E thấp từ PCM chia nhỏ và đóng Tuner khi quyền mic chưa trả về.

Một test Auth cũ được sửa fixture: dùng một Session cố định thay vì tạo token theo giây nhiều lần trong cùng test. Không thay đổi nghiệp vụ Auth.

## Các nhóm file triển khai

- Flutter: `lib/core/network/learning_repository.dart`, `shared/widgets/learning_ui.dart`, Home/Explore/Favorites, `features/learning/screens/learning_flow_screens.dart`, Lesson list/detail/service, `features/chords/screens/chord_library_screen.dart`, `features/songs/screens/song_catalog_screen.dart`, `features/practice/screens/practice_tools_screens.dart`, router/shell và theme. Audio click thật ở `assets/audio/`; Web microphone dùng adapter Record hiện có. Các màn hình MVP đã thay thế route placeholder.
- Backend: `src/modules/mvp/`, `controllers/mvp.controller.ts`, `services/mvp.service.ts`, client server nội bộ có kiểm tra actor, flags/config, routes và JSON parser; tests MVP ở `tests/mvp.test.ts`. Profile/Reminders và Lessons/Media cũ tiếp tục được tái sử dụng.
- Admin: `src/pages/Exercises.tsx`, `Users.tsx`, route/sidebar, hỗ trợ thêm bước Markdown trong LessonEditor, thông báo lỗi, stylesheet và tests.
- Database: chỉ thêm file readonly metadata và `supabase/review/mvp_completion.proposed.sql`, không thực thi. Migration review cũ giữ nguyên.
- Hướng dẫn/API: README root, tài liệu này và `backend/docs/mvp_api.md`.

## Bài học/luyện tập theo thiết kế công khai

Tham chiếu: https://both-silk-08684469.figma.site/ . Đã đọc HTML/CSS/component JSON công khai: sidebar 256px, header trắng, nền gray-50, indigo-600 cho điều hướng, orange-500 cho nút luyện tập, card radius 12px, khoảng cách 24px. Công cụ trình duyệt chưa có phiên kết nối nên chưa kiểm chứng đối chiếu ảnh chụp từng pixel. Không sao chép số liệu mẫu/nhận diện hợp âm giả của prototype.

- `/practice/chords`: chọn 2–8 hợp âm thật từ API, chỉnh mục tiêu 1/2/5/10 phút và chu kỳ 8/4/2 giây; đếm ngược từ timestamp phiên, chuyển sơ đồ theo chu kỳ, tự kết thúc khi hết giờ hoặc lưu sớm. Thời lượng server bị giới hạn theo mục tiêu. Không nhận diện/chấm đúng sai tiếng hợp âm; score/success_count không được tăng giả. Số chu kỳ hiển thị được suy ra từ thời lượng đã lưu.
- `/practice/scales`: chỉ lấy các bài published có bảng phím từ API. Bảng phím hiển thị nốt/dây/ngăn/ngón theo dữ liệu bài học, chuyển từng nốt hoặc hướng dẫn theo BPM; hoàn thành bước học dùng API Progress hiện có.
- Nội dung Markdown có mục `## Mục tiêu`, các heading bước và block `chord`/`fretboard` JSON đã validate phía server. Không thêm cột vào lessons. Không thực thi HTML/script hoặc URL ảnh nhúng tùy ý. Bản raw chỉ dùng cho Admin; User nhận phần chữ cùng DTO mục tiêu/sơ đồ/bảng phím.
- Admin → **Giáo trình mẫu** lấy bộ nội dung từ endpoint bảo vệ Admin; không đưa đáp án mẫu vào bundle React public. Có 21 bài, 42 câu hỏi, 6 hợp âm và hình PNG/SVG gốc. Xem trước rồi **Nhập thành bản nháp** sẽ upload ảnh private, tạo lesson và câu hỏi qua API Admin. Bài cùng tiêu đề/hợp âm cùng tên được giữ nguyên; không tự ghi đè. Có thể tiếp tục nhập câu hỏi sau lỗi; không tự xuất bản bài học. Nếu muốn câu hỏi hiện ngay sau lúc xuất bản lesson, đánh dấu ô câu hỏi đã duyệt khi nhập.
- Editor có form thêm bước/sơ đồ và nút xem trước. Các bước và sơ đồ được ghi vào content_markdown, không hardcode vào Flutter.

**Phê duyệt thêm trước khi lưu phiên có cấu hình:** `supabase/review/practice_guided.proposed.sql` chỉ thêm practice_sessions.practice_config (JSONB nullable) sau base MVP đã được duyệt. Giữ false/ROLLBACK, không tự chạy. Phiên tự do cũ vẫn dùng API/columns cũ. Chưa tạo Admin, bucket hay nhập bộ bài vào Development trong lần triển khai này.

Ảnh có thể tái tạo bằng `node tool/generate_curriculum_covers.mjs` sau khi cài backend dependencies. Chúng là sơ đồ giáo dục gốc, không phải ảnh tải từ Figma; preview và upload dùng file PNG đã tạo sẵn.

Cập nhật ảnh giáo trình: file nguồn và PNG đặt trong **backend/assets/curriculum/**, không được serve công khai từ Admin. `GET /api/v1/admin/curriculum/:slug/cover` yêu cầu Admin và trả binary; Admin dùng blob URL tạm để xem trước/upload. Khi deploy backend cần kèm thư mục assets. Đáp án bộ giáo trình cũng chỉ đi qua endpoint Admin; bundle React không chứa bộ câu hỏi/đáp án mẫu.

Đã sửa cấu hình cục bộ Admin: dùng public key cùng project Development với Flutter; thêm hai origin loopback 127.0.0.1 cho CORS. Khởi động lại backend/Admin để nhận `.env` mới. Không thay đổi cờ phê duyệt, role hay database.

## Kết quả cập nhật theo Figma — 13/11/2026

Bảng này là kết quả mới nhất, thay cho số lượng test của mốc MVP ban đầu phía trên.

| Kiểm tra | Kết quả cuối |
|---|---|
| Backend check | 56/56 tests, typecheck và build đạt |
| Admin check | 15/15 tests, typecheck và build đạt |
| Flutter analyze | Không có lỗi/lint |
| Flutter test | 90 đạt, 1 test chỉ dành cho trình duyệt được bỏ qua |
| Flutter Web | Build và Wasm dry run đạt |
| Nội dung giáo trình | 21 bài, 42 câu hỏi, 6 hợp âm, 9 PNG private; đã validate DTO và cao độ các vị trí Scale |
| SQL cũ | Hash khớp snapshot, không sửa các migration review cũ |
| Supabase Development thật | Chưa nhập giáo trình hoặc nghiệm thu end-to-end vì quyền/schema/bucket chưa được phê duyệt/kích hoạt |

Các test dùng transport/fixtures kiểm thử; luồng chạy ứng dụng không dùng chúng thay Supabase. Hình giáo trình chỉ tải qua endpoint Admin, không nằm trong Admin public/dist. Phần nhận diện hợp âm giả của prototype không được đưa vào ứng dụng; luyện chuyển hợp âm ghi thời gian và chu kỳ, không tạo điểm chính xác giả.

Để demo dữ liệu thật: duyệt và áp dụng đúng thứ tự Stage 3 core/Storage → MVP completion → practice_guided, tạo bucket private và Admin thủ công, cấu hình các flag đã mô tả, khởi động lại backend/Admin. Sau đó vào Admin → Giáo trình mẫu → nhập hợp âm còn thiếu → xem trước bài → nhập thành bản nháp → mở bài và xuất bản. Có thể đánh dấu câu hỏi đã duyệt khi nhập để chúng hiển thị sau khi lesson được xuất bản. Không tự ghi đè bài hoặc hợp âm có sẵn.

Chạy ba terminal tại root:

```powershell
npm run dev --prefix backend
```

```powershell
npm run dev --prefix admin
```

```powershell
powershell -ExecutionPolicy Bypass -File tool/run_flutter.ps1
```

Flutter cũng có cấu hình F5 **Flutter Development (Edge + root .env)**. Sau thay đổi dart-define/.env cần chạy lại tiến trình. Khi chưa bật quyền/schema, đăng nhập Auth vẫn độc lập, còn API nội dung trả trạng thái chưa sẵn sàng; đó không phải dữ liệu mẫu bị thiếu hoặc tài khoản tự nhận Admin.

Còn cần kiểm thử thủ công: JWT hai tài khoản A/B với RLS/Data API/Storage thật; Admin upload/xuất bản → Flutter học/làm bài → reload Progress; microphone và âm thanh thiết bị thật; nhắc lịch Android/iOS. Đối chiếu Figma hiện dựa trên HTML/CSS/component công khai, chưa có so sánh ảnh chụp từng pixel do trình duyệt điều khiển chưa kết nối.
