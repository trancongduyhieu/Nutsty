# Đưa Nutsty lên Microsoft Store (MSIX)

Bản Windows có hai dạng, build từ cùng một lần PyInstaller trong `.github/workflows/release.yml`:

| Bản | File | Ai ký | Ai cập nhật |
| :--- | :--- | :--- | :--- |
| Portable | `Nutsty_Windows_Portable.zip` | không ký (SmartScreen sẽ cảnh báo) | trình cập nhật trong app |
| Microsoft Store | `Nutsty_Windows_Store.msix` | Store tự ký khi nhận gói | Microsoft Store |

Các bước cần đăng nhập tài khoản Microsoft dưới đây là bạn tự làm.

## 1. Đăng ký tài khoản nhà phát triển cá nhân (miễn phí)

1. Mở https://storedeveloper.microsoft.com, chọn đăng ký với tư cách **Individual (cá nhân)**.
2. Đăng nhập bằng tài khoản Microsoft cá nhân của bạn và điền thông tin. Microsoft có thể yêu cầu xác minh danh tính (giấy tờ + ảnh chụp); làm theo hướng dẫn trên trang.
3. Khi xong, bạn vào được Partner Center: https://partner.microsoft.com/dashboard/apps-and-games/overview

## 2. Đặt trước tên ứng dụng

1. Trong Partner Center: **Apps and games → New product → MSIX or PWA app**.
2. Gõ tên **Nutsty** rồi **Reserve product name**.
3. Nếu tên "Nutsty" đã có người giữ, đặt tên khác (ví dụ "Nutsty Music") và báo lại: thẻ `DisplayName` trong `packaging/windows/msix/AppxManifest.xml.in` phải trùng đúng tên đã đặt, nếu không Store từ chối gói.

## 3. Lấy Identity Name và Publisher cho manifest

1. Mở app vừa tạo → **Product management → Product identity**.
2. Chép ba giá trị:
   - `Package/Identity/Name` (dạng `12345TenBan.Nutsty`)
   - `Package/Identity/Publisher` (dạng `CN=XXXXXXXX-XXXX-XXXX-XXXX-XXXXXXXXXXXX`)
   - `Package/Properties/PublisherDisplayName` (tên nhà phát triển của bạn)
3. Đưa vào biến của repo GitHub (không phải secret, vì các giá trị này nằm công khai trong gói). Trên máy có `gh`:

```bash
gh variable set MSIX_IDENTITY_NAME --body "12345TenBan.Nutsty"
```

```bash
gh variable set MSIX_PUBLISHER --body "CN=XXXXXXXX-XXXX-XXXX-XXXX-XXXXXXXXXXXX"
```

```bash
gh variable set MSIX_PUBLISHER_DISPLAY_NAME --body "Tên nhà phát triển"
```

   Hoặc trên web: repo → **Settings → Secrets and variables → Actions → Variables**.
   Chưa đặt các biến này thì CI vẫn ra `.msix` nhưng mang danh tính thử (`Nutsty.Test`), Store không nhận.

## 4. Build gói

- Đẩy tag `v<VERSION>` như mọi lần phát hành, hoặc chạy tay workflow **Build Nutsty release** (Actions → Run workflow).
- Job `build-windows` ra artifact **Nutsty_Windows_MSIX** gồm:
  - `Nutsty_Windows_Store.msix`: gói chưa ký, để nộp Store (cũng được đính kèm vào release khi đẩy tag);
  - `Nutsty_Windows_Test.msix` và `Nutsty_Windows_Test.cer`: bản ký bằng chứng chỉ tự tạo, chỉ để cài thử.
- Số phiên bản lấy từ file `VERSION`: `3.3.1` thành `3.3.1.0`. Mỗi lần nộp, số này phải lớn hơn lần trước.

## 5. Cài thử trên máy Windows (trước khi nộp)

1. Giải nén artifact, nhấp đúp `Nutsty_Windows_Test.cer` → **Install Certificate** → **Local Machine** → chọn **Place all certificates in the following store** → **Trusted People** (cần quyền quản trị).
2. Nhấp đúp `Nutsty_Windows_Test.msix` → **Install**.
3. Mở Nutsty từ Start, kiểm tra: phát nhạc (mpv), tải bài (yt-dlp), biểu tượng khay hệ thống, thư viện nhạc ghi được, công tắc "Mở cùng Windows" trong Cài đặt.
4. Gỡ bản thử (Settings → Apps) trước khi cài bản từ Store: hai bản cùng danh tính.
5. Xong thì có thể xóa chứng chỉ thử: `certlm.msc` → Trusted People → Certificates.

## 6. Nộp gói

1. Trong app trên Partner Center: **Start your submission**.
2. **Pricing and availability**: Free, chọn thị trường.
3. **Properties**: danh mục Music; khai báo app có kết nối Internet.
4. **Age ratings**: trả lời bảng câu hỏi IARC.
5. **Packages**: kéo thả `Nutsty_Windows_Store.msix`. Partner Center kiểm tra danh tính gói ngay lúc tải lên; báo lỗi Identity/Publisher nghĩa là bước 3 chưa khớp.
6. **Store listings**: mô tả tiếng Việt và tiếng Anh, ít nhất một ảnh chụp màn hình.
7. **Submission options → Restricted capabilities**: gói dùng `runFullTrust`. Ghi lý do, ví dụ:
   > Nutsty is a desktop (Win32) music player packaged with MSIX. It needs runFullTrust to run its bundled audio engine (mpv), show a system tray icon, and read the user's local music library.
8. **Submit to the Store**. Microsoft kiểm duyệt, thường mất từ vài giờ đến vài ngày. Nếu bị trả lại, Partner Center ghi rõ lý do.

Lần sau chỉ cần build bản mới, vào app → **Update** submission → thay gói ở mục Packages → Submit. Store tự cập nhật cho người dùng.

## Bản Store khác bản zip ở đâu

Trong gói MSIX, thư mục cài (`C:\Program Files\WindowsApps\...`) chỉ đọc, còn ghi vào AppData và HKCU bị chuyển vào vùng riêng của gói. Nutsty nhận biết mình đang chạy trong gói (`platform_compat.IS_MSIX`) và:

- Đặt `library.json` ở `%USERPROFILE%\.config\noctalia\nutsty_library.json` thay vì cạnh `Nutsty.exe` (biến `NUTSTY_LIBRARY_JSON`). Cấu hình, danh sách phát, đăng nhập vẫn ở `~\.config\noctalia` như bản zip, nên chuyển từ zip sang Store không mất dữ liệu (riêng thư viện nhạc tự quét lại).
- Không tự cập nhật: `updater.py` luôn trả "không có bản mới"; Store lo cập nhật.
- Không tự sửa lối tắt (`win_shortcuts.py`): Windows tự tạo mục trong Start.
- "Mở cùng Windows" dùng StartupTask khai trong manifest (`backend/win_package.py`) thay cho khóa `Run`; người dùng cũng tắt được trong Task Manager → Startup apps.
- Log `launcher.log` có thể nằm trong `%LOCALAPPDATA%\Packages\<tên gói>\LocalCache\Local\Temp\nutsty\` thay vì `%TEMP%\nutsty\`.
- Named pipe `\\.\pipe\nutsty_mpv`, cổng nội bộ 17890, khay hệ thống, mpv và yt-dlp đi kèm chạy như bản zip (app full trust, tiến trình con chạy cùng gói).
