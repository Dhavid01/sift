# Sift

**Keep the good stuff. Lose the junk.** Sift scans your iPhone, Android phone, Mac or Windows PC for junk files,
shows you what it found, and clears only what you pick.

## How it works

1. **Pick a device.** Sift cleans the device it's running on. The other devices are shown but locked.
   On platforms Sift doesn't clean (web, Linux) every device is selectable in a simulated *preview mode*.
2. **Scan.** Each category runs in a background isolate while a radar fills up.
3. **Review & pick.** Results are grouped by category with sizes and a "Safe" or "Review" label.
   Safe categories are pre-selected, and photos and videos are shown as a thumbnail grid.
4. **Clear.** Sift asks you to confirm, deletes, and records how much space you freed.

## What Sift looks for

| Platform | Categories |
|---|---|
| **macOS** | App caches (`~/Library/Caches`), logs, Trash (needs Full Disk Access), old temp files, `.dmg`/`.pkg` installers, developer junk (DerivedData, device support, simulator, Gradle and npm caches), duplicate files, big files untouched for 90+ days |
| **Android** | Sift's cache, thumbnail caches, WhatsApp cache (link previews, thumbnails, deleted media) and expired statuses, leftover APKs, logs and temp files, screenshots, large videos, similar shots, duplicates, old downloads, empty folders |
| **Windows** | Temp files older than 3 days, browser and app caches in `%LOCALAPPDATA%`, crash dumps and error reports, `.exe`/`.msi` installers in Downloads and Desktop, developer caches (npm, pip, Yarn, NuGet, Gradle), duplicate files, big files untouched for 90+ days |
| **iOS** | Sift's cache, screenshots, large videos, similar or burst shots. iOS sandboxing hides other apps' files. |

## Uninstalling apps

**Uninstall apps** on the home screen lists installed apps, biggest first. Tap one to see everything that belongs to it,
grouped as *The app*, *Settings & data* and *Caches & temporary files*. Then pick what goes and confirm.

- **macOS:** apps in `/Applications` and `~/Applications` (Apple's own apps aren't listed). Sift looks in `~/Library`
  (Application Support, Preferences, Caches, Logs, Containers, Group Containers, Saved Application State, HTTPStorages,
  WebKit, LaunchAgents). Files matched by the app's exact bundle id start picked. Files matched only by name or by a related
  id are flagged and left unpicked. The app is moved to the Trash first, then the files you picked, so you can put
  everything back. If a running app is open, Sift asks you to quit it first. If macOS blocks the move, allow Sift under
  *Privacy & Security › App Management*.
- **Android:** apps you installed (not the ones that came with the phone). Android shows its own uninstall prompt. Sift
  removes the app's shared-storage folders (`Android/media/<app>`, a same-name folder in storage) only after the app is gone.
- **Windows:** programs from the registry's Uninstall lists (Microsoft Store apps aren't listed yet). Sift runs the program's
  own uninstaller, and Windows may ask for permission. Once the program is gone, Sift moves the leftovers you picked to the Recycle Bin:
  folders named after it in `%APPDATA%`, `%LOCALAPPDATA%`, `%PROGRAMDATA%` (also under the publisher's folder) and `%TEMP%`,
  Start menu and Desktop shortcuts, and whatever the uninstaller left in the install folder. System folders like
  `Program Files` itself are never touched, even if the registry points at them.
- **iOS:** not available. iOS doesn't let one app remove another.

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
