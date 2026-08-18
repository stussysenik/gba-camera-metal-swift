//
//  MetalRenderer.swift
//  GBA Camera Metal Swift
//
//  Core Metal renderer for real-time GBA camera effects
//

import Metal
import MetalKit
import CoreVideo
import simd

class MetalRenderer: NSObject, MTKViewDelegate {
    // Metal objects
    let device: MTLDevice
    let commandQueue: MTLCommandQueue
    let library: MTLLibrary
    
    // Pipeline states
    private var renderPipelineState: MTLRenderPipelineState!
    private var compositePipelineState: MTLRenderPipelineState!
    
    // Textures
    private var textureCache: CVMetalTextureCache?
    private var currentTexture: MTLTexture?
    private var intermediateTexture: MTLTexture?
    
    // Render pass
    private var intermediateRenderPassDescriptor: MTLRenderPassDescriptor?
    
    // Buffers
    private var vertexBuffer: MTLBuffer!
    private var uniformBuffer: MTLBuffer!
    
    // State
    var currentEffect: GBAEffect = .classic
    private var lastEffect: GBAEffect = .classic
    private var startTime: CFTimeInterval = 0
    private var viewportSize: SIMD2<Float> = [1, 1]
    
    // Uniforms
    struct Uniforms {
        var time: Float
        var resolution: SIMD2<Float>
        private var padding: SIMD2<Float> = [0, 0] // 16-byte alignment
    }
    
    init?(device: MTLDevice) {
        self.device = device
        
        guard let queue = device.makeCommandQueue() else { return nil }
        self.commandQueue = queue
        
        guard let lib = device.makeDefaultLibrary() else { return nil }
        self.library = lib
        
        super.init()
        
        setupMetal()
    }
    
    private func setupMetal() {
        // Create texture cache for CVPixelBuffer
        CVMetalTextureCacheCreate(kCFAllocatorDefault, nil, device, nil, &textureCache)
        
        // Setup vertex buffer (full screen quad)
        let vertices: [Float] = [
            // Position (x,y)    // TexCoord (u,v)
            -1, -1,              0, 1,
             1, -1,              1, 1,
            -1,  1,              0, 0,
            -1,  1,              0, 0,
             1, -1,              1, 1,
             1,  1,              1, 0
        ]
        
        vertexBuffer = device.makeBuffer(
            bytes: vertices,
            length: vertices.count * MemoryLayout<Float>.size,
            options: .storageModeShared
        )
        
        // Uniform buffer
        uniformBuffer = device.makeBuffer(
            length: MemoryLayout<Uniforms>.size,
            options: .storageModeShared
        )
        
        // Create pipeline states
        createRenderPipelineState()
        createCompositePipelineState()
        
        startTime = CACurrentMediaTime()
    }
    
    private func createRenderPipelineState() {
        let vertexFunction = library.makeFunction(name: "vertex_shader")
        let fragmentFunction = library.makeFunction(name: "gba_classic")
        
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertexFunction
        descriptor.fragmentFunction = fragmentFunction
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        
        do {
            renderPipelineState = try device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            print("Failed to create render pipeline state: \(error)")
        }
    }
    
    private func createCompositePipelineState() {
        let vertexFunction = library.makeFunction(name: "composite_vertex")
        let fragmentFunction = library.makeFunction(name: "composite_fragment")
        
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertexFunction
        descriptor.fragmentFunction = fragmentFunction
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        
        do {
            compositePipelineState = try device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            print("Failed to create composite pipeline state: \(error)")
        }
    }
    
    // MARK: - Texture Management
    
    func updateTexture(pixelBuffer: CVPixelBuffer) {
        guard let textureCache = textureCache else { return }
        
        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        
        var cvTexture: CVMetalTexture?
        CVMetalTextureCacheCreateTextureFromImage(
            kCFAllocatorDefault,
            textureCache,
            pixelBuffer,
            nil,
            .bgra8Unorm,
            width,
            height,
            0,
            &cvTexture
        )
        
        if let cvTexture = cvTexture {
            currentTexture = CVMetalTextureGetTexture(cvTexture)
        }
    }
    
    private func createIntermediateTexture(width: Int, height: Int) {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: width,
            height: height,
            mipmapped: false
        )
        descriptor.usage = [.renderTarget, .shaderRead]
        intermediateTexture = device.makeTexture(descriptor: descriptor)
    }
    
    // MARK: - Pipeline Recreation for Effect
    
    private func recreatePipelineForEffect(_ effect: GBAEffect) {
        let fragmentFunction = library.makeFunction(name: effect.shaderFunctionName)
        
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "vertex_shader")
        descriptor.fragmentFunction = fragmentFunction
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        
        do {
            renderPipelineState = try device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            print("Failed to create pipeline for effect \(effect): \(error)")
        }
    }
    
    // MARK: - MTKViewDelegate
    
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        viewportSize = [Float(size.width), Float(size.height)]
        
        // Recreate intermediate texture at new size
        createIntermediateTexture(
            width: Int(size.width * UIScreen.main.scale),
            height: Int(size.height * UIScreen.main.scale)
        )
    }
    
    func draw(in view: MTKView) {
        guard let currentTexture = currentTexture,
              let intermediateTexture = intermediateTexture,
              let commandBuffer = commandQueue.makeCommandBuffer(),
              let drawable = view.currentDrawable else { return }
        
        // Update uniforms
        let elapsed = Float(CACurrentMediaTime() - startTime)
        var uniforms = Uniforms(
            time: elapsed,
            resolution: viewportSize
        )
        memcpy(uniformBuffer.contents(), &uniforms, MemoryLayout<Uniforms>.size)
        
        // Recreate pipeline if effect changed
        if currentEffect != lastEffect {
            recreatePipelineForEffect(currentEffect)
            lastEffect = currentEffect
        }
        
        // Pass 1: Apply GBA effect to intermediate texture
        let intermediatePass = MTLRenderPassDescriptor()
        intermediatePass.colorAttachments[0].texture = intermediateTexture
        intermediatePass.colorAttachments[0].loadAction = .clear
        intermediatePass.colorAttachments[0].storeAction = .store
        intermediatePass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        
        guard let effectEncoder = commandBuffer.makeRenderCommandEncoder(descriptor: intermediatePass) else { return }
        
        effectEncoder.setRenderPipelineState(renderPipelineState)
        effectEncoder.setVertexBuffer(vertexBuffer, offset: 0, index: 0)
        effectEncoder.setFragmentTexture(currentTexture, index: 0)
        effectEncoder.setFragmentBuffer(uniformBuffer, offset: 0, index: 0)
        effectEncoder.setFragmentBuffer(uniformBuffer, offset: 0, index: 1)
        effectEncoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6)
        effectEncoder.endEncoding()
        
        // Pass 2: Composite to screen with CRT effect
        guard let compositeEncoder = commandBuffer.makeRenderCommandEncoder(descriptor: view.currentRenderPassDescriptor!) else { return }
        
        compositeEncoder.setRenderPipelineState(compositePipelineState)
        compositeEncoder.setVertexBuffer(vertexBuffer, offset: 0, index: 0)
        compositeEncoder.setFragmentTexture(intermediateTexture, index: 0)
        compositeEncoder.setFragmentBuffer(uniformBuffer, offset: 0, index: 1)
        compositeEncoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6)
        compositeEncoder.endEncoding()
        
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }
    
    // MARK: - Effect Switching
    
    func setEffect(_ effect: GBAEffect) {
        currentEffect = effect
        recreatePipelineForEffect(effect)
    }
}
