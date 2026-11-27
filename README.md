# PixelForge Cam (GBA Camera, Metal + Swift)

Metal shader recreates the Game Boy Camera's eight-stage image pipeline on iPhone.

**Reviewed 2026-11-27** · 2026-08-18 → 2026-08-20 · 5 commits

- **What it is** — SwiftUI app that pushes the iPhone camera through the M64282FP sensor's ISP and a CRT display pass
- **Focus** — Reproduce a 1990s 2-bit camera from its register model, not from a photo filter preset
- **Learning outcome** — See how a 32-byte uniform register file drives a compute shader and a separate fragment shader
- **Innovation** — The CMOS die is swapped for the iPhone camera while all eight ISP stages stay hardware-faithful
- **Build** — 2 days, 5 commits

## Screenshots / evidence

No captured visual surface — Xcode/Metal project with no committed screenshots

## Run

```
Open PixelForgeCam.xcodeproj in Xcode 15+
Select iPhone 15 Pro (or any A12+ device)
Build & run (⌘R)
```

## Details

128×128 output, four-shade green at 2 bits per pixel, programmable 4×4 Bayer dither, scanlines and vignette, under 2.5 ms GPU time
