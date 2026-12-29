// Copyright (C) 2026 Jonas Nemeth
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import QuartzCore

/// Recolors the menu bar text without touching the wallpaper.
///
/// macOS draws the text white or black. A filter above the menu bar maps that value to the
/// chosen color, per channel: f(x) = gain * x + bias. A second filter below the menu bar applies
/// the inverse to the theme and the wallpaper. Since f(g(x)) = x, only the text in between
/// changes, including its antialiased edges.
struct InkFilter: Equatable {
    var gain: [Double]
    var bias: [Double]

    /// - Parameters:
    ///   - target: the text color we want
    ///   - nativeLight: whether macOS currently draws white text
    ///   - background: the theme color, if it is mostly opaque
    init(target: RGB, nativeLight: Bool, background: RGB?) {
        let ink = [target.r, target.g, target.b]
        let back = background.map { [$0.r, $0.g, $0.b] }
        let darkInk = target.luminance < 0.3
        gain = []
        bias = []
        for i in 0..<3 {
            // The other end of the channel. The background has to lie between it and the text
            // color, or it would be clipped.
            var opposite: Double
            if let back {
                opposite = back[i] >= ink[i] ? 1 : 0
            } else if ink[i] > 0.8 {
                opposite = 0
            } else if ink[i] < 0.2 {
                opposite = 1
            } else {
                opposite = darkInk ? 1 : 0
            }
            // If both ends were equal, the mapping could not be inverted.
            if abs(opposite - ink[i]) < 0.02 { opposite = 1 - opposite }
            if nativeLight {
                gain.append(ink[i] - opposite)
                bias.append(opposite)
            } else {
                gain.append(opposite - ink[i])
                bias.append(ink[i])
            }
        }
    }

    private init(gain: [Double], bias: [Double]) {
        self.gain = gain
        self.bias = bias
    }

    var inverse: InkFilter {
        InkFilter(gain: gain.map { 1 / $0 },
                  bias: zip(gain, bias).map { -$1 / $0 })
    }

    /// The text already has the right color.
    var isIdentity: Bool {
        zip(gain, bias).allSatisfy { abs($0 - 1) < 0.02 && abs($1) < 0.02 }
    }
}

/// Click-through window that runs everything below it through a color matrix.
///
/// CABackdropLayer and CAFilter are private. If a future macOS removes them, the text simply
/// keeps its system color.
final class FilterPanel: NSPanel {
    private let backdrop: CALayer
    private var current: InkFilter?

    static let isSupported = makeBackdrop() != nil && makeFilter() != nil

    private static func makeBackdrop() -> CALayer? {
        guard let type = NSClassFromString("CABackdropLayer") as? NSObject.Type,
              let layer = type.init() as? CALayer,
              layer.responds(to: NSSelectorFromString("setWindowServerAware:")) else { return nil }
        return layer
    }

    private static func makeFilter() -> NSObject? {
        let make = NSSelectorFromString("filterWithType:")
        guard let type = NSClassFromString("CAFilter") as? NSObject.Type,
              type.responds(to: make) else { return nil }
        return type.perform(make, with: "colorMatrix")?.takeUnretainedValue() as? NSObject
    }

    init?(level: NSWindow.Level) {
        guard let layer = FilterPanel.makeBackdrop() else { return nil }
        backdrop = layer
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        self.level = level
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]

        layer.setValue(true, forKey: "windowServerAware")
        let view = NSView()
        view.layer = layer
        view.wantsLayer = true
        contentView = view
    }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }

    func show(_ ink: InkFilter, frame: NSRect) {
        if self.frame != frame { setFrame(frame, display: true) }
        if ink != current, let filter = FilterPanel.makeFilter() {
            current = ink
            filter.setValue(FilterPanel.matrix(ink), forKey: "inputColorMatrix")
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            backdrop.filters = [filter]
            CATransaction.commit()
        }
        if !isVisible { orderFrontRegardless() }
    }

    /// CAColorMatrix: four rows (R, G, B, A) of five values (r, g, b, a, offset).
    private static func matrix(_ ink: InkFilter) -> NSValue {
        var m = [Float](repeating: 0, count: 20)
        for i in 0..<3 {
            m[i * 5 + i] = Float(ink.gain[i])
            m[i * 5 + 4] = Float(ink.bias[i])
        }
        m[18] = 1
        return m.withUnsafeBytes {
            NSValue(bytes: $0.baseAddress!, objCType: "{CAColorMatrix=ffffffffffffffffffff}")
        }
    }
}

@MainActor
final class InkWindows {
    private let below: FilterPanel
    private let above: FilterPanel

    init?() {
        let menuBar = Int(CGWindowLevelForKey(.mainMenuWindow))
        // Status items sit one level above the menu bar.
        guard FilterPanel.isSupported,
              let below = FilterPanel(level: NSWindow.Level(rawValue: menuBar - 1)),
              let above = FilterPanel(level: NSWindow.Level(rawValue: menuBar + 2))
        else { return nil }
        self.below = below
        self.above = above
    }

    func show(_ ink: InkFilter, bar: NSRect) {
        below.show(ink.inverse, frame: bar)
        above.show(ink, frame: bar)
    }

    func hide() {
        above.orderOut(nil)
        below.orderOut(nil)
    }
}
