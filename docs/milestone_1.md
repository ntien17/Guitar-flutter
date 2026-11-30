# Milestone 1 — Foundation

> Báo cáo khảo sát/triển khai ban đầu. Chiến lược hiện tại và kết quả kiểm tra
> mới nằm tại [web_first.md](web_first.md); các hạn chế SDK bên dưới là lịch sử
> của phiên đầu, không thay cho kết quả xác minh Web-first.

## Khảo sát trước thay đổi

- Workspace: `E:\TLHT_DH_TAYNGUYEN\LTDD-Fluter-7-8-2026\guitarleaning`.
- SDK metadata trên máy: Flutter 3.44.9 stable, Dart 3.12.2. Lệnh xác nhận phiên bản chưa chạy được do Flutter cần ghi cache ngoài workspace.
- Có Android, iOS, web, Linux, macOS, Windows; giữ nguyên tất cả nền tảng.
- 62 file Dart trong lib: 55 file rỗng và 7 file có nội dung. Entry point vẫn là Counter; test mặc định import sai tên package (`guitarleaning` thay vì `guitar_learning`).
- Mã tùy chỉnh cần giữ: bảng màu, tần số dây chuẩn, chord painter, metronome service, tuner DSP service, notification service. Các service chưa kết nối với UI.
- Không có assets hoặc migrations. Pubspec khai báo audio và thư mục ảnh chưa tồn tại, đồng thời đóng gói `.env`.
- Có `.env` cục bộ; không đọc/in giá trị, không sửa hoặc đóng gói file này. Supabase trong mã nguồn mới chỉ có chuỗi placeholder.
- Android manifest có các quyền nằm ngoài phần tử gốc, cần sửa XML.
- Git root được tìm thấy tại `E:/`; dự án hiện là nội dung untracked của repository cha. Không stage, commit, reset hoặc sửa repository cha.

## Quyết định kiến trúc

Giữ cấu trúc feature-first hiện có: `core`, `features`, `shared`, `navigation`, cùng `app.dart`. Không di chuyển hàng loạt các file rỗng do người dùng tạo. Các tầng data/domain sẽ được bổ sung khi có chức năng thực tế ở các milestone sau.

Foundation sử dụng Riverpod quản lý vòng đời GoRouter; StatefulShellRoute giữ navigator và trạng thái từng tab. Feature mở bằng push để có thể quay lại vị trí trước đó. Back từ tab phụ trở về Home.

Giữ các dependency đã có nhằm bảo toàn mã hiện hữu; chỉ bổ sung `flutter_test` và `flutter_lints` đang thiếu. Chưa nâng cấp thư viện audio, notifications hay Supabase trong mốc này. Các thư viện này vẫn cần được đánh giá tương thích khi có thể chạy pub/build.

## Thay đổi

- Thay Counter trong `main.dart` bằng ProviderScope và GuitarLearningApp.
- Điền các file sẵn có: app, router, theme, shell, Home, các widget Home, Favorites và Profile.
- Thêm catalog điều hướng, Explore, PageContent và trang placeholder tái sử dụng.
- Theme Material 3: primary #087F68, dark green #064E45, background #F6FAF8, surface trắng, text #17312D.
- Home tiếng Việt với banner học tập, tiến độ mẫu, danh mục công cụ và mẹo luyện đàn. Mọi chỉ số minh họa đều ghi rõ mock, không lưu hoặc gửi backend.
- Bốn tab Trang chủ / Khám phá / Yêu thích / Cá nhân. Feature chưa triển khai ghi rõ milestone dự kiến.
- Sửa quyền trong Android manifest, tên hiển thị Android/web và màu web manifest.
- Bật core library desugaring trong Android Gradle theo yêu cầu của dependency notifications đã có; chưa xác minh tải dependency hoặc build.
- Bỏ khai báo assets không tồn tại và `.env`; bổ sung ignore cho cấu hình cục bộ, signing key. Giữ nguyên file `.env`.
- Thay URL/key giả bằng String.fromEnvironment; không khởi tạo Supabase trong Foundation. `.env.example` chỉ mô tả tên biến cho Milestone 2.
- Thay test Counter bằng kiểm tra Home/mock, bốn tab, Back, các feature route, giữ scroll và ba kích thước màn hình.
- Không xóa file/thư mục nền tảng hoặc mã feature do người dùng tạo.

## Kiểm tra và giới hạn

Chưa thể xác nhận Milestone 1 hoàn thành ở mức chạy được. `flutter --version` và `flutter analyze` bị kẹt do launcher cần ghi `C:\flutter\bin\cache` ngoài workspace. Yêu cầu chạy với quyền bổ sung đã bị từ chối. Không né quyền bằng cách gọi trực tiếp executable SDK.

Vì cùng hạn chế SDK, chưa thực hiện pub get, dart format, flutter test hay build Android. Không khẳng định test pass, giao diện đã được chạy hoặc APK đã build thành công. Lockfile giữ nguyên cho đến khi chạy được pub get. Các test đã viết cần được chạy để xác nhận điều hướng, Back và responsive trên Flutter thực tế.

Kiểm tra tĩnh bằng đọc mã: đường dẫn import tương đối, catalog route không trùng, không còn Counter trong main/test, assets không tồn tại không còn được khai báo. Android manifest được kiểm tra XML sau sửa và web manifest được kiểm tra JSON bằng PowerShell.

## Cách hoàn tất xác minh

Chạy từ thư mục dự án khi Flutter có quyền dùng cache SDK:

```powershell
flutter --version
flutter pub get
dart format lib test
flutter analyze
flutter test
flutter build apk --debug
flutter devices
flutter run -d <android-device-id>
```

Trên thiết bị, kiểm tra Home, đổi tab, cuộn rồi đổi tab trở lại, mở feature và Back, Back từ tab phụ, xoay màn hình và cỡ chữ lớn. Foundation không cần mạng hay thông tin Supabase. Các tính năng âm thanh, microphone, thông báo và backend chưa được kích hoạt.

Sau khi Foundation được xác minh mới chuyển Milestone 2: Supabase initialization, migrations/RLS, Auth và Profile. Chưa tạo hoặc chạy migration trong Milestone 1.
