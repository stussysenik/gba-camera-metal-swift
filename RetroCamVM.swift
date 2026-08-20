// MARK: - RetroCamVM.swift
// PixelForge Cam — Fantasy VM Core
// Emulates M64282FP CMOS sensor ISP pipeline on Metal GPU

import SwiftUI
import Metal
import MetalKit
import AVFoundation
import CoreVideo

// MARK: - Camera Delegate

private class CameraDelegate: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let onFrame: (CVPixelBuffer) -> Void
    init(onFrame: @escaping (CVPixelBuffer) -> Void) { self.onFrame = onFrame }
    func captureOutput(_ o: AVCaptureOutput, didOutput sb: CMSampleBuffer, from c: AVCaptureConnection) {
        guard let pb = CMSampleBufferGetImageBuffer(sb) else { return }
        onFrame(pb)
    }
}

// MARK: - Retro Camera VM

class RetroCamVM: ObservableObject {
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
    private lazy var camDelegate = CameraDelegate { [weak self] pb in
        DispatchQueue.main.async { self?.feedCameraFrame(pb) }
    }
    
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
              let dispVtx = lib.makeFunction(name: "display_vertex")
        else { return nil }

        let dispDesc = MTLRenderPipelineDescriptor()
        dispDesc.vertexFunction = dispVtx
        dispDesc.fragmentFunction = dispFn
        dispDesc.colorAttachments[0].pixelFormat = .bgra8Unorm

        guard let disp = try? dev.makeRenderPipelineState(descriptor: dispDesc)
        else { return nil }
        
        ispPipeline = isp
        displayPipeline = disp
        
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
        videoOutput.setSampleBufferDelegate(camDelegate, queue: videoQ)
        if session.canAddOutput(videoOutput) { session.addOutput(videoOutput) }
    }
    
    func start() { sessionQ.async { self.session.startRunning() } }
    func stop() { sessionQ.async { self.session.stopRunning() } }
    
    // MARK: - Camera Feed
    
    func feedCameraFrame(_ pb: CVPixelBuffer) {
        guard let cache = textureCache else { return }
        let w = CVPixelBufferGetWidth(pb), h = CVPixelBufferGetHeight(pb)
        var cvTex: CVMetalTexture?
        CVMetalTextureCacheCreateTextureFromImage(nil, cache, pb, nil, .bgra8Unorm, w, h, 0, &cvTex)
        if let cvTex { cameraTexture = CVMetalTextureGetTexture(cvTex) }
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




