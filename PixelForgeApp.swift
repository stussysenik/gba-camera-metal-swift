//
//  PixelForgeApp.swift
//  PixelForge: Retro Cam — A GBA Display Hardware Fantasy VM
//

import SwiftUI

@main
struct PixelForgeApp: App {
    var body: some Scene {
        WindowGroup {
            RetroCameraView()
                .preferredColorScheme(.dark)
                .statusBarHidden()
        }
    }
}
