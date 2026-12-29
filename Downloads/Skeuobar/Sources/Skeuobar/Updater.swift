// Copyright (C) 2026 Jonas Nemeth
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Combine

/// Asks GitHub for the latest release. This is the only time Skeuobar goes online.
///
/// It does not install anything. Replacing an app safely needs a Developer ID signature, so for
/// now an update opens the release page.
@MainActor
final class Updater: ObservableObject {
    enum State: Equatable {
        case idle, checking, upToDate, failed
        case available(String)
    }

    static let shared = Updater()

    @Published private(set) var state = State.idle

    private static let lastCheckKey = "update.lastCheck"
    private static let interval: TimeInterval = 24 * 60 * 60

    private struct Release: Decodable {
        var tag_name: String
    }

    /// Called at launch and when the Mac wakes up, so there is no timer.
    func checkIfDue() {
        let last = UserDefaults.standard.object(forKey: Self.lastCheckKey) as? Date
        if let last, abs(last.timeIntervalSinceNow) < Self.interval { return }
        check()
    }

    func check() {
        guard state != .checking else { return }
        state = .checking
        UserDefaults.standard.set(Date(), forKey: Self.lastCheckKey)
        Task { state = await Self.fetch() }
    }

    func openDownload() {
        NSWorkspace.shared.open(AppInfo.repository.appendingPathComponent("releases/latest"))
    }

    private static func fetch() async -> State {
        // Ephemeral: no cookies and no cache on disk.
        let configuration = URLSessionConfiguration.ephemeral
        // After waking up, the network can take a moment.
        configuration.waitsForConnectivity = true
        configuration.timeoutIntervalForResource = 60
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }

        do {
            let (data, response) = try await session.data(from: AppInfo.latestRelease)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            // GitHub answers 404 while there is no release yet.
            if status == 404 { return .upToDate }
            guard status == 200 else { return .failed }
            let tag = try JSONDecoder().decode(Release.self, from: data).tag_name
            let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
            let isNewer = version.compare(AppInfo.version, options: .numeric) == .orderedDescending
            return isNewer ? .available(version) : .upToDate
        } catch {
            return .failed
        }
    }
}
