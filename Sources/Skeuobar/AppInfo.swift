// Copyright (C) 2026 Jonas Nemeth
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

enum AppInfo {
    static let author = "Jonas Nemeth"
    static let repository = URL(string: "https://github.com/jonasnemeth/Skeuobar")!
    static let latestRelease = URL(
        string: "https://api.github.com/repos/jonasnemeth/Skeuobar/releases/latest")!

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–"
    }
}
