// Copyright (C) 2026 Jonas Nemeth
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI

@main
@MainActor
enum SkeuobarApp {
    static let delegate = AppDelegate()

    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let store = ThemeStore()
    private let overlays = OverlayController()
    private var statusItem: NSStatusItem?
    private var editor: NSWindow?
    private var panel: GlassPanel?
    private var shownSymbol = ""
    private var observations: [NSKeyValueObservation] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.target = self
        item.button?.action = #selector(togglePanel)
        statusItem = item
        updateSymbol()

        NSApp.mainMenu = makeMainMenu()
        updateAppearance()
        store.onChange = { [weak self] in
            guard let self else { return }
            self.overlays.refresh(self.store)
            self.updateSymbol()
        }
        overlays.refresh(store)

        observations.append(NSApp.observe(\.effectiveAppearance) { [weak self] _, _ in
            DispatchQueue.main.async { self?.updateAppearance() }
        })
        if let button = item.button {
            observations.append(button.observe(\.effectiveAppearance) { [weak self] _, _ in
                DispatchQueue.main.async { self?.updateAppearance() }
            })
        }

        if store.s.checksForUpdates { Updater.shared.checkIfDue() }

        NotificationCenter.default.addObserver(
            self, selector: #selector(environmentChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification,
                     NSWorkspace.didWakeNotification] {
            workspace.addObserver(self, selector: #selector(environmentChanged),
                                  name: name, object: nil)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        store.saveNow()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openEditor()
        return false
    }

    @objc private func environmentChanged() {
        if store.s.checksForUpdates { Updater.shared.checkIfDue() }
        updateAppearance()
        overlays.refresh(store)
    }

    /// Unknown names fall back to the default icon.
    private func updateSymbol() {
        let name = store.s.symbol
        guard name != shownSymbol, let button = statusItem?.button else { return }
        shownSymbol = name
        button.image = NSImage(systemSymbolName: name, accessibilityDescription: "Skeuobar")
            ?? NSImage(systemSymbolName: Settings.symbols[0], accessibilityDescription: "Skeuobar")
    }

    private func updateAppearance() {
        let dark = Self.isDark(NSApp.effectiveAppearance)
        if store.isDark != dark { store.isDark = dark }
        if let button = statusItem?.button {
            let light = Self.isDark(button.effectiveAppearance)
            if store.lightText != light { store.lightText = light }
        }
    }

    private static func isDark(_ appearance: NSAppearance) -> Bool {
        let match = appearance.bestMatch(from: [.aqua, .darkAqua, .vibrantLight, .vibrantDark])
        return match == .darkAqua || match == .vibrantDark
    }

    // MARK: Panel

    @objc private func togglePanel() {
        guard let button = statusItem?.button else { return }
        let current = panel ?? makePanel()
        panel = current
        current.toggle(below: button)
    }

    private func makePanel() -> GlassPanel {
        let view = PanelView(store: store, state: PanelState(), updater: Updater.shared,
                             openSettings: { [weak self] in
            self?.panel?.dismiss()
            self?.openEditor()
        }, quit: {
            NSApp.terminate(nil)
        })
        return GlassPanel(content: NSHostingView(rootView: view))
    }

    // MARK: Main menu

    /// Only visible while the settings window is open. Provides ⌘C, ⌘V, ⌘W and ⌘Z.
    private func makeMainMenu() -> NSMenu {
        let main = NSMenu()
        func submenu(_ title: String, _ items: [NSMenuItem]) {
            let menu = NSMenu(title: title)
            for entry in items { menu.addItem(entry) }
            let holder = NSMenuItem()
            holder.submenu = menu
            main.addItem(holder)
        }
        func item(_ title: String, _ action: Selector, _ key: String) -> NSMenuItem {
            NSMenuItem(title: title, action: action, keyEquivalent: key)
        }
        submenu("Skeuobar", [
            item(L("About Skeuobar"), #selector(NSApplication.orderFrontStandardAboutPanel(_:)), ""),
            .separator(),
            item(L("Quit Skeuobar"), #selector(NSApplication.terminate(_:)), "q")
        ])
        submenu(L("Edit"), [
            item(L("Undo"), Selector(("undo:")), "z"),
            item(L("Redo"), Selector(("redo:")), "Z"),
            .separator(),
            item(L("Cut"), #selector(NSText.cut(_:)), "x"),
            item(L("Copy"), #selector(NSText.copy(_:)), "c"),
            item(L("Paste"), #selector(NSText.paste(_:)), "v"),
            item(L("Select All"), #selector(NSText.selectAll(_:)), "a")
        ])
        submenu(L("Window"), [
            item(L("Close"), #selector(NSWindow.performClose(_:)), "w"),
            item(L("Minimize"), #selector(NSWindow.performMiniaturize(_:)), "m")
        ])
        return main
    }

    @objc private func openEditor() {
        Wallpaper.shared.reload()
        if editor == nil {
            let state = EditorState(selection: .theme(store.active.id))
            let host = NSHostingController(rootView: EditorView(store: store, ui: state))
            host.sceneBridgingOptions = [.toolbars, .title]
            // Set the full style mask up front. Changing it later makes AppKit rebuild the title
            // bar with the old size and position of the window buttons.
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 560),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable,
                                              .fullSizeContentView],
                                  backing: .buffered, defer: false)
            window.toolbarStyle = .unified
            window.contentViewController = host
            window.title = "Skeuobar"
            window.delegate = self
            window.isReleasedWhenClosed = false
            window.setContentSize(NSSize(width: 720, height: 560))
            window.center()
            window.setFrameAutosaveName("Settings")
            editor = window
        }
        // A menu bar app does not reliably become active, which leaves the window buttons gray.
        // So act as a regular app while the window is open.
        NSApp.setActivationPolicy(.regular)
        DispatchQueue.main.async { [weak self] in
            guard let window = self?.editor else { return }
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            // The tall title bar needs a toolbar.
            if window.toolbar == nil { window.toolbar = NSToolbar(identifier: "Skeuobar") }
        }
    }

    func windowWillClose(_ notification: Notification) {
        store.saveNow()
        if NSColorPanel.sharedColorPanelExists { NSColorPanel.shared.close() }
        NSApp.setActivationPolicy(.accessory)
        // Free the window and the preview image. They are rebuilt when needed.
        DispatchQueue.main.async { [weak self] in
            self?.editor = nil
            Wallpaper.shared.unload()
        }
    }
}
