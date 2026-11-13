import AVFoundation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  /// 板书讲解的语音（要留着引用：它是语音合成器的代理）。
  private var speech: SpeechChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let messenger = engineBridge.applicationRegistrar.messenger()
    InterfaceOrientationChannel.register(with: messenger)
    speech = SpeechChannel(messenger: messenger)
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

/// 板书讲解的语音（docs/tech/explain-agent.md 第 7 节「语音」）：系统的 AVSpeechSynthesizer 念中文，
/// 念到哪用 willSpeakRange 报给 Dart（lib/core/platform/speech_engine.dart）。
///
/// 同一时刻只念一段：新的 speak 先停掉上一段，被停掉的那一段不再回调。音频会话和音效一样用环境音类别
/// （遵守静音键，不打断别的 App 的音乐）。选已装的质量最好的中文语音（系统设置里下载的增强语音更自然）。
/// 方法通道和语音合成器的代理回调都在主线程上，所以标成 `@unchecked Sendable`。
final class SpeechChannel: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
  static let name = "aiclass/speech"

  private let channel: FlutterMethodChannel
  private let synthesizer = AVSpeechSynthesizer()
  /// 每一段话对应 Dart 给的编号；不在这里的（被停掉的）不回调。
  private var ids: [ObjectIdentifier: Int] = [:]

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: SpeechChannel.name, binaryMessenger: messenger)
    super.init()
    synthesizer.delegate = self
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any]
    let language = args?["language"] as? String ?? "zh-CN"
    switch call.method {
    case "available":
      result(SpeechChannel.voice(for: language) != nil)
    case "speak":
      guard let id = args?["id"] as? Int, let text = args?["text"] as? String else {
        result(FlutterError(code: "bad_args", message: "id and text are required", details: nil))
        return
      }
      speak(id: id, text: text, language: language, speed: args?["rate"] as? Double ?? 1)
      result(nil)
    case "stop":
      stop()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func speak(id: Int, text: String, language: String, speed: Double) {
    stop()
    let session = AVAudioSession.sharedInstance()
    try? session.setCategory(.ambient, options: [.mixWithOthers])
    try? session.setActive(true)
    let utterance = AVSpeechUtterance(string: text)
    utterance.voice = SpeechChannel.voice(for: language)
    utterance.rate = SpeechChannel.rate(for: speed)
    ids[ObjectIdentifier(utterance)] = id
    synthesizer.speak(utterance)
  }

  private func stop() {
    ids.removeAll()
    if synthesizer.isSpeaking {
      synthesizer.stopSpeaking(at: .immediate)
    }
  }

  /// 已装的这种语言的语音里质量最好的（高级 > 增强 > 默认）；一个都没有就是 nil。
  static func voice(for language: String) -> AVSpeechSynthesisVoice? {
    let voices = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == language }
    return voices.max { $0.quality.rawValue < $1.quality.rawValue }
      ?? AVSpeechSynthesisVoice(language: language)
  }

  /// Dart 的语速倍数（1 是正常）换成 AVSpeechUtterance 的语速（默认 0.5，范围 0～1，不是线性的）。
  static func rate(for speed: Double) -> Float {
    let value = Double(AVSpeechUtteranceDefaultSpeechRate) + (speed - 1) * 0.2
    let low = Double(AVSpeechUtteranceMinimumSpeechRate)
    let high = Double(AVSpeechUtteranceMaximumSpeechRate)
    return Float(min(max(value, low), high))
  }

  private func send(_ method: String, _ utterance: AVSpeechUtterance, _ extra: [String: Any] = [:]) {
    guard let id = ids[ObjectIdentifier(utterance)] else { return }
    var arguments = extra
    arguments["id"] = id
    let channel = self.channel
    DispatchQueue.main.async {
      channel.invokeMethod(method, arguments: arguments)
    }
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
    send("onStart", utterance)
  }

  func speechSynthesizer(
    _ synthesizer: AVSpeechSynthesizer,
    willSpeakRangeOfSpeechString characterRange: NSRange,
    utterance: AVSpeechUtterance
  ) {
    send("onProgress", utterance, [
      "start": characterRange.location,
      "end": characterRange.location + characterRange.length,
    ])
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
    send("onDone", utterance)
    ids.removeValue(forKey: ObjectIdentifier(utterance))
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
    ids.removeValue(forKey: ObjectIdentifier(utterance))
  }
}
