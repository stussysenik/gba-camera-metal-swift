//
//  GBAEffect.swift
//  GBA Camera Metal Swift
//
//  Defines all the retro effects available
//

import Foundation

enum GBAEffect: CaseIterable {
    case classic      // Original GB dot-matrix green
    case gbaGreen     // GBA SP green tint
    case nightVision  // Green night vision
    case sunset       // Warm sunset
    case coolBlue     // Cool blue tones
    
    var displayName: String {
        switch self {
        case .classic: return "CLASSIC"
        case .gbaGreen: return "GBA"
        case .nightVision: return "NIGHT"
        case .sunset: return "SUNSET"
        case .coolBlue: return "COOL"
        }
    }
    
    var icon: String {
        switch self {
        case .classic: return "◉"
        case .gbaGreen: return "◈"
        case .nightVision: return "◇"
        case .sunset: return "◆"
        case .coolBlue: return "○"
        }
    }
    
    var shaderFunctionName: String {
        switch self {
        case .classic: return "gba_classic"
        case .gbaGreen: return "gba_green"
        case .nightVision: return "gba_night"
        case .sunset: return "gba_sunset"
        case .coolBlue: return "gba_cool"
    }
}
