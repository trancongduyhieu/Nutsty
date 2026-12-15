# Nghiên cứu: nhập bài hát và danh sách phát từ nhiều nền tảng

Ngày: 2026-12-15. Trạng thái: chỉ nghiên cứu, chưa viết code tính năng. Người dùng đã quyết định: xem mục 8.

Phạm vi: Mochy và SimpMusic (mã nguồn trong `references/`) làm việc nhập như thế nào, Nutsty đang làm thế nào, các nền tảng cho phép những gì, rồi đề xuất kiến trúc. Mọi nhận định về mã đều ghi kèm tệp và tên hàm.

---

## 1. Tóm tắt

- **Mochy** có trình nhập đầy đủ nhất. Nó đọc link chia sẻ của 6 nền tảng (Spotify, Apple Music, Tidal, Deezer, YouTube Music, SoundCloud) và file CSV (TuneMyMusic, Exportify, định dạng của chính Mochy). Nó còn nhập từ tài khoản đã đăng nhập bằng cách bắt token trong WebView. Mọi nguồn đều đưa về một kiểu dữ liệu chung `ImportedTrack` rồi đi qua **một** bộ so khớp `TrackMatcher` có dùng ISRC. Cái giá phải trả: phần lớn các nguồn chạy bằng API nội bộ hoặc token lấy trộm từ web player, nên vướng điều khoản.
- **SimpMusic** gần như không lấy dữ liệu trong app. Việc chuyển đổi nằm trên web (`simpmusic.org/tools`). App chỉ đọc file JSON do web xuất ra: hoặc đã có sẵn `videoId`, hoặc là "link file" chỉ có tên bài thì app tự so khớp bằng một bộ khớp **rất chặt** (thà bỏ sót còn hơn khớp sai).
- **Nutsty** chỉ có Spotify. Luồng lấy dữ liệu, bộ so khớp, trạng thái tiến trình, route HTTP và giao diện đều mang tên Spotify. Riêng bộ so khớp thì trên thực tế đã được dùng chung: `source_search.match()` gọi nó cho bài từ Apple và Tidal.
- **Khuyến nghị: Hướng B**, tức một gói `backend/importers/` gồm nhiều "nguồn nhập" (provider) cắm vào một bộ so khớp dùng chung và một trình quản lý tiến trình chung. Nên làm trước các nguồn sạch về điều khoản: CSV, YouTube Music, Deezer, Spotify (giữ nguyên như hiện tại). Apple Music và SoundCloud để giai đoạn sau, kèm cảnh báo về điều khoản (mục 5).

---

## 2. Mochy làm thế nào

Gốc: `references/Mochy-Music/app/src/main/kotlin/com/mochyy/mochymusic/importer/`

### 2.1 Mô hình dữ liệu chung
- `ImportModels.kt`
  - `data class ImportedTrack(title, artist, album, durationMs, videoId, thumbnailUrl, ytItem, addedAtMs, sourceId, isrc)`. Nếu nguồn đã biết sẵn `videoId` (CSV của Mochy, link YouTube) thì bỏ qua bước tìm kiếm.
  - `enum ImportSource` gồm SPOTIFY, APPLE_MUSIC, TIDAL, YOUTUBE_MUSIC, DEEZER, SOUNDCLOUD, NAVIDROME, OTHER. Nguồn được ghi vào từng bài để thư viện lọc được "nhập từ Spotify".
  - `ParsedImport(likedSongs, playlists, librarySongs, warnings, provider, playlistCovers, playlistOrigins)` và `PlaylistOrigin(remoteId, remoteUrl, author)`, giữ lại để đồng bộ lại sau.

### 2.2 Đọc link chia sẻ: `LinkImporter.kt`
- `enum LinkSource`, `LinkImporter.detect(link)` (nhận ra nền tảng qua host) và `fetch(link)`. Trước đó `extractUrl()` tách link ra khỏi câu chữ người dùng dán vào, còn `resolveShortLink()` mở các link rút gọn `spoti.fi`, `apple.co`, `link.deezer.com`, `on.soundcloud.com`…

| Nguồn | Hàm | Cách lấy dữ liệu | Đăng nhập |
|---|---|---|---|
| Spotify | `fetchSpotify`, `parseSpotifyEmbed` | Ưu tiên module Spotify đã đăng nhập. Nếu không có thì scrape trang `open.spotify.com/embed/...` (giải mã state base64) | Không bắt buộc |
| Apple Music | `fetchApple`, `parseApplePage` | (1) `AppleMusicModule.resolveLink`, gọi Catalog API `amp-api.music.apple.com`; (2) nếu hỏng thì scrape JSON `<script id="serialized-server-data">` trên trang SSR, lần lượt thử storefront trong URL, rồi `us`, rồi `gb` | Không |
| Tidal | `fetchTidal`, `fetchTidalPlaylistApi`, `parseTidalHtml` | `api.tidal.com/v1` với **token công khai của web player được hardcode** (`TIDAL_PUBLIC_TOKENS`), thử qua 5 quốc gia (`FALLBACK_COUNTRIES`). Nếu hỏng thì đọc JSON-LD trong HTML | Không |
| Deezer | `fetchDeezer`, `deezerJson` | API công khai `api.deezer.com/{playlist,album,track}/{id}`, phân trang bằng trường `next` | Không |
| YouTube Music | `fetchYouTube`, `fetchYouTubePlaylist`, `fetchYouTubeAlbum` | Qua `CatalogBackend` (InnerTube). Có sẵn videoId nên không cần khớp | Không |
| SoundCloud | `SoundCloudLink.fetch` (`SoundCloudLink.kt`) | `api-v2.soundcloud.com/resolve` với **client_id scrape từ file JS** `a-v2.sndcdn.com/assets/*.js` (`CLIENT_ID_REGEX`). Bài chỉ có id thì tra theo lô 50 bài | Không |

- Lấy token Apple: `modules/applemusic/.../AppleMusicModule.kt`, hàm `refreshDeveloperToken()`. Hàm tải `music.apple.com/us/browse`, tìm file `/assets/index-*.js`, rồi rút JWT `eyJ…` của web player làm developer token. Đây chính là kiểu dùng token mà diễn đàn Apple đã nêu là lạm dụng (xem nguồn mục 4).
- Nhập từ tài khoản: thư mục `account/`, gồm `AppleMusicConnector.connect()` và `SpotifyAccount.kt`, `TidalAccount.kt`, `YouTubeMusicAccount.kt`. Màn `CaptureWebView.kt` bắt header `Authorization` cùng `media-user-token` khi người dùng đăng nhập trong WebView.

### 2.3 Đọc file CSV: `CsvImport.kt`
- `parseImportCsv()` tìm cột **theo tên header**, không theo vị trí. Nó nhận nhiều biến thể: "Track name/Title/Song", "Artist name(s)", "Duration (ms)/Duration", "Video ID", "Type"… nên đọc được TuneMyMusic, Exportify và định dạng của Mochy.
- Tự đoán dấu phân cách `;` hay `,` (Excel ở một số locale lưu bằng `;`), bỏ BOM.
- Dòng không có nghệ sĩ và cũng không có videoId thì bỏ, vì "không có nghệ sĩ thì tìm kiếm chỉ là đoán".
- Có `writeMochyCsv()` để xuất ngược lại.

### 2.4 So khớp: `TrackMatcher.kt`
- `match(track)` chạy theo thứ tự: `ytItem`/`videoId` có sẵn → bài người dùng đã ghim (`ImportMatches.pinned`) → cache theo khóa `tiêu đề|nghệ sĩ|thời lượng/5s` → `findBest`.
- `findBest`:
  1. Tìm "tiêu đề đã làm sạch + nghệ sĩ đầu tiên" trong mục songs, ngưỡng `SONG_ACCEPT = 0.62`.
  2. **Tìm theo ISRC**, ngưỡng 0.5. Nếu kết quả là bản audio chính thức (ATV) và lệch không quá 5 giây thì nhận luôn, kể cả khi tiêu đề khác chữ viết (Nhật/Anh).
  3. Câu truy vấn dự phòng: tiêu đề thô hoặc tiêu đề + album.
  4. Tìm trong videos, ngưỡng `VIDEO_ACCEPT = 0.7`.
  5. Cuối cùng gộp kết quả, ngưỡng 0.5.
- `score()` = tiêu đề×0.5 + nghệ sĩ×0.25 + thời lượng×0.25 + album (±) + loại upload (ATV +0.05, UGC −0.08), rồi trừ phạt:
  - `VERSION_WORDS` như remix, live, sped up, slowed, karaoke… chỉ có ở một bên: −0.3 mỗi từ;
  - nghệ sĩ khác hẳn: −0.45;
  - tiêu đề dưới `MIN_TITLE = 0.45` thì 0 điểm.
- `similarity()` lấy giá trị lớn nhất trong ba cách: Jaccard theo từ, Levenshtein trên chuỗi bỏ dấu cách (để xử lý tiếng Nhật, Hàn, Trung không có dấu cách), và "chuỗi này chứa chuỗi kia" (0.8). `normalizeText()` dùng NFKD rồi bỏ dấu.
- `pick()` ưu tiên ứng viên lệch tối đa `CLOSE_SECONDS = 3` giây.
- `candidates()` liệt kê để người dùng tự "chọn phiên bản khác". Lựa chọn đó lưu vào `ImportMatches.kt` (file JSON nhỏ, khóa theo `sourceId`) và lần nhập hay đồng bộ sau sẽ dùng lại.

### 2.5 Chạy và xử lý bài không tìm thấy
- `ImportSteps.matchAll()` khớp song song 4 bài một lúc (`MATCH_PARALLELISM = 4`) bằng `Semaphore`, vẫn giữ thứ tự gốc. Bài không khớp được đưa vào `progress.unmatched` (`UnmatchedTrack(track, playlistName)`) để giao diện liệt kê.
- `PlaylistResync.kt` và `ServiceSyncEngine.kt` dùng `PlaylistOrigin` để đọc lại link hoặc tài khoản và cập nhật playlist.

---

## 3. SimpMusic làm thế nào

Gốc: `references/SimpMusic/`

- **Không có trình đọc link nào trong app.** Chuỗi `import_data_intro` (`composeApp/src/commonMain/composeResources/values/strings.xml`) nói rõ: phải chuyển đổi trên `simpmusic.org/tools`, app chỉ nhập "file playlist theo định dạng riêng".
- Hai định dạng (`core/domain/.../importdata/ImportData.kt`):
  - `ImportData`: web **đã khớp sẵn** sang `videoId`, app chỉ ghi vào DB, không gọi mạng.
  - `LinkImportData`: tạo từ link Spotify hoặc Apple Music. Mỗi bài có `key`, `title`, `artistName`, `albumName`, `durationSeconds` nhưng **không có ISRC**. App tự khớp.
  - Giới hạn 10.000 bài và 500 playlist mỗi file.
- `core/data/.../ImportRepositoryImpl.kt`:
  - `isLinkFile()` phân biệt hai loại file nhờ khóa `key`/`keys`.
  - `importLinkFile()` khớp theo nhóm 4 bài (`MATCH_PARALLELISM = 4`). **Chưa khớp xong hết thì chưa ghi gì**, nên hủy giữa chừng không làm bẩn thư viện. Nếu mọi lượt tìm đều lỗi thì báo lỗi mạng chứ không báo "N bài không tìm thấy".
  - `findOnYouTubeMusic()` tìm trong songs trước rồi mới đến videos.
  - `pickLinkImportMatch()` chỉ giữ ứng viên lệch tối đa 3 giây, điểm phải lớn hơn 0, chọn điểm cao nhất. Comment ghi rõ: "Never the top hit by default: a wrong song in an imported playlist is worse than a missing one."
  - `linkImportArtists()` tách "A, B & C" thành từng nghệ sĩ.
  - Playlist không khớp được bài nào thì bỏ, không tạo vỏ rỗng.
- `core/domain/.../utils/TrackMatch.kt`, hàm `trackMatchScore()`: dùng chung với tra lời bài hát và canvas.
  - Bộ từ chỉ phiên bản (`trackVersionTags`: remix, live, acoustic, slowed…) phải **trùng khít** ở hai bên. "Remastered" cố ý không tính, vì remaster vẫn là cùng một bản thu.
  - Tiêu đề so bằng hệ số Dice theo từ, tối thiểu 0.6; cắt từ "feat" trở đi và bỏ các từ trang trí ("official", "video"…).
  - Phải có ít nhất một nghệ sĩ trùng.
- Đăng nhập Spotify trong SimpMusic (`ui/screen/login/SpotifyLoginScreen.kt`) phục vụ lời bài hát và canvas, không dùng để nhập.

---

## 4. Nutsty hiện tại

### 4.1 Luồng
1. Giao diện: `components/SpotifyImportModal.qml`.
   - `checkClipboardLink()` chỉ nhận chuỗi có `spotify.com/playlist` hoặc `spotify:playlist`.
   - `resolveUrl()` gửi POST `/api/spotify/resolve_url`. `startImport()` gửi POST `/api/spotify/import_playlist`. `checkImportStatus()` gọi định kỳ GET `/api/spotify/import_status`. `cancelImport()` gọi `/api/spotify/cancel_import`.
   - Chỗ mở modal: `MainTrackGrid.qml` (`spotifyImportRequested`, thẻ `spotifyImportCard`), `NavSidebar.qml` và `shell.qml` (`spotifyImportModal`, action `open_spotify_import`).
2. Route: `backend/route_dispatcher.py` → `backend/music_routes.py` (`handle_post_spotify_resolve_url`, `handle_post_spotify_import`, `handle_get_spotify_import_status`, `handle_post_spotify_cancel_import`, `handle_get_spotify_playlists`).
3. Lấy dữ liệu: `backend/spotify_importer.py`.
   - `extract_playlist_id()` chỉ nhận id Spotify 22 ký tự.
   - `fetch_spotify_playlist_details()` thử lần lượt: Pathfinder GraphQL (`fetch_spotify_playlist_from_pathfinder`, dùng cookie `sp_dc`) → embed scrape (`fetch_spotify_playlist_from_embed`, tối đa khoảng 100 bài) → Web API.
   - `backend/spotify_web.py` (`SpotifyWebClient`) là client GraphQL dùng cho đồng bộ hai chiều.
4. So khớp: `match_spotify_track_to_ytmusic()` gọi `catalog_engine.filter_search(query, "songs", limit=5)`, chỉ tìm "videos" khi mục songs **trống**, rồi chấm bằng `calculate_track_match_score()`: tiêu đề khớp +55, nghệ sĩ +35, thời lượng từ +25 đến −70, karaoke/instrumental/cover bị trừ. Ngưỡng ≥ 50.
5. Chạy: `SpotifyImportManager._run_import()` là một thread **tuần tự**, nghỉ 0.06 giây giữa các bài. Kết quả ghi qua `playlist_manager.locked()` thành playlist `custom_pl_spotify_{pid}_{ts}`, mỗi bài có `source: "spotify_import"` và `spotifyId`.
6. Đồng bộ hai chiều: `spotify_sync.py` (`sync_once`, `match_item`, `migrate_legacy_imports`), `spotify_sync_merge.py` (`three_way()` là hàm thuần, không I/O, không phụ thuộc Spotify), `spotify_sync_state.py` (baseline theo từng máy). Giao diện: `components/SpotifySync.qml`.

### 4.2 Chỗ bị gắn chặt vào Spotify
| Chỗ | Vấn đề |
|---|---|
| `extract_playlist_id`, regex trong QML | Chỉ nhận id và URL Spotify |
| `match_spotify_track_to_ytmusic(sp_track)` | Đầu vào là dict kiểu Spotify (`name`, `duration_ms`), đầu ra ghi cứng `source: "spotify_import"` và `spotifyId` |
| `SpotifyImportManager` | Singleton chỉ chạy một job Spotify, chuỗi trạng thái "Đang kết nối Spotify..." viết cứng |
| Route `/api/spotify/*` | Không có route chung |
| `SpotifyImportModal.qml` | Tiêu đề, placeholder, kiểm tra clipboard đều viết riêng cho Spotify |
| `spotify_sync.py` | Khóa theo `spotifyId`/`spotifyIds` và `LINK_PREFIX = "custom_pl_spotify_"` |

### 4.3 Điểm yếu phát hiện khi đọc (để xử lý lúc refactor)
- **Trường `isrc` đang chứa URI chứ không phải ISRC.** `spotify_importer.py:258` và `:384` gán `"isrc": item.get("uri", "")`. Chỉ nhánh Web API (`:534`) lấy đúng `external_ids.isrc`. Hiện chưa có chỗ nào dùng ISRC để khớp.
- Không có bước tìm theo ISRC. Chỉ dùng 5 ứng viên. Mục videos chỉ được tìm khi songs **trống**, không tìm khi songs có kết quả nhưng toàn điểm thấp.
- Chạy tuần tự, nên playlist 1.000 bài mất cỡ 10 phút hoặc hơn.
- Không có danh sách "bài không tìm thấy" cho người dùng xem lại, không có "chọn phiên bản khác", không lưu lựa chọn ghim.
- Thông báo backend viết cứng tiếng Việt (`self.error = "Đã hủy bởi người dùng."`, `current_track = "Đang kết nối Spotify..."`). QML hiển thị nguyên văn (`root.importCurrentTrack`, `res.error`), nên ở chế độ `en` sẽ bị lẫn tiếng Việt. Vi phạm quy tắc 2 trong `AGENTS.md`. Backend nên trả **mã** (`code: "connecting"`, `"no_tracks"`…), QML tự dịch qua `I18n.tr`.
- Điểm cộng sẵn có, nên tận dụng:
  - `source_search.py` đã có nguồn `apple` (iTunes Search API công khai) và `soundcloud` (yt-dlp `scsearch`, phát thẳng URL SoundCloud qua hook ytdl của mpv).
  - `tidal_source.py` đã có phiên Tidal của người dùng.
  - `source_search.match()` đã dùng chung bộ khớp.
  - `FileDialog` đã được dùng trong `CreatePlaylistModal.qml` và `SettingsModal.qml`, nên chọn file CSV không cần thêm gì.

---

## 5. Các nền tảng: tài liệu chính thức và điều khoản

Mức rủi ro: **Sạch** = API chính thức hoặc file người dùng tự xuất. **Xám** = đọc trang công khai, API nội bộ, điều khoản không cho phép rõ ràng. **Vi phạm** = điều khoản cấm rõ.

| Nền tảng | Cách lấy | Cần tài khoản dev / phí | Điều khoản | Mức |
|---|---|---|---|---|
| **CSV / file xuất** (Exportify, TuneMyMusic, Soundiiz, file của Mochy) | Người dùng tự xuất rồi chọn file. Exportify bản gốc có cột `Track Duration (ms)` và `ISRC` | Không (Soundiiz thu phí khi xuất) | Không liên quan, vì dữ liệu là của người dùng | Sạch |
| **Apple Music: file xuất** | Ứng dụng Music trên Mac: File > Library > Export Playlist ra XML hoặc TXT. Chưa xác nhận app Apple Music trên Windows có lệnh này | Không | Sạch | Sạch |
| **Apple Music: MusicKit / Apple Music API chính thức** | `GET /v1/catalog/{sf}/playlists/{id}` với developer token (JWT ký bằng khóa MusicKit). Playlist công khai chỉ cần developer token. Thư viện cá nhân cần thêm Music User Token | **Có**: Apple Developer Program (trả phí theo năm). Khóa riêng **không được nhúng** vào app mã nguồn mở, nên phải ký token trên server (Cloudflare Worker sẵn có của Nutsty làm được) | Hợp lệ nếu dùng token của chính mình. Có giới hạn tần suất (429) | Sạch, nhưng tốn phí |
| **Apple Music: lấy token của web player** (cách chính của Mochy) | Rút JWT từ `/assets/index-*.js` | Không | Dùng credential của Apple cho ứng dụng khác. Trên diễn đàn dev của Apple đã có thread hỏi về việc ngăn chặn lạm dụng kiểu này | **Vi phạm / rủi ro cao** |
| **Apple Music: scrape trang SSR** (cách dự phòng của Mochy) | Đọc `serialized-server-data` trên `music.apple.com/{sf}/playlist/...` | Không | Đọc trang công khai, cấu trúc HTML có thể đổi bất cứ lúc nào | Xám |
| **Apple: iTunes Search/Lookup API** (Nutsty đang dùng để tìm kiếm) | `itunes.apple.com/lookup?id=...&entity=song`: lấy được album và bài, **không lấy được playlist người dùng** | Không cần key. Khoảng 20 lượt/phút theo IP, cần cache | Tài liệu nói nội dung quảng bá chỉ dùng để quảng bá cửa hàng | Sạch cho album/bài |
| **Deezer** | `api.deezer.com/playlist/{id}`, `/playlist/{id}/tracks`, `/album/{id}`, `/track/{id}`. Đọc không cần OAuth; muốn ghi thì cần OAuth `manage_library` | Không | Phải tuân Terms of Use. FAQ cho dev nói **không được lưu ảnh**, nên chỉ giữ URL ảnh, không tải về cache lâu dài | Sạch (lưu ý ảnh) |
| **YouTube / YouTube Music: Data API v3** | `playlistItems.list` tốn 1 đơn vị mỗi trang 50 bài. Mặc định 10.000 đơn vị mỗi ngày cho cả project | API key của Google Cloud (miễn phí). Mọi người dùng chung quota của key | Hợp lệ | Sạch |
| **YouTube Music: ytmusicapi / InnerTube** (Nutsty đang dùng trong `catalog_engine`) | `get_playlist(id)` trả sẵn videoId, không cần khớp | Không | ToS YouTube cấm truy cập bằng phương tiện tự động nếu không được phép. Nutsty **đã** phụ thuộc cách này để phát nhạc, nên không thêm rủi ro mới | Xám (rủi ro đã có từ trước) |
| **SoundCloud: API chính thức** | `/resolve`, `/playlists/{id}` | **Có**: khóa tự phục vụ chỉ cấp cho tài khoản **Artist Pro** (trả phí). Nhiều năm trước đó cổng đăng ký đóng hẳn | API Terms cấm rõ việc lách để lấy client ID khác | Sạch, nhưng tốn phí |
| **SoundCloud: scrape client_id** (cách của Mochy) | Rút client_id từ JS | Không | **Cấm rõ trong API Terms** | **Vi phạm** |
| **SoundCloud qua yt-dlp** (Nutsty đã dùng cho tìm kiếm) | `yt-dlp --flat-playlist URL_set`. Bên trong yt-dlp cũng tự lấy client_id | Không | Bản chất giống cách trên, chỉ khác là rủi ro do yt-dlp gánh và yt-dlp tự bảo trì khi trang đổi | Xám |
| **Spotify** (hiện tại) | Pathfinder GraphQL với `sp_dc`, scrape trang embed | Web API chính thức từ 02/2026: Development Mode cần Premium, tối đa 5 người dùng; Extended Access chỉ dành cho tổ chức lớn. Thực tế ứng dụng cá nhân không đi đường chính thức được | API nội bộ | Xám (đã có từ trước) |
| **Tidal** | Phiên đăng nhập của người dùng qua `tidalapi` (`tidal_source.py`, đã có). Mochy dùng token web công khai hardcode | Không | Dùng phiên của chính người dùng là chấp nhận được. Token hardcode thì xám | Xám |

Nguồn đã tra:
- Apple: [Generating developer tokens](https://developer.apple.com/documentation/applemusicapi/generating-developer-tokens), [User authentication for MusicKit](https://developer.apple.com/tutorials/data/documentation/applemusicapi/user-authentication-for-musickit.md), [Thread về lạm dụng token web](https://developer.apple.com/forums/thread/702228), [Thread hỏi có cần trả phí không](https://developer.apple.com/forums/thread/661313), [Export playlist trên Mac](https://support.apple.com/guide/music/mus27cd5060f/mac), [iTunes Search API](https://developer.apple.com/library/archive/documentation/AudioVideo/Conceptual/iTuneSearchAPI/index.html)
- Deezer: [Developer FAQ](https://support.deezer.com/hc/en-gb/articles/360011538897-Deezer-FAQs-For-Developers), [Guidelines](https://developers.deezer.com/guidelines)
- SoundCloud: [API Terms](https://developers.soundcloud.com/docs/api/terms-of-use), [Get an API key](https://developers.soundcloud.com/docs/api/register-app), [Self-serve API keys](https://developers.soundcloud.com/blog/vibe-coding-ai-agent-docs-self-serve-api-keys)
- YouTube: [Quota cost](https://developers.google.com/youtube/v3/determine_quota_cost), [YouTube ToS](https://www.youtube.com/static?gl=GB&template=terms), [API Developer Policies](https://developers.google.com/youtube/terms/developer-policies)
- Spotify: [Thay đổi 11/2024](https://developer.spotify.com/blog/2024-11-27-changes-to-the-web-api), [Thay đổi 02/2026](https://developer.spotify.com/blog/2026-02-06-update-on-developer-access-and-platform-security), [Extended Access 2025](https://developer.spotify.com/blog/2025-04-15-updating-the-criteria-for-web-api-extended-access)
- Exportify: [watsonbox/exportify](https://github.com/watsonbox/exportify)

Ghi chú: chưa đọc được trọn văn bản Terms of Use của Deezer, chỉ có FAQ và guidelines. Câu "không được lưu ảnh" lấy từ FAQ.

---

## 6. So sánh Mochy, SimpMusic và Nutsty

| Tiêu chí | Mochy | SimpMusic | Nutsty (hiện tại) |
|---|---|---|---|
| Nơi lấy dữ liệu | Trong app | Trên web của SimpMusic, app chỉ đọc file | Trong app (daemon Python) |
| Link chia sẻ | Spotify, Apple Music, Tidal, Deezer, YouTube, SoundCloud, cả link rút gọn | Không có trong app (web xử lý Spotify và Apple) | Chỉ playlist Spotify |
| Album / bài lẻ | Có | Có (qua web) | Không |
| File | CSV theo tên cột (TuneMyMusic, Exportify, Mochy), tự đoán `;`/`,` | JSON của riêng SimpMusic | Không |
| Từ tài khoản | Bắt token qua WebView (Spotify, Apple, Tidal, YTM) | Không | Spotify qua `sp_dc`, có đồng bộ hai chiều |
| Mô hình chung | `ImportedTrack`, `ParsedImport` | `LinkImportSong`, `ImportSong` | Không có, dùng dict kiểu Spotify |
| ISRC | Có, là bước khớp thứ hai | Không | Không (trường `isrc` đang chứa nhầm URI) |
| Thuật toán khớp | Tiêu đề 0.5, nghệ sĩ 0.25, thời lượng 0.25, album, ATV/UGC, phạt từ phiên bản, Levenshtein cho chữ không có dấu cách | Lọc lệch ≤3 giây, từ phiên bản trùng khít, Dice ≥0.6, phải trùng nghệ sĩ | Token overlap, 55/35/thời lượng, ngưỡng 50 |
| Số ứng viên | 10 songs + 10 videos | Mặc định của kết quả tìm | 5 |
| Song song | 4 | 4 | 1 (tuần tự) |
| Bài không tìm thấy | Danh sách `unmatched`, "chọn phiên bản khác", ghim | Đếm `notFound`, bỏ playlist rỗng, không ghi gì khi hủy | Bỏ qua lặng lẽ |
| Đồng bộ lại | `PlaylistResync` theo `PlaylistOrigin` | Không | Spotify hai chiều (`spotify_sync`) |
| Điều khoản | Nhiều chỗ xám hoặc vi phạm (token Apple, client_id SoundCloud, token Tidal) | Dồn rủi ro lên server của họ | Xám (Spotify nội bộ) |

---

## 7. Các hướng kiến trúc

### Hướng A: thêm từng nhánh `if source == ...` vào `spotify_importer.py`
- Ưu: nhanh, ít file.
- Nhược: file vốn đã 800 dòng sẽ phình to. Đầu ra vẫn mang `spotifyId`. Bộ khớp yếu vẫn giữ nguyên. Khó kiểm thử từng nguồn. Đi ngược tinh thần modular backend trong `.agents/rules/02-...`.
- Không khuyến nghị.

### Hướng B: gói nguồn nhập + bộ khớp dùng chung (khuyến nghị)

```
backend/importers/
  model.py        # ImportedTrack, ParsedImport, Origin (dataclass), mã lỗi
  registry.py     # detect(url) -> provider, extract_url(), resolve_short_link()
  matcher.py      # TrackMatcher: ISRC, phiên bản, thời lượng, cache, ghim
  manager.py      # ImportJob: song song 3-4 luồng, tiến trình, unmatched, hủy
  match_store.py  # lựa chọn ghim (JSON trong config dir, theo profile)
  sources/
    spotify.py    # bọc lại spotify_importer.fetch_* hiện có
    youtube.py    # ytmusicapi get_playlist / get_album, có sẵn videoId
    deezer.py     # api.deezer.com
    csv_file.py   # tìm cột theo tên header như Mochy
    apple.py      # giai đoạn 2
    soundcloud.py # giai đoạn 2, qua yt-dlp
    tidal.py      # giai đoạn 2, qua tidal_source
```

- **Giao kèo của mỗi nguồn**: `detect(text) -> bool` và `fetch(url, ctx) -> ParsedImport`. Nguồn chỉ **đọc**, không tự khớp, không ghi file.
- **Bộ khớp** lấy phần tốt của hai bên:
  - Theo thứ tự của Mochy: videoId có sẵn → ghim → cache → songs → ISRC → truy vấn dự phòng → videos.
  - Thêm bộ lọc của SimpMusic: từ chỉ phiên bản phải trùng, phải có ít nhất một nghệ sĩ trùng, ưu tiên lệch ≤3 giây.
  - Nguyên tắc "thà bỏ sót còn hơn khớp sai".
  - `source_search.match()` và `spotify_sync` chuyển sang dùng bộ khớp này.
  - Giữ `match_spotify_track_to_ytmusic` làm lớp bọc tương thích để không vỡ đồng bộ.
- **Bài từ SoundCloud** có thể **không cần khớp**: lưu `path` là URL SoundCloud, vì mpv phát thẳng được (`source_search.parse_soundcloud` đã làm vậy). Nên cho người dùng chọn giữa "giữ nguồn gốc" và "khớp sang YouTube Music".
- **Ghi playlist**: một hàm duy nhất qua `playlist_manager.locked()`.
  - Mỗi bài có `source: "<nguồn>_import"` và `sourceIds: {"spotify": "...", "deezer": "..."}`.
  - Vẫn giữ `spotifyId` cho bài từ Spotify để `spotify_sync` không vỡ.
  - Theo SimpMusic: khớp xong hết mới ghi, hủy giữa chừng thì không ghi gì, playlist rỗng thì không tạo.
- **Route mới**: `/api/import/detect`, `/resolve`, `/start`, `/status`, `/cancel`, `/unmatched`, `/rematch`. `/api/spotify/*` cũ chuyển thành alias mỏng gọi sang.
  - Trạng thái trả **mã** (`stage: "fetching"|"matching"|"saving"`, `error: "private"|"not_found"|"network"|"no_tracks"`). QML dịch bằng `I18n.tr`, xử lý luôn lỗi trộn ngôn ngữ ở mục 4.3.
- **Giao diện**: đổi `SpotifyImportModal.qml` thành `ImportModal.qml`.
  - Giữ hiệu ứng đĩa và hàng đợi hiện có.
  - Ô dán link tự nhận nền tảng, hiện nhãn nền tảng bằng icon SVG trong `assets/icons/` (không dùng emoji).
  - Nút "Chọn tệp CSV" dùng `FileDialog`.
  - Màn kết quả liệt kê bài không tìm thấy, mỗi bài có nút "Chọn bản khác".
  - Chip và nút theo quy tắc 8: nền trong suốt + hairline.
  - Mọi chuỗi qua `I18n.tr("…", "…")`.
- **Đa nền tảng (quy tắc 11)**:
  - Thuần Python `urllib` + `pc.get_ssl_context()` (đã chạy được trên Windows).
  - Không cần ffmpeg. yt-dlp đã có trong cả hai bản build.
  - Đường dẫn file đi qua `pathlib`.
  - CSV đọc bằng `encoding="utf-8-sig"`, tự đoán `;`/`,`.
  - `FileDialog` chạy trên cả Quickshell lẫn `compat/`, vì `CreatePlaylistModal.qml` đã dùng.
  - Cần chạy `scripts/verify_qml_compat.py`.
- Ưu: mỗi nguồn khoảng 100–200 dòng, kiểm thử riêng được bằng HTML/JSON mẫu. Bộ khớp tốt hơn sẽ cải thiện luôn tìm kiếm nhiều nguồn và đồng bộ Spotify.
- Nhược: phải refactor `spotify_importer` và di chuyển route. Cần thời gian chuyển `spotify_sync` sang bộ khớp mới một cách cẩn thận (có test hồi quy).

### Hướng C: chuyển đổi trên server (kiểu SimpMusic) qua Cloudflare Worker
- Worker nhận link và trả về JSON đã chuẩn hóa. Daemon chỉ khớp và ghi.
- Ưu: sửa nguồn mà không cần phát hành app mới. **Giữ được khóa MusicKit an toàn** nên có thể dùng Apple Music API chính thức.
- Nhược:
  - Tốn CPU và lượt gọi của Worker.
  - Lộ link playlist của người dùng lên server.
  - IP của Cloudflare dễ bị Spotify, Apple, SoundCloud chặn hoặc giới hạn hơn IP nhà người dùng.
  - Không chạy được khi không có mạng tới Worker.
  - Rủi ro điều khoản dồn về server do chủ dự án đứng tên.
  - Nutsty hiện dùng Worker cho mạng xã hội, chưa có tiền lệ cho tác vụ nặng.

### Khuyến nghị
Chọn **Hướng B**. Chỉ mượn một mảnh nhỏ của C khi cần: một endpoint `/apple/token` trên Worker để ký developer token MusicKit ngắn hạn, nếu chủ dự án đồng ý trả phí Apple Developer Program. Lộ trình đề xuất:

1. **Giai đoạn 1 (sạch, ít rủi ro)**: tạo `importers/` + `matcher.py`, bọc Spotify, thêm CSV (Exportify/TuneMyMusic/Mochy), YouTube Music, Deezer. Sửa trường `isrc`, thêm bước khớp theo ISRC (Deezer và Exportify cung cấp ISRC). Làm modal chung, danh sách bài không tìm thấy, backend trả mã lỗi.
2. **Giai đoạn 2 (cần quyết định)**:
   - Apple Music: nhập file XML/TXT xuất từ Music (sạch). Đọc link công khai thì chọn **một** trong hai: (a) scrape trang SSR (xám, không tốn phí) hoặc (b) MusicKit chính thức qua Worker (sạch, tốn phí). **Không** lấy token từ JS của web player như Mochy.
   - SoundCloud qua yt-dlp, mặc định giữ URL SoundCloud để phát thẳng.
   - Tidal qua phiên `tidal_source` sẵn có. Không hardcode token công khai.
3. **Giai đoạn 3**: tổng quát hóa "đồng bộ lại" theo `Origin` (kéo một chiều cho mọi nguồn). Giữ đồng bộ hai chiều riêng cho Spotify.

---

## 8. Quyết định của người dùng (2026-12-15)

1. **Vùng xám: chấp nhận.** Được scrape trang Apple Music công khai, đọc SoundCloud qua yt-dlp, và giữ cách lấy Spotify nội bộ như hiện tại.
2. **Không trả phí Apple.** Không dùng MusicKit chính thức, không cần endpoint ký token trên Worker. Hướng C bỏ hẳn.
3. **Bài SoundCloud phát thẳng từ SoundCloud.** Lưu `path` là URL SoundCloud, không khớp sang YouTube Music.
4. **Thứ tự: SoundCloud → Apple Music → các nguồn còn lại** (YouTube Music, Deezer, CSV, Tidal).

### Lộ trình đã chỉnh theo quyết định
- **Bước 0, khung chung** (bắt buộc làm trước): gói `importers/` (model, registry, manager, route `/api/import/*` trả mã lỗi), `ImportModal.qml` song ngữ, và alias cho `/api/spotify/*`. Spotify được bọc lại để không vỡ gì. `matcher.py` có thể làm trong bước này hoặc sang bước 2, vì SoundCloud không cần khớp.
- **Bước 1, SoundCloud**: `sources/soundcloud.py` chạy `yt-dlp --flat-playlist -J` trên link set hoặc album, hỗ trợ cả link rút gọn `on.soundcloud.com` và set riêng tư có `s-…`. Mỗi bài lưu `path` là URL SoundCloud, `source: "soundcloud_import"`, ảnh lấy theo `source_search._sc_image`.
  - **Bẫy cần kiểm tra trước khi làm**: tải nhạc (`download_manager.py`, khóa theo `videoId`), Nghe Cùng (event mang `videoId`, xem footguns), lời bài hát và liked đều giả định bài có `videoId`. Phải rà các chỗ này với bài chỉ có `path` là SoundCloud. Nếu chưa hỗ trợ thì ẩn nút tải cho loại bài này, không âm thầm hỏng.
- **Bước 2, Apple Music**: thêm `sources/apple.py` và `matcher.py` (có ISRC).
  - Playlist công khai: scrape JSON `serialized-server-data` trên trang SSR, thử storefront trong URL, rồi `us`, rồi `gb` (giống `fetchApple` và `parseApplePage` của Mochy).
  - Album và bài lẻ: dùng iTunes Lookup API.
  - Nhập file XML/TXT xuất từ app Music.
  - **Đã đổi theo yêu cầu người dùng (2026-12-15)**: lấy JWT từ JS của web player như Mochy là đường chính (amp-api, có ISRC, đủ mọi trang). Token cache trong thư mục tạm tới khi hết hạn, gặp 401 thì lấy lại một lần. Trang SSR chỉ còn là đường dự phòng, báo "partial" vì có thể thiếu bài.
- **Bước 3, các nguồn còn lại**: YouTube Music (ytmusicapi, có sẵn videoId), Deezer (API công khai, có ISRC), CSV (Exportify, TuneMyMusic, Mochy), Tidal (qua phiên `tidal_source`), rồi chuyển `spotify_sync` và `source_search.match()` sang bộ khớp mới.

## 9. Đã làm (2026-12-15)
- `backend/import_hub.py`, `import_soundcloud.py`, `import_apple.py`, `import_matcher.py`; route `/api/import/{resolve,start,status,cancel}` ở `route_dispatcher.py` và `auth_server.py`. Không tạo gói `importers/` và không đổi tên modal: giữ `SpotifyImportModal.qml`, Spotify vẫn đi đường cũ.
- SoundCloud: bài ALLOW phát thẳng từ SoundCloud; bài SNIP (nghe thử 30 giây), BLOCK, riêng tư thiếu token thì tìm trên YouTube Music.
- Bài phát từ SoundCloud: nút tải báo chưa hỗ trợ; Nghe Cùng nhận diện bài theo URL (`streamKey`) thay vì `videoId`. Liked và lời bài hát vốn khớp theo tên, không cần sửa.
- Test: `scripts/test_import_hub.py`, `scripts/test_listen_soundcloud.cjs`.
