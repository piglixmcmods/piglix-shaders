import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let channelName = "com.piglix.shader/launcher"

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let channel = FlutterMethodChannel(
      name: channelName,
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(FlutterError(code: "UNAVAILABLE", message: "AppDelegate released", details: nil))
        return
      }
      switch call.method {
      case "openWithMinecraft", "shareFile":
        guard
          let args = call.arguments as? [String: Any],
          let filePath = args["filePath"] as? String,
          FileManager.default.fileExists(atPath: filePath)
        else {
          result(FlutterError(code: "FILE_NOT_FOUND", message: "Shader file missing", details: nil))
          return
        }
        DispatchQueue.main.async {
          self.presentShareSheet(filePath: filePath, result: result)
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func presentShareSheet(filePath: String, result: @escaping FlutterResult) {
    guard
      let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
      let rootVC = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController
    else {
      result(FlutterError(code: "NO_CONTROLLER", message: "Unable to locate root view controller", details: nil))
      return
    }
    let fileUrl = URL(fileURLWithPath: filePath)
    let activityVC = UIActivityViewController(activityItems: [fileUrl], applicationActivities: nil)
    if let popover = activityVC.popoverPresentationController {
      popover.sourceView = rootVC.view
      popover.sourceRect = CGRect(
        x: rootVC.view.bounds.midX,
        y: rootVC.view.bounds.midY,
        width: 0,
        height: 0
      )
      popover.permittedArrowDirections = []
    }
    rootVC.present(activityVC, animated: true) {
      result(true)
    }
  }
}
