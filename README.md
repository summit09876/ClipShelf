# ClipShelf `v1.6.0`

A lightweight, native macOS menu bar clipboard manager written in **Swift** and **SwiftUI**, designed for **macOS 26 Tahoe** and **macOS 27 Golden Gate** with full **Liquid Glass** materials, morphing animations, rich text & image preservation, pinning, categories, and live themes.

> **Current Version:** `v1.6.0` (build `15`) — see [Version History](#version-history--whats-new) below for all new features by version.

## Quick Download & Run (Bash Commands)

### Option 1: From the latest `.zip` download
Download **[ClipShelf-v1.6.0.zip](https://github.com/summit09876/ClipShelf/archive/refs/tags/v1.6.0.zip)** (or the [branch zip](https://github.com/summit09876/ClipShelf/archive/refs/heads/feat/images-richtext-categories.zip)), unzip it, then run:

```bash
cd ~/Downloads/ClipShelf-1.6.0 && chmod +x build_app.sh && ./build_app.sh --install
```

*(If you unzipped the branch archive instead, use `cd ~/Downloads/ClipShelf-feat-images-richtext-categories`.)*

### Option 2: Update an existing git clone
```bash
cd ~/Downloads/ClipShelf-new && git pull && ./build_app.sh --install
```

### Option 3: Run directly without replacing `/Applications/ClipShelf.app`
```bash
cd ~/Downloads/ClipShelf-new && git pull && ./build_app.sh && pkill -x ClipShelf || true && open dist/ClipShelf.app
```

### Option 4: Build a distributable versioned macOS app `.zip` locally
```bash
./build_app.sh --zip
# Creates dist/ClipShelf-v1.6.0-macOS.zip
```

Look for the clipboard icon in the top-right macOS menu bar (or press **`⇧⌘V`**). You can check the installed version anytime in **Settings → General**.

> **Tip — Auto-Paste Permission (Optional):** ClipShelf works out of the box with zero permissions (selecting a clip copies it to your clipboard). To auto-paste with `⌘V` into the previous app on Enter or double-click, open **Settings → General → Grant Access** and enable ClipShelf under *System Settings → Privacy & Security → Accessibility*.

## Version History / What's New

### `v1.6.0` *(Latest)*
- **Settings → Appearance (Font Size, Window Box Sizes & Themes):**
  - **Live Theme Picker:** Choose between **System**, **Light**, **Dark**, **Midnight**, and **Warm Paper** themes, plus **7 Accent Colors** (*Purple*, *Blue*, *Teal*, *Green*, *Orange*, *Pink*, *Indigo*). Updates Quick Copy, Full Panel, Settings window, active focus rings, and tab pills immediately.
  - **Font Size Slider:** Scale fonts live from **85% – 145%** (with live preview text and one-click **Reset**) across Quick Copy cards, list rows, toolbar/tabs, rich-text previews, and the Full Panel.
  - **Window Box Sizes:** Quick presets (**Compact**, **Default**, **Large**, **XL**) plus fine sliders for **Quick Copy Width** (`360–640 pt`), **Quick Copy Height** (`480–860 pt`), **Full Panel Width** (`720–1160 pt`), and **Full Panel Height** (`440–780 pt`) — clamped safely to your screen size and applied live. Grid card heights adapt automatically to keep 4 rows clean.
- **Fixed `Links` Tab Hang & Glitch:**
  - Stopped synchronous WebKit `.html` `NSAttributedString` parsing from stalling the main thread on compact card/list previews (`allowHTMLParsing: false` for cards) and added negative caching (`failedRichTextIDs` / `failedCardPreviewIDs`) so broken rich payloads never retry on every re-render.
  - Pure links now display crisp domain titles with accent-tinted URLs (no WebKit HTML stall and safe truncation for massive tracking URLs).
  - Removed `morphSpring` animation warping across `LazyVGrid` ↔ `LazyVStack` tab switches and added `.id(viewModel.selectedTab)` to reset scroll offset cleanly on every tab switch.
  - Added fast length/prefix guards to `ClipItem.isLink` before constructing `URL(string:)`.

### `v1.5.0`
- **Versioning system:** Added single-source-of-truth [`VERSION`](VERSION) file, synced `Info.plist` (`CFBundleShortVersionString` / `CFBundleVersion`), live version badge in **Settings → General**, versioned `build_app.sh` output + `--zip` flag, versioned GitHub Actions artifact names, and release changelog in this README.
- **No hover auto-scroll:** Moving the cursor over Quick Copy clips no longer scrolls the menu automatically; scrolling follows keyboard arrow navigation only (`scrollRequestToken` decoupled from hover).
- **Larger Quick Copy UI & fonts:** Enlarged top toolbar buttons/search bar, category tab pills, bottom bar, empty state, card preview fonts (`12.8pt` mono / `13.5pt` prose in grid, `14pt`/`13pt` in list), and cached rich-text previews.
- **4-row grid viewport:** Widened and lengthened the Quick Copy dropdown to `424 × 690` with `126pt` tall cards so **4 vertical rows** fit cleanly on the `All` tab without clipping.

### `v1.4.0`
- **Reliable autostart at login:** Upgraded `LaunchAtLoginManager` to use native `SMAppService.mainApp` (for `/Applications/` and `~/Applications/`) with automatic `~/Library/LaunchAgents/com.clipshelf.app.plist` fallback for local/ad-hoc builds.
- Promoted **Startup** section to the top of **Settings → General** with live status text and an **Open Login Items** approval button.

### `v1.3.0`
- **PasteNow 2-column visual card grid:** Redesigned the Quick Copy **`All`** tab as a 2-column card grid preserving exact copied card background colors (`cardBackgroundHex` extracted from RTF/HTML).
- **Tab-specific layouts:** Kept the 2-column card grid exclusively on **`All`**, while **`Pinned`** and every category tab render the smooth horizontal app-icon list view.
- **Source app icons & smooth scrolling:** Added pre-resized Retina `appIconCache` and `cardPreviewCache` (`AttributedString` cache) in `ClipboardStore`, lighter hover visuals, and alpha/origin-only panel animations.
- Fixed Swift 6 `ConformanceIsolation` warnings on draft models (`nonisolated let id`) and removed stale `pressedItemID` references.

### `v1.2.0`
- **1-click Quick Copy dropdown:** Replaced the native menu bar dropdown with an animated Liquid Glass `QuickMenuPanelView` showing pinned and latest clips right under the top menu bar icon, with `1`–`9` single-key copy and **`⌥`** plain-text copy.
- **PasteNow-style motion:** Staggered row entrance, sliding highlight pill, press feedback, and copy checkmark flash.
- **Dynamic Island / notch glow:** Added non-activating, click-through `NotchGlowOverlay` around the MacBook notch (or top edge on non-notched displays) with color-coded glow per clip type and a **Test Glow** button in Settings.

### `v1.1.1`
- **Command Line Tools 27 / SwiftPM 6.4 fixes:** Auto-passes `--build-system native` in `build_app.sh` when supported.
- Replaced all `@State` macros with `ObservableObject` view models (`PanelViewModel`, `SettingsViewModel`, `QuickMenuViewModel`, `ClipEditDraft`, `CategoryEditorDraft`) for CLT-only builds missing `SwiftUIMacros`.
- Fixed macOS 13 fallback in `clipCircleButtonShape()` (`.capsule` → `.roundedRectangle`).

### `v1.1.0`
- **Images:** Lossless PNG capture in `Media/`, PNG + TIFF pasteboard restore, thumbnails, dimensions/size preview, **Open in Preview**, and **Save Image As…**.
- **Rich Text fidelity:** Captures `.rtf`, `.rtfd`, and `.html` with exact font, color, highlight, bold/italic, underline, and links via `RichTextPreviewView` (`NSTextView`), plus **`⌥↩`** plain-text paste.
- **Categories & deduplication:** Added SHA-256 content hashing, **7 default categories** (*Work*, *Personal*, *Code*, *Links*, *Images*, *Addresses*, *Templates*), auto-categorization, and unlimited custom categories.
- Added `macos-26` / `macos-15` manual dispatch selector in GitHub Actions workflow.

### `v1.0.0`
- Initial ClipShelf native macOS menu bar clipboard manager with SwiftUI, global hotkey (`⇧⌘V`), Liquid Glass design system (`NSGlassEffectView`, `GlassEffectContainer`, `.glassEffect`, `.buttonStyle(.glass)`), pinning, local storage, concealed-item filtering, pause capture, and JSON/text export.

## Highlights

- **Animated Quick Copy Dropdown:** 2-column visual card grid on `All` tab (4 rows visible), horizontal app-icon list view on `Pinned` and category tabs, no hover auto-scroll, larger fonts & header, `1`–`9` single-key copy, and **`⌥`** plain-text copy.
- **Dynamic Island / Notch Glow on Copy:** Rotating iridescent glow on copy (cyan/blue for text, purple/magenta for styled text, pink/orange for images, emerald on Quick Copy grab), testable via **Settings → General → Test Glow**.
- **Images + Rich Text Fidelity:** Lossless PNG storage, exact font/color/highlight restoration, SHA-256 deduplication.
- **Pinning & Categories:** 7 defaults + unlimited custom categories with SF Symbol icons & colors.
- **Native Liquid Glass (macOS 26+ & 27+):** Full `NSGlassEffectView` & morphing pill transitions with graceful macOS 13–15 fallback.
- **100% Local & Private:** Stored in `~/Library/Application Support/ClipShelf/`, ignores password managers, includes Pause Capture and startup autostart (`SMAppService` + `LaunchAgent` fallback).

## Compatibility & Requirements

- **Best experience:** **macOS 26 Tahoe** or **macOS 27 Golden Gate** (Apple Silicon) built with Xcode 26+/27+ / Swift 6.2+
- **Minimum supported:** macOS 13.0+ (standard Material fallback on macOS 13–15)
- **Build tooling:** Xcode Command Line Tools (`xcode-select --install`) — full Xcode is **not** required

## Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| `⇧⌘V` (default) | Open / hide ClipShelf globally (change in Settings) |
| `↑` / `↓` | Move selection (and scroll smoothly) |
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

A workflow is included at [build-macos.yml](.github/workflows/build-macos.yml) supporting both **`macos-26`** (default, native Liquid Glass) and **`macos-15`** (manual dispatch fallback). Builds produce a versioned artifact named **`ClipShelf-v<VERSION>-macOS.zip`**.

*(Note: After unzipping a downloaded ad-hoc signed app on macOS, right-click `ClipShelf.app` → **Open** the first time, or run `xattr -dr com.apple.quarantine /Applications/ClipShelf.app`.)*
