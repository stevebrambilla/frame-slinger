# Frame Slinger

A minimal native macOS app for sending artwork straight to a Samsung Frame TV over your local network — no SmartThings app or cloud required.

## Features

- **Drag & drop preview:** Drop a JPEG, PNG, HEIC, WebP, or TIFF image onto the window to auto center-crop it to 4K (3840 × 2160, 16:9, sRGB) and preview how it will look on your Frame TV.
- **Auto-discovery + remembered TVs:** Finds Samsung Frame TVs on your LAN via SSDP + `/api/v2/` capability checks, remembers their device ID (`duid`), network info, and pairing token across launches (including DHCP IP updates), and includes a tucked-away manual IP fallback.
- **Direct local upload & immediate display:** Connects directly to `wss://<tv-ip>:8002/api/v2/channels/com.samsung.art-app`, uploads over the TV's D2D socket, and immediately selects the new artwork on screen.

## Requirements

- macOS 27.0+
- Xcode 27.2+ (Swift 6)
- Samsung Frame TV on the same local network (powered on or in Art Mode)

## Local Build & Test

```bash
xcodebuild -project FrameSlinger.xcodeproj -scheme FrameSlinger -configuration Debug build
xcodebuild -project FrameSlinger.xcodeproj -scheme FrameSlinger test
```

The very first time you send artwork to a TV, select **Allow** on the Frame TV remote when prompted. Frame Slinger saves the pairing token for future sends.
