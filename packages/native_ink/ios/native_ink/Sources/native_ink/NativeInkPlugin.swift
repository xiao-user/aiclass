import Flutter
import UIKit

/// 注册原生手写画布（docs/tech/native-ink.md）。
public class NativeInkPlugin: NSObject, FlutterPlugin {
  private weak var registrar: FlutterPluginRegistrar?

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "native_ink", binaryMessenger: registrar.messenger())
    let plugin = NativeInkPlugin()
    plugin.registrar = registrar
    registrar.addMethodCallDelegate(plugin, channel: channel)
    registrar.register(NativeInkViewFactory(messenger: registrar.messenger()), withId: "native_ink/view")
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "canCaptureWindow":
      result(true)
    case "captureWindow":
      guard let view = registrar?.viewController?.view, view.window != nil, !view.bounds.isEmpty else {
        result(FlutterError(code: "capture_unavailable", message: "Window is unavailable", details: nil))
        return
      }
      let renderer = UIGraphicsImageRenderer(bounds: view.bounds)
      var captured = false
      let image = renderer.image { _ in
        captured = view.drawHierarchy(in: view.bounds, afterScreenUpdates: true)
      }
      guard captured, let data = image.pngData() else {
        result(FlutterError(code: "capture_failed", message: "Window capture failed", details: nil))
        return
      }
      result(FlutterStandardTypedData(bytes: data))
    case "isAvailable":
      // 用笔迹数据重建 PencilKit 笔画（PKStroke / PKStrokePath）需要 iOS 14
      if #available(iOS 14.0, *) {
        result(true)
      } else {
        result(false)
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}
