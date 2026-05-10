# Hiruno Downloader

A tiny native macOS menu bar app that downloads videos from YouTube, TikTok, Instagram, X, Reddit, and 1000+ other sites to your `~/Downloads` folder. Click the icon, paste a URL, hit Download.

Built on top of [yt-dlp](https://github.com/yt-dlp/yt-dlp). No Python, no Homebrew, no Electron — just a `MenuBarExtra` SwiftUI app with `yt-dlp` and `ffmpeg` bundled inside.

## Install

**[⬇ Download the latest DMG from Releases](../../releases/latest)**

1. Open the `.dmg`
2. Drag **HirunoDownloader.app** into **Applications**
3. Launch it from Spotlight or Applications

The app is signed with a Developer ID and notarized by Apple, so macOS will run it on first launch with no warnings or right-click rituals.

## Use

1. The ⬇︎ icon appears in your menu bar (top-right of the screen). No Dock icon, no main window.
2. Click the icon. A small popover appears.
3. If you have a URL on your clipboard, it's already filled in for you. Otherwise paste one.
4. Click **Download**. Progress shows live. The MP4 lands in `~/Downloads`.
5. Click **Reveal in Finder** when it's done.

### Defaults

- **Quality:** best video + best audio, merged to MP4 (universal compatibility).
- **Filename:** `Title [video_id].mp4`.
- **Save location:** `~/Downloads`.
- **No playlist downloads:** even if you paste a playlist URL, only the single video is fetched.

## Requirements

- macOS 14 (Sonoma) or later
- Apple Silicon (M1/M2/M3/M4). Intel Macs are not supported.

## How it works

The app spawns a bundled copy of `yt-dlp_macos` as a child process and parses its progress output line-by-line. `ffmpeg` is also bundled and used for video+audio merging. Everything happens locally — no servers, no telemetry, no analytics.

```
HirunoDownloader.app/
└── Contents/
    ├── MacOS/HirunoDownloader        ← the Swift app
    └── Resources/
        ├── yt-dlp_macos              ← bundled, signed, notarized
        └── ffmpeg                    ← bundled, signed, notarized
```

## Building from source

If you want to build it yourself or hack on it:

```bash
# Prerequisites
brew install xcodegen

# Clone
git clone https://github.com/angelobaricante/hiruno-downloader.git
cd hiruno-downloader

# Fetch the bundled binaries (yt-dlp + ffmpeg)
bash scripts/fetch-binaries.sh

# Generate the Xcode project
xcodegen generate

# Open in Xcode and ⌘R
open HirunoDownloader.xcodeproj
```

For a notarized release build (requires your own Apple Developer ID):

```bash
bash scripts/setup-notarization.sh    # one-time, stores credentials in keychain
bash scripts/release.sh               # builds, signs, notarizes, staples, packages DMG
```

## Project structure

```
HirunoDownloader/
├── HirunoDownloaderApp.swift   @main, MenuBarExtra scene
├── MenuBarView.swift           popover UI (URL field, paste, download, progress)
├── DownloadManager.swift       @Observable; spawns yt-dlp, parses progress
├── BinaryLocator.swift         resolves bundled binary paths
├── Info.plist                  LSUIElement = YES (menu-bar-only, no Dock)
└── Resources/                  yt-dlp_macos + ffmpeg (gitignored, fetched by script)
project.yml                     xcodegen spec
scripts/
├── fetch-binaries.sh           pulls latest yt-dlp + static ffmpeg
├── setup-notarization.sh       one-time notarytool keychain setup
└── release.sh                  full release pipeline (sign, notarize, DMG)
signing/                        codesign entitlements files
```

## Acknowledgments

- [yt-dlp](https://github.com/yt-dlp/yt-dlp) — the actual downloader
- [evermeet.cx](https://evermeet.cx/ffmpeg/) — static `ffmpeg` builds for macOS
- [alt-tab-macos](https://github.com/lwouis/alt-tab-macos) — design inspiration: native, no bloat

## License

MIT. See [LICENSE](LICENSE).
