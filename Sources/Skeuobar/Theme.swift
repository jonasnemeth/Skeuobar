// Copyright (C) 2026 Jonas Nemeth
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

struct RGB: Codable, Hashable {
    var r: Double
    var g: Double
    var b: Double

    init(r: Double, g: Double, b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }

    /// RGB(0x1B2A49)
    init(_ hex: Int) {
        r = Double((hex >> 16) & 0xFF) / 255
        g = Double((hex >> 8) & 0xFF) / 255
        b = Double(hex & 0xFF) / 255
    }

    /// Relative luminance as defined by WCAG.
    var luminance: Double {
        func linear(_ c: Double) -> Double {
            c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    func contrast(lightText: Bool) -> Double {
        lightText ? 1.05 / (luminance + 0.05) : (luminance + 0.05) / 0.05
    }

    /// Darkens or lightens the color until white or black text is readable on it.
    func readable(lightText: Bool, lift: Double, minimum: Double) -> RGB {
        let target = lightText ? 0.0 : 1.0
        for step in 0...20 {
            let f = Double(step) / 20
            let mixed = RGB(r: r + (target - r) * f,
                            g: g + (target - g) * f,
                            b: b + (target - b) * f)
            let lifted = RGB(r: mixed.r + (1 - mixed.r) * lift,
                             g: mixed.g + (1 - mixed.g) * lift,
                             b: mixed.b + (1 - mixed.b) * lift)
            if lifted.contrast(lightText: lightText) >= minimum { return mixed }
        }
        return RGB(r: target, g: target, b: target)
    }

    var clamped: RGB {
        RGB(r: min(max(r, 0), 1), g: min(max(g, 0), 1), b: min(max(b, 0), 1))
    }
}

enum BarFill: String, Codable, CaseIterable, Identifiable {
    case solid, horizontal, vertical
    var id: String { rawValue }
    var label: String {
        switch self {
        case .solid: return L("Solid")
        case .horizontal: return L("Horizontal gradient")
        case .vertical: return L("Vertical gradient")
        }
    }
}

enum BarShape: String, Codable, CaseIterable, Identifiable {
    case full, rounded, floating, split
    var id: String { rawValue }
    var label: String {
        switch self {
        case .full: return L("Full bar")
        case .rounded: return L("Rounded screen corners")
        case .floating: return L("Floating")
        case .split: return L("Two islands around the notch")
        }
    }
}

enum BarTexture: String, Codable, CaseIterable, Identifiable {
    case none, pinstripes, metal, streaks
    var id: String { rawValue }
    var label: String {
        switch self {
        case .none: return L("None")
        case .pinstripes: return L("Pinstripes")
        case .metal: return L("Brushed metal")
        case .streaks: return L("Glass reflections")
        }
    }
}

enum TextInk: String, Codable, CaseIterable, Identifiable {
    case auto, black, white, custom
    var id: String { rawValue }
    var label: String {
        switch self {
        case .auto: return L("Automatic")
        case .black: return L("Black")
        case .white: return L("White")
        case .custom: return L("Custom color")
        }
    }
}

/// What the bar is made of. Combines the glass flags of a theme into one choice.
enum BarMaterial: String, CaseIterable, Identifiable {
    case color, frosted, liquid, clearLiquid
    var id: String { rawValue }
    var label: String {
        switch self {
        case .color: return L("Color")
        case .frosted: return L("Frosted glass")
        case .liquid: return "Liquid Glass"
        case .clearLiquid: return L("Clear Liquid Glass")
        }
    }
}

struct Theme: Codable, Hashable, Identifiable {
    var id: String
    var name: String
    var fill: BarFill = .solid
    var color1: RGB
    var color2: RGB
    var opacity: Double = 0.85
    var shape: BarShape = .full
    var cornerRadius: Double = 12
    var inset: Double = 8
    var borderWidth: Double = 0
    var borderColor: RGB = RGB(0xFFFFFF)
    var shadow: Bool = false
    var texture: BarTexture = .none
    /// From 0 to 1.
    var gloss: Double = 0
    /// Blurs the background.
    var glass: Bool = false
    /// Liquid Glass on macOS 26 and later, blur before that.
    var liquid: Bool = false
    /// Clear instead of regular glass. Only regular glass is sure to follow the system slider.
    var clearGlass: Bool = true
    var ink: TextInk = .auto
    var inkColor: RGB = RGB(0x1D4ED8)

    var material: BarMaterial {
        get {
            if liquid { return clearGlass ? .clearLiquid : .liquid }
            return glass ? .frosted : .color
        }
        set {
            liquid = newValue == .liquid || newValue == .clearLiquid
            clearGlass = newValue != .liquid
            glass = newValue == .frosted
            // Bring the opacity into a range where the new material is visible.
            switch newValue {
            case .color: opacity = max(opacity, 0.35)
            case .frosted: opacity = min(max(opacity, 0.3), 0.8)
            case .liquid, .clearLiquid: opacity = min(opacity, 0.2)
            }
        }
    }

    /// How far the theme reaches below the menu bar.
    var overhang: Double {
        max(shape == .rounded ? cornerRadius : 0, shadow ? 16 : 0)
    }

    /// Pure glass needs no drawing of its own.
    var drawsNothing: Bool {
        opacity == 0 && gloss == 0 && borderWidth == 0 && !shadow && texture == .none
    }

    /// The text color, or nil to leave it to macOS.
    var inkTarget: RGB? {
        switch ink {
        case .auto: return nil
        case .black: return RGB(0x000000)
        case .white: return RGB(0xFFFFFF)
        case .custom: return inkColor
        }
    }

    /// See-through themes stay on automatic, because the wallpaper decides what is readable there.
    private var withMatchingInk: Theme {
        guard opacity >= 0.6 else { return self }
        var t = self
        t.ink = color1.luminance > 0.35 ? .black : .white
        return t
    }

    func readable(lightText: Bool) -> Theme {
        var t = self
        // Gloss brightens the surface. Accept a bit less contrast, or gel would lose its color.
        let lift = gloss * 0.25
        let minimum = gloss > 0 ? 3.2 : 4.5
        t.color1 = color1.readable(lightText: lightText, lift: lift, minimum: minimum)
        t.color2 = color2.readable(lightText: lightText, lift: lift, minimum: minimum)
        return t
    }

    /// Brings imported values into range.
    var clamped: Theme {
        var t = self
        t.name = String(name.prefix(60))
        t.color1 = color1.clamped
        t.color2 = color2.clamped
        t.borderColor = borderColor.clamped
        t.inkColor = inkColor.clamped
        t.opacity = min(max(opacity, 0), 1)
        t.cornerRadius = min(max(cornerRadius, 0), 24)
        t.inset = min(max(inset, 0), 40)
        t.borderWidth = min(max(borderWidth, 0), 4)
        t.gloss = min(max(gloss, 0), 1)
        return t
    }

    /// Simplified version for list icons.
    var mini: Theme {
        var t = self
        t.shape = .floating
        t.inset = 0
        t.cornerRadius = 4
        t.shadow = false
        t.opacity = 1
        t.borderWidth = min(borderWidth, 1)
        if liquid {
            t.fill = .vertical
            t.color1 = RGB(0xE4F1FF)
            t.color2 = RGB(0x8DB6E6)
            t.gloss = 0.5
        }
        return t
    }

    static let liquidGlass: [Theme] = [
        Theme(id: "clear-glass", name: "Clear Glass",
              color1: RGB(0xFFFFFF), color2: RGB(0xFFFFFF), opacity: 0, shape: .floating,
              cornerRadius: 24, inset: 8, liquid: true),
        Theme(id: "glass-bar", name: "Glass Bar",
              color1: RGB(0xFFFFFF), color2: RGB(0xFFFFFF), opacity: 0, shape: .full,
              liquid: true),
        Theme(id: "glass-islands", name: "Glass Islands",
              color1: RGB(0xFFFFFF), color2: RGB(0xFFFFFF), opacity: 0, shape: .split,
              cornerRadius: 24, inset: 8, liquid: true)
    ]

    static let modern: [Theme] = [
        Theme(id: "midnight", name: "Midnight",
              color1: RGB(0x111827), color2: RGB(0x1E3A5F), shape: .rounded),
        Theme(id: "northern-lights", name: "Northern Lights", fill: .horizontal,
              color1: RGB(0x0F766E), color2: RGB(0x5B3FA8), shape: .full),
        Theme(id: "sunset", name: "Sunset", fill: .horizontal,
              color1: RGB(0xC2410C), color2: RGB(0x9D174D), shape: .floating, shadow: true),
        Theme(id: "fir", name: "Fir",
              color1: RGB(0x14532D), color2: RGB(0x052E16), shape: .floating,
              borderWidth: 1, borderColor: RGB(0xD4AF37), shadow: true),
        Theme(id: "paper", name: "Paper",
              color1: RGB(0xF3EFE4), color2: RGB(0xE4DCC8), opacity: 0.95, shape: .rounded),
        Theme(id: "islands", name: "Islands",
              color1: RGB(0x18181B), color2: RGB(0x27272A), shape: .split,
              cornerRadius: 24, borderWidth: 1, borderColor: RGB(0x52525B)),
        Theme(id: "neon", name: "Neon",
              color1: RGB(0x0A0A0F), color2: RGB(0x1A0B2E), opacity: 0.9, shape: .full,
              borderWidth: 2, borderColor: RGB(0xFF2E93), shadow: true)
    ].map(\.withMatchingInk)

    static let retroDesktop: [Theme] = [
        Theme(id: "pinstripe-01", name: "Pinstripe ’01", fill: .vertical,
              color1: RGB(0xFFFFFF), color2: RGB(0xE3E8EF), opacity: 0.96, shape: .full,
              borderWidth: 1, borderColor: RGB(0x8C95A1), shadow: true,
              texture: .pinstripes, gloss: 0.35),
        Theme(id: "blue-gel-01", name: "Blue Gel ’01", fill: .vertical,
              color1: RGB(0x2F7FE0), color2: RGB(0x1557BE), opacity: 0.95, shape: .floating,
              cornerRadius: 24, borderWidth: 1, borderColor: RGB(0x0B3C8C), shadow: true,
              gloss: 0.8),
        Theme(id: "graphite-gel-01", name: "Graphite Gel ’01", fill: .vertical,
              color1: RGB(0x7C8794), color2: RGB(0x5A6572), opacity: 0.95, shape: .floating,
              cornerRadius: 24, borderWidth: 1, borderColor: RGB(0x3A434E), shadow: true,
              gloss: 0.75),
        Theme(id: "brushed-metal-03", name: "Brushed Metal ’03", fill: .vertical,
              color1: RGB(0xD3D5D8), color2: RGB(0xA9ACB0), opacity: 0.98, shape: .full,
              borderWidth: 1, borderColor: RGB(0x6E7175), shadow: true,
              texture: .metal, gloss: 0.2),
        Theme(id: "big-cat-05", name: "Big Cat ’05", fill: .vertical,
              color1: RGB(0xFFFFFF), color2: RGB(0xD9DEE5), opacity: 1.0, shape: .full,
              borderWidth: 1, borderColor: RGB(0x7A828C), shadow: true,
              gloss: 0.6),
        Theme(id: "big-cat-07", name: "Big Cat ’07", fill: .vertical,
              color1: RGB(0xF4F6F8), color2: RGB(0xC9CED6), opacity: 0.72, shape: .full,
              borderWidth: 1, borderColor: RGB(0x7D8590), shadow: true,
              gloss: 0.45, glass: true),
        Theme(id: "big-wave-13", name: "Big Wave ’13", fill: .vertical,
              color1: RGB(0xFFFFFF), color2: RGB(0xDDE1E6), opacity: 0.35, shape: .full,
              borderWidth: 1, borderColor: RGB(0x6F767F), shadow: true,
              gloss: 0.1),
        Theme(id: "big-wave-13-solid", name: "Big Wave ’13 Solid", fill: .vertical,
              color1: RGB(0xFDFDFD), color2: RGB(0xD6D6D6), opacity: 1.0, shape: .full,
              borderWidth: 1, borderColor: RGB(0x6B6B6B), shadow: true,
              gloss: 0.1),
        Theme(id: "half-dome-14-light", name: "Half Dome ’14 Light",
              color1: RGB(0xF6F6F6), color2: RGB(0xF6F6F6), opacity: 0.78, shape: .full,
              borderWidth: 1, borderColor: RGB(0xB4B4B4),
              glass: true),
        Theme(id: "half-dome-14-dark", name: "Half Dome ’14 Dark",
              color1: RGB(0x1C1C1E), color2: RGB(0x1C1C1E), opacity: 0.78, shape: .full,
              borderWidth: 1, borderColor: RGB(0x000000),
              glass: true)
    ].map(\.withMatchingInk)

    static let retroGlass: [Theme] = [
        Theme(id: "blue-glass-09", name: "Blue Glass ’09", fill: .vertical,
              color1: RGB(0x3F8FCB), color2: RGB(0x1D5F9E), opacity: 0.55, shape: .full,
              borderWidth: 1, borderColor: RGB(0x17476F), shadow: true,
              texture: .streaks, gloss: 0.5, glass: true),
        Theme(id: "black-glass-07", name: "Black Glass ’07", fill: .vertical,
              color1: RGB(0x20262E), color2: RGB(0x05070A), opacity: 0.7, shape: .full,
              borderWidth: 1, borderColor: RGB(0x000000), shadow: true,
              texture: .streaks, gloss: 0.4, glass: true),
        Theme(id: "meadow-glass-07", name: "Meadow Glass ’07", fill: .vertical,
              color1: RGB(0x1C8FA3), color2: RGB(0x2C7E1E), opacity: 0.85, shape: .floating,
              cornerRadius: 10, borderWidth: 1, borderColor: RGB(0x1E6B2E), shadow: true,
              texture: .streaks, gloss: 0.6, glass: true)
    ].map(\.withMatchingInk)

    static let builtIn: [Theme] = modern + liquidGlass + retroDesktop + retroGlass
}

// In an extension to keep the memberwise initializer. Missing fields fall back to defaults, so
// older theme files keep loading.
extension Theme {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try c.decode(String.self, forKey: .id),
                  name: try c.decode(String.self, forKey: .name),
                  color1: try c.decode(RGB.self, forKey: .color1),
                  color2: try c.decode(RGB.self, forKey: .color2))
        fill = try c.decodeIfPresent(BarFill.self, forKey: .fill) ?? fill
        opacity = try c.decodeIfPresent(Double.self, forKey: .opacity) ?? opacity
        shape = try c.decodeIfPresent(BarShape.self, forKey: .shape) ?? shape
        cornerRadius = try c.decodeIfPresent(Double.self, forKey: .cornerRadius) ?? cornerRadius
        inset = try c.decodeIfPresent(Double.self, forKey: .inset) ?? inset
        borderWidth = try c.decodeIfPresent(Double.self, forKey: .borderWidth) ?? borderWidth
        borderColor = try c.decodeIfPresent(RGB.self, forKey: .borderColor) ?? borderColor
        shadow = try c.decodeIfPresent(Bool.self, forKey: .shadow) ?? shadow
        texture = try c.decodeIfPresent(BarTexture.self, forKey: .texture) ?? texture
        gloss = try c.decodeIfPresent(Double.self, forKey: .gloss) ?? gloss
        glass = try c.decodeIfPresent(Bool.self, forKey: .glass) ?? glass
        liquid = try c.decodeIfPresent(Bool.self, forKey: .liquid) ?? liquid
        clearGlass = try c.decodeIfPresent(Bool.self, forKey: .clearGlass) ?? clearGlass
        ink = try c.decodeIfPresent(TextInk.self, forKey: .ink) ?? ink
        inkColor = try c.decodeIfPresent(RGB.self, forKey: .inkColor) ?? inkColor
    }
}
