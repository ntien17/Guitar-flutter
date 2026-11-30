# Guitar Learning

MVP hiện có Flutter học từng bước, trắc nghiệm chấm trên server, Progress, Favorites, thư viện hợp âm/bài hát và công cụ luyện tập; React Admin quản lý Lessons/Media/Exercises và trạng thái tài khoản. Các nghiệp vụ dùng REST API và Supabase thật. Xem [cách chạy và kích hoạt Development](docs/mvp_development.md), [API MVP](backend/docs/mvp_api.md). Schema/bucket/Admin vẫn cần phê duyệt; không có migration tự chạy. Chạy bình thường bằng `npm run dev --prefix backend` và `npm run dev --prefix admin`.

Tài liệu [Giai đoạn 3](docs/stage3_application.md) và entrypoint `dev:mock` được giữ cho kiểm thử riêng, không thay thế kết nối thật của MVP. Các mốc dưới đây là lịch sử triển khai.

Giai đoạn 2 đã nối Profile và Reminders qua Flutter → Express → Supabase bằng JWT người dùng. Xem [hướng dẫn chạy, danh sách file và nghiệm thu](docs/stage2_profile_reminders.md), [backend](backend/README.md) và [API](backend/docs/api.md). Supabase Auth SDK tiếp tục quản lý phiên; chưa áp dụng migration A/v4 hoặc thay đổi database. Các đoạn Milestone bên dưới là lịch sử Foundation/Auth trước giai đoạn này.

Milestone 2 Phần B đã có mã Auth email/password, recovery PKCE, session và
route guard. Edge chạy bằng dart-define; migration Development và integration
email/account vẫn chưa được xác nhận. Xem [báo cáo Auth và hướng dẫn Dashboard](docs/milestone_2_part_b.md).

Phát triển Web-first: Microsoft Edge → Android → iOS. Windows Desktop tạm
thời ngoài phạm vi; không cần Visual Studio C++. Giữ nguyên các nền tảng.

Milestone 1: giao diện tiếng Việt, Material 3, Riverpod, go_router và bốn tab.
Home sử dụng dữ liệu minh họa có nhãn mock. Các tính năng còn lại hiển thị
trang sắp ra mắt; chưa khởi tạo Supabase, audio hoặc thông báo.

Milestone 2 Phần A: khởi tạo Supabase tùy theo dart-define, hiển thị trạng thái
thiếu/sai cấu hình và chuẩn bị migration profiles/RLS. Chưa triển khai Auth/Profile
và chưa chạy migration trên database thật. Xem [hướng dẫn cấu hình và migration](docs/milestone_2_part_a.md).

Báo cáo khảo sát, danh sách thay đổi và giới hạn xác minh:
[docs/web_first.md](docs/web_first.md). Báo cáo khảo sát lần đầu được giữ tại
[docs/milestone_1.md](docs/milestone_1.md).

Chạy trong thư mục dự án với Flutter SDK có quyền truy cập cache:

```powershell
flutter pub get
dart format lib test
flutter analyze
flutter test
flutter build web
flutter run -d edge --web-port 7357
```

Không cần `.env` để chạy Foundation. Kết quả kiểm tra và giới hạn nền tảng
được cập nhật trong báo cáo Web-first.
Không đóng gói `.env` hoặc service role key vào ứng dụng.

Cấu trúc feature đã có (bao gồm các phần dành cho milestone tiếp theo):

```text
lib/
├── main.dart                                  # Supabase bootstrap, initial auth link và ProviderScope; không khởi động phần cứng
├── app.dart                                   # MaterialApp.router kết nối AppTheme và AppRouter
│
├── core/
│   ├── constants/
│   │   ├── app_colors.dart                    # Mã màu chủ đạo, màu cấp độ, gradient
│   │   └── app_constants.dart                 # Supabase URL/AnonKey, tần số chuẩn 6 dây đàn (E2..E4)
│   ├── theme/
│   │   └── app_theme.dart                     # Cấu hình ThemeData, TextTheme, InputDecorationTheme
│   ├── router/
│   │   └── app_router.dart                    # GoRouter, Auth Guard và StatefulShellRoute
│   └── utils/
│       ├── validators.dart                    # Kiểm tra email, số điện thoại, mật khẩu
│       └── formatters.dart                    # Format giây -> "15 phút 32 giây", format ngày tháng
│
├── shared/
│   ├── widgets/
│   │   ├── app_button.dart                    # Nút bấm chuẩn bo góc, hỗ trợ trạng thái loading
│   │   ├── loading_view.dart                  # Shimmer / CircularProgressIndicator
│   │   └── error_view.dart                    # Giao diện báo lỗi kèm nút Thử lại
│   └── models/
│       └── difficulty_level.dart              # Enum: basic (Cơ bản/Dễ), intermediate (Trung cấp), advanced (Nâng cao/Khó)
│
├── features/
│   ├── auth/                                  # [Màn hình 1] Đăng nhập, Đăng ký, Google Auth
│   │   ├── screens/ (login_screen.dart, register_screen.dart)
│   │   ├── widgets/ (auth_text_field.dart, social_login_button.dart)
│   │   └── services/ (auth_service.dart)
│   ├── home/                                  # [Màn hình 2] Trang chủ, Banner khóa học, Grid tiện ích
│   │   ├── screens/ (home_screen.dart)
│   │   └── widgets/ (course_banner.dart, feature_grid.dart, home_progress_card.dart)
│   ├── learning/                              # [Màn hình 3] Quản lý bài học guitar theo chủ đề & cấp độ
│   │   ├── screens/ (lesson_list_screen.dart, lesson_detail_screen.dart)
│   │   ├── models/ (lesson_model.dart)
│   │   └── services/ (lesson_service.dart)
│   ├── chords/                                # [Màn hình 4] Thư viện & Tra cứu hợp âm
│   │   ├── screens/ (chord_library_screen.dart, chord_detail_sheet.dart)
│   │   ├── models/ (chord_model.dart)
│   │   ├── widgets/ (chord_diagram_painter.dart) # CustomPaint vẽ sơ đồ bấm & vị trí ngón tay
│   │   └── services/ (chord_service.dart)
│   ├── practice/                              # [Màn hình 7, 8, 10] Metronome, Guitar Tuner, Phiên luyện tập
│   │   ├── screens/ (metronome_screen.dart, tuner_screen.dart, practice_session_screen.dart)
│   │   ├── widgets/ (bpm_dial.dart, headstock_widget.dart, pitch_meter.dart)
│   │   ├── models/ (practice_session_model.dart, guitar_string_note.dart)
│   │   └── services/ (metronome_service.dart, tuner_dsp_service.dart, session_service.dart)
│   ├── songs/                                 # [Màn hình 5] Thư viện bài hát đệm hát
│   │   ├── screens/ (song_library_screen.dart, song_detail_screen.dart)
│   │   ├── models/ (song_model.dart)
│   │   └── services/ (song_service.dart)
│   ├── exercises/                             # [Màn hình 9] Bài tập tương tác (Chuyển hợp âm, Nhận biết)
│   │   ├── screens/ (interactive_exercise_screen.dart)
│   │   ├── models/ (exercise_question_model.dart)
│   │   └── services/ (exercise_service.dart)
│   ├── progress/                              # [Màn hình 11] Thống kê tiến độ (fl_chart)
│   │   ├── screens/ (progress_stats_screen.dart)
│   │   ├── models/ (progress_summary_model.dart)
│   │   └── services/ (progress_service.dart)
│   ├── favorites/                             # [Màn hình 6] Tìm kiếm đa năng & Quản lý Yêu thích
│   │   ├── screens/ (search_favorites_screen.dart)
│   │   ├── models/ (favorite_item_model.dart)
│   │   └── services/ (favorite_service.dart)
│   ├── reminders/                             # [Màn hình 12] Nhắc nhở luyện tập
│   │   ├── screens/ (reminder_settings_screen.dart)
│   │   ├── models/ (reminder_config_model.dart)
│   │   └── services/ (notification_service.dart)
│   └── profile/                               # Hồ sơ cá nhân & Cài đặt tài khoản
│       ├── screens/ (profile_screen.dart, edit_profile_screen.dart)
│       ├── models/ (user_profile_model.dart)
│       └── services/ (profile_service.dart)
│
└── navigation/
    └── app_shell.dart                         # Scaffold chứa NavigationBar 4 tab
```
