import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    // Edge-to-edge look: Flutter draws under a transparent title bar.
    self.titlebarAppearsTransparent = true
    self.titleVisibility = .hidden
    self.styleMask.insert(.fullSizeContentView)
    self.isMovableByWindowBackground = true
    self.backgroundColor = NSColor(red: 0.043, green: 0.055, blue: 0.078, alpha: 1)
    self.minSize = NSSize(width: 420, height: 640)
    self.setContentSize(NSSize(width: 1120, height: 780))
    self.center()

    RegisterGeneratedPlugins(registry: flutterViewController)

    let channel = FlutterMethodChannel(
      name: "sift/storage",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "getStorage":
        let url = URL(fileURLWithPath: "/")
        let values = try? url.resourceValues(forKeys: [
          .volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey,
        ])
        result([
          "total": Int64(values?.volumeTotalCapacity ?? 0),
          "free": values?.volumeAvailableCapacityForImportantUsage ?? 0,
        ])
      case "reveal":
        if let args = call.arguments as? [String: Any], let path = args["path"] as? String {
          NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
        }
        result(nil)
      case "openFullDiskAccess":
        // macOS never lists apps here on its own; the user has to add Sift with "+".
        // Reveal the running Sift.app in Finder so it can be dragged into the list.
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
          NSWorkspace.shared.open(url)
        }
        result(nil)
      case "appPath":
        result(Bundle.main.bundlePath)
      case "listApps":
        DispatchQueue.global(qos: .userInitiated).async {
          let apps = MainFlutterWindow.listApps()
          DispatchQueue.main.async { result(apps) }
        }
      case "appIcon":
        guard let args = call.arguments as? [String: Any], let path = args["key"] as? String else {
          result(nil)
          return
        }
        result(MainFlutterWindow.iconPNG(path: path, side: 96).map { FlutterStandardTypedData(bytes: $0) })
      case "runningApps":
        result(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier })
      case "quitApp":
        if let args = call.arguments as? [String: Any], let id = args["id"] as? String {
          for app in NSRunningApplication.runningApplications(withBundleIdentifier: id) {
            app.terminate()
          }
        }
        result(nil)
      case "trash":
        // Finder-style move to the Trash, so the user can put things back.
        guard let args = call.arguments as? [String: Any], let paths = args["paths"] as? [String] else {
          result([String]())
          return
        }
        DispatchQueue.global(qos: .userInitiated).async {
          var moved = [String]()
          for p in paths {
            do {
              try FileManager.default.trashItem(at: URL(fileURLWithPath: p), resultingItemURL: nil)
              moved.append(p)
            } catch {
              if !FileManager.default.fileExists(atPath: p) { moved.append(p) }
            }
          }
          DispatchQueue.main.async { result(moved) }
        }
      case "openAppManagement":
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AppBundles") {
          NSWorkspace.shared.open(url)
        }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    super.awakeFromNib()
  }

  /// Apps in /Applications and ~/Applications (one level of subfolders too, e.g. "Adobe Photoshop 2025/").
  static func listApps() -> [[String: Any]] {
    let fm = FileManager.default
    var seen = Set<String>()
    var out = [[String: Any]]()
    func add(_ path: String) {
      guard !seen.contains(path), let b = Bundle(path: path), let id = b.bundleIdentifier else { return }
      seen.insert(path)
      let info = b.infoDictionary ?? [:]
      out.append([
        "path": path,
        "id": id,
        "fileName": ((path as NSString).lastPathComponent as NSString).deletingPathExtension,
        "bundleName": (info["CFBundleName"] as? String) ?? "",
        "version": (info["CFBundleShortVersionString"] as? String) ?? "",
      ])
    }
    for dir in ["/Applications", NSHomeDirectory() + "/Applications"] {
      guard let kids = try? fm.contentsOfDirectory(atPath: dir) else { continue }
      for k in kids where !k.hasPrefix(".") {
        let path = dir + "/" + k
        if k.hasSuffix(".app") {
          add(path)
        } else if k != "Utilities", let inner = try? fm.contentsOfDirectory(atPath: path) {
          for i in inner where i.hasSuffix(".app") { add(path + "/" + i) }
        }
      }
    }
    return out
  }

  static func iconPNG(path: String, side: Int) -> Data? {
    let img = NSWorkspace.shared.icon(forFile: path)
    guard let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)
    else { return nil }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    img.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
  }
}
