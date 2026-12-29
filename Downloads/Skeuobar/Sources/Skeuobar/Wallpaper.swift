// Copyright (C) 2026 Jonas Nemeth
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import ImageIO
import SwiftUI

/// Small version of the wallpaper for previews.
@MainActor
final class Wallpaper: ObservableObject {
    static let shared = Wallpaper()

    @Published private(set) var image: CGImage?
    private var loadedURL: URL?

    func reload() {
        guard let screen = NSScreen.main,
              let url = NSWorkspace.shared.desktopImageURL(for: screen),
              url != loadedURL else { return }
        loadedURL = url
        image = nil
        guard !Self.needsPermission(url) else { return }

        DispatchQueue.global(qos: .userInitiated).async {
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1200
            ]
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
            else { return }
            DispatchQueue.main.async {
                guard self.loadedURL == url else { return }
                self.image = thumb
            }
        }
    }

    func unload() {
        image = nil
        loadedURL = nil
    }

    /// macOS would ask for permission to read these folders. Show a gradient instead.
    private static func needsPermission(_ url: URL) -> Bool {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return ["Desktop", "Documents", "Downloads"].contains {
            url.path.hasPrefix(home + "/" + $0 + "/")
        }
    }
}

@MainActor
struct WallpaperView: View {
    @ObservedObject var wallpaper: Wallpaper
    var lightText: Bool

    var body: some View {
        // Color.clear sets the size, the image fills it from the top.
        Color.clear
            .overlay(alignment: .top) {
                if let image = wallpaper.image {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    LinearGradient(colors: fallback, startPoint: .topLeading, endPoint: .bottomTrailing)
                }
            }
            .clipped()
    }

    private var fallback: [Color] {
        lightText
            ? [Color(red: 0.11, green: 0.35, blue: 0.62), Color(red: 0.25, green: 0.63, blue: 0.77)]
            : [Color(red: 0.81, green: 0.90, blue: 0.96), Color(red: 0.95, green: 0.89, blue: 0.81)]
    }
}
