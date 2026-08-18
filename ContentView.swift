//
//  ContentView.swift
//  GBA Camera Metal Swift
//
//  Main UI - retro-styled camera interface
//

import SwiftUI

struct ContentView: View {
    @StateObject private var cameraManager = CameraManager()
    @State private var selectedEffect: GBAEffect = .classic
    @State private var showInfo = false
    @State private var flashOpacity: Double = 0
    @State private var shutterPressed = false
    
    var body: some View {
        ZStack {
            // Background - dark retro feel
            Color.black.ignoresSafeArea()
            
            VStack(spacing: 0) {
                // Top bar - retro HUD
                HStack {
                    Text("GBA CAM")
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundColor(.green)
                    
                    Spacer()
                    
                    // Battery indicator (decorative)
                    HStack(spacing: 2) {
                        ForEach(0..<3) { i in
                            Rectangle()
                                .fill(i < 2 ? Color.green : Color.gray.opacity(0.3))
                                .frame(width: 6, height: 10)
                        }
                    }
                    .overlay(
                        Rectangle()
                            .stroke(Color.green, lineWidth: 1)
                            .frame(width: 22, height: 12)
                    )
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                
                Spacer()
                
                // Camera preview with Metal effect
                ZStack {
                    // The Metal-rendered camera view
                    MetalCameraView(
                        cameraManager: cameraManager,
                        effect: selectedEffect
                    )
                    .aspectRatio(4/3, contentMode: .fit)
                    .cornerRadius(4)
                    .overlay(
                        // CRT scanline overlay
                        ScanlineOverlay()
                            .allowsHitTesting(false)
                    )
                    .overlay(
                        // Vignette
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(Color.black.opacity(0.5), lineWidth: 20)
                            .allowsHitTesting(false)
                    )
                    
                    // Flash effect
                    Rectangle()
                        .fill(Color.white)
                        .opacity(flashOpacity)
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                }
                .padding(.horizontal, 16)
                
                Spacer()
                
                // Effect selector
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(GBAEffect.allCases, id: \.self) { effect in
                            EffectButton(
                                effect: effect,
                                isSelected: selectedEffect == effect
                            ) {
                                selectedEffect = effect
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                }
                .padding(.bottom, 16)
                
                // Shutter button area
                HStack {
                    // Gallery button (decorative)
                    Button(action: {}) {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color.gray.opacity(0.2))
                            .frame(width: 50, height: 50)
                            .overlay(
                                Image(systemName: "photo.on.rectangle")
                                    .foregroundColor(.gray)
                            )
                    }
                    
                    Spacer()
                    
                    // Main shutter button
                    Button(action: capturePhoto) {
                        ZStack {
                            Circle()
                                .fill(Color.white)
                                .frame(width: 72, height: 72)
                            
                            Circle()
                                .fill(shutterPressed ? Color.red.opacity(0.8) : Color.red)
                                .frame(width: 60, height: 60)
                                .scaleEffect(shutterPressed ? 0.95 : 1.0)
                            
                            Circle()
                                .stroke(Color.white, lineWidth: 2)
                                .frame(width: 66, height: 66)
                        }
                    }
                    .scaleEffect(shutterPressed ? 0.9 : 1.0)
                    .animation(.easeInOut(duration: 0.1), value: shutterPressed)
                    
                    Spacer()
                    
                    // Info button
                    Button(action: { showInfo.toggle() }) {
                        Circle()
                            .fill(Color.gray.opacity(0.2))
                            .frame(width: 50, height: 50)
                            .overlay(
                                Image(systemName: "info")
                                    .foregroundColor(.gray)
                            )
                    }
                }
                .padding(.horizontal, 40)
                .padding(.bottom, 30)
            }
        }
        .onAppear {
            cameraManager.startSession()
        }
        .onDisappear {
            cameraManager.stopSession()
        }
        .sheet(isPresented: $showInfo) {
            InfoView()
        }
    }
    
    private func capturePhoto() {
        shutterPressed = true
        
        // Flash effect
        withAnimation(.easeOut(duration: 0.1)) {
            flashOpacity = 1.0
        }
        
        // Haptic feedback
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
        
        // Capture with current effect
        cameraManager.capturePhoto(effect: selectedEffect)
        
        // Reset animations
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            shutterPressed = false
            withAnimation(.easeIn(duration: 0.3)) {
                flashOpacity = 0
            }
        }
    }
}

// MARK: - Effect Button

struct EffectButton: View {
    let effect: GBAEffect
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(isSelected ? Color.green : Color.gray.opacity(0.3))
                    .frame(width: 50, height: 35)
                    .overlay(
                        Text(effect.icon)
                            .font(.system(size: 16))
                    )
                
                Text(effect.displayName)
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundColor(isSelected ? .green : .gray)
            }
        }
    }
}

// MARK: - Scanline Overlay

struct ScanlineOverlay: View {
    var body: some View {
        GeometryReader { geometry in
            let lineCount = Int(geometry.size.height / 3)
            VStack(spacing: 0) {
                ForEach(0..<lineCount, id: \.self) { _ in
                    Rectangle()
                        .fill(Color.black.opacity(0.1))
                        .frame(height: 1)
                    Spacer()
                }
            }
        }
    }
}

// MARK: - Info View

struct InfoView: View {
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            VStack(spacing: 20) {
                Text("GBA CAMERA")
                    .font(.system(size: 24, weight: .bold, design: .monospaced))
                    .foregroundColor(.green)
                
                Text("Replicate the iconic Game Boy Advance camera aesthetic using Metal shaders.")
                    .font(.system(size: 14, design: .monospaced))
                    .foregroundColor(.gray)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                
                VStack(alignment: .leading, spacing: 12) {
                    InfoRow(icon: "camera", text: "Real-time Metal shader effects")
                    InfoRow(icon: "square.grid.3x3", text: "Authentic pixelation & dithering")
                    InfoRow(icon: "paintpalette", text: "Multiple retro color palettes")
                    InfoRow(icon: "bolt", text: "Instant capture with flash")
                }
                .padding()
                
                Spacer()
                
                Text("v1.0 • One-time purchase")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(.gray.opacity(0.5))
            }
            .padding(.top, 40)
        }
    }
}

struct InfoRow: View {
    let icon: String
    let text: String
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundColor(.green)
                .frame(width: 24)
            
            Text(text)
                .font(.system(size: 13, design: .monospaced))
                .foregroundColor(.white)
        }
    }
}
