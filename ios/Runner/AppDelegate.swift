import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let registrar: FlutterPluginRegistrar? = engineBridge.pluginRegistry.registrar(forPlugin: "SiftStorage")
    guard let messenger = registrar?.messenger() else { return }
    let channel = FlutterMethodChannel(name: "sift/storage", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "getStorage":
        result(SiftStorage.read())
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

enum SiftStorage {
  static func read() -> [String: Int64]? {
    let url = URL(fileURLWithPath: NSHomeDirectory())
    guard let values = try? url.resourceValues(forKeys: [
      .volumeTotalCapacityKey,
      .volumeAvailableCapacityForImportantUsageKey,
    ]) else { return nil }
    let total = Int64(values.volumeTotalCapacity ?? 0)
    let free = values.volumeAvailableCapacityForImportantUsage ?? 0
    return ["total": total, "free": free]
  }
}
