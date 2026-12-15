# Sift

**Keep the good stuff. Lose the junk.** Sift scans your iPhone, Android phone or Mac for junk files,
shows you what it found, and clears only what you pick.

## How it works

1. **Pick a device.** Sift cleans the device it's running on. The other devices are shown but locked.
   On platforms Sift doesn't clean (web, Windows, Linux) every device is selectable in a simulated *preview mode*.
2. **Scan.** Each category runs in a background isolate while a radar fills up.
3. **Review & pick.** Results are grouped by category with sizes and a "Safe" or "Review" label.
   Safe categories are pre-selected, and photos and videos are shown as a thumbnail grid.
4. **Clear.** Sift asks you to confirm, deletes, and records how much space you freed.

## What Sift looks for

| Platform | Categories |
|---|---|
| **macOS** | App caches (`~/Library/Caches`), logs, Trash (needs Full Disk Access), old temp files, `.dmg`/`.pkg` installers, developer junk (DerivedData, device support, simulator, Gradle and npm caches), duplicate files, big files untouched for 90+ days |
| **Android** | Sift's cache, thumbnail caches, WhatsApp cache (link previews, thumbnails, deleted media) and expired statuses, leftover APKs, logs and temp files, screenshots, large videos, similar shots, duplicates, old downloads, empty folders |
| **iOS** | Sift's cache, screenshots, large videos, similar or burst shots. iOS sandboxing hides other apps' files. |

## Project layout

```
lib/
  brand/            Sift logo + device glyphs (CustomPainters, also used to render app icons)
  models/           JunkKind/JunkItem/ScanResult, DeviceKind
  services/
    scanners/       JunkScanner base + Mac/Android/iOS/Demo scanners, fs_utils (isolate-safe IO)
    storage_service MethodChannel 'sift/storage' (disk space, Finder reveal, all-files access)
  state/            AppState (ChangeNotifier) + AppScope
  ui/screens/       splash → device select → home → scan → results → cleaning → done
  ui/widgets/       ambient background, storage ring, buttons, cards, sheet, media thumbs
tool/
  export_icons_test.dart   renders the logo into assets/branding/*.png
  screenshots_test.dart    renders key screens into build/screens/*.png
```

## Running

```sh
flutter run -d macos      # or an iPhone / Android device
flutter test              # unit tests for the scanning/deleting helpers
```

Regenerate icons after changing the logo:

```sh
flutter test tool/export_icons_test.dart && dart run flutter_launcher_icons
```

## Platform notes

- **macOS:** the App Sandbox is **off** (see `macos/Runner/*.entitlements`). Sift can't reach `~/Library/Caches` from
  inside the sandbox, so distribute it with Developer ID rather than through the Mac App Store. macOS asks before Sift reads Desktop, Documents or Downloads.
- **Android:** file categories need *All files access* (`MANAGE_EXTERNAL_STORAGE`). Google Play only allows this permission for some app types and requires a declaration form.
  Android 8+ doesn't let apps clear other apps' private caches.
- **iOS:** media deletions go through the system confirmation dialog and land in *Recently Deleted* for 30 days.
- Fonts: Geist (UI and headlines) and GeistMono (numbers and labels). The bundled *Naira* files only contain the ₦ glyph,
  so they're registered as a fallback font.
