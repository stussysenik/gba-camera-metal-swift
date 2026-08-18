//
//  RetroCameraView.swift
//  PixelForge VM — Full frontend UI
//

import SwiftUI
import Metal
import MetalKit
import AVFoundation
import CoreVideo

// MARK: - GBA Hardware Types

/// RGB555 color — matches GBA hardware wire format: 0bbbbbgggggrrrrr
struct RGB555 {
    var value: UInt16
    init(_ v: UInt16) { value = v & 0x7FFF }
    init(r: UInt8, g: UInt8, b: UInt8) {
        value = UInt16(r >> 3) | (UInt16(g >> 3) << 5) | (UInt16(b >> 3) << 10)
    }
}

/// GBA I/O registers (0x04000000) — passed to Metal as uniform
struct GBARegs {
    var DISPCNT: UInt16 = 0x0300   // Mode 3, BG2 on
    var DISPSTAT: UInt16 = 0x0000
    var VCOUNT: UInt16 = 0x0000
    var BG0CNT: UInt16 = 0x0000
    var BG1CNT: UInt16 = 0x0000
    var BG2CNT: UInt16 = 0x0800
    var BG3CNT: UInt16 = 0x0000
    private var _pad: (UInt16, UInt16, UInt16, UInt16) = (0,0,0,0)
}

/// Display state machine — real GBA hardware states
enum DisplayState: UInt8 { case hDraw, hBlank, vBlank, vBlankEnd }

// MARK: - VM Core

/// Fantasy VM: emulates GBA display controller on Metal GPU
class PixelForgeVM: NSObject, ObservableObject {
    // Hardware state
    var regs = GBARegs()
    var vram = Array<UInt8>(repeating: 0, count: 240*160*2)
    var state: DisplayState = .hDraw
    var pixelClock: UInt32 = 0
    
    // Metal
    let device = MTLCreateSystemDefaultDevice()!
    let queue: MTLCommandQueue
    var camTex: MTLTexture?
    var vramTex: MTLTexture?
    var fbTex: MTLTexture?
    
    // Pipelines
    var quantizePipeline: MTLComputePipelineState!
    var mode3Pipeline: MTLRenderPipelineState!
    var crtPipeline: MTLRenderPipelineState!
    
    // Camera
    let session = AVCaptureSession()
    let videoOutput = AVCaptureVideoDataOutput()
    let sessionQ = DispatchQueue(label: "cam.session")
    let videoQ = DispatchQueue(label: "cam.video")
    
    // Timing
    @Published var scanline: UInt16 = 0
    
    override init() {
        queue = device.makeCommandQueue()!
        super.init()
        setupMetal()
        setupCamera()
    }
    
    func setupMetal() {
        let lib = device.makeDefaultLibrary()!
        
        // Quantize: BGRA8888 → RGB555 → VRAM
        let quantizeFn = lib.makeFunction(name: "quantize_rgb555")!
        quantizePipeline = try! device.makeComputePipelineState(function: quantizeFn)
        
        // Mode 3: VRAM → RGB888 intermediate
        let mode3Desc = MTLRenderPipelineDescriptor()
        mode3Desc.vertexFunction = lib.makeFunction(name: "vertex_fullscreen")
        mode3Desc.fragmentFunction = lib.makeFunction(name: "mode3_fragment")
        mode3Desc.colorAttachments[0].pixelFormat = .bgra8Unorm
        mode3Pipeline = try! device.makeRenderPipelineState(descriptor: mode3Desc)
        
        // CRT: intermediate → screen with scanline/vignette
        let crtDesc = MTLRenderPipelineDescriptor()
        crtDesc.vertexFunction = lib.makeFunction(name: "vertex_fullscreen")
        crtDesc.fragmentFunction = lib.makeFunction(name: "crt_composite")
        crtDesc.colorAttachments[0].pixelFormat = .bgra8Unorm
        crtPipeline = try! device.makeRenderPipelineState(descriptor: crtDesc)
    }
    
    func setupTextures(width: Int, height: Int) {
        let texDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba16Uint, width: 240, height: 160, mipmapped: false
        )
        texDesc.usage = [.shaderRead, .shaderWrite]
        vramTex = device.makeTexture(descriptor: texDesc)
        
        let fbDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: 240, height: 160, mipmapped: false
        )
        fbDesc.usage = [.renderTarget, .shaderRead]
        fbTex = device.makeTexture(descriptor: fbDesc)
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
    
    /// Write camera frame → VRAM via quantize shader
    func feedCameraFrame(_ pb: CVPixelBuffer) {
        let w = CVPixelBufferGetWidth(pb), h = CVPixelBufferGetHeight(pb)
        var cache: CVMetalTextureCache?
        CVMetalTextureCacheCreate(nil, nil, device, nil, &cache)
        var cvTex: CVMetalTexture?
        CVMetalTextureCacheCreateTextureFromImage(nil, cache!, pb, nil, .bgra8Unorm, w, h, 0, &cvTex)
        camTex = CVMetalTextureGetTexture(cvTex!)
    }
    
    /// Advance display state machine by one pixel clock
    func tick() {
        pixelClock += 1
        switch state {
        case .hDraw where pixelClock >= 1232: state = .hBlank
        case .hBlank where pixelClock >= 1688:
            pixelClock = 0
            scanline += 1
            regs.VCOUNT = scanline
            if scanline >= 160 { state = .vBlank }
            if scanline >= 228 { scanline = 0; regs.VCOUNT = 0; state = .hDraw }
        case .vBlank where pixelClock >= 1688:
            pixelClock = 0
            scanline += 1
            regs.VCOUNT = scanline
            if scanline >= 228 { scanline = 0; regs.VCOUNT = 0; state = .hDraw }
        default: break
        }
    }
    
    /// Full render: camera → quantize → VRAM → Mode3 → CRT → screen
    func render(to view: MTKView) {
        tick()
        guard let drawable = view.currentDrawable,
              let cmd = queue.makeCommandBuffer(),
              let camTex = camTex else { return }
        
        // Pass 1: Quantize BGRA → RGB555, write to VRAM texture
        if let enc = cmd.makeComputeCommandEncoder() {
            enc.setComputePipelineState(quantizePipeline)
            enc.setTexture(camTex, index: 0)
            enc.setTexture(vramTex, index: 1)
            let tg = MTLSize(width: 240, height: 160, depth: 1)
            let wg = MTLSize(width: 8, height: 8, depth: 1)
            enc.dispatchThreads(tg, threadsPerThreadgroup: wg)
            enc.endEncoding()
        }
        
        // Pass 2: Mode 3 render VRAM → framebuffer
        let pass1 = MTLRenderPassDescriptor()
        pass1.colorAttachments[0].texture = fbTex
        pass1.colorAttachments[0].loadAction = .clear
        pass1.colorAttachments[0].storeAction = .store
        pass1.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        
        if let enc = cmd.makeRenderCommandEncoder(descriptor: pass1) {
            enc.setRenderPipelineState(mode3Pipeline)
            enc.setFragmentTexture(vramTex, index: 0)
            enc.setFragmentBytes(&regs, length: MemoryLayout<GBARegs>.size, index: 0)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            enc.endEncoding()
        }
        
        // Pass 3: CRT composite framebuffer → screen
        if let enc = cmd.makeRenderCommandEncoder(descriptor: view.currentRenderPassDescriptor!) {
            enc.setRenderPipelineState(crtPipeline)
            enc.setFragmentTexture(fbTex, index: 0)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            enc.endEncoding()
        }
        
        cmd.present(drawable)
        cmd.commit()
    }
}

// MARK: - Camera Delegate

extension PixelForgeVM: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ o: AVCaptureOutput, didOutput sb: CMSampleBuffer, from c: AVCaptureConnection) {
        guard let pb = CMSampleBufferGetImageBuffer(sb) else { return }
        feedCameraFrame(pb)
    }
}

// MARK: - Metal View

struct MetalView: UIViewRepresentable {
    @ObservedObject var vm: PixelForgeVM
    
    func makeUIView(context: Context) -> MTKView {
        let v = MTKView()
        v.device = vm.device
        v.colorPixelFormat = .bgra8Unorm
        v.framebufferOnly = false
        v.preferredFramesPerSecond = 60
        v.isPaused = false
        v.enableSetNeedsDisplay = false
        v.delegate = context.coordinator
        vm.setupTextures(width: Int(v.bounds.width), height: Int(v.bounds.height))
        return v
    }
    
    func updateUIView(_ v: MTKView, context: Context) {}
    
    func makeCoordinator() -> Coordinator { Coordinator(vm: vm) }
    
    class Coordinator: NSObject, MTKViewDelegate {
        let vm: PixelForgeVM
        init(vm: PixelForgeVM) { self.vm = vm }
        func mtkView(_ v: MTKView, drawableSizeWillChange s: CGSize) {}
        func draw(in v: MTKView) { vm.render(to: v) }
    }
}

// MARK: - SwiftUI Frontend

struct RetroCameraView: View {
    @StateObject private var vm = PixelForgeVM()
    @State private var flash: Double = 0
    @State private var shutter = false
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            VStack(spacing: 0) {
                // HUD
                HStack {
                    Text("PIXELFORGE")
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundColor(.green)
                    Spacer()
                    Text("L:\(vm.scanline)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.green)
                }
                .padding(.horizontal, 20).padding(.top, 8)
                
                Spacer()
                
                // GBA display (4:3 = 240:160)
                MetalView(vm: vm)
                    .aspectRatio(3/2, contentMode: .fit)
                    .cornerRadius(2)
                    .overlay(Rectangle().stroke(Color.green.opacity(0.3), lineWidth: 1))
                    .padding(.horizontal, 16)
                
                Spacer()
                
                // Shutter
                Button(action: capture) {
                    ZStack {
                        Circle().fill(.white).frame(width: 70, height: 70)
                        Circle().fill(shutter ? .red.opacity(0.8) : .red).frame(width: 58, height: 58)
                        Circle().stroke(.white, lineWidth: 2).frame(width: 64, height: 64)
                    }
                }
                .scaleEffect(shutter ? 0.9 : 1)
                .animation(.easeInOut(duration: 0.1), value: shutter)
                .padding(.bottom, 30)
            }
            
            // Flash
            Rectangle().fill(.white).opacity(flash).ignoresSafeArea().allowsHitTesting(false)
        }
        .onAppear { vm.start() }
        .onDisappear { vm.stop() }
    }
    
    func capture() {
        shutter = true
        withAnimation(.easeOut(duration: 0.1)) { flash = 1.0 }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            shutter = false
            withAnimation(.easeIn(duration: 0.3)) { flash = 0 }
        }
    }
}
