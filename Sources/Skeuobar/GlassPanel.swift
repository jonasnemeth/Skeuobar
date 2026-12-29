// Copyright (C) 2026 Jonas Nemeth
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI

/// The panel below the menu bar icon.
///
/// The glass has no tint and nothing behind it. Otherwise it would not follow the slider in
/// System Settings > Appearance > Liquid Glass.
final class GlassPanel: LiveGlassPanel {
    static let contentWidth: CGFloat = 290
    private static let radius: CGFloat = 20
    /// Room for the shadow that the glass draws itself.
    private let margin: CGFloat
    private let surface: NSView
    private let content: NSView
    private var clickMonitor: Any?
    private(set) var closedAt = Date.distantPast

    init(content: NSView) {
        self.content = content
        var glass: NSView?
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            let view = NSGlassEffectView()
            view.cornerRadius = GlassPanel.radius
            view.contentView = content
            glass = view
        }
        #endif

        if let glass {
            surface = glass
            margin = 24
        } else {
            let view = NSVisualEffectView()
            view.material = .menu
            view.state = .active
            view.blendingMode = .behindWindow
            view.wantsLayer = true
            view.layer?.cornerRadius = 10
            view.layer?.masksToBounds = true
            content.autoresizingMask = [.width, .height]
            view.addSubview(content)
            surface = view
            margin = 0
        }
        let usesGlass = glass != nil

        super.init(contentRect: NSRect(x: 0, y: 0, width: 100, height: 100),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = !usesGlass
        level = .popUpMenu
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .utilityWindow
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]

        let container = NSView()
        container.addSubview(surface)
        contentView = container
    }

    override var canBecomeKey: Bool { true }

    func toggle(below button: NSStatusBarButton) {
        if isVisible {
            dismiss()
        } else if Date().timeIntervalSince(closedAt) > 0.3 {
            // The same click may have just closed the panel.
            show(below: button)
        }
    }

    private func show(below button: NSStatusBarButton) {
        guard let window = button.window else { return }
        let anchor = window.convertToScreen(button.convert(button.bounds, to: nil))
        let size = NSSize(width: Self.contentWidth, height: content.fittingSize.height)

        var x = anchor.midX - size.width / 2
        if let area = (window.screen ?? NSScreen.main)?.visibleFrame {
            x = min(max(x, area.minX + 8), area.maxX - size.width - 8)
        }
        let visible = NSRect(x: x, y: anchor.minY - 6 - size.height,
                             width: size.width, height: size.height)
        setFrame(visible.insetBy(dx: -margin, dy: -margin), display: false)
        surface.frame = NSRect(x: margin, y: margin, width: size.width, height: size.height)
        if margin == 0 { content.frame = surface.bounds }

        makeKeyAndOrderFront(nil)
        clickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            DispatchQueue.main.async { self?.dismiss() }
        }
    }

    func dismiss() {
        guard isVisible else { return }
        closedAt = Date()
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
        orderOut(nil)
    }

    override func resignKey() {
        super.resignKey()
        dismiss()
    }

    /// Escape
    override func cancelOperation(_ sender: Any?) {
        dismiss()
    }
}
