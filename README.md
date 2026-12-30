# ClipShelf

A lightweight, native macOS menu bar clipboard manager written in **Swift** and **SwiftUI**, designed for **macOS 26 Tahoe** and **macOS 27 Golden Gate** with full **Liquid Glass** materials, morphing animations, rich text & image preservation, pinning, and categories.

## Highlights

- **Animated Quick Copy Dropdown + PasteNow-Style List Motion**
  - Click the top menu bar clipboard icon to drop down a smooth, spring-animated Liquid Glass card list of your **Pinned** and **latest copied clips** (with miniature image thumbnails, category/app badges, hover pin buttons, and `1`–`9` single-key copy).
  - **PasteNow-inspired choreography:** staggered waterfall row entrance, magnetic sliding highlight pill across both the Quick Copy dropdown and full panel, tactile press bounce, and emerald checkmark copy flash.
  - Hold **`⌥`** while clicking a styled clip to copy plain text. Switch between **Quick Copy Menu** and **Full ClipShelf Panel** anytime in **Settings → General**.
- **Dynamic Island / Notch Glow on Copy**
  - Detects MacBook notch geometry automatically (and centers neatly at the top edge on non-notched displays).
  - Every copy expands a sleek obsidian Dynamic Island pill from the notch with a rotating iridescent glow (cyan/blue for text, purple/magenta for styled text, pink/orange for images, emerald checkmark when grabbed from Quick Copy). Click-through (`ignoresMouseEvents`), non-activating, Reduce Motion aware, and testable via **Settings → General → Test Glow**.
- **Images + Rich Text Fidelity (Exact Font, Color & Styling)**
  - **Images:** Automatically captures copied screenshots, browser images, Preview/Figma copies, and copied image files as lossless PNGs under `~/Library/Application Support/ClipShelf/Media/`. Shows thumbnails in the list and full aspect-fit previews with pixel dimensions, file size, **Open in Preview**, and **Save Image As…**. Restores both `.png` and `.tiff` when pasting so images work across apps.
  - **Styled / Rich Text:** Captures `.rtf`, `.rtfd`, and `.html` alongside plain text. Renders the **exact copied font family, size, text color, highlight background, bold/italic, underline, and links** inside an AppKit `NSTextView` preview pane, and restores full formatting on paste — or press **`⌥↩`** to paste plain text anytime.
  - **Smart Deduplication:** SHA-256 content hashing keeps styled variations distinct from plain text and deduplicates identical images cleanly.
- **Pinning & Categories (7 Defaults + Custom)**
  - Pin important clips (`⌘P`, hover button, or right-click) so they stay at the top and never expire when history trims.
  - Ships with **7 default categories:** *Work*, *Personal*, *Code*, *Links*, *Images*, *Addresses*, and *Templates*.
  - Automatically categorizes newly copied **Images**, **Links**, and **Code** snippets (toggleable in Settings).
  - Create, edit, recolor, and pick SF Symbol icons for unlimited custom categories right from the panel's **`+ New`** chip or **Settings → Categories**.
  - Filter instantly by **type** (`All`, `Pinned`, `Formatted`, `Images`, `Links`, `Multi-line`) AND by **category**.
- **Native Liquid Glass Design Language (macOS 26+ & 27+)**
  - Floating HUD panel backed directly by AppKit's **`NSGlassEffectView`** (`cornerRadius = 24`, single glass layer with no double-blur).
  - Adjacent controls grouped in **`GlassEffectContainer`**, morphing filter pill via **`glassEffectID(_:in:)`** + **`glassEffectTransition(.matchedGeometry)`**, **`.buttonStyle(.glass)` / `.buttonStyle(.glassProminent)`**, **`.scrollEdgeEffectStyle(.soft, for: .vertical)`**, and Liquid Glass confirmation toasts.
  - Modern motion with `.contentTransition(.numericText())`, `.contentTransition(.symbolEffect(.replace))`, `.symbolEffect(.bounce)`, `.symbolEffect(.pulse.byLayer)`, and full **Reduce Motion** / **Reduce Transparency** support.
  - Graceful fallback to `NSVisualEffectView`, `matchedGeometryEffect`, and `.ultraThinMaterial` on macOS 13–15.
- **Privacy & Backup**
  - 100% local storage at `~/Library/Application Support/ClipShelf/` (`history.json`, `categories.json`, and `Media/`).
  - Automatically ignores password-manager/concealed pasteboard items, includes one-click **Pause Capture**, and cleans up deleted media files automatically.
  - Export history to JSON or plain text anytime, and enable **Start ClipShelf automatically when macOS starts** in **Settings → General → Startup** (uses native `SMAppService` in `/Applications`, with automatic user `~/Library/LaunchAgents/com.clipshelf.app.plist` fallback for ad-hoc or non-Applications builds).

## Compatibility & Requirements

- **Best experience:** **macOS 26 Tahoe** or **macOS 27 Golden Gate** (Apple Silicon) built with Xcode 26+/27+ / Swift 6.2+
- **Minimum supported:** macOS 13.0+ (standard Material fallback on macOS 13–15)
- **Build tooling:** Xcode Command Line Tools (`xcode-select --install`) — full Xcode is **not** required

## Build & Install

```bash
cd ClipShelf
chmod +x build_app.sh
./build_app.sh --install
```

Look for the clipboard icon in the top-right macOS menu bar (or press **`⇧⌘V`**).

> **Tip — Auto-Paste Permission (Optional):** ClipShelf works out of the box with zero permissions (selecting a clip copies it to your clipboard). To auto-paste with `⌘V` into the previous app on Enter or double-click, open **Settings → General → Grant Access** and enable ClipShelf under *System Settings → Privacy & Security → Accessibility*.

## Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| `⇧⌘V` (default) | Open / hide ClipShelf globally (change in Settings) |
| `↑` / `↓` | Move selection |
| `↩` (Enter) | Paste with original font, color, or image |
| `⌥↩` | Paste as plain text (strip formatting) |
| `⇧↩` | Copy selected clip without pasting |
| `⌘1` – `⌘9` | Quick-grab one of the top 9 visible clips |
| `⌘P` | Pin or unpin selected clip |
| `⌘E` | Edit label, category, or text |
| `⌘F` | Focus the search bar |
| `⌘⌫` | Delete selected clip |
| `⌘,` | Open Settings |
| `Esc` | Clear search, or close panel |

## Alternative: Build via GitHub Actions

A workflow is included at [build-macos.yml](.github/workflows/build-macos.yml) supporting both **`macos-26`** (default, native Liquid Glass) and **`macos-15`** (manual dispatch fallback). Pushing to `main` builds `ClipShelf.app` and uploads `ClipShelf-macOS.zip` as a downloadable artifact.

*(Note: After unzipping a downloaded ad-hoc signed app on macOS, right-click `ClipShelf.app` → **Open** the first time, or run `xattr -dr com.apple.quarantine /Applications/ClipShelf.app`.)*
