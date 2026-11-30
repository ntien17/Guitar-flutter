# Stage 6.1 — Edge UI runtime

Chạy `powershell -File tool/run_flutter.ps1 -Device edge -WebPort 8080 -ApiBaseUrl http://localhost:3000`.
URL nghiệm thu: http://localhost:8080. Backend: http://127.0.0.1:3000.

Backend Development đã restart để nhận thêm CORS localhost/127.0.0.1:8080; không đổi gates hoặc secrets. Health HTTP 200, CORS trả origin đúng, Lessons thiếu JWT trả 401. Không dùng kết quả này thay thế nghiệm thu có session.

LessonCard dùng chung cho Home recommendations và catalogue, giữ private image provider. Pagination wrap tránh ép một hàng trên mobile. Detail/Player bắt đầu dùng spacing/color/radius tokens; logic quiz, practice, clock và offline queue giữ nguyên. Shell bốn tab/sidebar và Auth không chồng navigation kế thừa foundation hiện tại. Chưa thiết kế lại toàn bộ Practice, Metronome, Progress, Profile hoặc thêm Continue Learning mới.

Source review: Auth form cuộn được; Home/Practice shortcuts và Progress dùng API; Detail có CTA bắt đầu; Player có navigation bước, completion/sync và năm loại block. Các màn hình này cần nghiệm thu hình ảnh và thao tác thực tế; chưa có phiên browser điều khiển (inventory rỗng) hoặc credentials test trong lượt này.

Targeted widget tests shell/Lessons/Player: 33/33 PASS, gồm 320/360/390/412/768/1200 px và text scale 150%. Flutter analyze sạch. Đây là mocked/widget evidence, không phải hosted acceptance.

Kiểm thử thủ công: login A → Home/Khám phá → tìm/lọc → chi tiết/ảnh → học từng block → lưu → Progress refresh; logout → B đối chiếu dữ liệu riêng; C bị từ chối. Mở DevTools kiểm tra viewport 360/390/768/1200. Không gửi token/password trong báo lỗi.

Files: backend/.env (CORS local), lib/features/learning/widgets/lesson_card.dart, learning/screens/{lesson_list_screen,lesson_detail_screen,lesson_player_screen}.dart, home/screens/home_screen.dart, test/widget_test.dart và tài liệu này. Không sửa schema/RLS/RPC, Auth hoặc Progress business logic.
