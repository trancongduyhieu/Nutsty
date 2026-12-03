---
name: qs-urls-defeat-qml-disk-cache
description: Quickshell (noctalia-qs 0.0.12) nạp file của config qua URL qs:@/qs/..., mà cache QML của Qt từ chối mọi URL không phải file cục bộ, nên mỗi lần mở Nutsty biên dịch lại toàn bộ component (~2 s). Dùng khi mở từ đầu chậm trên Linux, khi sửa dòng import components trong shell.qml, khi thêm launcher mới gọi quickshell -p, hoặc khi gặp lỗi "module components is not installed".
---

# URL qs: làm hỏng cache QML

Mọi file nạp tương đối từ `shell.qml` (`import "./components"`, `import "x.js"`) đều có URL
`qs:@/qs/...`. Bộ cache của Qt chỉ đọc/ghi file có đường dẫn cục bộ, nên log ghi:

```
qt.qml.diskcache: Error loading "qs:@/qs/components/X.qml" from disk cache: "File has to be a local file."
```

Lỗi gốc là của Quickshell (quickshell-mirror/quickshell issue #1434, PR #1049 chưa merge tính tới
12/2026). Cách lách: `components/` đã có `qmldir`, nên `shell.qml` import nó như một **module**
(`import components`), với thư mục app nằm trong `QML_IMPORT_PATH`. Module nạp qua import path
có URL `file://`, nên Qt cache được (`QML_DISK_CACHE_PATH=~/.cache/nutsty/qmlcache`).

Đo trên CachyOS (188 file): mở từ đầu 5,1–6,4 s xuống 3,3–4,0 s. Lần đầu sau khi xoá cache vẫn
chậm vì đang dựng cache.

## Traps

**Mọi launcher phải đặt `QML_IMPORT_PATH`.** `run.sh` và `scripts/run_dual_profile_test.sh` export
nó; `launcher_win.py` và `verify_qml_compat.py` gọi `engine.addImportPath(APP_ROOT)`. Chạy
`quickshell -p shell.qml` trơn thì báo "module components is not installed". Thêm launcher mới
thì phải đặt biến này.

**Thư viện JS có `.pragma library` thành hai bản.** `shell.qml` vẫn import `components/x.js` qua
`qs:`, còn component import cùng file qua `file://`, nên hai URL khác nhau tạo hai instance. Hiện
mọi biến top-level trong các thư viện dùng chung đều là hằng số nên vô hại. Đừng đặt state thay
đổi được vào chúng; nếu cần state chung thì khai báo JS đó trong `qmldir` rồi dùng qua module.

**`shell.qml` vẫn chưa được cache** (~0,5 s cho 7.500 dòng) vì chính nó là file gốc của config.
Muốn cache nó thì phải chuyển nội dung vào một file trong module.

**Kiểm tra bằng log, đừng đoán.** `QT_LOGGING_RULES=qt.qml.diskcache.debug=true`: file `file://` mà
không có dòng "Error loading ... from disk cache" là đang dùng cache. Dòng "No pre-compiled unit
found" chỉ nói về bản biên dịch sẵn lúc build, không phải cache trên đĩa.
