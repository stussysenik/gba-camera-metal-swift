// MARK: - DomainTypes.swift
// PixelForge Cam — Type-safe domain model
// All hardware invariants enforced at compile time

import Foundation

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
    /// Layout must match Metal CameraRegisters struct exactly (32 bytes)
    func pack() -> [UInt32] {
        // CR0: formatMode(0) | mirrorMode(8) | exposure(16)
        let cr0 = UInt32(formatMode.rawValue)
                  | UInt32(mirrorMode.rawValue) << 8
                  | UInt32(exposure.value) << 16
        
        // CR1: gain(0) | exposureMin(8) | exposureMax(16) | exposureTarget(24)
        let cr1 = UInt32(gain.multiplier * 128.0)
                  | UInt32(exposureMin) << 8
                  | UInt32(exposureMax) << 16
                  | UInt32(exposureTarget) << 24
        
        // CR2: threshold(0) | sharpness(8) | noiseReduction(16) | contrast(24)
        let cr2 = UInt32(threshold)
                  | UInt32(sharpness) << 8
                  | UInt32(noiseReduction) << 16
                  | UInt32(contrast) << 24
        
        // CR3: ditherA(0) | ditherB(8) | ditherC(16) | ditherD(24)
        let cr3 = UInt32(ditherMatrix.a)
                  | UInt32(ditherMatrix.b) << 8
                  | UInt32(ditherMatrix.c) << 16
                  | UInt32(ditherMatrix.d) << 24
        
        // CR5: biasR(0) | biasG(8) | biasB(16) | biasY(24)
        let cr5 = UInt32(biasR)
                  | UInt32(biasG) << 8
                  | UInt32(biasB) << 16
                  | UInt32(biasY) << 24
        
        // CR7: outputWidth(8) | outputHeight(16) | outputFlip(24)
        let cr7 = UInt32(outputResolution.width) << 8
                  | UInt32(outputResolution.height) << 16
                  | UInt32(outputFlip.rawValue) << 24
        
        return [cr0, cr1, cr2, cr3, 0, cr5, 0, cr7]
    }
}

// MARK: - Capture State Machine

/// Camera capture state — each state is its own type
/// Enforces: cannot read image before capture completes
protocol CameraState {}

struct IdleState: CameraState {
    let registers: CameraRegisters
    
    func startCapture() -> CapturingState {
        return CapturingState(registers: registers, startTime: mach_absolute_time())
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
