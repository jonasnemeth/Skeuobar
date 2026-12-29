// Copyright (C) 2026 Jonas Nemeth
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit

/// Window in which macOS draws real Liquid Glass.
///
/// NSGlassEffectView only refracts in windows that look active and falls back to a flat frosted
/// fill everywhere else. AppKit asks these two private methods, and there is no public
/// alternative. They only affect drawing. Keyboard focus stays with the frontmost app.
class LiveGlassPanel: NSPanel {
    @objc(_hasActiveAppearance)
    nonisolated func liveGlassActiveAppearance() -> Bool { true }

    @objc(_hasActiveAppearanceIgnoringKeyFocus)
    nonisolated func liveGlassActiveAppearanceIgnoringKeyFocus() -> Bool { true }
}

/// Click-through window at the height of the menu bar.
final class OverlayPanel: LiveGlassPanel {
    let barView: BarView
    private let glassView = NSVisualEffectView()
    private var maskKey = ""
    private var liquidViews: [NSView] = []

    static var supportsLiquid: Bool {
        #if compiler(>=6.2)
        if #available(macOS 26, *) { return true }
        #endif
        return false
    }

    init(barView: BarView) {
        self.barView = barView
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]

        glassView.material = .hudWindow
        glassView.blendingMode = .behindWindow
        glassView.state = .active
        glassView.isHidden = true
        let container = NSView()
        for view in [glassView, barView] {
            view.autoresizingMask = [.width, .height]
            container.addSubview(view)
        }
        contentView = container
    }

    // AppKit would otherwise push the window below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }

    /// Pass nil to turn it off.
    func updateLiquid(_ theme: Theme?) {
        #if compiler(>=6.2)
        guard #available(macOS 26, *) else { return }
        let size = barView.bounds.size
        let bar = CGRect(x: 0, y: size.height - barView.barHeight,
                         width: size.width, height: barView.barHeight)
        let pieces = theme.map {
            BarRenderer.pieces($0, bar: bar, islands: barView.islands)
        } ?? []

        while liquidViews.count > pieces.count {
            liquidViews.removeLast().removeFromSuperview()
        }
        while liquidViews.count < pieces.count {
            let view = NSGlassEffectView()
            view.contentView = NSView()
            contentView?.addSubview(view, positioned: .below, relativeTo: barView)
            liquidViews.append(view)
        }
        for (view, piece) in zip(liquidViews, pieces) {
            guard let glass = view as? NSGlassEffectView else { continue }
            if glass.frame != piece.body { glass.frame = piece.body }
            glass.cornerRadius = piece.radius
            glass.style = theme?.clearGlass == true ? .clear : .regular
            // Keep alphaValue at 1. Anything lower turns the glass effect off.
        }
        #endif
    }

    /// Pass nil to turn it off.
    func updateGlass(_ theme: Theme?, lightText: Bool) {
        guard let theme else {
            glassView.isHidden = true
            return
        }
        glassView.isHidden = false
        glassView.appearance = NSAppearance(named: lightText ? .vibrantDark : .vibrantLight)

        let size = barView.bounds.size
        let height = barView.barHeight
        let islands = barView.islands
        let key = "\(size) \(height) \(islands) \(theme.shape) \(theme.cornerRadius) \(theme.inset)"
        guard key != maskKey, size.width > 0, size.height > 0 else { return }
        maskKey = key
        glassView.maskImage = NSImage(size: size, flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let bar = CGRect(x: 0, y: rect.height - height, width: rect.width, height: height)
            ctx.setFillColor(CGColor(gray: 0, alpha: 1))
            for piece in BarRenderer.pieces(theme, bar: bar, islands: islands) {
                ctx.addPath(piece.path)
                ctx.fillPath()
            }
            return true
        }
    }
}

final class BarView: NSView {
    var theme: Theme? { didSet { if theme != oldValue { needsDisplay = true } } }
    var barHeight: CGFloat = 0 { didSet { if barHeight != oldValue { needsDisplay = true } } }
    var islands: [CGRect] = [] { didSet { if islands != oldValue { needsDisplay = true } } }
    var maxOpacity = 1.0 { didSet { if maxOpacity != oldValue { needsDisplay = true } } }

    override func draw(_ dirtyRect: NSRect) {
        guard let theme, let ctx = NSGraphicsContext.current?.cgContext else { return }
        let bar = CGRect(x: 0, y: bounds.height - barHeight,
                         width: bounds.width, height: barHeight)
        BarRenderer.draw(theme, in: ctx, bar: bar, islands: islands,
                         maxOpacity: maxOpacity)
    }
}

/// Everything that decides how one display looks.
private struct OverlayModel: Equatable {
    var theme: Theme
    var ink: InkFilter?
    var behind: Bool
    var lightText: Bool
    /// The menu bar in screen coordinates.
    var bar: NSRect
    /// The areas beside the notch in screen coordinates.
    var islands: [NSRect]
}

/// Keeps one overlay per display up to date.
///
/// There is no timer. refresh() runs when something changes and only touches displays whose model
/// is different from what is already on screen.
@MainActor
final class OverlayController {
    private struct Display {
        var panel: OverlayPanel
        var ink: InkWindows?
        var model: OverlayModel
    }

    private var displays: [CGDirectDisplayID: Display] = [:]

    func refresh(_ store: ThemeStore) {
        var models: [CGDirectDisplayID: OverlayModel] = [:]
        if store.s.enabled {
            for screen in NSScreen.screens {
                let key = NSDeviceDescriptionKey("NSScreenNumber")
                guard let number = screen.deviceDescription[key] as? NSNumber else { continue }
                models[CGDirectDisplayID(number.uint32Value)] = model(for: screen, store)
            }
        }

        for (id, display) in displays where models[id] == nil {
            display.ink?.hide()
            display.panel.orderOut(nil)
            displays[id] = nil
        }
        for (id, model) in models where displays[id]?.model != model {
            displays[id] = apply(model, to: displays[id])
        }
    }

    private func model(for screen: NSScreen, _ store: ThemeStore) -> OverlayModel? {
        // 0 when the menu bar hides automatically.
        let height = screen.frame.maxY - screen.visibleFrame.maxY
        guard height > 4 else { return nil }
        let theme = store.rendered
        return OverlayModel(
            theme: theme,
            ink: store.inkFilter,
            behind: store.drawsBehind,
            lightText: store.showsLightText(theme),
            bar: NSRect(x: screen.frame.minX, y: screen.frame.maxY - height,
                        width: screen.frame.width, height: height),
            islands: [screen.auxiliaryTopLeftArea, screen.auxiliaryTopRightArea].compactMap { $0 })
    }

    private func apply(_ model: OverlayModel, to existing: Display?) -> Display {
        var display = existing
            ?? Display(panel: OverlayPanel(barView: BarView()), ink: nil, model: model)
        display.model = model
        let panel = display.panel
        let theme = model.theme
        let bar = model.bar

        // Leaves one level free in between for the text filter.
        let base = Int(CGWindowLevelForKey(.mainMenuWindow))
        panel.level = NSWindow.Level(rawValue: model.behind ? base - 2 : base + 2)

        // Only as large as needed. The window server composites every pixel of it.
        let overhang = CGFloat(theme.overhang.rounded(.up))
        let frame = NSRect(x: bar.minX, y: bar.minY - overhang,
                           width: bar.width, height: bar.height + overhang)
        if panel.frame != frame { panel.setFrame(frame, display: false) }

        panel.barView.barHeight = bar.height
        panel.barView.islands = model.islands.map {
            CGRect(x: $0.minX - bar.minX, y: overhang, width: $0.width, height: bar.height)
        }
        // On top of the bar, the text has to show through.
        panel.barView.maxOpacity = model.behind ? 1 : 0.55
        panel.barView.theme = theme
        panel.barView.isHidden = theme.drawsNothing

        // On top of the bar, glass would blur the menu text.
        let liquid = theme.liquid && OverlayPanel.supportsLiquid
        let frosted = !liquid && (theme.glass || theme.liquid)
        panel.updateLiquid(model.behind && liquid ? theme : nil)
        panel.updateGlass(model.behind && frosted ? theme : nil, lightText: model.lightText)
        if !panel.isVisible { panel.orderFrontRegardless() }

        if let filter = model.ink {
            let ink = display.ink ?? InkWindows()
            ink?.show(filter, bar: bar)
            display.ink = ink
        } else {
            display.ink?.hide()
            display.ink = nil
        }
        return display
    }
}
