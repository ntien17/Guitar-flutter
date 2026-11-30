# UI/UX foundation — 2026-11-15

Phạm vi ưu tiên: cleanup có chứng cứ, kiến trúc hiện hữu, token thương hiệu và shell Android. Đây là nền tảng đã kiểm thử; chưa phải hoàn tất thiết kế lại tất cả màn hình hoặc nghiệm thu Android thực tế.

## Phân loại và bảo toàn

- KEEP: Backend routes/controllers/services, Auth, Progress/offline queue, AdminApi, tất cả migrations/review SQL, tests/fixtures, assets và cấu hình local. Không sửa secrets, gates hoặc dữ liệu hosted.
- DELETE: 26 file Dart rỗng, không được tham chiếu; một `FeaturePlaceholderScreen` cũ không có caller. Danh sách chính xác trong [manifest](foundation_cleanup.json). Không xóa `.history` vì có thể chứa thay đổi chưa được Git theo dõi.
- REFACTOR: hai file `lib/navigation/` chuyển sang `lib/app/navigation/`, cập nhật imports. Giữ `core/router/app_router.dart`, entrypoints và feature `learning` để không tạo hệ thống song song hoặc phá các consumers/test hiện tại.
- ARCHIVE: README cũ lưu byte-for-byte tại `archive/README.foundation-history.md`; README chính chuyển sang hướng dẫn Android hiện hành. SQL/tài liệu Stage giữ nguyên đường dẫn để bảo toàn truy vết và các liên kết đang dùng.
- Git status trước sửa là `?? ./`: toàn dự án chưa được theo dõi trong repository cha. Không sử dụng reset/clean, không xóa dựa trên Git untracked, không commit/push.

## Design System và shell

`shared/design-tokens.json` định nghĩa màu, thang chữ/khoảng cách, radius, elevation và breakpoint. Generator không cần dependency sinh `lib/core/theme/design_tokens.dart` và `admin/src/theme/tokens.css`. `AppColors` giữ API tương thích nhưng lấy màu từ tokens. Không tự tải font qua mạng.

Flutter Material theme chuẩn hóa card/button/form; controls có touch target 48, PageContent giảm lề trên màn hình nhỏ. AppButton giữ nhãn khi đang gửi, chặn nhấn lặp; LoadingView/ErrorView/EmptyState dùng chung trong luồng Lessons/LearningData. Shell giữ bốn tab và sidebar desktop, ẩn chrome trong Auth để không chồng điều hướng. Home banner dùng palette chung.

Admin giữ nguyên components, API và luồng CRUD; thay palette cũ bằng tokens, tăng touch targets, focus rõ ràng, sidebar cuộn được và skip-link đến nội dung chính. Không đổi AuthProvider hoặc gọi database từ UI.

Chưa chuyển mọi spacing/font hardcode trong từng feature sang tokens; chưa có bộ AppHeader/LessonCard/Dialog dùng chung hoàn chỉnh, chưa thêm dark mode và chưa thiết kế lại toàn bộ Player/Practice/Progress/Profile. Dùng Material components hiện có thay vì tạo wrappers chưa được sử dụng. Không đánh dấu Phase 3–4 DONE.

## Lỗi thực tế đã sửa

1. URL Android truyền qua helper bị `.env` localhost ghi đè: explicit URL nay ưu tiên; emulator mặc định 10.0.2.2, thiết bị khác cần URL rõ ràng. Export vẫn chỉ allowlist public configuration.
2. Progress lifecycle `fireImmediately` phát `notifyListeners` ngay lúc provider đang khởi tạo: cập nhật owner đồng bộ để vô hiệu phiên cũ, trì hoãn notification một microtask và bỏ qua switch đã lỗi thời/disposed. Không đổi DTO, clock, queue hoặc thuật toán credit.

## Kiểm tra và giới hạn

- `flutter pub get`: PASS; không upgrade dependency chủ động.
- `flutter analyze`: PASS, không có issues sau sửa.
- Flutter targeted Auth/shell/Lessons/config/Progress: 49/49 PASS; bao gồm 320/412/1200 px với text scale 150%, lỗi mạng/empty, private image và persistence qua mock. Không phải hosted acceptance.
- Lesson Player: 6/6 PASS (năm block, private image retry, quiz, practice/reset UUID, legacy Markdown); tổng Flutter targeted 55/55.
- `node tool/generate_design_tokens.mjs --check`: PASS, Dart/CSS khớp nguồn token chung.
- Admin typecheck/build: PASS; tests shell/lessons/content editor 34/34 PASS (jsdom/mock).
- Backend typecheck/build: PASS; targeted Auth/lesson management/progress 21/21 PASS (mock); Backend Development đang chạy trả Health HTTP 200.
- Android debug build: BLOCKED, Flutter báo `No Android SDK found`. `flutter devices` chỉ có Windows/Edge; Android Runtime BLOCKED. Không cài SDK hay thay cấu hình hệ thống tự động.
- Chưa nghiệm thu UI bằng browser hoặc thiết bị Android; chưa có credentials test để khẳng định luồng hosted login → học → lưu progress PASS.

## File thay đổi

- Thêm: `shared/design-tokens.json`, `tool/generate_design_tokens.mjs`, `lib/core/theme/design_tokens.dart`, `admin/src/theme/tokens.css`, `lib/shared/widgets/empty_state.dart`, tài liệu này, `foundation_cleanup.json`, README archive.
- Chuyển: `lib/navigation/{app_shell,design_frame}.dart` → `lib/app/navigation/`; sửa `lib/core/router/app_router.dart`.
- Sửa: `lib/core/constants/app_colors.dart`, `lib/core/theme/app_theme.dart`; widgets `page_content`, `learning_ui`, `app_button`, `loading_view`, `error_view`; `auth_form_screen.dart`, `lesson_list_screen.dart`, `course_banner.dart`, `progress_service.dart`.
- Sửa: `admin/src/styles.css`, `admin/src/components/AdminShell.tsx`, `tool/flutter_dev_config.dart`, `tool/run_flutter.ps1`, `test/auth_widget_test.dart`, `test/flutter_dev_config_test.dart`, `test/progress_persistence_test.dart`, README root.
- Xóa: 27 đường dẫn đã liệt kê trong manifest. Không xóa test, SQL, assets hoặc dữ liệu người dùng.

## Bước tiếp theo

Cài Android SDK/JDK và mở emulator, chạy lệnh README với tài khoản test. Nghiệm thu shell/Auth/Lessons trên thiết bị trước khi tiếp tục chuẩn hóa layout Player/Practice/Progress. Tiếp tục dùng API acceptance script hiện có cho hosted verification; không thay mock bằng kết luận tích hợp thật.
