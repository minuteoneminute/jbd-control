import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    if let controller = window?.rootViewController as? FlutterViewController {
      let channel = FlutterMethodChannel(
        name: "ro.localbms/monitor", binaryMessenger: controller.binaryMessenger)
      channel.setMethodCallHandler { call, result in
        switch call.method {
        case "appInfo":
          let info = Bundle.main.infoDictionary ?? [:]
          result([
            "name": info["CFBundleShortVersionString"] as? String ?? "",
            "code": Int(info["CFBundleVersion"] as? String ?? "") ?? 0,
          ])
        default:
          // Foreground services, Android alerts and APK installation have no iOS implementation.
          result(FlutterMethodNotImplemented)
        }
      }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
