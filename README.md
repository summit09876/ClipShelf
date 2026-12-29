# ClipShelf

A lightweight, native macOS menu bar clipboard manager written in **Swift** and **SwiftUI**, designed for **macOS 26 Tahoe** and **macOS 27 Golden Gate** with full **Liquid Glass** materials, morphing animations, and graceful fallbacks back to macOS 13.

## Highlights

- **Native Liquid Glass Design Language (macOS 26+ & 27+)**
  - Floating HUD panel backed directly by AppKit's **`NSGlassEffectView`** (`cornerRadius = 24`, single glass layer with no muddy double-blur).
  - Adjacent controls grouped inside **`GlassEffectContainer`** so their surfaces sample, blend, and react cohesively.
  - Morphing active filter pill powered by **`glassEffectID(_:in:)`** + **`glassEffectTransition(.matchedGeometry)`**.
  - Native **`.buttonStyle(.glass)`** & **`.buttonStyle(.glassProminent)`** action buttons and floating Liquid Glass confirmation toast.
  - Soft content blurring under scroll edges via **`.scrollEdgeEffectStyle(.soft, for: .vertical)`**.
- **Modern macOS Motion & Accessibility**
  - Smooth lift-in/out panel transitions that settle at full opacity so refraction stays sharp.
  - Live **`.contentTransition(.numericText())`** counters for saved clips, pinned count, and character/word/line badges.
  - **`.contentTransition(.symbolEffect(.replace))`**, **`.symbolEffect(.bounce)`**, and subtle **`.symbolEffect(.pulse.byLayer)`** indicators for listening/paused state, pin toggling, and copy confirmation.
  - Full **Reduce Motion** (`@Environment(\.accessibilityReduceMotion)` & `accessibilityDisplayShouldReduceMotion`) and system **Reduce Transparency** support.
  - Graceful fallback to `NSVisualEffectView`, `matchedGeometryEffect`, and `.ultraThinMaterial` on macOS 13–15.
- **Fast, Private Clipboard Management**
  - Silently captures copied text every 0.35s, tracks the source app, and promotes duplicates instead of repeating them.
  - Instant search across text, labels, and source apps, with **All**, **Pinned**, **Links**, and **Multi-line** filters.
  - Pinned items never expire when trimming history; edit text or add custom labels (`⌘E`).
  - 100% local storage (`~/Library/Application Support/ClipShelf/history.json`), automatic skipping of password-manager/concealed pasteboard items, **Pause Capture**, and **JSON / TXT export**.
  - Native **Launch at Login** (`SMAppService`).

## Compatibility & Requirements

- **Best experience:** **macOS 26 Tahoe** or **macOS 27 Golden Gate** (Apple Silicon) built with Xcode 26+/27+ / Swift 6.2+
- **Minimum supported:** macOS 13.0+ (uses standard Material fallbacks on macOS 13–15)
- **Build tooling:** Xcode Command Line Tools (`xcode-select --install`) — full Xcode is **not** required

## Build & Install

```bash
cd ClipShelf
chmod +x build_app.sh
./build_app.sh --install
```

This builds a Release binary with Swift Package Manager, generates the layered Liquid Glass app icon (`AppIcon.icns`), packages `dist/ClipShelf.app`, ad-hoc signs it, installs it to `/Applications/ClipShelf.app`, and launches it.

Look for the clipboard icon in the top-right macOS menu bar (or press **`⇧⌘V`**).

> **Tip — Auto-Paste Permission (Optional):** ClipShelf works out of the box with zero permissions (selecting a clip copies it to your clipboard). To also auto-paste with `⌘V` into the previous app on Enter or double-click, open **Settings → General → Grant Access** and enable ClipShelf under *System Settings → Privacy & Security → Accessibility*.

## Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| `⇧⌘V` (default) | Open / hide ClipShelf globally (change in Settings) |
| `↑` / `↓` | Move selection |
| `↩` (Enter) | Paste selected clip (or copy if Accessibility isn't granted) |
| `⇧↩` | Copy selected clip without pasting |
| `⌘1` – `⌘9` | Quick-grab one of the top 9 visible clips |
| `⌘P` | Pin or unpin selected clip |
| `⌘E` | Edit text or add a custom label |
| `⌘F` | Focus the search bar |
| `⌘⌫` | Delete selected clip |
| `⌘,` | Open Settings |
| `Esc` | Clear search, or close panel |

## Alternative: Build via GitHub Actions

A workflow is included at [build-macos.yml](.github/workflows/build-macos.yml) configured for the **`macos-26`** Apple Silicon runner. Pushing this folder to GitHub builds `ClipShelf.app` with native Liquid Glass enabled and uploads `ClipShelf-macOS.zip` as a downloadable artifact.

*(Note: After unzipping a downloaded ad-hoc signed app on macOS, right-click `ClipShelf.app` → **Open** the first time, or run `xattr -dr com.apple.quarantine /Applications/ClipShelf.app`.)*

## Data & Privacy

- **Storage path:** `~/Library/Application Support/ClipShelf/history.json`
- **No network calls, no telemetry, no accounts.**
- Inspect the storage folder, export to JSON/TXT, or clear history anytime in **Settings → Privacy & Storage**.
