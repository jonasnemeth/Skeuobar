// Copyright (C) 2026 Jonas Nemeth
// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

struct BarPreview: NSViewRepresentable {
    var theme: Theme
    var barHeight: CGFloat

    func makeNSView(context: Context) -> BarView { BarView() }

    func updateNSView(_ view: BarView, context: Context) {
        view.barHeight = barHeight
        view.theme = theme
    }
}

enum SidebarItem: Hashable {
    case general
    case theme(String)
}

/// Window state. This avoids @State on purpose: it is a macro in the macOS 27 SDK, and the
/// Command Line Tools do not ship its plugin.
@MainActor
final class EditorState: ObservableObject {
    @Published var selection: SidebarItem?
    @Published var themeToDelete: Theme?

    init(selection: SidebarItem) {
        self.selection = selection
    }
}

@MainActor
struct EditorView: View {
    @ObservedObject var store: ThemeStore
    @ObservedObject var ui: EditorState

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 280)
        } detail: {
            detail
                .toolbar { toolbarItems }
        }
        .frame(minWidth: 640, minHeight: 440)
        .onChange(of: ui.selection) { _, item in
            guard case .theme(let id) = item, id != store.active.id,
                  let theme = store.allThemes.first(where: { $0.id == id }) else { return }
            store.active = theme
        }
        .onChange(of: store.active.id) { _, id in
            // The theme can also change when the system switches to Dark Mode.
            if ui.selection != .general { ui.selection = .theme(id) }
        }
        .confirmationDialog(L("Delete “%@”?", ui.themeToDelete?.name ?? ""),
                            isPresented: deleteDialogShown,
                            presenting: ui.themeToDelete) { theme in
            Button(L("Delete"), role: .destructive) { store.delete(theme) }
            Button(L("Cancel"), role: .cancel) {}
        } message: { _ in
            Text(L("You can’t undo this action."))
        }
    }

    private var deleteDialogShown: Binding<Bool> {
        Binding(get: { ui.themeToDelete != nil },
                set: { if !$0 { ui.themeToDelete = nil } })
    }

    // MARK: Sidebar

    private var sidebar: some View {
        List(selection: $ui.selection) {
            Label(L("General"), systemImage: "gearshape")
                .tag(SidebarItem.general)
            ForEach(store.groups) { group in
                Section(group.title) {
                    ForEach(group.themes) { theme in
                        row(theme).tag(SidebarItem.theme(theme.id))
                    }
                }
            }
        }
        .listStyle(.sidebar)
    }

    private func row(_ theme: Theme) -> some View {
        Label {
            Text(theme.name)
        } icon: {
            BarPreview(theme: theme.mini, barHeight: 14)
                .frame(width: 24, height: 14)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .contextMenu { actions(theme) }
    }

    private func duplicate(_ theme: Theme) {
        store.duplicate(theme)
        ui.selection = .theme(store.active.id)
    }

    // MARK: Toolbar

    @ToolbarContentBuilder
    private var toolbarItems: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Menu {
                if ui.selection != .general {
                    actions(store.active)
                    Divider()
                }
                Button(L("Import…"), systemImage: "square.and.arrow.down") {
                    if store.importTheme() { ui.selection = .theme(store.active.id) }
                }
            } label: {
                Label(L("More"), systemImage: "ellipsis")
            }
            .menuIndicator(.hidden)
        }
    }

    /// Shared by the toolbar and the context menu in the sidebar.
    @ViewBuilder
    private func actions(_ theme: Theme) -> some View {
        Button(L("Duplicate"), systemImage: "plus.square.on.square") { duplicate(theme) }
        Button(L("Export…"), systemImage: "square.and.arrow.up") { store.export(theme) }
        if store.isCustom(theme) {
            Button(L("Delete…"), systemImage: "trash", role: .destructive) {
                ui.themeToDelete = theme
            }
        } else if theme.id == store.active.id && store.activeIsModified {
            Button(L("Reset to Original"), systemImage: "arrow.uturn.backward") {
                store.resetActive()
            }
        }
    }

    // MARK: Detail

    @ViewBuilder
    private var detail: some View {
        if ui.selection == .general {
            GeneralPage(store: store, updater: Updater.shared)
        } else {
            ThemePage(store: store)
        }
    }
}

// MARK: - General

@MainActor
struct GeneralPage: View {
    @ObservedObject var store: ThemeStore
    @ObservedObject var updater: Updater

    var body: some View {
        Form {
            Section {
                Toggle(L("Apply theme"), isOn: $store.s.enabled)
                Toggle(L("Open at login"), isOn: $store.opensAtLogin)
                Picker(L("Menu bar icon"), selection: $store.s.symbol) {
                    ForEach(symbols, id: \.self) { name in
                        Image(systemName: name).accessibilityLabel(name).tag(name)
                    }
                }
            }

            Section {
                Toggle(L("Translucent menu bar"), isOn: $store.s.translucent)
                Toggle(isOn: $store.s.autoContrast) {
                    Text(L("Adapt colors to the menu text"))
                    Text(L("Darkens or lightens themes so the menus stay readable."))
                }
            }

            Section {
                Toggle(L("Separate theme for Dark Mode"), isOn: $store.separate)
                if store.separate {
                    themePicker(L("Light Mode"), $store.lightID)
                    themePicker(L("Dark Mode"), $store.darkID)
                }
            }

            Section {
                LabeledContent {
                    if case .available = updater.state {
                        Button(L("Show Update")) { updater.openDownload() }
                    } else {
                        Button(L("Check Now")) { updater.check() }
                            .disabled(updater.state == .checking)
                    }
                } label: {
                    Text(L("Version %@", AppInfo.version))
                    if let status = updateStatus { Text(status) }
                }
                Toggle(L("Check for updates automatically"), isOn: $store.s.checksForUpdates)
            }

            Section {
                LabeledContent(L("Created by"), value: AppInfo.author)
                Link(L("Source code on GitHub"), destination: AppInfo.repository)
            }
        }
        .formStyle(.grouped)
        .navigationTitle(L("General"))
    }

    private var updateStatus: String? {
        switch updater.state {
        case .idle: return nil
        case .checking: return L("Checking…")
        case .upToDate: return L("Up to date")
        case .failed: return L("Couldn’t check for updates.")
        case .available(let version): return L("Version %@ is available.", version)
        }
    }

    /// Keeps an icon from an older version selectable.
    private var symbols: [String] {
        Settings.symbols.contains(store.s.symbol)
            ? Settings.symbols
            : Settings.symbols + [store.s.symbol]
    }

    private func themePicker(_ title: String, _ id: Binding<String>) -> some View {
        Picker(title, selection: id) {
            ForEach(store.groups) { group in
                Section(group.title) {
                    ForEach(group.themes) { Text($0.name).tag($0.id) }
                }
            }
        }
    }
}

// MARK: - Theme

@MainActor
struct ThemePage: View {
    @ObservedObject var store: ThemeStore

    var body: some View {
        Form {
            Section {
                ThemePreview(store: store, wallpaper: Wallpaper.shared)
                    .listRowInsets(EdgeInsets())
            } footer: {
                if store.isAdapted {
                    Text(store.showsLightText(store.active)
                         ? L("Darkened so the light menu text stays readable.")
                         : L("Lightened so the dark menu text stays readable."))
                }
                if store.separate {
                    Text(store.isDark ? L("You’re editing the theme for Dark Mode.")
                                      : L("You’re editing the theme for Light Mode."))
                }
            }

            if store.isCustom(store.active) {
                Section {
                    TextField(L("Name"), text: $store.active.name)
                }
            }

            colorSection
            shapeSection
            Section {
                DisclosureGroup(L("Details")) { details }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(store.active.name)
    }

    private var colorSection: some View {
        Section {
            if store.drawsBehind {
                Picker(L("Material"), selection: $store.active.material) {
                    ForEach(BarMaterial.allCases) { Text($0.label).tag($0) }
                }
            }
            Picker(L("Fill"), selection: $store.active.fill) {
                ForEach(BarFill.allCases) { Text($0.label).tag($0) }
            }
            ColorPicker(store.active.fill == .solid ? L("Color") : L("From"),
                        selection: $store.active.color1.color, supportsOpacity: false)
            if store.active.fill != .solid {
                ColorPicker(L("To"), selection: $store.active.color2.color, supportsOpacity: false)
            }
            slider(L("Opacity"), $store.active.opacity, 0...1, percent(store.active.opacity))
                .disabled(store.s.translucent)
            if store.drawsBehind {
                Picker(L("Text color"), selection: $store.active.ink) {
                    ForEach(TextInk.allCases) { Text($0.label).tag($0) }
                }
                if store.active.ink == .custom {
                    ColorPicker(L("Custom color"), selection: $store.active.inkColor.color,
                                supportsOpacity: false)
                }
            }
        } footer: {
            if store.s.translucent {
                Text(L("“Translucent menu bar” is on and limits opacity to 35%."))
            }
        }
    }

    private var shapeSection: some View {
        Section {
            Picker(L("Shape"), selection: $store.active.shape) {
                ForEach(BarShape.allCases) { Text($0.label).tag($0) }
            }
            if store.active.shape != .full {
                slider(L("Corner radius"), $store.active.cornerRadius, 0...24,
                       points(store.active.cornerRadius))
            }
            if store.active.shape == .floating || store.active.shape == .split {
                slider(L("Spacing"), $store.active.inset, 0...40, points(store.active.inset))
            }
            Toggle(L("Shadow"), isOn: $store.active.shadow)
        }
    }

    @ViewBuilder
    private var details: some View {
        Picker(L("Texture"), selection: $store.active.texture) {
            ForEach(BarTexture.allCases) { Text($0.label).tag($0) }
        }
        slider(L("Gloss"), $store.active.gloss, 0...1, percent(store.active.gloss))
        slider(L("Border"), $store.active.borderWidth, 0...4,
               store.active.borderWidth.formatted(.number.precision(.fractionLength(1))) + " pt")
        if store.active.borderWidth > 0 {
            ColorPicker(L("Border color"), selection: $store.active.borderColor.color,
                        supportsOpacity: false)
        }
    }

    private func percent(_ value: Double) -> String {
        value.formatted(.percent.precision(.fractionLength(0)))
    }
    private func points(_ value: Double) -> String { "\(Int(value.rounded())) pt" }

    private func slider(_ title: String, _ value: Binding<Double>,
                        _ range: ClosedRange<Double>, _ label: String) -> some View {
        LabeledContent(title) {
            HStack {
                Slider(value: value, in: range) { Text(title) }
                    .labelsHidden()
                Text(label)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 52, alignment: .trailing)
            }
            .frame(maxWidth: 260)
        }
    }
}

@MainActor
struct ThemePreview: View {
    @ObservedObject var store: ThemeStore
    @ObservedObject var wallpaper: Wallpaper

    var body: some View {
        ZStack(alignment: .top) {
            WallpaperView(wallpaper: wallpaper, lightText: store.lightText)
            glass
            BarPreview(theme: store.rendered, barHeight: 30)
            HStack(spacing: 16) {
                Text("Finder").bold()
                Text(L("File"))
                Text(L("Edit"))
                Spacer()
                Image(systemName: "wifi")
                Image(systemName: "battery.75percent")
                Text(Date.now, format: .dateTime.hour().minute())
            }
            .font(.system(size: 13))
            .lineLimit(1)
            .foregroundStyle(store.shownInk.color)
            .padding(.horizontal, 24)
            .frame(height: 30)
        }
        .frame(height: 130)
        .clipped()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("Preview: %@", store.active.name))
    }

    @ViewBuilder
    private var glass: some View {
        if store.active.liquid {
            #if compiler(>=6.2)
            if #available(macOS 26, *) {
                let floating = store.active.shape == .floating || store.active.shape == .split
                Color.clear
                    .frame(height: floating ? 24 : 30)
                    .glassEffect(store.active.clearGlass ? .clear : .regular, in: RoundedRectangle(
                        cornerRadius: floating ? min(store.active.cornerRadius, 12) : 0))
                    .padding(.horizontal, floating ? store.active.inset : 0)
                    .padding(.top, floating ? 3 : 0)
            }
            #endif
        }
    }
}
