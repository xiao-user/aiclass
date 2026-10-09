import Flutter
import PencilKit
import UIKit

final class NativeInkViewFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?) -> FlutterPlatformView {
    if #available(iOS 14.0, *) {
      return NativeInkPlatformView(frame: frame, viewId: viewId, messenger: messenger)
    }
    return EmptyPlatformView()
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }
}

/// iOS 13：Dart 侧不会创建原生画布（isAvailable 返回 false），这里只是兜底。
final class EmptyPlatformView: NSObject, FlutterPlatformView {
  func view() -> UIView { UIView() }
}

/// PencilKit 画布。笔迹数据、撤销重做、橡皮命中都由 Dart 管理，这里只负责书写和显示：
/// - 写完一笔：生成 ID，通过 strokeFinished 发给 Dart
/// - Dart 增删笔迹：setStrokes / addStroke / removeStrokes / clear
/// - 橡皮：关闭 PencilKit 的书写手势，把橡皮经过的位置发给 Dart
@available(iOS 14.0, *)
final class NativeInkPlatformView: NSObject, FlutterPlatformView, PKCanvasViewDelegate, UIGestureRecognizerDelegate {
  private let canvas: PKCanvasView
  private let channel: FlutterMethodChannel

  /// 与画布上的笔画一一对应（同样的顺序）。
  private var ids: [String] = []
  private var strokes: [PKStroke] = []

  /// 程序修改 drawing 时，忽略 PencilKit 的变化回调。
  private var syncing = false
  private var penColor: UIColor = .black
  private var penWidth: CGFloat = 3
  private var stylusReported = false
  private lazy var eraser: UILongPressGestureRecognizer = {
    // minimumPressDuration = 0：按下就开始，移动时持续回调
    let gesture = UILongPressGestureRecognizer(target: self, action: #selector(handleEraser(_:)))
    gesture.minimumPressDuration = 0
    gesture.isEnabled = false
    return gesture
  }()

  init(frame: CGRect, viewId: Int64, messenger: FlutterBinaryMessenger) {
    canvas = PKCanvasView(frame: frame)
    channel = FlutterMethodChannel(name: "native_ink/\(viewId)", binaryMessenger: messenger)
    super.init()

    canvas.backgroundColor = .clear
    canvas.isOpaque = false
    canvas.drawingPolicy = .anyInput
    // 笔迹颜色由 Dart 按主题决定，不让 PencilKit 在深色模式下自动反转
    canvas.overrideUserInterfaceStyle = .light
    canvas.isScrollEnabled = false
    canvas.showsVerticalScrollIndicator = false
    canvas.showsHorizontalScrollIndicator = false
    canvas.contentInsetAdjustmentBehavior = .never
    canvas.delegate = self
    canvas.tool = PKInkingTool(.pen, color: penColor, width: penWidth)

    canvas.addGestureRecognizer(eraser)
    let pencil = PencilObserver { [weak self] in self?.reportStylus() }
    pencil.delegate = self
    canvas.addGestureRecognizer(pencil)

    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
  }

  deinit {
    channel.setMethodCallHandler(nil)
  }

  func view() -> UIView { canvas }

  // MARK: Dart → 原生

  private func handle(_ call: FlutterMethodCall, result: FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "setTool":
      if args["tool"] as? String == "eraser" {
        setErasing(true)
      } else {
        penColor = UIColor(argb: (args["color"] as? NSNumber)?.uint32Value ?? 0xFF00_0000)
        penWidth = CGFloat((args["width"] as? NSNumber)?.doubleValue ?? 3)
        canvas.tool = PKInkingTool(.pen, color: penColor, width: penWidth)
        setErasing(false)
      }
    case "setStylusOnly":
      let stylusOnly = args["value"] as? Bool ?? false
      canvas.drawingPolicy = stylusOnly ? .pencilOnly : .anyInput
      // 防误触对橡皮同样有效：手掌、手指碰到画布不会擦掉笔迹
      eraser.allowedTouchTypes = stylusOnly
        ? [NSNumber(value: UITouch.TouchType.pencil.rawValue)]
        : [UITouch.TouchType.direct, .pencil, .indirectPointer].map { NSNumber(value: $0.rawValue) }
    case "setStrokes":
      let items = (args["strokes"] as? [[String: Any]] ?? []).compactMap(StrokeCodec.decode)
      replace(ids: items.map(\.id), strokes: items.map(\.stroke))
    case "addStroke":
      if let item = (args["stroke"] as? [String: Any]).flatMap(StrokeCodec.decode) {
        replace(ids: ids + [item.id], strokes: strokes + [item.stroke])
      }
    case "removeStrokes":
      let remove = Set(args["ids"] as? [String] ?? [])
      let keep = zip(ids, strokes).filter { !remove.contains($0.0) }
      replace(ids: keep.map(\.0), strokes: keep.map(\.1))
    case "clear":
      replace(ids: [], strokes: [])
    default:
      result(FlutterMethodNotImplemented)
      return
    }
    result(nil)
  }

  private func replace(ids newIds: [String], strokes newStrokes: [PKStroke]) {
    ids = newIds
    strokes = newStrokes
    syncing = true
    canvas.drawing = PKDrawing(strokes: newStrokes)
    syncing = false
  }

  private func setErasing(_ erasing: Bool) {
    canvas.drawingGestureRecognizer.isEnabled = !erasing
    eraser.isEnabled = erasing
  }

  // MARK: 原生 → Dart

  func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
    if syncing { return }
    let current = canvasView.drawing.strokes
    if current.count == strokes.count + 1, let stroke = current.last {
      let id = UUID().uuidString
      ids.append(id)
      strokes.append(stroke)
      channel.invokeMethod(
        "strokeFinished",
        arguments: ["stroke": StrokeCodec.encode(stroke, id: id, color: penColor, width: penWidth)]
      )
    } else if current.count != strokes.count {
      // 系统手势（例如三指撤销）改了画布：以 Dart 管理的笔迹为准，恢复原样
      replace(ids: ids, strokes: strokes)
    }
  }

  @objc private func handleEraser(_ gesture: UILongPressGestureRecognizer) {
    guard gesture.state == .began || gesture.state == .changed else { return }
    let point = gesture.location(in: canvas)
    channel.invokeMethod("eraseAt", arguments: ["x": Double(point.x), "y": Double(point.y)])
  }

  private func reportStylus() {
    if stylusReported { return }
    stylusReported = true
    channel.invokeMethod("stylusDetected", arguments: nil)
  }

  func gestureRecognizer(
    _ gestureRecognizer: UIGestureRecognizer,
    shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
  ) -> Bool {
    true
  }
}

/// 只用来发现 Apple Pencil：看到笔的触摸就回调，然后立刻失败，不影响书写。
private final class PencilObserver: UIGestureRecognizer {
  private let onPencil: () -> Void

  init(onPencil: @escaping () -> Void) {
    self.onPencil = onPencil
    super.init(target: nil, action: nil)
    cancelsTouchesInView = false
    delaysTouchesBegan = false
    delaysTouchesEnded = false
  }

  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
    if touches.contains(where: { $0.type == .pencil }) {
      onPencil()
    }
    state = .failed
  }
}

/// 笔迹 ↔ Dart 数据。压力按笔点粗细换算：粗细 = 笔宽 × (0.6 + 0.8 × 压力)，
/// 与 Flutter 版画布一致，保存再载入后笔迹不变样。
@available(iOS 14.0, *)
enum StrokeCodec {
  /// 距离上一个点不到这么远的点丢掉：PencilKit 采样很密，丢掉不影响观感，数据小很多。
  private static let minDistance: CGFloat = 0.75

  static func encode(_ stroke: PKStroke, id: String, color: UIColor, width: CGFloat) -> [String: Any] {
    var values: [Double] = []
    var last: CGPoint?
    for point in stroke.path {
      let location = point.location.applying(stroke.transform)
      if let previous = last, hypot(location.x - previous.x, location.y - previous.y) < minDistance {
        continue
      }
      last = location
      let pressure = min(max((point.size.width / width - 0.6) / 0.8, 0), 1)
      values.append(contentsOf: [Double(location.x), Double(location.y), Double(pressure)])
    }
    return [
      "id": id,
      "color": NSNumber(value: color.argb),
      "width": Double(width),
      "points": FlutterStandardTypedData(float64: values.withUnsafeBufferPointer { Data(buffer: $0) }),
    ]
  }

  static func decode(_ map: [String: Any]) -> (id: String, stroke: PKStroke)? {
    guard
      let id = map["id"] as? String,
      let data = (map["points"] as? FlutterStandardTypedData)?.data
    else { return nil }
    let color = UIColor(argb: (map["color"] as? NSNumber)?.uint32Value ?? 0xFF00_0000)
    let width = CGFloat((map["width"] as? NSNumber)?.doubleValue ?? 3)
    let values: [Double] = data.withUnsafeBytes { Array($0.bindMemory(to: Double.self)) }
    var points: [PKStrokePoint] = []
    points.reserveCapacity(values.count / 3)
    for i in stride(from: 0, to: values.count - 2, by: 3) {
      let pressure = CGFloat(values[i + 2])
      let size = width * (0.6 + 0.8 * pressure)
      points.append(
        PKStrokePoint(
          location: CGPoint(x: values[i], y: values[i + 1]),
          timeOffset: TimeInterval(i / 3) * 0.008,
          size: CGSize(width: size, height: size),
          opacity: 1,
          force: pressure,
          azimuth: 0,
          altitude: .pi / 2
        )
      )
    }
    guard !points.isEmpty else { return nil }
    let path = PKStrokePath(controlPoints: points, creationDate: Date())
    return (id, PKStroke(ink: PKInk(.pen, color: color), path: path))
  }
}

extension UIColor {
  convenience init(argb: UInt32) {
    self.init(
      red: CGFloat((argb >> 16) & 0xFF) / 255,
      green: CGFloat((argb >> 8) & 0xFF) / 255,
      blue: CGFloat(argb & 0xFF) / 255,
      alpha: CGFloat((argb >> 24) & 0xFF) / 255
    )
  }

  var argb: UInt32 {
    var r: CGFloat = 0
    var g: CGFloat = 0
    var b: CGFloat = 0
    var a: CGFloat = 0
    getRed(&r, green: &g, blue: &b, alpha: &a)
    func byte(_ v: CGFloat) -> UInt32 { UInt32((min(max(v, 0), 1) * 255).rounded()) }
    return byte(a) << 24 | byte(r) << 16 | byte(g) << 8 | byte(b)
  }
}
