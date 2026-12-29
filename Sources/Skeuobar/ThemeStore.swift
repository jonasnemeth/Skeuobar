// Copyright (C) 2026 Jonas Nemeth
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Combine
import ServiceManagement
import UniformTypeIdentifiers

struct ThemeGroup: Identifiable {
    var title: String
    var themes: [Theme]
    var id: String { title }
}

struct Settings: Codable {
    var enabled = true
    var light = Theme.builtIn[0]
    var dark = Theme.builtIn[0]
    var separate = false
    var customs: [Theme] = []
    var autoContrast = true
    /// Applies to every theme.
    var translucent = false
    var checksForUpdates = false
    /// Name of the SF Symbol in the menu bar.
    var symbol = Settings.symbols[0]

    static let symbols = [
        "paintbrush.fill", "paintpalette.fill", "menubar.rectangle", "drop.fill",
        "sparkles", "circle.lefthalf.filled", "moon.stars.fill", "snowflake",
        "leaf.fill", "bolt.fill", "star.fill", "cat.fill"
    ]
}

// Missing fields fall back to defaults, so updates never discard settings.
extension Settings {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? enabled
        light = try c.decodeIfPresent(Theme.self, forKey: .light) ?? light
        dark = try c.decodeIfPresent(Theme.self, forKey: .dark) ?? dark
        separate = try c.decodeIfPresent(Bool.self, forKey: .separate) ?? separate
        customs = try c.decodeIfPresent([Theme].self, forKey: .customs) ?? customs
        autoContrast = try c.decodeIfPresent(Bool.self, forKey: .autoContrast) ?? autoContrast
        translucent = try c.decodeIfPresent(Bool.self, forKey: .translucent) ?? translucent
        checksForUpdates = try c.decodeIfPresent(Bool.self, forKey: .checksForUpdates)
            ?? checksForUpdates
        symbol = try c.decodeIfPresent(String.self, forKey: .symbol) ?? symbol
    }
}

@MainActor
final class ThemeStore: ObservableObject {
    private static let key = "settings.v1"

    @Published var s: Settings { didSet { scheduleSave(); onChange?() } }
    @Published var isDark = false { didSet { onChange?() } }
    /// Whether macOS currently draws light menu bar text.
    @Published var lightText = true { didSet { onChange?() } }

    var onChange: (() -> Void)?
    private var pendingSave: Task<Void, Never>?
    private var savedData: Data?

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode(Settings.self, from: data) {
            // Built-in themes always use their current name.
            var current = saved
            for theme in Theme.builtIn {
                if current.light.id == theme.id { current.light.name = theme.name }
                if current.dark.id == theme.id { current.dark.name = theme.name }
            }
            s = current
            savedData = data
        } else {
            s = Settings()
        }
    }

    /// Dragging a slider changes the settings many times a second. Write once it has settled.
    private func scheduleSave() {
        pendingSave?.cancel()
        pendingSave = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    /// Writes pending changes, if there are any.
    func saveNow() {
        guard pendingSave != nil else { return }
        pendingSave?.cancel()
        pendingSave = nil
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(s), data != savedData else { return }
        savedData = data
        UserDefaults.standard.set(data, forKey: Self.key)
    }

    // MARK: Active theme

    /// The visible theme. Changes to custom themes are saved right away.
    var active: Theme {
        get { s.separate && isDark ? s.dark : s.light }
        set {
            var next = s
            if let i = next.customs.firstIndex(where: { $0.id == newValue.id }) {
                next.customs[i] = newValue
                if next.light.id == newValue.id { next.light = newValue }
                if next.dark.id == newValue.id { next.dark = newValue }
            }
            if next.separate && isDark { next.dark = newValue } else { next.light = newValue }
            s = next
        }
    }

    var separate: Bool {
        get { s.separate }
        set {
            var next = s
            if newValue { next.dark = next.light } else { next.light = active }
            next.separate = newValue
            s = next
        }
    }

    var lightID: String {
        get { s.light.id }
        set { if let theme = allThemes.first(where: { $0.id == newValue }) { s.light = theme } }
    }

    var darkID: String {
        get { s.dark.id }
        set { if let theme = allThemes.first(where: { $0.id == newValue }) { s.dark = theme } }
    }

    var opensAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            do {
                if newValue {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                NSAlert(error: error).runModal()
            }
            // macOS sometimes wants the user to approve login items.
            if newValue && SMAppService.mainApp.status == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
            }
        }
    }

    /// The theme as it is actually drawn.
    var rendered: Theme { displayed(active) }

    private func inkTarget(_ theme: Theme) -> RGB? {
        drawsBehind && FilterPanel.isSupported ? theme.inkTarget : nil
    }

    /// Whether the text ends up light after recoloring.
    func showsLightText(_ theme: Theme) -> Bool {
        inkTarget(theme).map { $0.luminance > 0.3 } ?? lightText
    }

    /// The text color as it ends up on screen.
    var shownInk: RGB {
        inkTarget(active) ?? (lightText ? RGB(0xFFFFFF) : RGB(0x000000))
    }

    /// nil if the text already has the right color.
    var inkFilter: InkFilter? {
        let theme = rendered
        guard let target = inkTarget(theme) else { return nil }
        let filter = InkFilter(target: target, nativeLight: lightText,
                               background: theme.opacity >= 0.6 ? theme.color1 : nil)
        return filter.isIdentity ? nil : filter
    }

    /// Whether the drawn colors differ from those of the theme.
    var isAdapted: Bool {
        let theme = active
        return rendered.color1 != theme.color1 && theme.opacity > 0.1
    }

    func displayed(_ theme: Theme) -> Theme {
        var t = s.autoContrast ? theme.readable(lightText: showsLightText(theme)) : theme
        if s.translucent { t.opacity = min(t.opacity, 0.35) }
        return t
    }

    /// The menu bar is transparent since macOS 26, so the theme can go behind it. That does not
    /// work on older systems or with "Show menu bar background" turned on.
    var drawsBehind: Bool {
        // macOS 26 reports 16 or 26, depending on the SDK.
        guard ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 16 else { return false }
        return !UserDefaults.standard.bool(forKey: "SLSMenuBarUseBlurredAppearance")
    }

    // MARK: Custom themes

    var allThemes: [Theme] { Theme.builtIn + s.customs }

    var groups: [ThemeGroup] {
        var result = [ThemeGroup(title: "Glass", themes: Theme.liquidGlass),
                      ThemeGroup(title: "Modern", themes: Theme.modern),
                      ThemeGroup(title: "Retro Desktop", themes: Theme.retroDesktop),
                      ThemeGroup(title: "Retro Glass", themes: Theme.retroGlass)]
        if !s.customs.isEmpty {
            result.append(ThemeGroup(title: L("Custom"), themes: s.customs))
        }
        return result
    }

    func isCustom(_ theme: Theme) -> Bool { s.customs.contains { $0.id == theme.id } }

    private var original: Theme? { Theme.builtIn.first { $0.id == active.id } }

    /// Whether a built-in theme was changed.
    var activeIsModified: Bool {
        guard let original else { return false }
        return original != active
    }

    func resetActive() {
        if let original { active = original }
    }

    func duplicate(_ theme: Theme) {
        var copy = theme
        copy.id = UUID().uuidString
        copy.name = L("%@ Copy", theme.name)
        add(copy)
    }

    func add(_ theme: Theme) {
        s.customs.append(theme)
        active = theme
    }

    func delete(_ theme: Theme) {
        var next = s
        next.customs.removeAll { $0.id == theme.id }
        if next.light.id == theme.id { next.light = Theme.builtIn[0] }
        if next.dark.id == theme.id { next.dark = Theme.builtIn[0] }
        s = next
    }

    func export(_ theme: Theme) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = theme.name + ".json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            try encoder.encode(theme).write(to: url)
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    /// Returns whether a theme was loaded.
    func importTheme() -> Bool {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return false }
        do {
            var theme = try JSONDecoder().decode(Theme.self, from: Data(contentsOf: url)).clamped
            theme.id = UUID().uuidString
            add(theme)
            return true
        } catch {
            let alert = NSAlert()
            alert.messageText = L("The theme couldn’t be loaded.")
            alert.informativeText = L("The file isn’t a Skeuobar theme or is damaged.")
            alert.runModal()
            return false
        }
    }
}
