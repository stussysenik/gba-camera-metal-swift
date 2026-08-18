//
//  README.md
//  GBA Camera Metal Swift
//
# GBA Camera - Metal Swift iOS App

A beautifully crafted micro-app that replicates the iconic Game Boy Advance camera aesthetic using Metal shaders. This is a **one-time purchase** app that turns your iPhone into a retro gaming camera.

## 🎮 Features

- **Real-time Metal shaders** - 60fps GBA effect rendering
- **5 Retro Effects**:
  - **Classic** - Original Game Boy dot-matrix green palette with 4 shades
  - **GBA** - GBA SP backlit green tint with 15-bit color depth
  - **Night Vision** - Green phosphor night vision with noise grain
  - **Sunset** - Warm retro sunset palette
  - **Cool Blue** - Cool blue-toned retro effect
- **Authentic Pixelation** - Nearest-neighbor downsampling to GBA resolution (~240x160)
- **Bayer Dithering** - 4x4 ordered dithering matrix for smooth gradients
- **RGB555 Color Quantization** - True 15-bit color depth like real GBA
- **Scanline Effect** - CRT-style horizontal scanlines
- **CRT Curvature** - Subtle barrel distortion
- **Vignette** - Dark corners like a real GBA screen
- **RGB Chromatic Aberration** - Subtle color fringing
- **Instant Capture** - Shutter with flash animation and haptic feedback

## 💰 Business Model (How Levelsio Would Sell This)

### One-Time Purchase - $1.99
**Positioning**: "The most authentic retro camera for iPhone"

### Why This Works as a Micro App:
1. **Tiny but complete** - Does one thing perfectly
2. **Nostalgia play** - GBA/Game Boy is beloved by millions
3. **Shareability** - Retro photos are social media gold
4. **No subscriptions** - Users love honest one-time purchases
5. **Metal showcase** - Demonstrates real-time GPU effects

### Marketing Angles:
- **"Turn your iPhone into a Game Boy Camera"**
- **"The Game Boy Camera app you always wanted"**
- **"Real Metal shaders, not just a filter"**
- **"Instagram for retro gaming fans"**

### Distribution Strategy:
- Product Hunt launch with retro gaming community
- TikTok demos of the transformation (normal → GBA)
- r/GameBoy, r/iOSProgramming, r/Metal cross-posts
- Influencer seeding to retro gaming YouTubers

## 📁 Project Structure

```
gba-camera-metal-swift/
├── GBACameraApp.swift          # App entry point
├── ContentView.swift            # Main UI (retro-styled camera)
├── CameraManager.swift          # AVFoundation camera + photo capture
├── MetalCameraView.swift        # SwiftUI wrapper for MTKView
├── MetalRenderer.swift          # Core Metal rendering engine
├── GBAEffect.swift              # Effect enum definitions
├── Shaders.metal                # Metal shader code (the magic)
└── Info.plist                   # App configuration
```

## 🔧 Technical Details

- **Swift 5.9** with SwiftUI
- **Metal 3** for GPU-accelerated shaders
- **AVFoundation** for camera capture
- **60fps real-time** shader pipeline
- **Two-pass rendering**:
  1. Pass 1: Apply GBA effect to offscreen texture
  2. Pass 2: Composite with CRT effects to screen

## 🚀 Building & Running

1. Open in Xcode 15+
2. Select iOS 17+ deployment target
3. Build & run on physical device (Metal requires real hardware)
4. Camera permission required

---

*Built with 💚 for the retro gaming community*
