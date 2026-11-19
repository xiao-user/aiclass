import AVFoundation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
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

final class SpeechChannel: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
  static let name = "aiclass/speech"

  private let channel: FlutterMethodChannel
  private let synthesizer = AVSpeechSynthesizer()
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

  static func voice(for language: String) -> AVSpeechSynthesisVoice? {
    let voices = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == language }
    return voices.max { $0.quality.rawValue < $1.quality.rawValue }
      ?? AVSpeechSynthesisVoice(language: language)
  }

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
