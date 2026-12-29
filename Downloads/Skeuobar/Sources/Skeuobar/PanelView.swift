// Copyright (C) 2026 Jonas Nemeth
// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Tracks the row under the pointer. See EditorState for why this is not @State.
@MainActor
final class PanelState: ObservableObject {
    @Published var hovered: String?
}

/// Modeled on the Wi-Fi and Bluetooth menus. Themes are chosen in the settings window.
@MainActor
struct PanelView: View {
    @ObservedObject var store: ThemeStore
    @ObservedObject var state: PanelState
    @ObservedObject var updater: Updater
    var openSettings: () -> Void
    var quit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            separator
            option(L("Translucent menu bar"), symbol: "circle.lefthalf.filled",
                   isOn: $store.s.translucent)
            separator
            if case .available(let version) = updater.state {
                command(L("Update to %@…", version)) { updater.openDownload() }
            }
            command(L("Skeuobar Settings…"), action: openSettings)
            command(L("Quit"), action: quit)
        }
        .padding(8)
        .frame(width: GlassPanel.contentWidth)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text("Skeuobar").font(.system(size: 13, weight: .semibold))
                Text(store.s.enabled ? store.active.name : L("Off"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Toggle(L("Apply theme"), isOn: $store.s.enabled)
                .toggleStyle(.switch)
                .labelsHidden()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    private var separator: some View {
        Divider()
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
    }

    private func option(_ title: String, symbol: String, isOn: Binding<Bool>) -> some View {
        let on = isOn.wrappedValue
        return Button {
            isOn.wrappedValue.toggle()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(on ? Color.white : Color.primary)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(on ? Color.accentColor : Color.primary.opacity(0.12)))
                Text(title).font(.system(size: 13))
                Spacer(minLength: 0)
            }
            .padding(.vertical, 5)
            .modifier(MenuRow(id: title, state: state))
        }
        .buttonStyle(.plain)
        .disabled(!store.s.enabled)
        .accessibilityValue(on ? L("On") : L("Off"))
    }

    private func command(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).font(.system(size: 13))
                Spacer(minLength: 0)
            }
            .padding(.vertical, 6)
            .modifier(MenuRow(id: title, state: state))
        }
        .buttonStyle(.plain)
    }
}

@MainActor
struct MenuRow: ViewModifier {
    var id: String
    @ObservedObject var state: PanelState

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 10)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(state.hovered == id ? 0.10 : 0)))
            .contentShape(Rectangle())
            .onHover { inside in
                if inside {
                    state.hovered = id
                } else if state.hovered == id {
                    state.hovered = nil
                }
            }
    }
}
