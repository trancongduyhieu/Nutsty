---
name: reclaim-only-own-cgroup
description: Trên Linux, Nutsty giảm RAM lúc ẩn bằng cách ghi vào memory.reclaim của cgroup, thứ tương đương EmptyWorkingSet bên Windows. Ghi này tác động lên MỌI tiến trình trong cgroup, nên UI phải chạy trong scope systemd riêng và phải bỏ qua khi mpv nằm chung. Dùng khi sửa cách run.sh khởi động quickshell, khi sửa cgroupReclaimTimer, hoặc khi Nutsty ẩn mà vẫn ăn vài trăm MB, nhạc giật lúc cửa sổ ẩn, hay terminal/launcher bỗng chậm.
---

# Chỉ reclaim cgroup của riêng Nutsty

Windows "giảm RAM" bằng `EmptyWorkingSet` (`launcher_win.py`, `trim_working_set`). Linux không có
lệnh đó cho một tiến trình mà không cần quyền root (`process_madvise` cần `CAP_SYS_NICE`). Thứ
dùng được là cgroup v2: user sở hữu `memory.reclaim` trong scope của mình. Ghi `1G` vào đó thì
kernel đẩy các trang ít dùng xuống swap (zram trên CachyOS, được nén).

Đo khi ẩn: `memory.current` 293 MB xuống 34 MB, mở lại mất 0,2–0,9 s vì phải lấy trang về từ zram.

Cách làm:
- `run.sh` chạy quickshell bằng `systemd-run --user --scope -E NUTSTY_OWN_CGROUP=1`. Nó chỉ làm vậy
  khi `systemctl --user show-environment` chạy được; không có systemd thì chạy như cũ, không reclaim.
- `shell.qml`: `cgroupReclaimTimer` có `running: win.ownCgroup && win.inBackground`. Lần đầu chạy
  sau 30 s ẩn, sau đó cứ 5 phút một lần.

## Traps

**Không có scope riêng thì đừng reclaim.** Mở bằng Claude, terminal hay launcher thì quickshell
nằm chung scope với chúng. Reclaim lúc đó sẽ đẩy cả app khác ra zram. Vì vậy cờ
`NUTSTY_OWN_CGROUP` chỉ do `run.sh` đặt khi đã tạo được scope.

**mpv có thể rơi vào cùng scope.** `shell.qml` khởi động lại mpv qua `player_daemon.py`, nên mpv
thành con của quickshell. Reclaim sẽ đẩy buffer âm thanh đang phát ra zram, gây giật. Lệnh shell
sẽ duyệt `cgroup.procs` và thoát nếu thấy `comm` là `mpv`.

**Phải là binding, không chỉ dựa vào `onInBackgroundChanged`.** Khi mở bằng `--background`, cửa
sổ ẩn ngay từ đầu nên không có tín hiệu thay đổi nào. Timer dùng `running:` thì vẫn chạy.

**`exec systemd-run` không có đường lui.** Nếu tạo scope thất bại thì Nutsty không mở. Vì vậy
điều kiện kiểm tra phải chạy trước, và để systemd tự đặt tên unit (`run-p...scope`) cho khỏi
trùng tên với một scope cũ chưa dọn xong.
