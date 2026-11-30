# Guitar Learning — Web-first

> Cập nhật Auth: [Milestone 2 Phần B](milestone_2_part_b.md). Các mục kiểm tra
> Foundation bên dưới không thay thế kiểm tra tích hợp tài khoản/email thật.

> Trạng thái mới: [Milestone 2 Phần A](milestone_2_part_a.md) bổ sung bootstrap
> Supabase theo dart-define và migration profiles/RLS. Các mục "chưa khởi tạo"
> trong báo cáo kiểm tra ngày 09/11 dưới đây mô tả Foundation trước Phần A.

Ưu tiên Edge (Flutter Web), sau đó Android cho mobile/phần cứng; giữ tương thích iOS để triển khai sau. Giữ tất cả thư mục nền tảng. Windows Desktop chưa triển khai và không yêu cầu Visual Studio C++.

## Chạy và kiểm tra

```powershell
flutter pub get
dart format lib test
flutter analyze
flutter test
flutter build web
flutter run -d edge --web-port 7357
```

Cổng cố định giúp chuẩn bị cấu hình redirect Supabase. Hiện ứng dụng dùng hash routing (`/#/explore`, `/#/lessons`) nên refresh link feature không cần rewrite server. Push feature cập nhật URL; link trực tiếp có Back fallback về Khám phá. Các tab giữ trạng thái qua StatefulShellRoute.

Để chạy widget/unit tests bằng engine trình duyệt Edge:

```powershell
$env:CHROME_EXECUTABLE = 'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe'
flutter test --platform chrome
```

Tên test platform của Flutter là `chrome`; biến trên chọn executable Edge Chromium. Đây là browser tests tự động, khác với kiểm tra tương tác thủ công bằng Edge.

## Rà soát dependencies

Đọc `pubspec.yaml` và mã nguồn của các phiên bản đã resolve trong Pub cache. Không nâng major version hoặc xóa dependency/code có sẵn trong lần rà soát này. Cột Web chỉ mô tả khả năng của package; không có nghĩa mọi tính năng sản phẩm đã được triển khai hoặc kiểm thử phần cứng.

| Dependency | Phiên bản resolve | Web / lưu ý |
|---|---|---|
| cupertino_icons | 1.0.9 | Font icon cho widget thích ứng iOS/Web; bổ sung sau cảnh báo thiếu font khi build. |
| flutter_dotenv | 5.2.1 | Đọc asset trên Flutter; Foundation không dùng và không đóng gói `.env`. |
| flutter_riverpod | 2.6.1 | Dùng được trên Web; đang quản lý router. |
| go_router | 14.8.1 | Có Web routing; cần kiểm tra URL, refresh, Back/Forward. |
| supabase_flutter | 2.18.3 | Khai báo Web; SDK có xử lý callback/session cho trình duyệt. Auth ứng dụng chưa triển khai. |
| record | 5.2.1 | Có record_web 1.3.0 và API stream PCM16; tuner Web chưa xác minh nên factory trả trạng thái không hỗ trợ. |
| fftea | 1.5.0+1 | DSP Dart; chưa dùng trong luồng Foundation. |
| permission_handler | 11.4.0 | Có permission_handler_html; không đồng nghĩa mọi quyền mobile có Web tương đương. Chưa gọi từ UI. |
| just_audio | 0.9.46 | Có just_audio_web; chưa được ứng dụng dùng. |
| audioplayers | 6.8.1 | Có audioplayers_web; click audio qua interface, chỉ khởi tạo khi người dùng Start. Chưa có assets click thực. |
| fl_chart | 0.69.2 | Widget Flutter dùng được trên Web; chưa có thống kê thật. |
| flutter_local_notifications | 17.2.4 | Không có Web implementation. Chỉ import trong adapter native; Web từ chối lập lịch rõ ràng. |
| timezone | 0.9.4 | Core/data dùng Dart; không dùng browser-specific loader hoặc dart:io loader trong mã chung. |
| intl | 0.19.0 | Dart, dùng được trên Web. |
| google_fonts | 6.3.3 | Có hỗ trợ Web; Foundation không tải font mạng. |
| cached_network_image | 3.4.1 | Có cached_network_image_web; cache browser khác cache file native; Foundation chưa dùng ảnh mạng. |
| flutter_test / flutter_lints | SDK / 5.0.0 | Dev tools, không phải runtime phần cứng. |

## Ranh giới nền tảng

- `core/platform/microphone_input.dart`: mono PCM16 contract cho DSP. Factory conditional import chọn Record adapter cho Android/iOS; Web trả UnsupportedError kèm lý do. Không phát pitch giả.
- `core/platform/click_audio.dart`: contract ClickAudio và adapter audioplayers dùng được trên native/Web. Metronome nhận audio qua constructor; không khởi tạo plugin lúc tạo notifier. Assets phải là file thật trước khi mở tính năng; browser có autoplay policy và throttling timer ở tab nền. Chưa xác nhận độ ổn định nhịp.
- `core/platform/reminder_scheduler.dart`: contract lập lịch. Factory conditional import loại plugin notifications khỏi luồng Web. Web trả UnsupportedError, không trả thành công giả. Facade NotificationService giữ API cũ.
- Mã dùng chung không import `dart:io`. Các service chưa được khởi động bởi Foundation. Không xin quyền microphone/notification khi mở Home.

## Responsive và phạm vi kiểm tra

PageContent giới hạn nội dung ở 920px, có scroll; feature grid chuyển 1/2/3 cột theo chiều rộng khả dụng. Widget tests kiểm tra bốn tab ở 320×640, 412×915, 1200×900 và cỡ chữ 150%, mock labels, giữ vị trí cuộn, click feature, URL, Back, link trực tiếp và trang không tồn tại.

Widget tests không thay thế đo pitch/audio trên thiết bị thật hoặc kiểm tra browser Back/Forward và refresh thủ công.

## Kết quả xác minh ngày 09/11/2026

| Kiểm tra | Kết quả |
|---|---|
| SDK | Flutter 3.44.9 stable, Dart 3.12.2. |
| `flutter pub get` | Thành công; lockfile đã resolve, thêm cupertino_icons 1.0.9. |
| `dart format lib test` | Thành công, 77 file được xử lý. |
| `flutter analyze` | No issues found sau khi sửa 3 lint trong adapter mới. |
| `flutter test` | 12 pass, 1 Web-only skip. Bao gồm Home, 4 tab, feature routes, URL, direct links, Back, scroll, responsive/cỡ chữ 150% và lỗi service không hỗ trợ. |
| `flutter build web` | Build cuối thành công (67,5 giây), Wasm dry run thành công. Cảnh báo thiếu Cupertino font đã hết sau khi bổ sung font. |
| `flutter devices` | Edge 157.0.4341.42 và Windows; chưa có Android kết nối. |
| `flutter run -d edge --web-port 7357` | Đã khởi chạy debug và kết nối VM Service. Log xác nhận `Starting application from main method ... web_entrypoint.dart`. |
| `flutter test --platform chrome` với executable Edge | Chưa có kết quả pass; trình biên dịch hoàn tất và Edge headless mở được, nhưng runner đứng ở tải suite đầu. Đã thử log verbose để phân biệt bước compile với bước chạy suite; dừng lần chạy không tiến triển, không tính là pass. |
| Kiểm tra thủ công trong Edge | Chưa hoàn tất: công cụ UI automation không có browser/session kết nối với cửa sổ Edge do Flutter mở. Không khẳng định đã bấm Back/Forward hoặc refresh bằng trình duyệt. |
| Android / iOS hardware | Chưa chạy thiết bị; chưa kiểm tra pitch, audio timing, microphone hoặc lịch thông báo. |

Build và khởi động Web đã được xác minh qua CLI. Khi dừng browser test không tiến triển, runner báo `Connection closed before test suite loaded` / `Some tests failed`; đây là lỗi tải suite khi phiên bị ngắt, không phải kết quả assertion của widget. Trước khi coi kiểm thử Web là hoàn tất, cần xử lý test harness Edge headless hoặc kiểm tra trực tiếp Home, 4 tab, mở feature, browser Back/Forward và refresh các hash URL trên Edge. Không đồng nhất log khởi chạy `main` với việc đã kiểm tra trực quan mọi màn hình.

Log chẩn đoán cục bộ ở `build/edge_test.log` và `build/edge_run.log` (không commit build artifacts). Một số lệnh VM Service private stream của debugger báo `Method not found`; ứng dụng vẫn tiếp tục tới main. Chưa sửa SDK hoặc cài Visual Studio để xử lý các chẩn đoán công cụ này.

## Chuẩn bị Milestone 2 (chưa triển khai)

Auth screens/services hiện còn rỗng. Foundation chưa gọi Supabase.initialize, chưa có auth guard hoặc route đăng nhập/callback. Vì vậy chưa thể kiểm thử đăng nhập/đăng ký/khôi phục mật khẩu, phiên sau reload, logout hay chuyển trang sau đăng nhập bằng tài khoản thật.

Khi bắt đầu Milestone 2:

1. Dùng URL và anon/publishable key do người dùng cung cấp qua dart-define. Không service role, không mật khẩu trong database ứng dụng, không log token.
2. Khởi tạo Supabase và xử lý session/callback trước khi router đổi URL. Dùng auth state provider để cập nhật redirect; không tạo lại router khi refresh token, tránh redirect loop.
3. Cho Home/nội dung công khai truy cập được, guard trang cá nhân khi đã triển khai. Lưu đích nội bộ hợp lệ để quay lại sau login; không redirect tới URL ngoài ứng dụng từ query tùy ý.
4. Thiết lập Site URL và redirect allowlist trong Supabase theo môi trường. Dev dự kiến `http://localhost:7357/`; xác nhận chính xác URL gửi trong auth flow trước khi cấu hình dashboard. Không thay đổi dashboard tự động trong Foundation.
5. Viết và chạy test login thành công/thất bại, xác nhận email, quên mật khẩu, PKCE callback, callback lỗi/hết hạn, reload phiên, logout, link được bảo vệ và Back/Forward. Backend thật, migrations, RLS và Android deep link sẽ được kiểm tra riêng.

Nguồn chính thức: [Flutter Web và Edge](https://docs.flutter.dev/platform-integration/web/setup), [Supabase redirect URLs](https://supabase.com/docs/guides/auth/redirect-urls), [Supabase Flutter SDK](https://github.com/supabase/supabase-flutter/tree/main/packages/supabase_flutter). Khả năng package cụ thể được đối chiếu với mã phiên bản trong Pub cache, không suy từ phiên bản mới nhất.
