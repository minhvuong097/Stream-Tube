<p align="center">
  <img src="assets/logo.png" alt="Stream Tube" width="120">
</p>

<h1 align="center">Stream Tube</h1>

<p align="center">
  <strong>Ứng dụng YouTube gốc — không quảng cáo, không theo dõi — cho Windows, Linux, Android, macOS và iOS</strong><br>
  <em>A native, ad-free, privacy-first YouTube client for Windows, Linux, Android, macOS and iOS.</em><br>
  No browser, no ads, no tracking. SponsorBlock, DeArrow and Return YouTube Dislike built in.
</p>

<p align="center">
  <a href="https://github.com/minhvuong097/Stream-Tube/releases/tag/apple-build-2026-12-25"><b>🍎 Tải bản Apple</b></a>
</p>

<p align="center">
  <a href="#tải-về-và-cài-đặt"><img src="https://img.shields.io/badge/platform-Windows%20%7C%20Linux%20%7C%20Android%20%7C%20macOS%20%7C%20iOS-0078D6" alt="Windows, Linux, Android, macOS, and iOS"></a>
  <a href="https://github.com/Avaneesh-Inamdar/Stream-Tube-Desktop/releases"><img src="https://img.shields.io/github/v/release/Avaneesh-Inamdar/Stream-Tube-Desktop?include_prereleases&sort=semver&label=release" alt="Latest release"></a>
  <a href="https://github.com/Avaneesh-Inamdar/Stream-Tube-Desktop/releases"><img src="https://img.shields.io/github/downloads/Avaneesh-Inamdar/Stream-Tube-Desktop/total?label=downloads&color=FF0033&cacheSeconds=3600" alt="Total downloads"></a>
  <a href="#-tiếng-việt"><img src="https://img.shields.io/badge/built%20with-Rust%20%26%20Kotlin%20%26%20Swift-B7410E" alt="Rust, Kotlin and Swift"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-green" alt="MIT license"></a>
</p>

<p align="center">
  <strong>🍎 Stream Tube for Apple (macOS + iOS)</strong>
</p>

<p align="center">
  Bản dựng sẵn cho iPhone/iPad và Mac:<br>
  <a href="https://github.com/minhvuong097/Stream-Tube/releases/download/apple-build-2026-12-25/StreamTube-iOS-unsigned.ipa"><b>Tải StreamTube-iOS-unsigned.ipa</b></a> ·
  <a href="https://github.com/minhvuong097/Stream-Tube/releases/download/apple-build-2026-12-25/StreamTube-macOS.zip">StreamTube-macOS.zip</a> ·
  <a href="Apple/README.md">Hướng dẫn &amp; mã nguồn</a>
</p>

<p align="center">
  <strong>📱 Stream Tube cho Android đã ra mắt!</strong>
</p>

<p align="center">
  Trải nghiệm YouTube không quảng cáo, riêng tư tương tự ngay trên điện thoại — Trang chủ, đăng ký và lịch sử được đồng bộ từ tài khoản Google của bạn.<br>
  <a href="https://github.com/Avaneesh-Inamdar/Stream-Tube-Desktop/releases/tag/android-v1.2.4"><b>Tải StreamTube-Android-1.2.4.apk</b></a> · <a href="#-tiếng-việt">Xem tính năng</a>
</p>

<p align="center">
  <img src="docs/screenshots/home-vi.png" alt="Giao diện Stream Tube" width="900">
</p>

---

## 🇻🇳 Tiếng Việt

**Stream Tube** là ứng dụng YouTube gốc (native), **không quảng cáo, không theo dõi**, dành cho **Windows, Linux, Android, macOS và iOS**. Ứng dụng dùng công nghệ gốc của từng nền tảng — **Rust + GPUI + libmpv** trên máy tính, **Kotlin + Jetpack Compose + Media3** trên Android và **SwiftUI + AVFoundation** trên Apple — với **SponsorBlock**, **DeArrow** và **Return YouTube Dislike** tích hợp sẵn.

- 🚫 **Không quảng cáo, không theo dõi**: phát trực tiếp luồng video, không tải quảng cáo, không thu thập dữ liệu.
- 🎬 **Đầy đủ tính năng**: Trang chủ, Shorts, Đăng ký, Tìm kiếm có bộ lọc, kênh, danh sách phát, thư viện cục bộ, phụ đề, chương, tốc độ phát, PiP, phát nền.
- 👤 **Tài khoản tùy chọn**: dùng hoàn toàn cục bộ không cần đăng nhập, hoặc đăng nhập để đồng bộ Trang chủ, đăng ký, lịch sử xem và danh sách phát.
- 📥 **Tải ngoại tuyến**: tải video hoặc chỉ âm thanh, phát lại ngay trong ứng dụng.
- 🧹 **Ít nhiễu**: SponsorBlock theo từng loại phân đoạn, DeArrow, Return YouTube Dislike, ẩn Shorts / live / video đã xem, chặn kênh và từ khóa.
- 🌐 **Hơn 14 ngôn ngữ giao diện**, có **Tiếng Việt**, cùng proxy HTTP/SOCKS và chế độ chỉ IPv4.

### Tải về và cài đặt

| Nền tảng | Yêu cầu | Bản dựng |
| --- | --- | --- |
| **iPhone / iPad** | iOS 17+ | [StreamTube-iOS-unsigned.ipa](https://github.com/minhvuong097/Stream-Tube/releases/download/apple-build-2026-12-25/StreamTube-iOS-unsigned.ipa) — IPA chưa ký, cần ký bằng Sideloadly/AltStore với Apple ID cá nhân |
| **Mac** | macOS 14+ (Apple Silicon) | [StreamTube-macOS.zip](https://github.com/minhvuong097/Stream-Tube/releases/download/apple-build-2026-12-25/StreamTube-macOS.zip) |
| **Android** | Android 8.0+ | [StreamTube-Android-1.2.4.apk](https://github.com/Avaneesh-Inamdar/Stream-Tube-Desktop/releases/tag/android-v1.2.4) |
| **Windows** | Windows 10/11 64-bit | [StreamTube-*-setup.exe / bản portable](https://github.com/Avaneesh-Inamdar/Stream-Tube-Desktop/releases) |
| **Linux** | x86_64 | [.deb / .rpm / AppImage / .tar.gz](https://github.com/Avaneesh-Inamdar/Stream-Tube-Desktop/releases) |

**Cài lên iPhone/iPad:** tải Sideloadly (hoặc AltStore) trên máy tính → kéo file IPA vào → nhập Apple ID → bấm **Start** → trên iPhone vào **Cài đặt → Cài đặt chung → VPN & Quản lý thiết bị** để tin cậy chứng chỉ. Apple ID miễn phí cần ký lại sau mỗi 7 ngày.

**Tự build không cần máy Mac:** vào tab **Actions** → workflow **Apple** → **Run workflow**. Workflow dùng runner `macos-15-intel`, build và chạy kiểm thử cả macOS lẫn iOS Simulator, rồi xuất các artifact `StreamTube-macOS`, `StreamTube-iOS-Simulator`, `StreamTube-iOS-unsigned`. Bản build gần nhất đã pass toàn bộ (run [#51812947237](https://github.com/minhvuong097/Stream-Tube/actions/runs/51812947237)).

---

## Đóng góp

Pull request luôn được chào đón. Xem [`CONTRIBUTING.md`](CONTRIBUTING.md) để biết cách build, tiêu chí một PR dễ được duyệt và những gì sẽ không được chấp nhận.

## Ghi công

Stream Tube được xây dựng dựa trên công sức của nhiều dự án mã nguồn mở:
[mpv](https://mpv.io), [yt-dlp](https://github.com/yt-dlp/yt-dlp), [SponsorBlock](https://sponsor.ajay.app), [DeArrow](https://dearrow.ajay.app), [Return YouTube Dislike](https://returnyoutubedislike.com), [GPUI](https://www.gpui.rs), [FFmpeg](https://ffmpeg.org) và kho lưu trữ chú thích video do [Archive Team](https://wiki.archiveteam.org/index.php/YouTube/Annotations) lưu giữ.

Cảm ơn tất cả mọi người đã đóng góp sửa lỗi và tính năng. Đây là dự án độc lập, không liên kết hay được YouTube hoặc Google bảo trợ.
