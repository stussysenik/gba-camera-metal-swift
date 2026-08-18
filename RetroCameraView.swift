// MARK: - RetroCameraView.swift
// PixelForge Cam — SwiftUI Frontend
// Metal-backed camera preview with retro Game Boy Camera aesthetics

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
    @State private var selectedFormat: Int = 0
    @State private var selectedMirror: Int = 0
    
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
                
                // Camera preview (square, 128×128 effective)
                MetalContainer(vm: vm)
                    .aspectRatio(1, contentMode: .fit)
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
                    Menu {
                        Button("NORMAL") { 
                            selectedFormat = 0
                            vm.registers.formatMode = .normal
                        }
                        Button("2-SHADE") { 
                            selectedFormat = 1
                            vm.registers.formatMode = .twoShade
                        }
                        Button("CONTRAST") { 
                            selectedFormat = 2
                            vm.registers.formatMode = .highContrast
                        }
                        Button("NEGATIVE") { 
                            selectedFormat = 3
                            vm.registers.formatMode = .negative
                        }
                    } label: {
                        Text(formatLabel)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(.green)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .overlay(
                                RoundedRectangle(cornerRadius: 4)
                                    .stroke(Color.green.opacity(0.5), lineWidth: 1)
                            )
                    }
                    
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
                    Menu {
                        Button("NONE") { 
                            selectedMirror = 0
                            vm.registers.mirrorMode = .none
                        }
                        Button("H-FLIP") { 
                            selectedMirror = 1
                            vm.registers.mirrorMode = .horizontal
                        }
                        Button("V-FLIP") { 
                            selectedMirror = 2
                            vm.registers.mirrorMode = .vertical
                        }
                        Button("BOTH") { 
                            selectedMirror = 3
                            vm.registers.mirrorMode = .both
                        }
                    } label: {
                        Text(mirrorLabel)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(.green)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .overlay(
                                RoundedRectangle(cornerRadius: 4)
                                    .stroke(Color.green.opacity(0.5), lineWidth: 1)
                            )
                    }
                }
                .padding(.bottom, 30)
            }
            
            // Flash overlay
            Rectangle().fill(.white).opacity(flash).ignoresSafeArea().allowsHitTesting(false)
        }
        .onAppear { vm.start() }
        .onDisappear { vm.stop() }
    }
    
    var formatLabel: String {
        switch selectedFormat {
        case 0: return "NORMAL"
        case 1: return "2-SHADE"
        case 2: return "CONTRAST"
        case 3: return "NEGATIVE"
        default: return "NORMAL"
        }
    }
    
    var mirrorLabel: String {
        switch selectedMirror {
        case 0: return "NONE"
        case 1: return "H-FLIP"
        case 2: return "V-FLIP"
        case 3: return "BOTH"
        default: return "NONE"
        }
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
