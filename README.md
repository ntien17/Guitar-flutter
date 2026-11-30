# Guitar Learning

Ứng dụng học và luyện tập guitar đệm hát gồm 3 thành phần:

- **Flutter App** (thư mục gốc): Ứng dụng cho người học (ưu tiên Android, hỗ trợ Web).
- **React Admin** ([admin/README.md](admin/README.md)): Trang quản trị bài học, hợp âm/thế bấm, bài hát và media.
- **Express Backend** ([backend/README.md](backend/README.md)): REST API dùng Express 5 + TypeScript kết nối Supabase Auth, PostgreSQL và private Storage.

---

## Tính năng chính (Flutter App)

- **Khám phá & Thư viện hợp âm:** Tra cứu hợp âm, xem sơ đồ thế bấm chuẩn và các thế bấm thay thế.
- **Thư viện bài hát:** Xem lời bài hát kèm hợp âm, chuyển tone/capo và xem nhanh thế bấm.
- **Công cụ luyện tập:**
  - **Định âm (Guitar Tuner):** Thu âm liên tục qua microphone, tự động nhận diện 6 dây (`E4`, `B3`, `G3`, `D3`, `A2`, `E2`) trong ngưỡng `±20 Hz`, hiển thị biểu đồ dao động âm thanh thực, thước đo `-50 .. 0 .. +50`, tùy chọn ngưỡng chuẩn (`±0.5 / ±1.2 / ±2.0 Hz`) và chạm vào từng dây để nghe âm thanh mẫu.
  - **Metronome:** Máy đếm nhịp hỗ trợ luyện tiết tấu.
- **Hồ sơ, Tiến độ & Nhắc nhở:** Lưu phiên tập, thống kê luyện tập và nhắc lịch học.

---

## Yêu cầu môi trường

- **Flutter SDK** (`>= 3.6.0` Dart SDK, đã kiểm thử trên Flutter `3.44.9`)
- **Android SDK / JDK** (nếu chạy hoặc build Android)
- **Node.js 24 LTS** và `npm` (cho `backend/` và `admin/`)

---

## Cấu hình môi trường (`.env`)

Sao chép `.env.example` thành `.env` tại thư mục gốc và điền thông tin public của dự án Supabase:

```powershell
Copy-Item .env.example .env
```

Các biến trong `.env`:

| Biến | Mô tả |
| --- | --- |
| `SUPABASE_URL` | URL dự án Supabase |
| `SUPABASE_PUBLISHABLE_KEY` | Publishable key (hoặc `SUPABASE_ANON_KEY`) |
| `API_BASE_URL` | URL Backend API (mặc định `http://localhost:3000`) |

> **Bảo mật:** Không commit `.env`, `.dart_tool/flutter_dev.public.json`, keystore (`*.jks`, `*.keystore`) hoặc `SUPABASE_ADMIN_KEY` / `service_role` key vào Flutter/Git.

---

## Chạy Development

Mở **3 terminal PowerShell** tại thư mục gốc `guitarleaning` (khởi động **Backend** trước):

| Dịch vụ | Lệnh | Địa chỉ mặc định |
| --- | --- | --- |
| Backend | `powershell -NoProfile -File .\tool\run_development.ps1 -Service Backend` | `http://127.0.0.1:3000` |
| React Admin | `powershell -NoProfile -File .\tool\run_development.ps1 -Service Admin` | `http://127.0.0.1:5173` |
| Flutter Web (Edge) | `powershell -NoProfile -File .\tool\run_development.ps1 -Service Flutter` | `http://localhost:8080` |

Kiểm tra nhanh trạng thái cổng (`3000`, `5173`, `8080`):

```powershell
powershell -NoProfile -File .\tool\run_development.ps1 -Service Status
```

### Chạy Flutter trên Android / Thiết bị thật

```powershell
flutter pub get
# Emulator (mặc định gọi Backend qua http://10.0.2.2:3000)
powershell -File tool/run_flutter.ps1 -Device emulator-5554

# Thiết bị Android thật (truyền IP LAN của máy chạy Backend)
powershell -File tool/run_flutter.ps1 -Device <device-id> -ApiBaseUrl http://<LAN-IP>:3000

# Web trên Edge
powershell -File tool/run_flutter.ps1 -Device edge -WebPort 8080


```

### Chạy Flutter trên Web 

# Backend
powershell -NoProfile -File .\tool\run_development.ps1 -Service Backend

# Admin
powershell -NoProfile -File .\tool\run_development.ps1 -Service Admin

# Flutter
powershell -NoProfile -File .\tool\run_development.ps1 -Service Flutter

# Kiểm tra trạng thái
powershell -NoProfile -File .\tool\run_development.ps1 -Service Status

> Lưu ý: Sử dụng `tool/run_flutter.ps1` hoặc `tool/run_development.ps1` để tự động nạp `.env` vào `--dart-define-from-file`; tránh chạy `flutter run` trần vì sẽ thiếu cấu hình API/Supabase.

---

## Kiểm thử & Build Deploy (Flutter)

```powershell
# Phân tích mã nguồn & chạy unit test
flutter analyze
flutter test

# Chuẩn bị dart-defines công khai & build Android APK
powershell -File tool/run_flutter.ps1 -Device emulator-5554 -PrepareOnly
flutter build apk --debug --dart-define-from-file=.dart_tool/flutter_dev.public.json
flutter build apk --release --dart-define-from-file=.dart_tool/flutter_dev.public.json

# Build Flutter Web
flutter build web --release --dart-define-from-file=.dart_tool/flutter_dev.public.json
```

---

## Cấu trúc thư mục

- `lib/app/`: Khởi tạo app và điều hướng responsive (`lib/main.dart`, `lib/app.dart`).
- `lib/core/`: Cấu hình, router, API client, theme và dịch vụ nền tảng (microphone, audio, notifications).
- `lib/features/`: Auth, Home, Learning, Practice (Tuner, Metronome), Progress, Profile.
- `lib/shared/`: Widget và UI dùng chung.
- `admin/`: Ứng dụng quản trị React + TypeScript + Vite ([xem README](admin/README.md)).
- `backend/`: REST API Express + TypeScript ([xem README](backend/README.md)).
- `shared/design-tokens.json`: Design tokens dùng chung (`node tool/generate_design_tokens.mjs` để sinh Dart/CSS).
- `supabase/`: Tài liệu và SQL tham chiếu/review schema.
- `docs/`: Tài liệu thiết kế và nghiệm thu các giai đoạn.
