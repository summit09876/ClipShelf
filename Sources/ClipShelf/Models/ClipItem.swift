import Foundation

enum ClipFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case pinned = "Pinned"
    case links = "Links"
    case snippets = "Multi-line"

    var id: String { rawValue }

    var symbolName: String {
        switch self {
        case .all: return "tray.full"
        case .pinned: return "pin.fill"
        case .links: return "link"
        case .snippets: return "text.alignleft"
        }
    }
}

enum HotkeyPreset: String, CaseIterable, Identifiable, Codable {
    case cmdShiftV = "cmd_shift_v"
    case cmdOptionV = "cmd_option_v"
    case cmdShiftC = "cmd_shift_c"
    case ctrlOptionV = "ctrl_option_v"

    var id: String { rawValue }

    var displayLabel: String {
        switch self {
        case .cmdShiftV: return "⇧⌘V"
        case .cmdOptionV: return "⌥⌘V"
        case .cmdShiftC: return "⇧⌘C"
        case .ctrlOptionV: return "⌃⌥V"
        }
    }

    var descriptionText: String {
        switch self {
        case .cmdShiftV: return "Shift + Command + V"
        case .cmdOptionV: return "Option + Command + V"
        case .cmdShiftC: return "Shift + Command + C"
        case .ctrlOptionV: return "Control + Option + V"
        }
    }
}

struct ClipItem: Identifiable, Codable, Equatable, Hashable {
    let id: UUID
    var text: String
    var copiedAt: Date
    var isPinned: Bool
    var sourceAppName: String?
    var sourceBundleID: String?
    var customLabel: String?

    init(
        id: UUID = UUID(),
        text: String,
        copiedAt: Date = Date(),
        isPinned: Bool = false,
        sourceAppName: String? = nil,
        sourceBundleID: String? = nil,
        customLabel: String? = nil
    ) {
        self.id = id
        self.text = text
        self.copiedAt = copiedAt
        self.isPinned = isPinned
        self.sourceAppName = sourceAppName
        self.sourceBundleID = sourceBundleID
        self.customLabel = customLabel
    }

    var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var isLink: Bool {
        let candidate = trimmedText
        guard !candidate.isEmpty,
              !candidate.contains(where: { $0.isWhitespace || $0.isNewline }),
              let url = URL(string: candidate),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" || scheme == "mailto" || scheme == "ftp",
              url.host != nil || scheme == "mailto"
        else {
            return false
        }
        return true
    }

    var isMultiLine: Bool {
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        return lines.count > 1
    }

    var characterCount: Int {
        text.count
    }

    var wordCount: Int {
        text.split { $0.isWhitespace || $0.isNewline }.count
    }

    var lineCount: Int {
        guard !text.isEmpty else { return 0 }
        return text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).count
    }

    var previewTitle: String {
        if let customLabel, !customLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return customLabel
        }
        let singleLine = text
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\t", with: " ")
            .trimmingCharacters(in: .whitespaces)
        let collapsed = singleLine.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
        return collapsed.isEmpty ? "(Whitespace)" : collapsed
    }

    var secondaryPreview: String? {
        guard let customLabel, !customLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        let singleLine = text
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .trimmingCharacters(in: .whitespaces)
        return singleLine.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
    }
}

struct AppSettings: Codable, Equatable {
    var maxHistoryCount: Int = 200
    var autoPasteOnSelect: Bool = true
    var ignoreConcealedContent: Bool = true
    var showSourceApp: Bool = true
    var hotkeyPreset: HotkeyPreset = .cmdShiftV
    var soundFeedback: Bool = false
    var launchAtLogin: Bool = false

    static let historyLimitOptions: [Int] = [50, 100, 200, 500, 1000]
}
