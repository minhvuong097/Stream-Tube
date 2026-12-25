<p align="center">
  <img src="assets/logo.png" alt="Stream Tube" width="120">
</p>

<h1 align="center">Stream Tube</h1>

<p align="center">
  <strong>Ứng dụng YouTube gốc — không quảng cáo, không theo dõi — cho Windows, Linux, Android, macOS và iOS</strong><br>
  <sub>Native YouTube client for Windows, Linux, Android, macOS and iOS</sub>
</p>

<p align="center">
  <a href="README.md">🇬🇧 English</a> · <b>🇻🇳 Tiếng Việt</b>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/platform-Windows%20%7C%20Linux%20%7C%20Android%20%7C%20macOS%20%7C%20iOS-0078D6" alt="Windows, Linux, Android, macOS và iOS">
  <img src="https://img.shields.io/badge/built%20with-Rust%20%26%20Kotlin%20%26%20Swift-B7410E" alt="Rust, Kotlin và Swift">
  <img src="https://img.shields.io/badge/license-MIT-green" alt="Giấy phép MIT">
  <img src="https://img.shields.io/badge/ads-none-FF0033" alt="Không quảng cáo">
</p>

<p align="center">
  <a href="https://github.com/minhvuong097/Stream-Tube/releases/tag/apple-build-2026-12-25"><b>🍎 Bản dựng Apple mới nhất (macOS + iOS)</b></a>
</p>

<p align="center">
  <a href="docs/screenshots/home.png"><img src="docs/screenshots/home.png" alt="Giao diện trang chủ Stream Tube" width="900"></a>
</p>

## Giới thiệu

**Stream Tube** là ứng dụng YouTube gốc (native) dành cho **Windows, Linux, Android, macOS và iOS** — không cần mở trình duyệt, không quảng cáo, không theo dõi người dùng. Ứng dụng được viết riêng cho từng nền tảng bằng các công nghệ hiện đại: **Rust + GPUI + libmpv** trên máy tính, **Kotlin + Jetpack Compose + Media3** trên Android và **SwiftUI + AVFoundation** trên Apple.

Các tính năng cộng đồng như **SponsorBlock**, **DeArrow** và **Return YouTube Dislike** đều được tích hợp sẵn. Dữ liệu của bạn được lưu cục bộ trên thiết bị; bạn có thể sử dụng mà không cần tài khoản, hoặc đăng nhập để đồng bộ trang chủ, đăng ký, lịch sử xem và danh sách phát.

> Đây là bản fork bổ sung **ứng dụng Apple native (macOS 14+ / iOS 17+)** cùng tài liệu tiếng Việt. Mã nguồn ứng dụng Apple nằm trong [`Apple/`](Apple/README.md).

## Tính năng nổi bật

### Không quảng cáo, không theo dõi

- Không quảng cáo trước, giữa hay phủ lên video: ứng dụng phát trực tiếp luồng video nên quảng cáo không được tải về.
- Không video được tài trợ, banner hay thẻ quảng cáo trong Trang chủ, Tìm kiếm và Shorts.
- Đoạn quảng cáo do nhà sáng tạo lồng trong video được **SponsorBlock** tự động bỏ qua.
- Không cần cài đặt hay cập nhật trình chặn quảng cáo — quảng cáo đơn giản không nằm trong luồng phát của ứng dụng.

### Xem video và điều hướng

- Trang chủ, Shorts, Đăng ký, các danh mục Khám phá, kênh (gồm khóa học và chương trình) và danh sách phát.
- Tìm kiếm với bộ lọc, gợi ý, lịch sử tìm kiếm và tải thêm kết quả khi cuộn.
- Trang chủ cá nhân hóa ngay cả khi không đăng nhập: mục "Dành cho bạn" dựa trên nội dung bạn đã xem và tìm kiếm, kết hợp video mới từ các kênh đã đăng ký.
- Chip *Recently uploaded* trên Trang chủ: video mới trong hai tuần gần nhất, sắp xếp mới nhất trước.
- Tua video, tốc độ phát, chất lượng từ 360p đến 4K, phụ đề tùy chỉnh (phông chữ, màu, độ mờ, nền, viền), chương và ảnh xem trước khi kéo thanh tua.
- Ghi nhớ vị trí đang xem, chất lượng và tốc độ phát; tự động phát video tiếp theo, lặp lại, phát cả danh sách phát như hàng đợi.
- Hỗ trợ live stream (có live chat ở bản máy tính/Android), Shorts ở trình phát dọc, bảng chương bên cạnh trình phát và ảnh động GIF/bộ nhận diện cảm xúc trong bình luận.
- Phím tắt cho phát/tạm dừng, tua, âm lượng, phụ đề, toàn màn hình, rạp hát, PiP và hàng đợi.
- **Phát nền & Picture-in-Picture**: xuất hiện trên màn hình chính (bản máy tính), cửa sổ nổi hoặc mini-player; chế độ *Theater* và toàn màn hình.
- **Chế độ âm thanh**: chỉ tải luồng âm thanh cho podcast, nhạc và hội thảo, tiết kiệm dung lượng.

### Tài khoản và đồng bộ

- **Đăng ký không cần tài khoản**: nguồn cấp đăng ký được xây dựng cục bộ bằng cách tải trực tiếp từng kênh (Atom/RSS).
- Đăng nhập bằng tài khoản Google để có Trang chủ, đăng ký, danh sách phát, lượt thích và nút đăng ký của riêng bạn.
- Trên bản máy tính, Stream Tube mở `youtube.com/activate` với mã đăng nhập đã điền sẵn; lịch sử xem và tìm kiếm gần đây được nhập tự động sau khi đăng nhập.
- **Thư viện cục bộ**: Watch later, Liked videos, Favorites, danh sách phát tự tạo (tạo/đổi tên/xóa, thêm/bỏ video), lịch sử xem và tìm kiếm gần đây.
- **Nhập / xuất dữ liệu**: nhập từ YouTube Takeout, NewPipe, FreeTube hoặc OPML; xuất sang NewPipe JSON, CSV của YouTube, OPML hoặc bản sao lưu đầy đủ.

### Cộng đồng: SponsorBlock, DeArrow, Return YouTube Dislike

- **SponsorBlock**: bỏ qua tự động, hỏi trước, chỉ hiển thị trên thanh tua hoặc bỏ qua cho từng loại phân đoạn; phân đoạn hiển thị theo màu loại trên thanh tua; dùng được Private ID của riêng bạn và xem thống kê đóng góp.
- **DeArrow**: tiêu đề và ảnh thu nhỏ do cộng đồng đóng góp để bạn thấy đúng nội dung video.
- **Return YouTube Dislike**: hiển thị số lượt không thích và tỷ lệ phần trăm.
- **Bộ lọc nội dung**: ẩn Shorts, live, video công chiếu, video dành cho thành viên, video đã xem, bình luận, video liên quan, mô tả, chương, ảnh đại diện kênh, số lượt xem và mục Khám phá. Chặn kênh hoặc từ khóa trên mọi nguồn cấp; nhập danh sách chặn từ FreeTube.

### Tải xuống và xem ngoại tuyến

- **Bản máy tính**: tải video hoặc âm thanh ở mọi chất lượng qua `yt-dlp` (có thể tải `yt-dlp` và FFmpeg ngay trong ứng dụng trên Windows/Linux), kèm chương SponsorBlock và tiến độ tải.
- Chọn định dạng *MP4 (H.264 + AAC, 1080p)* để phát trên TV và đầu phát cũ; lưu phụ đề dạng `.txt` hoặc `.srt`.
- **Bản Apple**: tải HLS (playlist master/media và toàn bộ phân đoạn) hoặc luồng progressive MP4; hàng đợi có tiến độ, tạm hủy, thử lại, xóa và phát ngoại tuyến ngay trong ứng dụng.
- **Bản Android**: tải nền qua WorkManager (MP4 hoặc M4A chỉ âm thanh) vào bộ nhớ ứng dụng hoặc thư mục `Download/Stream Tube`.

### Giao diện và tùy biến

- Giao diện Tối / Sáng / Theo hệ thống, màu nhấn tùy chọn, phong cách bo góc ảnh thu nhỏ, mật độ và tỷ lệ giao diện.
- Hơn 14 ngôn ngữ giao diện (gồm **Tiếng Việt**) trong *Cài đặt → Chung → Ngôn ngữ ứng dụng*.
- Tự kiểm tra bản cập nhật mới khi khởi động và cài đặt trong một lần bấm (bản máy tính, Android); mọi bản tải về được kiểm tra SHA-256 trước khi sử dụng.
- **Proxy HTTP/HTTPS hoặc SOCKS** cho duyệt, phát video, ảnh thu nhỏ, tải xuống và đăng nhập.
- **Chế độ chỉ IPv4**, chọn máy khách phát (TV, visionOS, Android VR hoặc yt-dlp) trên bản máy tính.

## Nền tảng và tải xuống

| Nền tảng | Yêu cầu | Bản dựng / cách cài |
| --- | --- | --- |
| **iPhone / iPad** | iOS / iPadOS 17.0+ | [`StreamTube-iOS-unsigned.ipa`](https://github.com/minhvuong097/Stream-Tube/releases/download/apple-build-2026-12-25/StreamTube-iOS-unsigned.ipa) (chưa ký — xem hướng dẫn bên dưới) |
| **Mac** | macOS 14.0+ (Apple Silicon) | [`StreamTube-macOS.zip`](https://github.com/minhvuong097/Stream-Tube/releases/download/apple-build-2026-12-25/StreamTube-macOS.zip) |
| **iOS Simulator** | Mac có Xcode | [`StreamTube-iOS-Simulator.zip`](https://github.com/minhvuong097/Stream-Tube/releases/download/apple-build-2026-12-25/StreamTube-iOS-Simulator.zip) |
| **Android** | Android 8.0+ (API 26+) | [`StreamTube-Android-1.2.4.apk`](https://github.com/Avaneesh-Inamdar/Stream-Tube-Desktop/releases/tag/android-v1.2.4) |
| **Windows** | Windows 10/11 64-bit | [`StreamTube-*-setup.exe`](https://github.com/Avaneesh-Inamdar/Stream-Tube-Desktop/releases) (hoặc bản portable `.zip`) |
| **Linux** | x86_64 | [`.deb`, `.rpm`, AppImage, `.tar.gz`](https://github.com/Avaneesh-Inamdar/Stream-Tube-Desktop/releases) |

> Bản macOS dành cho Apple Silicon (arm64). Bản desktop Windows/Linux và Android là sản phẩm gốc từ dự án nguồn; xem [Releases của dự án gốc](https://github.com/Avaneesh-Inamdar/Stream-Tube-Desktop/releases).

## Stream Tube cho Apple (macOS + iOS)

Thư mục [`Apple/`](Apple/README.md) chứa ứng dụng **SwiftUI + AVFoundation** dùng chung lõi cho **macOS 14+** và **iOS 17+**, không có thư viện bên thứ ba, không quảng cáo và không thu thập dữ liệu.

**Tính năng chính**

- Giao diện gốc: `TabView` trên iOS, `NavigationSplitView` với sidebar và menu macOS trên Mac; giao diện Sáng/Tối/Hệ thống, màu nhấn tùy chọn.
- Trang chủ, Khám phá, Tìm kiếm với bộ lọc YouTube (mã hóa protobuf), gợi ý và lịch sử tìm kiếm; mở liên kết YouTube, `youtu.be`, `streamtube://`, `@handle`, ID video/kênh/playlist.
- Trình phát `AVPlayerViewController` (iOS) / `AVPlayerView` (macOS): HLS từ máy khách `VISIONOS` / `IOS` (dự phòng MP4 progressive), phụ đề WebVTT, chương, chọn chất lượng, tốc độ phát, tự động phát video kế tiếp, ghi nhớ vị trí xem.
- Shorts dạng trình phát dọc, tự chuyển bài, tắt/bật tiếng.
- **SponsorBlock**, **DeArrow**, **Return YouTube Dislike** và bình luận (chỉ đọc).
- Kênh, danh sách phát, thư viện cục bộ (Watch later, Liked videos, Favorites, playlist tự tạo, lịch sử xem) và nguồn cấp đăng ký cục bộ từ Atom/RSS.
- **Đăng nhập OAuth thiết bị kiểu TV** (`youtube.com/activate`), token lưu trong **Keychain**; thích/không thích, đăng ký/hủy đăng ký kênh. Không đăng bình luận và không đọc cookie trình duyệt.
- **Tải ngoại tuyến**: HLS hoặc MP4, chọn chất lượng tối đa 2160p, chế độ chỉ tải âm thanh; proxy HTTP/HTTPS hoặc SOCKS.
- Phát nền trên iOS, điều khiển từ Trung tâm điều khiển / màn hình khóa, `PrivacyInfo.xcprivacy` (không theo dõi, không thu thập dữ liệu).

### Cài Stream Tube lên iPhone / iPad

IPA được build ở chế độ Release cho arm64 nhưng **chưa được ký** (không có chứng chỉ Apple Developer). Bạn cần ký lại bằng Apple ID cá nhân trước khi cài lên thiết bị:

1. Tải [`StreamTube-iOS-unsigned.ipa`](https://github.com/minhvuong097/Stream-Tube/releases/download/apple-build-2026-12-25/StreamTube-iOS-unsigned.ipa).
2. Trên máy tính Windows (hoặc Mac), cài **Sideloadly** hoặc **AltStore**.
3. Kết nối iPhone/iPad với máy tính, kéo file IPA vào Sideloadly, nhập **Apple ID** của bạn rồi bấm **Start** để ký và cài.
4. Trên thiết bị: **Cài đặt → Cài đặt chung → VPN & Quản lý thiết bị** → tin cậy chứng chỉ Apple ID của bạn.
5. Với Apple ID miễn phí, ứng dụng cần được ký lại sau mỗi **7 ngày** (AltStore/Sideloadly có thể tự động gia hạn); Apple Developer Program cho phép ký lâu dài và đưa lên TestFlight/App Store.

### Cài Stream Tube lên Mac

1. Tải [`StreamTube-macOS.zip`](https://github.com/minhvuong097/Stream-Tube/releases/download/apple-build-2026-12-25/StreamTube-macOS.zip) và giải nén để có `StreamTube.app`.
2. Chuyển `StreamTube.app` vào thư mục **Applications** rồi mở.
3. Nếu macOS chặn ứng dụng tải từ Internet (app ký ad-hoc, chưa notarize), bấm chuột phải vào app → **Open**, hoặc chạy:

   ```sh
   xattr -dr com.apple.quarantine /Applications/StreamTube.app
   ```

### Tự build không cần máy Mac

Bạn không cần sở hữu máy Mac để biên dịch hoặc chạy kiểm thử. Workflow **Apple** (`.github/workflows/apple.yml`) chạy miễn phí trên GitHub Actions với runner `macos-15-intel`:

1. Vào tab **Actions** → chọn workflow **Apple** → **Run workflow** (hoặc push thay đổi trong `Apple/` lên `main`).
2. Hai job chạy song song:
   - **macOS build and tests**: build app, xác minh chữ ký ad-hoc, đóng gói `StreamTube-macOS.zip`, chạy `StreamTube-macOSTests`.
   - **iOS build and tests**: build app cho Simulator, build bản Release cho thiết bị và đóng gói IPA chưa ký, rồi chạy `StreamTubeTests` trên Simulator.
3. Tải các artifact ở cuối trang chạy: `StreamTube-macOS`, `StreamTube-iOS-Simulator`, `StreamTube-iOS-unsigned`.
4. Có thể chọn runner (`macos-15-intel`, `macos-15`, `macos-26`) khi bấm **Run workflow**. Lưu ý GitHub có thể xếp hàng lâu hơn vào giờ cao điểm.

Lần build gần nhất (workflow run [#51812947237](https://github.com/minhvuong097/Stream-Tube/actions/runs/51812947237)) đã pass toàn bộ build và kiểm thử trên cả macOS và iOS Simulator; sản phẩm được đính kèm trong [release `apple-build-2026-12-25`](https://github.com/minhvuong097/Stream-Tube/releases/tag/apple-build-2026-12-25).

Chi tiết đầy đủ về mã nguồn, kiến trúc, kiểm thử và giới hạn: [`Apple/README.md`](Apple/README.md).

## Stream Tube cho Android

Thư mục `Android/StreamTube-Android/` chứa ứng dụng Android gốc (phiên bản `1.2.4`, Android 8.0+ / API 26+), viết bằng **Kotlin**, **Jetpack Compose (Material 3 + Material You)**, **Media3 (ExoPlayer)**, **Room** và **NewPipeExtractor**.

<p align="center">
  <img src="docs/screenshots/android.png" alt="Stream Tube Android — Trình phát" width="260" />
  <img src="docs/screenshots/android-comments.png" alt="Stream Tube Android — Bình luận" width="260" />
  <img src="docs/screenshots/android-channel.png" alt="Stream Tube Android — Kênh & Mini-Player" width="260" />
</p>

- **Trang chủ theo sở thích**: đề xuất từ nội dung bạn xem/tìm kiếm và tài khoản Google (khi đăng nhập), kéo để làm mới, tải thêm khi cuộn.
- **Live chat**: đọc chat nổi bật hoặc mọi tin nhắn và trò chuyện khi đã đăng nhập.
- **Trình phát như YouTube**: tự động phát, phụ đề, thẻ màn hình kết thúc, đếm ngược "Tiếp theo", thích/không thích/bình luận/lưu/chia sẻ, chương và bình luận cạnh video, vuốt lên để xem thêm video.
- **Đồng bộ tài khoản**: đăng nhập để lấy đăng ký, lịch sử xem và lịch sử tìm kiếm; kéo xuống ở tab **Bạn** để đồng bộ lại.
- **Không quảng cáo**: luồng DASH/HLS/progressive đến 4K, chọn codec (AV1, VP9, H.264), chỉ âm thanh, tốc độ phát, chương, ảnh xem trước, phụ đề tùy chỉnh, mini-player, PiP và điều khiển trên màn hình khóa.
- **Shorts**: trình phát dọc riêng, giữ để phát 2x, kéo lên để xem bình luận, tự chuyển bài.
- **Cộng đồng & ngoại tuyến**: SponsorBlock đầy đủ theo từng loại, Return YouTube Dislike, DeArrow, tải nền MP4/M4A bằng WorkManager.
- **Riêng tư & cập nhật**: chỉ HTTPS, proxy IPv4-only / HTTP / SOCKS5, token lưu bằng Android Keystore, tự cập nhật APK qua GitHub Releases có kiểm tra SHA-256.

Tải APK: [`StreamTube-Android-1.2.4.apk`](https://github.com/Avaneesh-Inamdar/Stream-Tube-Desktop/releases/tag/android-v1.2.4).

## Ảnh chụp màn hình

<table>
  <tr>
    <td><img src="docs/screenshots/live.png" alt="Live stream với live chat"></td>
    <td><img src="docs/screenshots/search.png" alt="Kết quả tìm kiếm"></td>
  </tr>
  <tr>
    <td align="center">Live stream với live chat</td>
    <td align="center">Tìm kiếm</td>
  </tr>
  <tr>
    <td><img src="docs/screenshots/settings.png" alt="Cài đặt chung"></td>
    <td><img src="docs/screenshots/sponsorblock.png" alt="Cài đặt SponsorBlock"></td>
  </tr>
  <tr>
    <td align="center">Cài đặt</td>
    <td align="center">SponsorBlock và DeArrow</td>
  </tr>
  <tr>
    <td colspan="2" align="center"><img src="docs/screenshots/stats.png" alt="Thống kê cho người tò mò" width="60%"><br>Thống kê cho người tò mò (Stats for nerds)</td>
  </tr>
</table>

## Build từ mã nguồn

### Ứng dụng máy tính (Rust + GPUI)

Yêu cầu:

- **Rust 1.92 trở lên** ([rustup.rs](https://rustup.rs)).
- **libmpv** — tải `mpv-dev-x86_64` từ [bản build của shinchiro](https://github.com/shinchiro/mpv-winbuild-cmake/releases) và đặt `libmpv-2.dll` vào `third_party/mpv/` (không nằm trong repo vì dung lượng hơn 100 MB).
- **yt-dlp** (khuyến nghị, tùy chọn) — có trong `PATH` hoặc trỏ tới trong *Cài đặt → Backend & mạng*; dùng để tải xuống và dự phòng khi bộ trích xuất tích hợp không lấy được luồng.

```sh
git clone https://github.com/Avaneesh-Inamdar/Stream-Tube-Desktop.git
cd Stream-Tube-Desktop
cargo build --release
```

Trên Windows, file thực thi nằm ở `target\release\streamtube.exe`; sao chép `libmpv-2.dll` bên cạnh nếu chạy ở nơi khác. Để tạo bộ cài, cài [Inno Setup 6](https://jrsoftware.org/isinfo.php) rồi chạy:

```powershell
ISCC.exe /DAppVersion=1.2.0 installer\streamtube.iss
```

Trên Linux, cài các gói trong [`.github/workflows/linux.yml`](.github/workflows/linux.yml) rồi chạy `cargo build --release`.

### Ứng dụng Apple (SwiftUI)

Cần macOS 14+ và Xcode 15.4+ / 16.x. Mở `Apple/StreamTube.xcodeproj`, chọn scheme `StreamTube` (iOS) hoặc `StreamTube-macOS` (macOS):

```sh
open Apple/StreamTube.xcodeproj

# Build macOS
xcodebuild -project Apple/StreamTube.xcodeproj -scheme StreamTube-macOS \
  -configuration Debug -destination 'platform=macOS' build

# Build iOS cho Simulator
xcodebuild -project Apple/StreamTube.xcodeproj -scheme StreamTube \
  -configuration Debug -destination 'generic/platform=iOS Simulator' build
```

Khi thêm hoặc xóa tệp Swift, sinh lại project Xcode (chỉ cần Node.js):

```sh
node Apple/scripts/generate_xcodeproj.mjs          # ghi lại project
node Apple/scripts/generate_xcodeproj.mjs --check  # kiểm tra project không lệch
```

Xem thêm [`Apple/README.md`](Apple/README.md) để biết lệnh test, cấu trúc thư mục và giới hạn.

### Ứng dụng Android

Mã nguồn và hướng dẫn build nằm trong `Android/StreamTube-Android/` (Gradle + Android SDK). APK chính thức được phát hành qua GitHub Releases.

## Nơi lưu dữ liệu

- **Windows**: `%APPDATA%\StreamTube\streamtube.db` (lịch sử, đăng ký) và `settings.json` (cài đặt, bộ lọc, SponsorBlock).
- **Linux**: `~/.local/share/StreamTube/`.
- Đặt biến môi trường `STREAMTUBE_DATA_DIR` để lưu dữ liệu ở nơi khác. Trên Windows, tạo tệp `portable.txt` cạnh `streamtube.exe` để lưu mọi thứ vào thư mục `Data` bên cạnh ứng dụng.
- **Apple**: cài đặt, thư viện và danh sách tải lưu dạng JSON trong `Application Support/StreamTube`; token đăng nhập lưu trong **Keychain** (service `com.streamtube.apple`).
- **Android**: cơ sở dữ liệu Room SQLite và bộ nhớ ứng dụng; token lưu bằng Android Keystore.

## Cấu trúc dự án

```
src/            Ứng dụng máy tính (Rust + GPUI + libmpv)
  api/          Innertube, trích xuất luồng, đăng nhập, SponsorBlock/DeArrow/RYD
  player/       Giao kết libmpv, điều khiển phát, giao diện player, proxy luồng cục bộ
  ui/           Vỏ ứng dụng, trang (home, watch, shorts, settings…), thẻ, cửa sổ PiP
  i18n/         Bản dịch giao diện (locales/)
  feed.rs       Nguồn cấp đăng ký cục bộ
  import.rs     Nhập Takeout / NewPipe / FreeTube / OPML
  store.rs      Lưu trữ SQLite
Android/        Ứng dụng Android (Kotlin + Jetpack Compose + Media3)
Apple/          Ứng dụng Apple dùng chung cho macOS + iOS (SwiftUI + AVFoundation)
  StreamTube/   App, Core (Models, Networking, Playback, Account, Download, Storage, Utilities), UI, Resources
  StreamTubeTests/  XCTest (8 tệp)
  scripts/      Sinh project Xcode và AppIcon
.github/workflows/  CI cho Windows, Linux, Android và Apple (apple.yml)
```

## Kiểm thử

- **Apple**: `Apple/StreamTubeTests/` gồm 8 bộ XCTest dùng chung cho macOS và iOS (phân tích JSON, bộ lọc tìm kiếm, HLS playlist, thu thập mục, WebVTT, phân tích liên kết, lưu cài đặt, dịch vụ cộng đồng). Workflow **Apple** tự động build và chạy test trên cả macOS lẫn iOS Simulator.
- **Desktop / Android**: kiểm tra bằng `cargo test` và Gradle tương ứng; xem log các workflow trong `.github/workflows/`.

## Vấn đề đã biết

- YouTube đôi khi yêu cầu "Sign in to confirm you're not a bot". Hãy đăng nhập trong ứng dụng; nếu vẫn gặp, cập nhật `yt-dlp` thường khắc phục được.
- Windows là nền tảng chính của bản desktop Rust/GPUI; bản Linux ít được thử nghiệm hơn.
- Ứng dụng Apple phụ thuộc vào phản hồi InnerTube; YouTube có thể thay đổi API hoặc yêu cầu xác minh.
- Bản macOS/Apple ký ad-hoc có thể không lưu được token Keychain cho tới khi ký bằng Apple Developer Team của bạn (các tính năng còn lại vẫn chạy).
- IPA iOS chưa được ký; cần ký bằng Apple ID cá nhân hoặc chứng chỉ Developer trước khi cài lên thiết bị thật.

## Đóng góp

Pull request luôn được chào đón. Xem [`CONTRIBUTING.md`](CONTRIBUTING.md) để biết cách build, tiêu chí một PR dễ được duyệt và những gì sẽ không được chấp nhận.

## Ghi công

Stream Tube được xây dựng dựa trên công sức của nhiều dự án mã nguồn mở:
[mpv](https://mpv.io), [yt-dlp](https://github.com/yt-dlp/yt-dlp), [SponsorBlock](https://sponsor.ajay.app), [DeArrow](https://dearrow.ajay.app), [Return YouTube Dislike](https://returnyoutubedislike.com), [GPUI](https://www.gpui.rs), [FFmpeg](https://ffmpeg.org) và kho lưu trữ chú thích video do [Archive Team](https://wiki.archiveteam.org/index.php/YouTube/Annotations) lưu giữ.

Cảm ơn tất cả mọi người đã đóng góp sửa lỗi và tính năng. Đây là dự án độc lập, không liên kết hay được YouTube hoặc Google bảo trợ.

## Giấy phép

[MIT](LICENSE)
