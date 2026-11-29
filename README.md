<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="Frame Slinger App Icon" />
</p>

<h1 align="center">Frame Slinger</h1>

<p align="center">
  <strong>Drag, preview, and sling artwork straight from your Mac to your Samsung Frame TV.</strong><br />
  No SmartThings app. No Samsung cloud. Just your local Wi-Fi and Liquid Glass.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-27%2B-000000?logo=apple&logoColor=white" alt="macOS 27+" />
  <img src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white" alt="Swift 6" />
  <img src="https://img.shields.io/badge/UI-Liquid%20Glass-4A90E2" alt="Liquid Glass" />
  <img src="https://img.shields.io/badge/Network-100%25%20Local%20LAN-2EA043" alt="100% Local LAN" />
</p>

<p align="center">
  <img src="docs/screenshot.jpg" width="820" alt="Frame Slinger showing Starry Night with a Warm Thin matte preview and Liquid Glass matte tray" />
</p>

---

## Why Frame Slinger?

Putting a piece of art on a Samsung Frame TV shouldn't require fighting a bloated phone app, manually cropping images to 3840 × 2160, or bouncing photos through the cloud. **Frame Slinger** is a focused native macOS utility built for one job: drop an image, dial in the matte, hit `⌘↩`, and watch it appear on your wall seconds later.

## Highlights

- 🖼️ **Drop, Crop & Preview in 4K** — Drop JPEG, PNG, HEIC, WebP, or TIFF artwork straight onto the window. Images are automatically center-cropped to 4K (`3840 × 2160`, 16:9, sRGB) with a `4K` badge when your source has native 4K detail.
- 🎨 **Live Matte Studio** — Experiment with all **7 matte styles** (*None, Thin, Modern, Wide, Shadowbox, Flexible, Panoramic*) and **16 Frame TV matte colors** in a non-blocking Liquid Glass tray (`⌘M`) with an accurate live preview. Choosing **Flexible** preserves non-16:9 artwork without cropping.
- 📡 **Zero-Config TV Discovery** — Automatically finds Samsung Frame TVs on your LAN via SSDP + `/api/v2/` capability checks, remembers your TV's device ID (`duid`) and pairing token across launches (even if its IP changes via DHCP), and tucks a manual IP fallback out of the way for multi-VLAN setups.
- ⚡ **Direct Local Upload & Instant Display** — Talks directly to your Frame TV's local Art Mode WebSocket (`wss://<tv-ip>:8002/api/v2/channels/com.samsung.art-app`), transfers the artwork over the TV's D2D socket, and switches the screen to display it immediately.
- 🧊 **Built for Modern macOS** — Pure SwiftUI, Swift 6 strict concurrency, native Liquid Glass controls, an Icon Composer `.icon` bundle, and Xcode 27.2's JSON project format (`project.xcproj`).

## Quick Start

### Requirements
- **macOS 27.0+** & **Xcode 27.2+**
- A **Samsung The Frame TV** (2022–2025+ Tizen models tested on 2023 hardware) powered on or in Art Mode on the same local network

### Build & Run
Open `FrameSlinger.xcodeproj` in Xcode and press `⌘R`, or build from the terminal:

```bash
xcodebuild -project FrameSlinger.xcodeproj -scheme FrameSlinger -configuration Release build
xcodebuild -project FrameSlinger.xcodeproj -scheme FrameSlinger test
```

> **First-time pairing:** The very first time you send artwork to a TV, select **Allow** on your Frame TV remote when the on-screen prompt appears. Frame Slinger saves the token locally so every future send is one click.

### Keyboard Shortcuts
| Shortcut | Action |
|---|---|
| `⌘O` | Choose artwork |
| `⌘M` | Toggle matte tray |
| `⌘↩` | Send & display on Frame TV |
| `⌘R` | Rescan local network for TVs |
| `⌘⌫` | Clear current artwork |
