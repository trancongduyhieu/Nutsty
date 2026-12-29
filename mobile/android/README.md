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

Chạm một bài mẫu hoặc biểu tượng nốt nhạc ở góc trên bên phải để chọn tệp. Chạm thanh phát nhỏ để mở trình phát. Kéo bìa xuống rồi đổi hướng trước khi thả để thử hủy. Vuốt từ mép màn hình để quay lại. Android 14 trở lên cung cấp tiến độ vuốt mép.

Album Giờ xanh gồm ba đoạn nhạc không lời do Sound tạo cho bản thử. Bìa do ImageGen tạo. Tệp tự chọn được mở qua trình chọn tệp của Android. Chọn bài mẫu sẽ đưa hàng đợi về album mẫu.
