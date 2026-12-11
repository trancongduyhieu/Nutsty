# Trailer Nutsty: bàn giao

Trailer giới thiệu Nutsty cho Microsoft Store, dựng bằng Remotion. Có hai bản: `Trailer-vi` và `Trailer-en`, mỗi bản 1920x1080, 30 fps, dài 76 giây, có nhạc nền và hiệu ứng âm thanh.

## Render (chỉ cần Node 20+ và ffmpeg)

```bash
cd marketing/trailer
npm ci
npx remotion render Trailer-vi out/nutsty-trailer-vi.mp4 --concurrency=6
npx remotion render Trailer-en out/nutsty-trailer-en.mp4 --concurrency=6
```

Mỗi bản mất khoảng 4–5 phút. Sau khi render, chuẩn hoá âm lượng về −14 LUFS, đỉnh ≤ −1 dBTP:

```bash
for l in vi en; do ffmpeg -y -i out/nutsty-trailer-$l.mp4 -c:v copy -af "volume=6.08dB,alimiter=limit=0.85:level=false" -c:a aac -b:a 256k out/nutsty-trailer-$l.final.mp4; done
```

Nếu đã đổi nhạc hoặc hiệu ứng âm thanh, đo lại trước rồi tính mức tăng mới (`-14 − input_i`):

```bash
ffmpeg -i out/nutsty-trailer-vi.mp4 -af loudnorm=I=-14:TP=-1:print_format=json -f null -
```

Xem và chỉnh trực tiếp: `npm run studio`.

## Sửa nội dung

- **`src/content.ts` là nơi sửa gần như mọi thứ:** thứ tự cảnh, tiêu đề, dòng phụ (vi/en), đoạn quay dùng cho mỗi cảnh, điểm cắt đầu (`skip`, tính bằng giây) và độ dài cảnh (`frames`). Ngoài ra:
  - `keys`: khung camera.
  - `compactAt`: khung hình mà tiêu đề thu nhỏ lên trên.
  - `blurs`: ô làm mờ tên riêng.
  - `cues`: hiệu ứng âm thanh.
  - `musicDip`: hạ nhạc trong cả cảnh.
- **`src/Trailer.tsx`** chứa bố cục, chuyển cảnh, mở đầu, kết và lớp âm thanh (hàm `cues()` và `musicVolume()`).
- **`src/Logo.tsx`** là logo nét trắng, vẽ lại từ `assets/icons/nutsty-outline-symbolic.svg`.

**Quy tắc nhịp:** nhạc 120 BPM, một phách bằng 15 khung hình. Mọi `frames` phải là bội số của 15 thì cảnh mới cắt đúng phách. Chuyển cảnh dài 15 khung hình.

**Quy tắc đọc kịp:** tiêu đề phải hiện đủ khoảng 2 giây trước khi thu nhỏ (`compactAt` ≥ 50). Thao tác chính trong đoạn quay (thả bài, tin nhắn hiện ra) phải đứng ít nhất 2,5 giây trước khi sang cảnh mới.

## Tài nguyên (`public/`)

| Thư mục | Nội dung | Nguồn / giấy phép |
|---|---|---|
| `clips/` | Đoạn quay app thật, 1914x1224. Cảnh ghi chú, chào mừng, song ca có bản `-vi`/`-en` | Quay từ app |
| `lyrics/p1-*.webm`, `p7-*.webm` | Lyric desktop, nền trong suốt | Dựng bằng `harness/`, lời tự viết |
| `clips/duet-*.mp4` | Màn Đang phát với lời song ca | Dựng bằng `harness/`, lời và ảnh bìa tự làm |
| `music/mixkit-158.mp3` | Nhạc nền "Happy Times" (người dùng đã chọn) | Mixkit Stock Music Free License |
| `sfx/` | Hiệu ứng âm thanh | CC0, xem `sfx/LICENSE.md` |

Các file khác trong `clips/` và `music/` là đồ cũ không còn dùng. Trong đó `lyrics.mp4`, `preset*.mp4` và `mixtape.mp4` có lời bài hát có bản quyền, **không được đưa lại vào video**.

## Dựng lại cảnh lyric (khi app đổi giao diện)

`harness/` chạy chính component QML của app trong cửa sổ GPU ẩn, không chiếm màn hình. Lời song ca tự viết nằm trong `harness/lyrics_demo.js`.

```bash
# lyric desktop, mẫu 1/2/7 (cần PySide6)
python3 harness/render_lyrics.py --scale 2 --preset 7 --lang vi --start 0.2 --seconds 9 --out /tmp/p7-vi
ffmpeg -framerate 30 -i /tmp/p7-vi/f%05d.png -c:v libvpx-vp9 -pix_fmt yuva420p -b:v 10M -auto-alt-ref 0 public/lyrics/p7-vi.webm

# màn Đang phát; --app-dir trỏ tới một thư mục chỉ có symlink assets/ (để app không tự tải lời bài hát)
python3 harness/render_lyrics.py --qml NowPlayingHarness.qml --app-dir /tmp/fakeapp --scale 1.5 --lang vi --start 2.4 --seconds 9 --warmup 2 --out /tmp/np-vi
ffmpeg -framerate 30 -i /tmp/np-vi/f%05d.png -c:v libx264 -pix_fmt yuv420p -crf 14 public/clips/duet-vi.mp4
```

## Quay lại đoạn app (cần máy Linux có app đang chạy, Wayland/niri)

- **Công cụ:**
  - Quay: `wf-recorder -g "x,y 1276x816" -r 30`.
  - Chuột: `ydotool`, toạ độ màn hình chia 2.
  - Điều khiển app: `qs ipc --pid <pid> call frostify|nutsty <hàm>`.
- **Màn chào mừng:** chạy một bản Nutsty hồ sơ trống, `NUTSTY_PROFILE=trailer`, với `LANG=vi_VN.UTF-8` hoặc `en_US.UTF-8`.
- **Phải dùng màn hình của người dùng nên hỏi trước khi quay.**

## Bản cinematic (`Cinematic-vi` / `Cinematic-en`)

- **Hướng dựng:** xem `SHAPE.md`. Không dùng đoạn quay màn hình nào. Mọi mảnh giao diện là chuỗi PNG trong suốt ở `public/seq/`, render từ QML thật của app.
- **Dựng lại các mảnh:** chạy `harness/render_pieces.sh` (cần PySide6 và GPU, khoảng 10 phút). Đặt `TMP_DIR` để chọn chỗ ghi các khung chưa cắt.
- **Nhạc:** `public/music/mixkit-441.mp3`, 120 BPM. Mỗi lần cắt cảnh nhạc hạ xuống rồi bật lại với tiếng hit. Phần này nằm trong hàm `bedVolume`.

## Những điều không được làm

- Không đưa lời hay ảnh bìa bài hát có bản quyền vào làm nội dung chính.
- Làm mờ tên tài khoản và tên bạn bè thật (xem `blurs` trong `content.ts`).
- Khi quay: không bấm Chia sẻ ghi chú, không gửi băng, không kết nối hay đăng nhập dịch vụ nào.
- Không tự nộp lên Microsoft Store. Phần Partner Center là việc người dùng tự làm.
- Muốn dừng render đang chạy, dùng `pgrep -f "[r]emotion render"`. Đừng dùng `pkill -f "remotion render"` vì lệnh đó khớp với chính shell của bạn và tự tắt nó. Render dài nên chạy tách nền bằng `setsid nohup`.

### Cinematic sound
- Music: "Cinematic Intro" by arctsound (Pixabay, Pixabay Content License: commercial use allowed, no attribution required), `public/music/arctsound-cinematic-intro.mp3`.
- `public/music/bed-arct.wav` is that track with one boom cycle spliced in (30.94 s jumps back to the 23.65 s boom; the join sits under the boom), 62.6 s long.
- Every scene cut lands on a boom (`BOOM` in `Cinematic.tsx`). The close holds through the track's own breath, and the logo lands on its final hit at frame 1628, thickened by `synth-hit.wav` at 0.3.
- Interface foley (`FOLEY`) is timed to the app pieces' own events.
- After rendering, run each mp4 through `loudnorm=I=-14:TP=-1.5:LRA=11` (audio only, `-c:v copy`). The raw mix measures −15.6 LUFS with a −0.5 dBFS peak; after loudnorm it is −13.9 LUFS, peak −1.2 dBFS.
- Covers and friend avatars in the harness are Unsplash photos; see `harness/PHOTO-CREDITS.md`.
