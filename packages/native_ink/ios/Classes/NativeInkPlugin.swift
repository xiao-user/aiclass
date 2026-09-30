import Flutter
import UIKit

/// 注册原生手写画布（docs/tech/native-ink.md）。
public class NativeInkPlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "native_ink", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(NativeInkPlugin(), channel: channel)
    registrar.register(NativeInkViewFactory(messenger: registrar.messenger()), withId: "native_ink/view")
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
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
