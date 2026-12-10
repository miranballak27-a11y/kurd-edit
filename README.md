# Kurd Edit

Original iOS Video, Photo & AI Editor built with **SwiftUI**, **AVFoundation**, **CoreImage**, **Apple Vision**, and **Speech**.

## Features
- **Video Timeline Editor:** Multi-clip import, trim, playback speed (0.25x–4.0x), clip audio mute/mix, voiceover recording, aspect ratios (`9:16`, `1:1`, `4:5`, `16:9`), and canvas backgrounds (Black, White, Blur, Kurd Lime).
- **Filters & Adjustments:** Real-time CoreImage presets (Vivid, Noir, Warm, Cool, Cinema, Chrome, Fade) + Brightness, Contrast, Saturation, Warmth, and Vignette controls.
- **Overlays & On-Device AI:** Timed text overlays, emoji stickers, on-device **Speech** auto-captions, and **Vision** foreground/person background cutout.
- **Photo & Collage Studio:** Standalone photo editor with AI background removal and a 4-photo grid collage maker.
- **Drafts & Export:** Persistent local drafts and 720p / 1080p / 4K MP4 export to Photos.

## Building an `.ipa` on GitHub Actions
Push this repository to GitHub and trigger **Actions → Build Kurd Edit IPA** (or push to `main`). The `macos-latest` workflow generates `KurdEdit.xcodeproj` with `xcodegen`, builds an unsigned `KurdEdit.ipa`, and uploads it as an artifact (`KurdEdit-iOS-IPA`) ready to sideload with AltStore, Sideloadly, or Xcode.
