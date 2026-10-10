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
    InterfaceOrientationChannel.register(with: engineBridge.applicationRegistrar.messenger())
  }
}

/// 向 Dart 报告界面（不是机身）此刻的朝向，拍题的相机用来决定取景方向。
///
/// 相机插件在 iOS 上读的是 `UIDevice.orientation`（机身的物理朝向）：平板平放在桌上拍纸时它是
/// faceUp / faceDown，插件一律当竖屏，界面明明是横屏、取景却是竖的。这里读界面方向，Dart 那边
/// （lib/core/platform/interface_orientation.dart）再换成相机插件认的方向。
/// 返回 UIKit 的名字：portrait、portraitUpsideDown、landscapeLeft、landscapeRight；读不到时返回 nil。
enum InterfaceOrientationChannel {
  static let name = "aiclass/interface_orientation"

  static func register(with messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: name, binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        if call.method == "current" {
          result(current())
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
  }

  static func current() -> String? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    switch scene?.interfaceOrientation {
    case .portrait: return "portrait"
    case .portraitUpsideDown: return "portraitUpsideDown"
    case .landscapeLeft: return "landscapeLeft"
    case .landscapeRight: return "landscapeRight"
    default: return nil
    }
  }
}
