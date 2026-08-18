//
//  MetalCameraView.swift
//  GBA Camera Metal Swift
//
//  SwiftUI wrapper for MTKView that renders camera feed with Metal effects
//

import SwiftUI
import Metal
import MetalKit

struct MetalCameraView: UIViewRepresentable {
    @ObservedObject var cameraManager: CameraManager
    var effect: GBAEffect
    
    func makeCoordinator() -> Coordinator {
        Coordinator(cameraManager: cameraManager)
    }
    
    func makeUIView(context: Context) -> MTKView {
        let mtkView = MTKView()
        
        guard let device = MTLCreateSystemDefaultDevice() else {
            fatalError("Metal is not supported on this device")
        }
        
        mtkView.device = device
        mtkView.colorPixelFormat = .bgra8Unorm
        mtkView.framebufferOnly = false
        mtkView.preferredFramesPerSecond = 60
        mtkView.enableSetNeedsDisplay = false
        mtkView.isPaused = false
        mtkView.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        
        // Create renderer
        guard let renderer = MetalRenderer(device: device) else {
            fatalError("Could not create MetalRenderer")
        }
        renderer.currentEffect = effect
        
        mtkView.delegate = renderer
        context.coordinator.renderer = renderer
        
        return mtkView
    }
    
    func updateUIView(_ uiView: MTKView, context: Context) {
        context.coordinator.renderer?.setEffect(effect)
    }
    
    class Coordinator: NSObject {
        let cameraManager: CameraManager
        var renderer: MetalRenderer?
        private var cancellables = Set<AnyCancellable>()
        
        init(cameraManager: CameraManager) {
            self.cameraManager = cameraManager
            super.init()
            
            // Subscribe to camera frames
            cameraManager.$currentFrame
                .compactMap { $0 }
                .receive(on: DispatchQueue.main)
                .sink { [weak self] pixelBuffer in
                    self?.renderer?.updateTexture(pixelBuffer: pixelBuffer)
                }
                .store(in: &cancellables)
        }
    }
}
