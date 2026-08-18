// MARK: - PixelForgeApp.swift
// PixelForge Cam — App Entry Point
// A fantasy VM emulating the Game Boy Camera module (MBC-N10) ISP pipeline

import SwiftUI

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
