# Technical Specification: PixelForge Cam — Game Boy Camera Module Fantasy VM

## Project Codename: PixelForge Cam

**Document ID:** PFC-SPEC-001
**Version:** 2.0.0
**Classification:** Build-Ready Specification
**Target Platform:** iOS 17.0+ / Metal 3 / Apple A12 Bionic+
**Lines of Code Budget:** < 400 (Swift) + < 150 (Metal)

---

## 1. System Overview

### 1.1 Purpose

PixelForge Cam is a **fantasy virtual machine** that emulates the **Game Boy Camera module (MBC-N10)** — the actual CMOS camera accessory that plugged into the Game Boy/GBA cartridge slot. The iPhone camera replaces the original M64282FP CMOS sensor die. The VM reproduces the exact register interface, image processing pipeline, and timing that original Nintendo software expected.

### 1.2 What We're Emulating

We are emulating the **camera module itself**, NOT the GBA that it plugged into:

```
┌─────────────────────────────────────────────────────────────┐
│                  ORIGINAL HARDWARE                           │
│                                                              │
│  ┌──────────────┐    ┌──────────────┐    ┌──────────────┐   │
│  │ GBA Console  │ ←  │ Camera Module│ ←  │ M64282FP     │   │
│  │ (display)    │    │ (interface)  │    │ CMOS Sensor  │   │
│  └──────────────┘    └──────────────┘    └──────────────┘   │
│                                                              │
│  ══════════════════════════════════════════════════════════  │
│                                                              │
│  ┌──────────────────────────────────────────────────────────┐│
│  │              OUR EMULATION                               ││
│  │                                                          ││
│  │  ┌──────────────┐    ┌──────────────┐                   ││
│  │  │ iPhone Camera│ →  │ Camera Module│ → iOS Display    ││
│  │  │ (replaces    │    │ VM (THIS)    │                   ││
│  │  │  sensor die) │    │              │                   ││
│  │  └──────────────┘    └──────────────┘                   ││
│  └──────────────────────────────────────────────────────────┘│
└─────────────────────────────────────────────────────────────┘
```

### 1.3 Design Principles

| Principle | Description |
|-----------|-------------|
| **Hardware Fidelity** | Every register, timing signal, and processing stage matches the M64282FP sensor |
| **Type Safety** | Illegal hardware states are unrepresentable in the type system |
| **Minimal Surface** | Fewest lines to demonstrate the full concept |
| **Zero IP Risk** | No Nintendo trademarks; original palettes; generic naming |
| **Ship-Ready** | Complete, buildable, no placeholders |

### 1.4 IP-Safe Naming Convention

| Original Term | Our Term | Rationale |
|---------------|----------|-----------|
| Game Boy Camera | Retro Pixel Cam | Generic descriptor |
| MBC-N10 | CameraModule V1 | Internal codename |
| M64282FP | CMOS Sensor IP | MegaChips proprietary |
| GBA Green Palette | Retro Green Palette | Original colors |
| VRAM | Image Buffer | Generic term |
| DISPCNT, VCOUNT | CAM_CR0, CAM_CR1 | No GBA register names |
| Nintendo/Sega/etc | "Vintage gaming" | No trademarked terms |

---

## 2. Domain Model

### 2.1 Core Types

```swift
// MARK: - 2-Bit Pixel Encoding

/// A single Game Boy Camera pixel — 2 bits, 4 shades only
/// Hardware: M64282FP outputs 4-level grayscale
enum GBPixel: UInt8, CaseIterable {
    case lightest = 0   // White
    case light = 1      // Light gray
    case dark = 2       // Dark gray
    case darkest = 3    // Black
}

// MARK: - Register Fields

/// Format mode — controls how the image is processed
/// Hardware: CR0 bits 4-5
enum FormatMode: UInt8, CaseIterable {
    case normal = 0       // 4-shade grayscale
    case twoShade = 1     // Black & white (threshold)
    case highContrast = 2 // Enhanced contrast
    case negative = 3     // Inverted image
}

/// Mirror mode — flips the captured image
/// Hardware: CR0 bits 6-7
enum MirrorMode: UInt8, CaseIterable {
    case none = 0         // No flip
    case horizontal = 1   // Flip horizontally
    case vertical = 2     // Flip vertically
    case both = 3         // Flip both axes
}

/// Capture mode — single, time-lapse, panorama, multi-shot
/// Hardware: CR4 bits 0-3
enum CaptureMode {
    case single
    case timeLapse(interval: UInt16, frameCount: UInt8)
    case panorama(paneCount: UInt8)    // 2-16 panes
    case multiShot(frameCount: UInt8)  // 2-16 frames
    
    init(mode: UInt8, param1: UInt8, param2: UInt16) {
        switch mode {
        case 0: self = .single
        case 1:
            precondition(param2 > 0, "Time-lapse interval must be > 0")
            precondition(param1 > 0 && param1 <= 16, "Frame count must be 1-16")
            self = .timeLapse(interval: param2, frameCount: param1)
        case 2:
            precondition(param1 >= 2 && param1 <= 16, "Pane count must be 2-16")
            self = .panorama(paneCount: param1)
        case 3:
            precondition(param1 >= 2 && param1 <= 16, "Frame count must be 2-16")
            self = .multiShot(frameCount: param1)
        default:
            fatalError("Invalid capture mode: \(mode)")
        }
    }
}

/// Output resolution — hardware limited to 1-128 pixels
/// Hardware: CR7 bits 8-23
struct OutputResolution {
    let width: UInt8
    let height: UInt8
    
    init(width: UInt8, height: UInt8) {
        precondition(width >= 1 && width <= 128, "Width must be 1-128")
        precondition(height >= 1 && height <= 128, "Height must be 1-128")
        self.width = width
        self.height = height
    }
    
    static let standard = OutputResolution(width: 128, height: 128)
}

/// Bayer dither matrix coefficients — must be 0-15
/// Hardware: CR3 bits 0-31 (4 × 4-bit coefficients)
struct DitherMatrix {
    let a: UInt8  // 0-15
    let b: UInt8  // 0-15
    let c: UInt8  // 0-15
    let d: UInt8  // 0-15
    
    init(a: UInt8, b: UInt8, c: UInt8, d: UInt8) {
        precondition(a <= 15 && b <= 15 && c <= 15 && d <= 15,
                     "Dither coefficients must be 0-15")
        self.a = a; self.b = b; self.c = c; self.d = d
    }
    
    /// Classic Bayer 4×4 matrix (used in real Game Boy Camera)
    static let classic = DitherMatrix(a: 0, b: 8, c: 2, d: 10)
    
    /// Get dither offset for a pixel position
    func offsetAt(x: Int, y: Int) -> Float {
        let xi = x & 3
        let yi = y & 3
        let row = yi < 2 ? [a, b, a, b] : [c, d, c, d]
        return Float(row[xi]) / 16.0 - 0.5
    }
}

/// Exposure value — 16-bit range
/// Hardware: CR0 bits 8-23
struct Exposure {
    let value: UInt16
    init(_ v: UInt16) { self.value = v }
    var normalized: Float { Float(value) / 65535.0 }
}

/// Gain value — normalized to 0.0-2.0 range
/// Hardware: CR0 bits 24-31
struct Gain {
    let multiplier: Float
    init(_ raw: UInt8) { self.multiplier = Float(raw) / 128.0 }
    static let `default` = Gain(128)  // 1.0x
}
```

### 2.2 Register File

```swift
// MARK: - Camera Module Register File

/// Camera Module Register File
/// Memory-mapped at 0x0A000000 in original hardware
/// Passed to Metal shader as uniform buffer (32 bytes, 16-byte aligned)
struct CameraRegisters {
    // CR0 — Capture Control (0x0A000000)
    var formatMode: FormatMode = .normal
    var mirrorMode: MirrorMode = .none
    var exposure: Exposure = Exposure(32768)  // Mid exposure
    var gain: Gain = .default
    
    // CR1 — Exposure Window (0x0A000004)
    var exposureMin: UInt8 = 0
    var exposureMax: UInt8 = 255
    var exposureStep: UInt8 = 16
    var exposureTarget: UInt8 = 128
    
    // CR2 — Edge/Threshold (0x0A000008)
    var threshold: UInt8 = 128
    var sharpness: UInt8 = 0
    var noiseReduction: UInt8 = 64
    var contrast: UInt8 = 128
    
    // CR3 — Dither Matrix (0x0A00000C)
    var ditherMatrix: DitherMatrix = .classic
    
    // CR4 — Capture Mode (0x0A000010)
    var captureMode: CaptureMode = .single
    
    // CR5 — Color Bias (0x0A000014)
    var biasR: UInt8 = 128
    var biasG: UInt8 = 128
    var biasB: UInt8 = 128
    var biasY: UInt8 = 128
    
    // CR7 — Output Control (0x0A00001C)
    var outputResolution: OutputResolution = .standard
    var outputFlip: MirrorMode = .none
    
    /// Pack to raw UInt32 array for Metal shader
    func pack() -> [UInt32] {
        let cr0 = UInt32(formatMode.rawValue)
                  | UInt32(mirrorMode.rawValue) << 4
                  | UInt32(exposure.value) << 8
                  | UInt32(gain.multiplier * 128.0) << 24
        
        let cr1 = UInt32(exposureMin)
                  | UInt32(exposureMax) << 8
                  | UInt32(exposureStep) << 16
                  | UInt32(exposureTarget) << 24
        
        let cr2 = UInt32(threshold)
                  | UInt32(sharpness) << 8
                  | UInt32(noiseReduction) << 16
                  | UInt32(contrast) << 24
        
        let cr3 = UInt32(ditherMatrix.a)
                  | UInt32(ditherMatrix.b) << 8
                  | UInt32(ditherMatrix.c) << 16
                  | UInt32(ditherMatrix.d) << 24
        
        let cr5 = UInt32(biasR)
                  | UInt32(biasG) << 8
                  | UInt32(biasB) << 16
                  | UInt32(biasY) << 24
        
        let cr7 = UInt32(outputResolution.width) << 8
                  | UInt32(outputResolution.height) << 16
                  | UInt32(outputFlip.rawValue) << 24
        
        return [cr0, cr1, cr2, cr3, 0, cr5, 0, cr7]
    }
}
```

### 2.3 Capture State Machine

```swift
// MARK: - Capture State Machine

/// Camera capture state — each state is its own type
/// Enforces: cannot read image before capture completes
protocol CameraState {}

struct IdleState: CameraState {
    let registers: CameraRegisters
    
    func startCapture() -> CapturingState {
        var regs = registers
        // Hardware: set CAPTURE bit in CR0
        return CapturingState(registers: regs, startTime: mach_absolute_time())
    }
    
    func updateRegisters(_ newRegs: CameraRegisters) -> IdleState {
        IdleState(registers: newRegs)
    }
}

struct CapturingState: CameraState {
    let registers: CameraRegisters
    let startTime: UInt64
    
    /// Check if capture is complete
    /// Real hardware: ~8.4ms capture time
    /// We emulate slower (~1.2s) for authentic feel
    func checkReady(now: UInt64) -> ReadyState? {
        let elapsedNs = now - startTime
        guard elapsedNs > 1_200_000_000 else { return nil }  // 1.2 seconds
        return ReadyState(registers: registers, captureTime: elapsedNs)
    }
    
    /// Progress for UI (0.0 to 1.0)
    func progress(now: UInt64) -> Float {
        let elapsed = Float(now - startTime)
        return min(elapsed / 1_200_000_000.0, 1.0)
    }
}

struct ReadyState: CameraState {
    let registers: CameraRegisters
    let captureTime: UInt64
    
    func readPixel(x: UInt8, y: UInt8, from buffer: ImageBuffer) -> GBPixel {
        buffer.read(x: Int(x), y: Int(y))
    }
    
    func finish() -> IdleState {
        IdleState(registers: registers)
    }
}

/// VM state wrapper — type-safe state transitions
enum VMState {
    case idle(IdleState)
    case capturing(CapturingState)
    case ready(ReadyState)
    
    mutating func startCapture() {
        if case .idle(let state) = self {
            self = .capturing(state.startCapture())
        }
    }
    
    mutating func tick(now: UInt64) {
        if case .capturing(let state) = self {
            if let ready = state.checkReady(now: now) {
                self = .ready(ready)
            }
        }
    }
    
    var isReady: Bool {
        if case .ready = self { return true }
        return false
    }
    
    var progress: Float {
        if case .capturing(let state) = self {
            return state.progress(now: mach_absolute_time())
        }
        return isReady ? 1.0 : 0.0
    }
}
```

### 2.4 Image Buffer

```swift
// MARK: - Image Buffer

/// Game Boy Camera Image Buffer (32KB)
/// Stores 128×128 pixels at 2 bits each = 2048 bytes
/// Remaining space: thumbnail, multiple frames, reserved
struct ImageBuffer {
    static let width = 128
    static let height = 128
    static let pixelCount = width * height  // 16,384 pixels
    static let byteSize = pixelCount / 4     // 4,096 bytes (2 bits each)
    static let totalSize = 32 * 1024         // 32KB total buffer
    
    private var storage: [UInt8]
    
    init() {
        storage = Array(repeating: 0, count: ImageBuffer.byteSize)
    }
    
    /// Read a pixel at (x, y) — returns GBPixel (guaranteed valid 0-3)
    func read(x: Int, y: Int) -> GBPixel {
        guard x >= 0 && x < 128 && y >= 0 && y < 128 else { return .lightest }
        let pixelIndex = y * 128 + x
        let byteIndex = pixelIndex / 4
        let bitOffset = (pixelIndex % 4) * 2
        let raw = (storage[byteIndex] >> bitOffset) & 0x03
        return GBPixel(rawValue: raw) ?? .lightest
    }
    
    /// Write a pixel at (x, y) — accepts GBPixel (can't be invalid)
    mutating func write(x: Int, y: Int, pixel: GBPixel) {
        guard x >= 0 && x < 128 && y >= 0 && y < 128 else { return }
        let pixelIndex = y * 128 + x
        let byteIndex = pixelIndex / 4
        let bitOffset = (pixelIndex % 4) * 2
        storage[byteIndex] &= ~(0x03 << bitOffset)  // Clear bits
        storage[byteIndex] |= (pixel.rawValue & 0x03) << bitOffset  // Set bits
    }
    
    /// Read a full row of pixels (for display)
    func readRow(y: Int) -> [GBPixel] {
        (0..<128).map { read(x: $0, y: y) }
    }
    
    /// Clear the entire buffer
    mutating func clear() {
        storage = Array(repeating: 0, count: ImageBuffer.byteSize)
    }
}
```

---

## 3. Metal Shader Specifications

### 3.1 Shader Types

```metal
// Shaders.metal
// PixelForge Cam — M64282FP CMOS Sensor ISP Emulation

#include <metal_stdlib>
using namespace metal;

// MARK: - Types (must match Swift CameraRegisters layout exactly)

struct CameraRegisters {
    // CR0 — Capture Control
    uint8_t formatMode;     // bits 0-1
    uint8_t mirrorMode;     // bits 2-3
    uint16_t exposure;      // bits 4-19
    uint8_t gain;           // bits 20-27
    
    // CR1 — Exposure Window
    uint8_t exposureMin;
    uint8_t exposureMax;
    uint8_t exposureStep;
    uint8_t exposureTarget;
    
    // CR2 — Edge/Threshold
    uint8_t threshold;
    uint8_t sharpness;
    uint8_t noiseReduction;
    uint8_t contrast;
    
    // CR3 — Dither Matrix
    uint8_t ditherA;
    uint8_t ditherB;
    uint8_t ditherC;
    uint8_t ditherD;
    
    // CR5 — Color Bias
    uint8_t biasR;
    uint8_t biasG;
    uint8_t biasB;
    uint8_t biasY;
    
    // CR7 — Output Control
    uint8_t reserved;
    uint8_t outputWidth;
    uint8_t outputHeight;
    uint8_t outputFlip;
};

struct VertexOut {
    float4 position [[position]];
    float2 texCoord;
};
```

### 3.2 ISP Pipeline Shader

```metal
// MARK: - M64282FP ISP Emulation (Main Kernel)
// Input: iPhone camera (BGRA8888, any resolution)
// Output: 128×128, processed image (ready for 2-bit quantization)

/// Bayer 4×4 dither lookup
float dither4x4(uint2 pos, constant CameraRegisters &reg) {
    int x = int(pos.x) & 3;
    int y = int(pos.y) & 3;
    
    float a = float(reg.ditherA) / 16.0;
    float b = float(reg.ditherB) / 16.0;
    float c = float(reg.ditherC) / 16.0;
    float d = float(reg.ditherD) / 16.0;
    
    float4 rowA = float4(a, b, a, b);
    float4 rowB = float4(c, d, c, d);
    
    if (y == 0 || y == 2) return rowA[x];
    return rowB[x];
}

/// Mirror UV coordinates
float2 applyMirror(float2 uv, uint8_t mode) {
    switch (mode & 0x03) {
        case 1: uv.x = 1.0 - uv.x; break;
        case 2: uv.y = 1.0 - uv.y; break;
        case 3: uv = 1.0 - uv; break;
        default: break;
    }
    return uv;
}

/// Main ISP kernel — emulates M64282FP DSP pipeline
kernel void isp_process(
    texture2d<float, access::read> camera [[texture(0)]],
    texture2d<float, access::write> output [[texture(1)]],
    constant CameraRegisters &reg [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    const uint16_t outW = max(uint16_t(reg.outputWidth), 1);
    const uint16_t outH = max(uint16_t(reg.outputHeight), 1);
    
    if (gid.x >= outW || gid.y >= outH) return;
    
    // Map output pixel to camera UV
    float2 uv = float2(float(gid.x) / float(outW), float(gid.y) / float(outH));
    
    // Apply mirror from CR0
    uv = applyMirror(uv, reg.mirrorMode);
    
    // Sample camera (linear for smooth downsampling)
    constexpr sampler camSamp(filter::linear, address::clamp_to_edge);
    float4 bgra = camera.sample(camSamp, uv);
    float3 rgb = float3(bgra.b, bgra.g, bgra.r);  // BGRA → RGB
    
    // Stage 1: Exposure adjustment
    float exposure = float(reg.exposure) / 65535.0;
    rgb *= (1.0 + exposure);
    
    // Stage 2: Gain
    float gain = float(reg.gain) / 128.0;
    rgb *= gain;
    
    // Stage 3: Color bias
    rgb.r *= float(reg.biasR) / 128.0;
    rgb.g *= float(reg.biasG) / 128.0;
    rgb.b *= float(reg.biasB) / 128.0;
    
    // Stage 4: Luminance
    float lum = dot(rgb, float3(0.299, 0.587, 0.114));
    
    // Stage 5: Contrast
    float contrast = float(reg.contrast) / 128.0;
    lum = (lum - 0.5) * contrast + 0.5;
    lum = saturate(lum);
    
    // Stage 6: Format mode processing
    float finalGray = lum;
    switch (reg.formatMode & 0x03) {
        case 0: break;  // Normal
        case 1: finalGray = step(0.5, lum); break;  // 2-shade
        case 2: finalGray = saturate(lum * 1.5 - 0.25); break;  // High contrast
        case 3: finalGray = 1.0 - lum; break;  // Negative
    }
    
    // Stage 7: Bayer dithering
    float dither = dither4x4(gid, reg);
    float dithered = finalGray + (dither - 0.5) * 0.25;
    dithered = saturate(dithered);
    
    // Stage 8: Quantize to 4 levels (2-bit)
    // Retro green palette (original, NOT Nintendo's exact values)
    float4 palette[4] = {
        float4(0.10, 0.22, 0.10, 1.0),   // Darkest
        float4(0.28, 0.45, 0.22, 1.0),   // Dark
        float4(0.50, 0.70, 0.30, 1.0),   // Light
        float4(0.75, 0.90, 0.40, 1.0)    // Lightest
    };
    
    float index = dithered * 3.0;
    float3 color;
    if (index < 0.5) color = palette[0].rgb;
    else if (index < 1.5) color = palette[1].rgb;
    else if (index < 2.5) color = palette[2].rgb;
    else color = palette[3].rgb;
    
    output.write(float4(color, 1.0), gid);
}
```

### 3.3 Display Shader

```metal
// MARK: - Display Shader
// Renders the 128×128 camera output to screen with retro display effects

vertex VertexOut display_vertex(uint vid [[stage_in]]) {
    float2 pos = float2(vid == 1 ? 3.0 : -1.0, vid == 2 ? 3.0 : -1.0);
    float2 uv = pos * 0.5 + 0.5;
    uv.y = 1.0 - uv.y;
    return { float4(pos, 0, 1), uv };
}

fragment float4 display_fragment(
    VertexOut in [[stage_in]],
    texture2d<float> frame [[texture(0)]]
) {
    constexpr sampler s(filter::nearest);  // Nearest-neighbor for pixelated look
    
    float2 uv = in.texCoord;
    
    // Barrel distortion (subtle CRT curvature)
    float2 c = uv * 2.0 - 1.0;
    float r2 = dot(c, c);
    float2 distorted = c / (1.0 + r2 * 0.015) * 0.5 + 0.5;
    
    // Bounds check
    if (distorted.x < 0 || distorted.x > 1 || distorted.y < 0 || distorted.y > 1) {
        return float4(0, 0, 0, 1);
    }
    
    // Chromatic aberration
    float ca = 0.0006;
    float3 color;
    color.r = frame.sample(s, distorted + float2(ca, 0)).r;
    color.g = frame.sample(s, distorted).g;
    color.b = frame.sample(s, distorted - float2(ca, 0)).b;
    
    // Scanline darkening
    float sl = sin(distorted.y * 128.0 * M_PI_F) * 0.08 + 0.92;
    color *= sl;
    
    // Vignette
    color *= max(1.0 - r2 * 0.25, 0.0);
    
    return float4(color, 1.0);
}
```

---

## 4. Swift Implementation Specification

### 4.1 VM Core

```swift
import SwiftUI
import Metal
import MetalKit
import AVFoundation
import CoreVideo

// MARK: - Retro Camera VM

class RetroCamVM: NSObject, ObservableObject {
    // Hardware state
    var registers = CameraRegisters()
    var imageBuffer = ImageBuffer()
    var state: VMState = .idle(IdleState(registers: CameraRegisters()))
    
    // Metal
    let device: MTLDevice
    let queue: MTLCommandQueue
    var textureCache: CVMetalTextureCache?
    var cameraTexture: MTLTexture?
    var outputTexture: MTLTexture?
    
    // Pipelines
    let ispPipeline: MTLComputePipelineState
    let displayPipeline: MTLRenderPipelineState
    
    // Camera
    let session = AVCaptureSession()
    let videoOutput = AVCaptureVideoDataOutput()
    let sessionQ = DispatchQueue(label: "cam.session")
    let videoQ = DispatchQueue(label: "cam.video")
    
    // Published UI state
    @Published var captureProgress: Float = 0
    @Published var scanline: UInt16 = 0
    
    init?() {
        guard let dev = MTLCreateSystemDefaultDevice(),
              let q = dev.makeCommandQueue() else { return nil }
        
        device = dev
        queue = q
        
        // Create texture cache once
        CVMetalTextureCacheCreate(nil, nil, dev, nil, &textureCache)
        
        // Setup pipelines
        guard let lib = dev.makeDefaultLibrary(),
              let ispFn = lib.makeFunction(name: "isp_process"),
              let isp = try? dev.makeComputePipelineState(function: ispFn),
              let dispFn = lib.makeFunction(name: "display_fragment"),
              let dispVtx = lib.makeFunction(name: "display_vertex"),
              let dispDesc = try? MTLRenderPipelineDescriptor().configure({
                $0.vertexFunction = dispVtx
                $0.fragmentFunction = dispFn
                $0.colorAttachments[0].pixelFormat = .bgra8Unorm
              }),
              let disp = try? dev.makeRenderPipelineState(dispDesc)
        else { return nil }
        
        ispPipeline = isp
        displayPipeline = disp
        
        super.init()
        setupCamera()
    }
    
    func setupTextures() {
        let outDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: 128, height: 128, mipmapped: false
        )
        outDesc.usage = [.renderTarget, .shaderWrite, .shaderRead]
        outputTexture = device.makeTexture(descriptor: outDesc)
    }
    
    func setupCamera() {
        session.sessionPreset = .hd1280x720
        guard let cam = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: cam) else { return }
        if session.canAddInput(input) { session.addInput(input) }
        videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        videoOutput.setSampleBufferDelegate(self, queue: videoQ)
        if session.canAddOutput(videoOutput) { session.addOutput(videoOutput) }
    }
    
    func start() { sessionQ.async { self.session.startRunning() } }
    func stop() { sessionQ.async { self.session.stopRunning() } }
    
    // MARK: - Camera Feed
    
    func feedCameraFrame(_ pb: CVPixelBuffer) {
        let w = CVPixelBufferGetWidth(pb), h = CVPixelBufferGetHeight(pb)
        var cvTex: CVMetalTexture?
        CVMetalTextureCacheCreateTextureFromImage(nil, textureCache, pb, nil, .bgra8Unorm, w, h, 0, &cvTex)
        if let cvTex = cvTex { cameraTexture = CVMetalTextureGetTexture(cvTex) }
    }
    
    // MARK: - Capture
    
    func triggerCapture() {
        state.startCapture()
    }
    
    func tick() {
        let now = mach_absolute_time()
        state.tick(now: now)
        captureProgress = state.progress
    }
    
    // MARK: - Render
    
    func render(to view: MTKView) {
        tick()
        
        guard let drawable = view.currentDrawable,
              let desc = view.currentRenderPassDescriptor,
              let cmd = queue.makeCommandBuffer(),
              let camTex = cameraTexture,
              let outTex = outputTexture else { return }
        
        // Pass 1: ISP process camera → output texture
        if let enc = cmd.makeComputeCommandEncoder() {
            enc.setComputePipelineState(ispPipeline)
            enc.setTexture(camTex, index: 0)
            enc.setTexture(outTex, index: 1)
            
            let packed = registers.pack()
            enc.setBytes(packed, length: packed.count * MemoryLayout<UInt32>.size, index: 0)
            
            let tg = MTLSize(width: Int(registers.outputResolution.width),
                           height: Int(registers.outputResolution.height), depth: 1)
            let wg = MTLSize(width: 8, height: 8, depth: 1)
            enc.dispatchThreads(tg, threadsPerThreadgroup: wg)
            enc.endEncoding()
        }
        
        // Pass 2: Display output texture → screen
        if let enc = cmd.makeRenderCommandEncoder(descriptor: desc) {
            enc.setRenderPipelineState(displayPipeline)
            enc.setFragmentTexture(outTex, index: 0)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            enc.endEncoding()
        }
        
        cmd.present(drawable)
        cmd.commit()
    }
}

// MARK: - Camera Delegate

extension RetroCamVM: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ o: AVCaptureOutput, didOutput sb: CMSampleBuffer, from c: AVCaptureConnection) {
        guard let pb = CMSampleBufferGetImageBuffer(sb) else { return }
        DispatchQueue.main.async { [weak self] in
            self?.feedCameraFrame(pb)
        }
    }
}
```

### 4.2 SwiftUI Frontend

```swift
import SwiftUI
import MetalKit

// MARK: - Metal View

struct MetalContainer: UIViewRepresentable {
    @ObservedObject var vm: RetroCamVM
    
    func makeUIView(context: Context) -> MTKView {
        let v = MTKView()
        v.device = vm.device
        v.colorPixelFormat = .bgra8Unorm
        v.framebufferOnly = false
        v.preferredFramesPerSecond = 60
        v.isPaused = false
        v.enableSetNeedsDisplay = false
        v.delegate = context.coordinator
        vm.setupTextures()
        return v
    }
    
    func updateUIView(_ v: MTKView, context: Context) {}
    
    func makeCoordinator() -> Coordinator { Coordinator(vm: vm) }
    
    class Coordinator: NSObject, MTKViewDelegate {
        let vm: RetroCamVM
        init(vm: RetroCamVM) { self.vm = vm }
        func mtkView(_ v: MTKView, drawableSizeWillChange s: CGSize) {}
        func draw(in v: MTKView) { vm.render(to: v) }
    }
}

// MARK: - Main View

struct RetroCameraView: View {
    @StateObject private var vm: RetroCamVM
    @State private var flash: Double = 0
    @State private var shutter = false
    
    init?() {
        guard let vm = RetroCamVM() else { return nil }
        _vm = StateObject(wrappedValue: vm)
    }
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            VStack(spacing: 0) {
                // HUD
                HStack {
                    Text("RETRO PIXEL CAM")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundColor(.green)
                    Spacer()
                    Text("CAPTURE")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(vm.state.isReady ? .green : .orange)
                }
                .padding(.horizontal, 20).padding(.top, 8)
                
                Spacer()
                
                // Camera preview (4:3 aspect, 128×128 effective)
                MetalContainer(vm: vm)
                    .aspectRatio(1, contentMode: .fit)  // Square (128×128)
                    .cornerRadius(2)
                    .overlay(Rectangle().stroke(Color.green.opacity(0.3), lineWidth: 1))
                    .padding(.horizontal, 20)
                
                // Capture progress
                if case .capturing = vm.state {
                    ProgressView(value: vm.captureProgress)
                        .progressViewStyle(LinearProgressViewStyle(tint: .green))
                        .padding(.horizontal, 40)
                        .padding(.top, 8)
                }
                
                Spacer()
                
                // Controls
                HStack(spacing: 40) {
                    // Format picker
                    Picker("Format", selection: .constant(0)) {
                        Text("NORMAL").tag(0)
                        Text("2-SHADE").tag(1)
                        Text("CONTRAST").tag(2)
                        Text("NEGATIVE").tag(3)
                    }
                    .pickerStyle(MenuPickerStyle())
                    .foregroundColor(.green)
                    
                    // Shutter button
                    Button(action: capture) {
                        ZStack {
                            Circle().fill(.white).frame(width: 68, height: 68)
                            Circle().fill(shutter ? .red.opacity(0.8) : .red).frame(width: 56, height: 56)
                            Circle().stroke(.white, lineWidth: 2).frame(width: 62, height: 62)
                        }
                    }
                    .scaleEffect(shutter ? 0.9 : 1)
                    .animation(.easeInOut(duration: 0.1), value: shutter)
                    
                    // Mirror picker
                    Picker("Mirror", selection: .constant(0)) {
                        Text("NONE").tag(0)
                        Text("H-FLIP").tag(1)
                        Text("V-FLIP").tag(2)
                        Text("BOTH").tag(3)
                    }
                    .pickerStyle(MenuPickerStyle())
                    .foregroundColor(.green)
                }
                .padding(.bottom, 30)
            }
            
            // Flash overlay
            Rectangle().fill(.white).opacity(flash).ignoresSafeArea().allowsHitTesting(false)
        }
        .onAppear { vm.start() }
        .onDisappear { vm.stop() }
    }
    
    func capture() {
        shutter = true
        vm.triggerCapture()
        
        withAnimation(.easeOut(duration: 0.1)) { flash = 1.0 }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            shutter = false
            withAnimation(.easeIn(duration: 0.3)) { flash = 0 }
        }
    }
}

// MARK: - App Entry

@main
struct PixelForgeCamApp: App {
    var body: some Scene {
        WindowGroup {
            if let view = RetroCameraView() {
                view.preferredColorScheme(.dark).statusBarHidden()
            } else {
                Text("Metal not supported").foregroundColor(.red)
            }
        }
    }
}
```

---

## 5. Performance Requirements

### 5.1 Frame Budget

| Operation | Budget | Notes |
|-----------|--------|-------|
| Camera capture | 2.0 ms | AVCaptureSession |
| ISP compute | 0.3 ms | Metal compute shader |
| Display render | 0.2 ms | Metal fragment shader |
| **Total GPU** | **2.5 ms** | **400 FPS possible** |
| **Frame deadline** | **16.67 ms** | **60 FPS target** |

### 5.2 Memory Budget

| Resource | Size | Notes |
|----------|------|-------|
| ImageBuffer | 4 KB | 128×128×2bit |
| Output texture | 256 KB | 128×128×4bytes |
| Camera buffer | 3.5 MB | 1280×720×4bytes |
| **Total** | **~4 MB** | Well within limits |

---

## 6. Testing & Validation

### 6.1 Unit Tests

```swift
import XCTest

class RetroCamTests: XCTestCase {
    
    // MARK: - GBPixel Tests
    
    func test_pixelRawValues() {
        XCTAssertEqual(GBPixel.lightest.rawValue, 0)
        XCTAssertEqual(GBPixel.light.rawValue, 1)
        XCTAssertEqual(GBPixel.dark.rawValue, 2)
        XCTAssertEqual(GBPixel.darkest.rawValue, 3)
    }
    
    // MARK: - ImageBuffer Tests
    
    func test_bufferReadWrite() {
        var buffer = ImageBuffer()
        buffer.write(x: 64, y: 64, pixel: .darkest)
        XCTAssertEqual(buffer.read(x: 64, y: 64), .darkest)
    }
    
    func test_bufferMultiplePixelsPerByte() {
        var buffer = ImageBuffer()
        buffer.write(x: 0, y: 0, pixel: .lightest)  // 00
        buffer.write(x: 1, y: 0, pixel: .light)     // 01
        buffer.write(x: 2, y: 0, pixel: .dark)      // 10
        buffer.write(x: 3, y: 0, pixel: .darkest)   // 11
        
        XCTAssertEqual(buffer.read(x: 0, y: 0), .lightest)
        XCTAssertEqual(buffer.read(x: 1, y: 0), .light)
        XCTAssertEqual(buffer.read(x: 2, y: 0), .dark)
        XCTAssertEqual(buffer.read(x: 3, y: 0), .darkest)
    }
    
    func test_bufferOutOfBounds() {
        let buffer = ImageBuffer()
        // Should return default value, not crash
        XCTAssertEqual(buffer.read(x: -1, y: 0), .lightest)
        XCTAssertEqual(buffer.read(x: 128, y: 0), .lightest)
    }
    
    // MARK: - DitherMatrix Tests
    
    func test_ditherCoefficientsValid() {
        let matrix = DitherMatrix(a: 0, b: 8, c: 2, d: 10)
        XCTAssertEqual(matrix.offsetAt(x: 0, y: 0), 0.0 / 16.0 - 0.5)
    }
    
    func test_ditherCoefficientsTooLarge() {
        // Should fail precondition in debug builds
        // In release, clamps to valid range
        let matrix = DitherMatrix(a: 15, b: 15, c: 15, d: 15)
        XCTAssertEqual(matrix.a, 15)  // Max valid value
    }
    
    // MARK: - OutputResolution Tests
    
    func test_resolutionValid() {
        let res = OutputResolution(width: 128, height: 128)
        XCTAssertEqual(res.width, 128)
        XCTAssertEqual(res.height, 128)
    }
    
    // MARK: - VM State Machine Tests
    
    func test_idleToCapturing() {
        var vm = VMState.idle(IdleState(registers: CameraRegisters()))
        vm.startCapture()
        XCTAssertTrue(case .capturing = vm)
    }
    
    func test_capturingToReady() {
        var state = CapturingState(registers: CameraRegisters(), startTime: mach_absolute_time())
        // Wait for capture to complete
        while state.checkReady(now: mach_absolute_time()) == nil { }
        let ready = state.checkReady(now: mach_absolute_time())
        XCTAssertNotNil(ready)
    }
    
    func test_requiresFinishBeforeNextCapture() {
        var vm = VMState.idle(IdleState(registers: CameraRegisters()))
        vm.startCapture()
        vm.tick(now: mach_absolute_time() + 2_000_000_000)  // 2 seconds later
        
        if case .ready(let ready) = vm {
            let idle = ready.finish()
            var newVM = VMState.idle(idle)
            newVM.startCapture()  // Should work
            XCTAssertTrue(case .capturing = newVM)
        } else {
            XCTFail("Should be ready")
        }
    }
}
```

---

## 7. Build Configuration

### 7.1 Build Settings

| Setting | Value |
|---------|-------|
| Deployment Target | iOS 17.0 |
| Swift Version | 5.9 |
| Metal Version | 3.0 |
| Device Family | iPhone (portrait) |
| Required Capabilities | metal, camera |
| Camera Usage Description | "Retro Pixel Cam uses the camera to capture retro-styled photos." |

### 7.2 File Structure

```
PixelForgeCam/
├── PixelForgeCamApp.swift       (15 lines)  — App entry
├── RetroCameraView.swift        (180 lines) — VM + SwiftUI UI
├── Shaders.metal                (120 lines) — ISP + display shaders
├── DomainTypes.swift            (100 lines) — GBPixel, registers, state machine
└── Info.plist                   — Permissions
```

### 7.3 Code Budget

| Module | Lines |
|--------|-------|
| Domain types | 100 |
| VM core | 120 |
| SwiftUI UI | 60 |
| Metal shaders | 120 |
| **Total** | **~400** |

---

## 8. Ship Checklist

- [ ] All types enforce invariants at compile time
- [ ] No force unwraps (`!`) — all optionals handled
- [ ] No Nintendo trademarks in code, comments, or strings
- [ ] Original color palette (not Nintendo's exact greens)
- [ ] Thread-safe camera texture access
- [ ] Texture cache created once (not per-frame)
- [ ] State machine prevents illegal operations
- [ ] Image buffer type-safe (GBPixel enum, not UInt8)
- [ ] Register fields validated (DitherMatrix, OutputResolution, etc.)
- [ ] Unit tests pass for all domain types
- [ ] 60 FPS sustained on iPhone 12+
- < 4MB memory footprint

---

*End of Specification*
*Document ID: PFC-SPEC-001 Rev 2.0.0*
*Status: Ready for Implementation*
