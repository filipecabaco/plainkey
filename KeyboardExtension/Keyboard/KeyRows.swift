import UIKit

// Which keys show, by field and page. Keys are named by what they type; the
// special ones are listed in `KeyboardTheme.isFunction`.
extension KeyboardViewController {
    /// Some devices show no system globe key; without ours, users would be
    /// stuck on this keyboard.
    func withGlobe(_ row: [String]) -> [String] {
        guard needsInputModeSwitchKey else { return row }
        // On the number pad it takes the place of the space, to keep the columns.
        if row.contains("0"), let space = row.firstIndex(of: "␣") { return row[..<space] + ["🌐"] + row[(space + 1)...] }
        if row.first == "" { return ["🌐"] + row.dropFirst() }
        return [row[0], "🌐"] + row.dropFirst()
    }

    func currentRows() -> [[String]] {
        var rows = baseRows()
        if isSearching { rows = rows.map { $0.filter { $0 != "☺" } } }
        return rows.dropLast() + [withGlobe(rows[rows.count - 1])]
    }

    private func baseRows() -> [[String]] {
        // Number fields need digits whatever mode was left on.
        if !isSearching && isNumberPad {
            let separator = fieldContext == .decimal ? (Locale.current.decimalSeparator ?? ".") : ""
            return [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], [separator, "0", "⌫"]]
        }
        // Before the extra keys, as code has no digits of its own.
        if let symbolPage {
            let top = symbolPage == 0
                ? [["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"], ["-", "/", ":", ";", "(", ")", "€", "&", "@", "\""]]
                : [["[", "]", "{", "}", "#", "%", "^", "*", "+", "="], ["_", "\\", "|", "~", "<", ">", "$", "£", "¥", "•"]]
            return top + [
                [symbolPage == 0 ? "#+=" : "123", ".", ",", "?", "!", "'", "⌫"],
                ["ABC", "☺", "␣", "↵"],
            ]
        }
        if showsExtraKeys, let extraTab { return extraTab.pages[extraPlace.page] }
        var rows = layout.rows.map { $0.map(String.init) }
        rows[2] = ["⇧"] + rows[2] + ["⌫"]
        switch isSearching ? .text : fieldContext {
        case .email: rows.append(["123", "☺", "␣", "@", ".", "↵"])
        case .url: rows.append(["123", "␣"] + (showsAt ? ["@"] : []) + [".", "/", ".com", "↵"])
        default:
            let at = showsAt && !isSearching ? ["@"] : []
            let space = showsPunctuation && !isSearching ? [",", "␣"] + at + ["."] : ["␣"] + at
            rows.append((usesExtraKeys && !isSearching ? ["{}", "123"] : ["123", "☺"]) + space + ["↵"])
        }
        // Not over search results, or in landscape, where there is no room.
        if showsNumberRow && !isCompactHeight && !isSearching {
            rows.insert(["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"], at: 0)
        }
        return rows
    }
}
