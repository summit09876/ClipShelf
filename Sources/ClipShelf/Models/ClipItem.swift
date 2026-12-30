import Foundation

enum ClipKind: String, Codable, Equatable, Hashable {
    case text
    case richText
    case image
}

enum ClipFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case pinned = "Pinned"
    case richText = "Formatted"
    case images = "Images"
    case links = "Links"
    case snippets = "Multi-line"

    var id: String { rawValue }

    var symbolName: String {
        switch self {
        case .all: return "tray.full"
        case .pinned: return "pin.fill"
        case .richText: return "textformat"
        case .images: return "photo"
        case .links: return "link"
        case .snippets: return "text.alignleft"
        }
    }
}

enum CategoryColor: String, CaseIterable, Identifiable, Codable, Hashable {
    case blue
    case purple
    case pink
    case orange
    case green
    case teal
    case indigo
    case red
    case gray

    var id: String { rawValue }

    var displayName: String {
        rawValue.capitalized
    }
}

struct ClipCategory: Identifiable, Codable, Equatable, Hashable {
    let id: String
    var name: String
    var symbolName: String
    var color: CategoryColor
    var isBuiltIn: Bool

    init(
        id: String = UUID().uuidString,
        name: String,
        symbolName: String = "folder.fill",
        color: CategoryColor = .blue,
        isBuiltIn: Bool = false
    ) {
        self.id = id
        self.name = name
        self.symbolName = symbolName
        self.color = color
        self.isBuiltIn = isBuiltIn
    }

    static let workID = "work"
    static let personalID = "personal"
    static let codeID = "code"
    static let linksID = "links"
    static let imagesID = "images"
    static let addressesID = "addresses"
    static let templatesID = "templates"

    static let defaultCategories: [ClipCategory] = [
        ClipCategory(id: workID, name: "Work", symbolName: "briefcase.fill", color: .blue, isBuiltIn: true),
        ClipCategory(id: personalID, name: "Personal", symbolName: "person.fill", color: .purple, isBuiltIn: true),
        ClipCategory(id: codeID, name: "Code", symbolName: "chevron.left.forwardslash.chevron.right", color: .teal, isBuiltIn: true),
        ClipCategory(id: linksID, name: "Links", symbolName: "link", color: .indigo, isBuiltIn: true),
        ClipCategory(id: imagesID, name: "Images", symbolName: "photo.fill", color: .pink, isBuiltIn: true),
        ClipCategory(id: addressesID, name: "Addresses", symbolName: "mappin.and.ellipse", color: .orange, isBuiltIn: true),
        ClipCategory(id: templatesID, name: "Templates", symbolName: "doc.text.fill", color: .green, isBuiltIn: true)
    ]

    static let availableSymbols: [String] = [
        "folder.fill",
        "briefcase.fill",
        "person.fill",
        "star.fill",
        "heart.fill",
        "bookmark.fill",
        "tag.fill",
        "chevron.left.forwardslash.chevron.right",
        "terminal.fill",
        "link",
        "globe",
        "photo.fill",
        "doc.text.fill",
        "envelope.fill",
        "mappin.and.ellipse",
        "creditcard.fill",
        "lightbulb.fill",
        "bolt.fill",
        "bubble.left.and.bubble.right.fill",
        "list.bullet.rectangle.fill"
    ]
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

enum MenuBarClickBehavior: String, CaseIterable, Identifiable, Codable {
    case quickMenu = "quick_menu"
    case fullPanel = "full_panel"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .quickMenu: return "Quick Copy Menu"
        case .fullPanel: return "Full ClipShelf Panel"
        }
    }
}

struct ClipItem: Identifiable, Codable, Equatable, Hashable {
    let id: UUID
    var kind: ClipKind
    var text: String
    var copiedAt: Date
    var isPinned: Bool
    var sourceAppName: String?
    var sourceBundleID: String?
    var customLabel: String?
    var categoryID: String?

    // Rich text & image sidecar files inside Application Support/ClipShelf/Media/
    var rtfFilename: String?
    var htmlFilename: String?
    var fontSummary: String?
    var cardBackgroundHex: String?
    var imageFilename: String?
    var imageWidth: Int?
    var imageHeight: Int?
    var byteSize: Int?
    var contentHash: String?

    init(
        id: UUID = UUID(),
        kind: ClipKind = .text,
        text: String,
        copiedAt: Date = Date(),
        isPinned: Bool = false,
        sourceAppName: String? = nil,
        sourceBundleID: String? = nil,
        customLabel: String? = nil,
        categoryID: String? = nil,
        rtfFilename: String? = nil,
        htmlFilename: String? = nil,
        fontSummary: String? = nil,
        cardBackgroundHex: String? = nil,
        imageFilename: String? = nil,
        imageWidth: Int? = nil,
        imageHeight: Int? = nil,
        byteSize: Int? = nil,
        contentHash: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.text = text
        self.copiedAt = copiedAt
        self.isPinned = isPinned
        self.sourceAppName = sourceAppName
        self.sourceBundleID = sourceBundleID
        self.customLabel = customLabel
        self.categoryID = categoryID
        self.rtfFilename = rtfFilename
        self.htmlFilename = htmlFilename
        self.fontSummary = fontSummary
        self.cardBackgroundHex = cardBackgroundHex
        self.imageFilename = imageFilename
        self.imageWidth = imageWidth
        self.imageHeight = imageHeight
        self.byteSize = byteSize
        self.contentHash = contentHash
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.kind = try container.decodeIfPresent(ClipKind.self, forKey: .kind) ?? .text
        self.text = try container.decodeIfPresent(String.self, forKey: .text) ?? ""
        self.copiedAt = try container.decode(Date.self, forKey: .copiedAt)
        self.isPinned = try container.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        self.sourceAppName = try container.decodeIfPresent(String.self, forKey: .sourceAppName)
        self.sourceBundleID = try container.decodeIfPresent(String.self, forKey: .sourceBundleID)
        self.customLabel = try container.decodeIfPresent(String.self, forKey: .customLabel)
        self.categoryID = try container.decodeIfPresent(String.self, forKey: .categoryID)
        self.rtfFilename = try container.decodeIfPresent(String.self, forKey: .rtfFilename)
        self.htmlFilename = try container.decodeIfPresent(String.self, forKey: .htmlFilename)
        self.fontSummary = try container.decodeIfPresent(String.self, forKey: .fontSummary)
        self.cardBackgroundHex = try container.decodeIfPresent(String.self, forKey: .cardBackgroundHex)
        self.imageFilename = try container.decodeIfPresent(String.self, forKey: .imageFilename)
        self.imageWidth = try container.decodeIfPresent(Int.self, forKey: .imageWidth)
        self.imageHeight = try container.decodeIfPresent(Int.self, forKey: .imageHeight)
        self.byteSize = try container.decodeIfPresent(Int.self, forKey: .byteSize)
        self.contentHash = try container.decodeIfPresent(String.self, forKey: .contentHash)
    }

    var isImage: Bool {
        kind == .image && imageFilename != nil
    }

    var isRichText: Bool {
        kind == .richText || rtfFilename != nil || htmlFilename != nil
    }

    var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var isLink: Bool {
        guard !isImage else { return false }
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
        guard !isImage else { return false }
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        return lines.count > 1
    }

    var looksLikeCode: Bool {
        guard !isImage else { return false }
        let t = trimmedText
        guard t.count >= 12 else { return false }
        let signals = [
            "func ", "struct ", "class ", "import ", "const ", "let ", "var ",
            "function ", "return ", "def ", "SELECT ", "FROM ", "WHERE ",
            "=>", "->", "(){", "```", "</", "public ", "private ", "async "
        ]
        let hits = signals.filter { t.contains($0) }.count
        return hits >= 2 || (isMultiLine && (t.contains("{") && t.contains("}")))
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

    var formattedImageDimensions: String? {
        guard let w = imageWidth, let h = imageHeight, w > 0, h > 0 else { return nil }
        return "\(w) × \(h)"
    }

    var formattedByteSize: String? {
        guard let byteSize, byteSize > 0 else { return nil }
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: Int64(byteSize))
    }

    var previewTitle: String {
        if let customLabel, !customLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return customLabel
        }
        if isImage {
            if let dims = formattedImageDimensions {
                return "Image (\(dims))"
            }
            return "Copied Image"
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
        if isImage {
            return formattedImageDimensions ?? "Image"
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
    var preserveRichFormatting: Bool = true
    var autoCategorize: Bool = true
    var maxImageMegabytes: Int = 20
    var menuBarClickBehavior: MenuBarClickBehavior = .quickMenu
    var quickMenuItemLimit: Int = 12
    var showNotchGlow: Bool = true

    static let historyLimitOptions: [Int] = [50, 100, 200, 500, 1000]
    static let imageLimitOptions: [Int] = [5, 10, 20, 50]
    static let quickMenuLimitOptions: [Int] = [5, 8, 12, 15, 20]

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.maxHistoryCount = try c.decodeIfPresent(Int.self, forKey: .maxHistoryCount) ?? 200
        self.autoPasteOnSelect = try c.decodeIfPresent(Bool.self, forKey: .autoPasteOnSelect) ?? true
        self.ignoreConcealedContent = try c.decodeIfPresent(Bool.self, forKey: .ignoreConcealedContent) ?? true
        self.showSourceApp = try c.decodeIfPresent(Bool.self, forKey: .showSourceApp) ?? true
        self.hotkeyPreset = try c.decodeIfPresent(HotkeyPreset.self, forKey: .hotkeyPreset) ?? .cmdShiftV
        self.soundFeedback = try c.decodeIfPresent(Bool.self, forKey: .soundFeedback) ?? false
        self.launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? false
        self.preserveRichFormatting = try c.decodeIfPresent(Bool.self, forKey: .preserveRichFormatting) ?? true
        self.autoCategorize = try c.decodeIfPresent(Bool.self, forKey: .autoCategorize) ?? true
        self.maxImageMegabytes = try c.decodeIfPresent(Int.self, forKey: .maxImageMegabytes) ?? 20
        self.menuBarClickBehavior = try c.decodeIfPresent(MenuBarClickBehavior.self, forKey: .menuBarClickBehavior) ?? .quickMenu
        self.quickMenuItemLimit = try c.decodeIfPresent(Int.self, forKey: .quickMenuItemLimit) ?? 12
        self.showNotchGlow = try c.decodeIfPresent(Bool.self, forKey: .showNotchGlow) ?? true
    }
}
