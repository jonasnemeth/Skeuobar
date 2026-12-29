// Copyright (C) 2026 Jonas Nemeth
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Looks up a string in Localization/*.lproj. The key is the English text.
func L(_ key: String) -> String {
    Bundle.main.localizedString(forKey: key, value: nil, table: nil)
}

/// Same, but replaces %@ with a name.
func L(_ key: String, _ name: String) -> String {
    L(key).replacingOccurrences(of: "%@", with: name)
}
