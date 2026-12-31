# Nutsty trên Android

Bản thử dùng Qt Quick, Java và Media3. Cài đặt riêng với mã ứng dụng `com.nutsty.mobile`.

## Chạy thử

Cần Qt 6.12.1 cho máy phát triển và Android ARM64, Qt Quick, Qt SVG, JDK 21, Android SDK 36, Build Tools 36.0.0, NDK r30 và Ninja. Đặt `QT_ANDROID`, `QT_HOST_PATH`, `ANDROID_SDK_ROOT` và `ANDROID_NDK_ROOT` trỏ đến các thư mục tương ứng.

Từ gốc repo, chạy trên Linux với điện thoại đã kết nối ADB.

```sh
"$QT_ANDROID/bin/qt-cmake" -S mobile/android -B /tmp/nutsty-android -G Ninja \
    -DCMAKE_BUILD_TYPE=Debug -DQT_HOST_PATH="$QT_HOST_PATH" \
    -DANDROID_SDK_ROOT="$ANDROID_SDK_ROOT" -DANDROID_NDK_ROOT="$ANDROID_NDK_ROOT"
cmake --build /tmp/nutsty-android --target apk
adb install -r /tmp/nutsty-android/android-build/NutstyMobile.apk
adb shell am start -n com.nutsty.mobile/.MainActivity
```

## Thao tác

Vuốt ngang giữa Sảnh, Tìm kiếm, Thư viện và Tin nhắn. Có thể chạm biểu tượng hoặc kéo trên thanh dưới rồi thả để chọn. Kéo ngược về tab ban đầu trước khi thả để hủy. Sảnh giữ vị trí cuộn khi đổi tab.

Chạm một bài mẫu để phát hoặc chạm biểu tượng nốt nhạc ở góc trên bên phải để chọn tệp. Chạm thanh phát nhỏ để mở trình phát. Kéo bìa xuống rồi đổi hướng trước khi thả để thử hủy. Vuốt ngang bìa để đổi bài, chạm hai lần để thích và chạm dòng Tiếp theo để xem hàng đợi. Vuốt từ mép màn hình để quay lại. Android 14 trở lên cung cấp tiến độ vuốt mép.

Album gồm ba đoạn nhạc không lời do Sound tạo cho bản thử. Tệp tự chọn được mở qua trình chọn tệp của Android. Chọn bài mẫu sẽ đưa hàng đợi về album mẫu. Sảnh và Tìm kiếm dùng danh mục khách của YouTube Music, tối đa 20 bài mỗi truy vấn. Chạm kết quả mở liên kết trong ứng dụng tương thích hoặc trình duyệt. Media3 chỉ phát bài mẫu và tệp tự chọn. Phòng Nghe cùng phát thử Blue Hour trên thiết bị. Tin và mục cộng đồng dùng dữ liệu mẫu. Lịch sử chỉ lưu các bài mẫu trong phiên hiện tại. Tin nhắn hiển thị trạng thái trống.

Ảnh bìa từ Unsplash theo thứ tự [Blue Hour](https://images.unsplash.com/photo-1475924156734-496f6cac6ec1?w=1200), [Salt Air](https://images.unsplash.com/photo-1470770841072-f978cf4d019e?w=1200) và [Last Light](https://images.unsplash.com/photo-1472396961693-142e6e269027?w=1200).


## Kiểm tra cử chỉ

Chạy từ gốc repo với Qt 6.12 và Qt Test. Bộ kiểm tra dùng cầu nối giả để thử vuốt ngang, cuộn dọc, kéo ngược thanh dưới, quay lại và hủy thu nhỏ trình phát.

```sh
QT_QPA_PLATFORM=offscreen "$QT_HOST_PATH/bin/qmltestrunner" -import "$PWD/compat" -input mobile/gesture-tests
```
