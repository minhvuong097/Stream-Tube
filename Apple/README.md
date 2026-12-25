# Stream Tube cho Apple (macOS + iOS)

Ứng dụng YouTube gốc cho **macOS 14+** và **iOS 17+**, viết bằng **SwiftUI** và **AVFoundation**, dùng chung một lõi xử lý cho cả hai nền tảng. Không dùng thư viện hay gói phụ thuộc bên thứ ba, không có quảng cáo, không thu thập dữ liệu; mọi thứ chạy trực tiếp trên thiết bị.

## Tính năng

- **Giao diện gốc**
  - iOS: `TabView` (Home, Search, Shorts, Subscriptions, Library) với `NavigationStack` cho từng tab.
  - macOS: `NavigationSplitView` với sidebar, thanh công cụ và menu **Playback → Settings… (⌘,)**.
  - Chế độ Sáng / Tối / Hệ thống, màu nhấn tùy chọn, thumbnail bo góc, ẩn tab Shorts.
- **Trang chủ & Khám phá**
  - Feed Home từ InnerTube (đăng nhập thì dùng feed tài khoản), tải thêm khi cuộn, kéo để làm mới.
  - Mục *Continue watching* dựa trên tiến độ xem đã lưu.
  - Bộ lọc nội dung: ẩn Shorts / Live / Upcoming / video đã xem, từ khóa chặn, kênh chặn và "Không quan tâm" (lưu theo video id).
- **Tìm kiếm**
  - Gợi ý tìm kiếm (JSONP), lịch sử tìm kiếm, bộ lọc YouTube (sắp xếp, thời gian đăng, loại, thời lượng, Live, 4K, HD, phụ đề, Creative Commons, HDR) mã hóa protobuf giống youtube.com.
  - Dán liên kết YouTube, `youtu.be`, `streamtube://`, handle `@ten`, ID kênh / playlist / video để mở trực tiếp.
- **Video & Player**
  - Lấy luồng HLS từ client `VISIONOS` / `IOS` của InnerTube (giống bản desktop), có dự phòng luồng progressive (MP4).
  - `AVPlayerViewController` trên iOS và `AVPlayerView` trên macOS; overlay điều khiển, phụ đề WebVTT tự phân tích (bật/tắt, chọn track), tua, tốc độ phát, chọn chất lượng (HLS variant / progressive), chương (chapters), tua đến chương, phát tự động video kế tiếp, lặp lại, ghi nhớ vị trí đang xem và tốc độ theo kênh.
  - Phát nền trên iOS (audio session + remote command center + Now Playing), tự tạm dừng khi app vào nền nếu tắt *Keep playing in background*.
  - **Shorts**: trình phát dọc phân trang, tự chuyển bài (hoặc lặp lại khi tắt tự chuyển), tắt/bật tiếng, mở sang màn hình xem thường.
- **Tích hợp cộng đồng**
  - **SponsorBlock**: tự động tua / hiện nút tua / chỉ hiện trên thanh tua / tắt cho từng loại phân đoạn; gửi `markViewed` kèm ID người dùng tùy chọn; bỏ qua phân đoạn ngắn hơn ngưỡng tối thiểu.
  - **DeArrow**: tiêu đề và thumbnail cộng đồng (có thể tùy chỉnh máy chủ).
  - **Return YouTube Dislike**: hiển thị lượt không thích và tỷ lệ phần trăm tùy chọn.
  - **Bình luận**: đọc và phân trang từ continuation, sắp xếp mặc định / mới nhất, hiển thị số câu trả lời (chỉ đọc).
- **Kênh, Playlist, Thư viện**
  - Trang kênh: banner, avatar, số người đăng ký, mô tả, các tab của kênh (Video, Shorts, Live, Playlist…), tải thêm; theo dõi (đăng ký) cục bộ và đồng bộ với tài khoản khi đã đăng nhập; chặn kênh.
  - Playlist YouTube: danh sách video, tải thêm.
  - Thư viện cục bộ: **Watch later**, **Liked videos**, **Favorites**, playlist tự tạo (tạo / đổi tên / xóa, thêm / bỏ video), lịch sử xem, tìm kiếm gần đây.
  - Feed đăng ký cục bộ: tải Atom feed của từng kênh song song, gộp và sắp xếp mới nhất trước; nhập kênh đang đăng ký từ tài khoản YouTube.
- **Tài khoản (OAuth thiết bị kiểu TV)**
  - Đăng nhập bằng mã thiết bị (`youtube.com/activate`), hiển thị mã người dùng, đếm ngược thời gian hết hạn, tự thăm dò token, tự làm mới token.
  - Token lưu trong **Keychain** (service `com.streamtube.apple`), không lưu cookie trình duyệt.
  - Thích / không thích video, đăng ký / hủy đăng ký kênh, đồng bộ danh sách đăng ký và feed Home cá nhân.
  - Giới hạn có chủ đích: chỉ dùng luồng thiết bị TV, **không đăng bình luận**, không đọc cookie tài khoản.
- **Tải ngoại tuyến**
  - Tải HLS: tải playlist master / media và toàn bộ phân đoạn (kể cả init map / audio rendition), viết lại thành playlist cục bộ để `AVPlayer` phát trực tiếp từ đĩa; với luồng progressive thì tải file MP4.
  - Hàng đợi tải có tiến độ, tạm hủy, thử lại, xóa, xóa các mục đã xong, phát ngoại tuyến ngay trong app.
  - Chọn chất lượng tải (tối đa 2160p) và chế độ chỉ tải âm thanh.
- **Mạng & lưu trữ**
  - Proxy HTTP/HTTPS hoặc SOCKS (đổi trực tiếp trong Settings, không cần khởi động lại).
  - Ngôn ngữ / vùng nội dung cho API (`hl`, `gl`).
  - Cài đặt, thư viện và danh sách tải lưu dạng JSON trong `Application Support/StreamTube`; ghi nguyên tử (atomic); khi đọc sẽ trộn với giá trị mặc định để nâng cấp lược đồ không làm hỏng dữ liệu cũ.
  - `PrivacyInfo.xcprivacy`: không theo dõi, không thu thập dữ liệu.

## Yêu cầu

- macOS 14.0 trở lên (Sonoma) hoặc iOS / iPadOS 17.0 trở lên.
- Xcode 15.0 trở lên (khuyến nghị Xcode 15.4+ hoặc 16.x).
- Không cần cài thêm gói nào; project dùng sẵn SwiftUI, AVKit, AVFoundation, MediaPlayer, CryptoKit, Keychain, Combine.

## Mở và chạy

Mở project có sẵn:

```bash
open Apple/StreamTube.xcodeproj
```

Chọn scheme:

- **StreamTube** — app iOS (iPhone / iPad) và test `StreamTubeTests`.
- **StreamTube-macOS** — app macOS và test `StreamTube-macOSTests`.

Trong *Signing & Capabilities*, chọn Team của bạn nếu muốn chạy trên thiết bị thật. Bundle ID mặc định là `com.streamtube.apple`; đổi nếu cần. macOS dùng App Sandbox + quyền mạng ra ngoài (`StreamTube-macOS.entitlements`) và ký cục bộ kiểu *Sign to Run Locally* (`CODE_SIGN_STYLE = Manual`, `CODE_SIGN_IDENTITY = "-"`), nên build máy Mac không cần tài khoản Apple Developer; khi muốn ký Developer ID để phân phối, đổi signing trong Xcode.

### Dòng lệnh

```bash
# Build macOS
xcodebuild -project Apple/StreamTube.xcodeproj -scheme StreamTube-macOS \
  -configuration Debug -destination 'platform=macOS' build

# Chạy test trên macOS
xcodebuild -project Apple/StreamTube.xcodeproj -scheme StreamTube-macOS \
  -configuration Debug -destination 'platform=macOS' test

# Build iOS cho Simulator
xcodebuild -project Apple/StreamTube.xcodeproj -scheme StreamTube \
  -configuration Debug -destination 'generic/platform=iOS Simulator' build

# Chạy test trên Simulator (thay <UDID> bằng `xcrun simctl list devices available`)
xcodebuild -project Apple/StreamTube.xcodeproj -scheme StreamTube \
  -configuration Debug -destination 'id=<UDID>' test
```

Trên máy CI không có chứng chỉ ký, thêm `CODE_SIGNING_ALLOWED=NO` sau `xcodebuild`.

### Không có máy Mac?

Bạn vẫn biên dịch và chạy kiểm thử được nhờ GitHub Actions (miễn phí cho repository public), trên runner `macos-15-intel` (macOS 15, Intel) có sẵn Xcode:

1. Đưa mã nguồn (gồm `Apple/` và `.github/workflows/apple.yml`) lên một repository GitHub.
2. Vào tab **Actions** → chọn workflow **Apple** → **Run workflow** (workflow cũng tự chạy khi push vào `main`/`master` hoặc mở pull request có thay đổi trong `Apple/`).
3. Workflow có hai job chạy song song:
   - **macOS build and tests**: build app, xác minh chữ ký ad-hoc, đóng gói `StreamTube-macOS.zip`, tải lên artifact **StreamTube-macOS**, rồi chạy `StreamTube-macOSTests`.
   - **iOS build and tests**: build app cho Simulator, tải lên artifact **StreamTube-iOS-Simulator**, build bản Release cho thiết bị và đóng gói IPA chưa ký thành artifact **StreamTube-iOS-unsigned**, rồi chạy `StreamTubeTests` trên Simulator.
4. Tải artifact ở cuối trang chạy (mục **Artifacts**), hoặc xem log từng bước nếu có lỗi biên dịch/test.

Cách dùng từng artifact:

| Artifact | Dùng để làm gì |
| --- | --- |
| `StreamTube-macOS` (`StreamTube-macOS.zip`) | Giải nén ra `StreamTube.app` trên một máy Mac rồi mở. App đã ký ad-hoc kèm App Sandbox; nếu macOS chặn do tải từ Internet, bấm chuột phải → **Open**, hoặc chạy `xattr -dr com.apple.quarantine StreamTube.app`. |
| `StreamTube-iOS-unsigned` (`StreamTube-iOS-unsigned.ipa`) | Cài lên iPhone/iPad bằng công cụ sideload như **Sideloadly** hoặc **AltStore** với Apple ID cá nhân (cần máy Windows hoặc Mac để chạy công cụ; Apple ID miễn phí phải ký lại sau 7 ngày). |
| `StreamTube-iOS-Simulator` (`StreamTube-iOS-Simulator.zip`) | Cài lên iOS Simulator trên máy Mac có Xcode (`xcrun simctl install booted StreamTube.app`). |

Lưu ý: GitHub Actions chỉ build/test và tạo artifact, không có màn hình để dùng app trực tiếp. Muốn vừa lập trình vừa chạy thử tương tác mà không có Mac, hãy thuê cloud Mac theo giờ (MacinCloud, MacStadium, Scaleway Mac mini…). Đưa lên TestFlight/App Store cần tài khoản Apple Developer Program và chứng chỉ ký của bạn. Bản macOS ký ad-hoc có thể không lưu được token Keychain cho tới khi ký bằng Team của bạn (các tính năng còn lại vẫn chạy).

### Sinh lại project / biểu tượng

`StreamTube.xcodeproj` được sinh sẵn trong repo. Khi thêm hoặc xóa file `.swift`, chạy lại:

```bash
node Apple/scripts/generate_xcodeproj.mjs          # ghi lại project
node Apple/scripts/generate_xcodeproj.mjs --check  # chỉ kiểm tra, lỗi nếu lệch
```

Script chỉ cần Node.js (không cần `npm install`) và tự thêm mọi file Swift trong `Apple/StreamTube` / `Apple/StreamTubeTests` vào đúng target (app iOS, app macOS, test iOS, test macOS).

Biểu tượng ứng dụng được tạo bằng:

```bash
node Apple/scripts/generate_icons.mjs
```

(kết quả ghi vào `Apple/StreamTube/Resources/Assets.xcassets/AppIcon.appiconset`).

## Kiểm thử

`Apple/StreamTubeTests/` chứa 8 tệp XCTest (dùng chung cho cả hai nền tảng):

| Tệp | Nội dung |
| --- | --- |
| `ParsingTests.swift` | `J` helpers, `Parsing.duration/count/relativeAge`, chọn thumbnail, giới hạn kích thước avatar |
| `SearchFiltersTests.swift` | Mã hóa protobuf của bộ lọc tìm kiếm, `activeCount`, Codable |
| `HLSPlaylistTests.swift` | Phân tích master / media playlist, gộp variant, ưu tiên SDR, khóa AES-128, MAP, live/VOD, thuộc tính HLS |
| `ItemCollectorTests.swift` | Thu thập video / kênh / playlist / lockup, bỏ quảng cáo, token continuation, chống trùng |
| `CaptionParserTests.swift` | WebVTT, CRLF, sắp xếp cue, làm sạch thẻ và thực thể HTML |
| `LinkParserTests.swift` | Liên kết YouTube / youtu.be / Shorts / Live / embed / handle / deep link, thời điểm bắt đầu |
| `SettingsPersistenceTests.swift` | Round-trip `AppSettings`, trộn mặc định khi nâng cấp JSON, `LibraryData`, proxy, playlist hệ thống, tiến độ xem |
| `ThirdPartyServicesTests.swift` | Hash prefix SponsorBlock / DeArrow, URL thumbnail DeArrow, hành động mặc định theo loại phân đoạn |

GitHub Actions (`.github/workflows/apple.yml`, runner `macos-15-intel`) kiểm tra project không lệch với script sinh, build + test macOS và build + test iOS Simulator, đồng thời tải lên các artifact `StreamTube-macOS`, `StreamTube-iOS-Simulator` và `StreamTube-iOS-unsigned`.

## Cấu trúc thư mục

```
Apple/
├── StreamTube.xcodeproj/            # project Xcode (đã sinh sẵn)
├── StreamTube/
│   ├── App/
│   │   ├── StreamTubeApp.swift      # @main, StateObject dùng chung, commands macOS
│   │   └── RootView.swift           # tab iOS, split view macOS, deep link, proxy, tải dở
│   ├── Core/
│   │   ├── Models/                  # Models.swift, LibraryModels.swift, Settings.swift, SearchFilters.swift
│   │   ├── Networking/              # HTTPClient, InnerTubeClient, YouTubeAPI, ItemCollector, WatchNextParser, CommentsParser, LiveChatParser, RSSClient, ThirdPartyServices
│   │   ├── Playback/                # StreamResolver, PlayerController, CaptionParser
│   │   ├── Account/                 # AccountStore (TV device flow)
│   │   ├── Download/                # DownloadManager (HLS + progressive)
│   │   ├── Storage/                 # KeychainStore, LibraryStore
│   │   └── Utilities/               # JSON, HLSPlaylist, LinkParser
│   ├── UI/                          # Home, Search, Shorts, Subscriptions, Library, Watch, Player, Channel, Playlist, LocalPlaylist/History, Downloads, Account, Settings, components, theme, navigation
│   └── Resources/
│       ├── Assets.xcassets/         # AppIcon (iOS 1024, macOS 16–512 @1x/@2x)
│       ├── Config/                  # Info-iOS.plist, Info-macOS.plist
│       ├── StreamTube-macOS.entitlements
│       └── PrivacyInfo.xcprivacy
├── StreamTubeTests/                 # XCTest
├── scripts/
│   ├── generate_xcodeproj.mjs       # sinh lại .xcodeproj từ danh sách file
│   └── generate_icons.mjs           # sinh AppIcon PNG
└── README.md
```

## Lưu ý và giới hạn

- **Không có quảng cáo**: app phát trực tiếp luồng video do InnerTube trả về nên không tải quảng cáo; nội dung tài trợ trong video được SponsorBlock xử lý.
- **Tài khoản**: chỉ hỗ trợ luồng OAuth thiết bị của YouTube TV. Một số hành động như đăng bình luận, đăng video hoặc quản lý playlist trên YouTube không nằm trong phạm vi ứng dụng.
- **Phụ thuộc InnerTube**: YouTube có thể thay đổi phản hồi hoặc yêu cầu xác minh ("Sign in to confirm you're not a bot"). Khi đó hãy đăng nhập trong app hoặc thử lại sau; phần phân tích nằm trong `Core/Networking` và `Core/Playback/StreamResolver.swift`.
- **Tải ngoại tuyến**: chỉ tải được luồng mà YouTube trả về cho client (không xử lý nội dung có DRM); ước tính dung lượng có thể chênh lệch nhẹ so với file thực tế.
- **Dữ liệu cục bộ**: xóa app hoặc xóa thư mục `Application Support/StreamTube` sẽ xóa cài đặt, thư viện và bản tải; token nằm trong Keychain và bị xóa khi đăng xuất.
- Đây là dự án cá nhân phục vụ học tập / sử dụng cá nhân, không liên kết với YouTube hay Google. Hãy tuân thủ Điều khoản dịch vụ và bản quyền khi sử dụng.
