// MARK: - PixelForgeTests.swift
// Unit tests for all domain types
// Verifies hardware invariants and type safety

import XCTest
@testable import PixelForgeCam

class RetroCamTests: XCTestCase {
    
    // MARK: - GBPixel Tests
    
    func test_pixelRawValues() {
        XCTAssertEqual(GBPixel.lightest.rawValue, 0)
        XCTAssertEqual(GBPixel.light.rawValue, 1)
        XCTAssertEqual(GBPixel.dark.rawValue, 2)
        XCTAssertEqual(GBPixel.darkest.rawValue, 3)
    }
    
    func test_pixelCaseIterable() {
        XCTAssertEqual(GBPixel.allCases.count, 4)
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
        XCTAssertEqual(buffer.read(x: 0, y: -1), .lightest)
        XCTAssertEqual(buffer.read(x: 0, y: 128), .lightest)
    }
    
    func test_bufferClear() {
        var buffer = ImageBuffer()
        buffer.write(x: 50, y: 50, pixel: .darkest)
        XCTAssertEqual(buffer.read(x: 50, y: 50), .darkest)
        buffer.clear()
        XCTAssertEqual(buffer.read(x: 50, y: 50), .lightest)
    }
    
    func test_bufferReadRow() {
        var buffer = ImageBuffer()
        buffer.write(x: 0, y: 10, pixel: .dark)
        buffer.write(x: 1, y: 10, pixel: .light)
        let row = buffer.readRow(y: 10)
        XCTAssertEqual(row[0], .dark)
        XCTAssertEqual(row[1], .light)
        XCTAssertEqual(row[2], .lightest) // Default
    }
    
    // MARK: - DitherMatrix Tests
    
    func test_ditherCoefficientsValid() {
        let matrix = DitherMatrix(a: 0, b: 8, c: 2, d: 10)
        XCTAssertEqual(matrix.offsetAt(x: 0, y: 0), 0.0 / 16.0 - 0.5)
        XCTAssertEqual(matrix.offsetAt(x: 1, y: 0), 8.0 / 16.0 - 0.5)
    }
    
    func test_ditherCoefficientsMax() {
        let matrix = DitherMatrix(a: 15, b: 15, c: 15, d: 15)
        XCTAssertEqual(matrix.a, 15)
        XCTAssertEqual(matrix.b, 15)
    }
    
    func test_ditherClassic() {
        let classic = DitherMatrix.classic
        XCTAssertEqual(classic.a, 0)
        XCTAssertEqual(classic.b, 8)
        XCTAssertEqual(classic.c, 2)
        XCTAssertEqual(classic.d, 10)
    }
    
    // MARK: - OutputResolution Tests
    
    func test_resolutionValid() {
        let res = OutputResolution(width: 128, height: 128)
        XCTAssertEqual(res.width, 128)
        XCTAssertEqual(res.height, 128)
    }
    
    func test_resolutionStandard() {
        let res = OutputResolution.standard
        XCTAssertEqual(res.width, 128)
        XCTAssertEqual(res.height, 128)
    }
    
    // MARK: - Exposure Tests
    
    func test_exposureNormalized() {
        let exp = Exposure(0)
        XCTAssertEqual(exp.normalized, 0.0, accuracy: 0.01)
        let expMax = Exposure(65535)
        XCTAssertEqual(expMax.normalized, 1.0, accuracy: 0.01)
    }
    
    // MARK: - Gain Tests
    
    func test_gainDefault() {
        let gain = Gain.default
        XCTAssertEqual(gain.multiplier, 1.0, accuracy: 0.01)
    }
    
    func test_gainMultiplier() {
        let gain = Gain(200)
        XCTAssertEqual(gain.multiplier, 200.0/128.0, accuracy: 0.01)
    }
    
    // MARK: - FormatMode Tests
    
    func test_formatModeRawValues() {
        XCTAssertEqual(FormatMode.normal.rawValue, 0)
        XCTAssertEqual(FormatMode.twoShade.rawValue, 1)
        XCTAssertEqual(FormatMode.highContrast.rawValue, 2)
        XCTAssertEqual(FormatMode.negative.rawValue, 3)
    }
    
    // MARK: - MirrorMode Tests
    
    func test_mirrorModeRawValues() {
        XCTAssertEqual(MirrorMode.none.rawValue, 0)
        XCTAssertEqual(MirrorMode.horizontal.rawValue, 1)
        XCTAssertEqual(MirrorMode.vertical.rawValue, 2)
        XCTAssertEqual(MirrorMode.both.rawValue, 3)
    }
    
    // MARK: - CaptureMode Tests
    
    func test_captureModeSingle() {
        let mode = CaptureMode(mode: 0, param1: 0, param2: 0)
        if case .single = mode {
            // Pass
        } else {
            XCTFail("Expected single mode")
        }
    }
    
    func test_captureModeTimeLapse() {
        let mode = CaptureMode(mode: 1, param1: 5, param2: 60)
        if case .timeLapse(let interval, let frameCount) = mode {
            XCTAssertEqual(interval, 60)
            XCTAssertEqual(frameCount, 5)
        } else {
            XCTFail("Expected timeLapse mode")
        }
    }
    
    func test_captureModePanorama() {
        let mode = CaptureMode(mode: 2, param1: 4, param2: 0)
        if case .panorama(let paneCount) = mode {
            XCTAssertEqual(paneCount, 4)
        } else {
            XCTFail("Expected panorama mode")
        }
    }
    
    func test_captureModeMultiShot() {
        let mode = CaptureMode(mode: 3, param1: 8, param2: 0)
        if case .multiShot(let frameCount) = mode {
            XCTAssertEqual(frameCount, 8)
        } else {
            XCTFail("Expected multiShot mode")
        }
    }
    
    // MARK: - CameraRegisters Tests
    
    func test_registersPack() {
        let regs = CameraRegisters()
        let packed = regs.pack()
        XCTAssertEqual(packed.count, 8)
    }
    
    func test_registersDefaultValues() {
        let regs = CameraRegisters()
        XCTAssertEqual(regs.formatMode, .normal)
        XCTAssertEqual(regs.mirrorMode, .none)
        XCTAssertEqual(regs.exposure.value, 32768)
        XCTAssertEqual(regs.gain.multiplier, 1.0, accuracy: 0.01)
        XCTAssertEqual(regs.outputResolution.width, 128)
        XCTAssertEqual(regs.outputResolution.height, 128)
    }
    
    // MARK: - VM State Machine Tests
    
    func test_idleToCapturing() {
        var vm = VMState.idle(IdleState(registers: CameraRegisters()))
        vm.startCapture()
        if case .capturing = vm {
            // Pass
        } else {
            XCTFail("Expected capturing state")
        }
    }
    
    func test_capturingToReady() {
        let capturing = CapturingState(registers: CameraRegisters(), startTime: mach_absolute_time())
        // Wait for capture to complete (1.2s is too long for tests, so we check the logic)
        let futureTime = capturing.startTime + 2_000_000_000 // 2 seconds later
        let ready = capturing.checkReady(now: futureTime)
        XCTAssertNotNil(ready)
    }
    
    func test_capturingNotReadyImmediately() {
        let capturing = CapturingState(registers: CameraRegisters(), startTime: mach_absolute_time())
        let ready = capturing.checkReady(now: capturing.startTime)
        XCTAssertNil(ready)
    }
    
    func test_progressIncreases() {
        let capturing = CapturingState(registers: CameraRegisters(), startTime: mach_absolute_time())
        let progress1 = capturing.progress(now: capturing.startTime)
        XCTAssertEqual(progress1, 0.0, accuracy: 0.01)
        
        let later = capturing.startTime + 600_000_000 // 0.6 seconds
        let progress2 = capturing.progress(now: later)
        XCTAssertGreaterThan(progress2, progress1)
    }
    
    func test_requiresFinishBeforeNextCapture() {
        var vm = VMState.idle(IdleState(registers: CameraRegisters()))
        vm.startCapture()
        
        // Advance time to complete capture
        vm.tick(now: mach_absolute_time() + 2_000_000_000)
        
        if case .ready(let ready) = vm {
            let idle = ready.finish()
            var newVM = VMState.idle(idle)
            newVM.startCapture()
            if case .capturing = newVM {
                // Pass
            } else {
                XCTFail("Should be capturing after finish and restart")
            }
        } else {
            XCTFail("Should be ready after tick with sufficient time")
        }
    }
    
    func test_vmStateIsReady() {
        let idle = VMState.idle(IdleState(registers: CameraRegisters()))
        XCTAssertFalse(idle.isReady)
        
        let ready = VMState.ready(ReadyState(registers: CameraRegisters(), captureTime: 0))
        XCTAssertTrue(ready.isReady)
    }
    
    func test_vmStateProgress() {
        let idle = VMState.idle(IdleState(registers: CameraRegisters()))
        XCTAssertEqual(idle.progress, 0.0)
        
        let ready = VMState.ready(ReadyState(registers: CameraRegisters(), captureTime: 0))
        XCTAssertEqual(ready.progress, 1.0)
    }
    
    // MARK: - IdleState Tests
    
    func test_idleStartCapture() {
        let idle = IdleState(registers: CameraRegisters())
        let capturing = idle.startCapture()
        XCTAssertEqual(capturing.registers.formatMode, .normal)
    }
    
    func test_idleUpdateRegisters() {
        let idle = IdleState(registers: CameraRegisters())
        var newRegs = CameraRegisters()
        newRegs.formatMode = .negative
        let newIdle = idle.updateRegisters(newRegs)
        XCTAssertEqual(newIdle.registers.formatMode, .negative)
    }
    
    // MARK: - ReadyState Tests
    
    func test_readyReadPixel() {
        var buffer = ImageBuffer()
        buffer.write(x: 10, y: 20, pixel: .dark)
        let ready = ReadyState(registers: CameraRegisters(), captureTime: 0)
        let pixel = ready.readPixel(x: 10, y: 20, from: buffer)
        XCTAssertEqual(pixel, .dark)
    }
    
    func test_readyFinish() {
        let ready = ReadyState(registers: CameraRegisters(), captureTime: 0)
        let idle = ready.finish()
        XCTAssertEqual(idle.registers.formatMode, .normal)
    }
}
