//
//  GBACameraApp.swift
//  GBA Camera Metal Swift
//
//  A retro camera that replicates the iconic GBA Camera aesthetic
//  using Metal shaders for real-time pixelation, color reduction,
//  and scanline effects.
//

import SwiftUI

@main
struct GBACameraApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.dark)
                .statusBarHidden()
        }
    }
}
