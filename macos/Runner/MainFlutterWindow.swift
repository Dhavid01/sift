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
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    super.awakeFromNib()
  }
}
