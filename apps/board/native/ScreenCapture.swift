import AppKit
import ImageIO
import ScreenCaptureKit
import UniformTypeIdentifiers

struct Region {
    let displayID: UInt32
    let excludedPID: Int32
    let x: Double
    let y: Double
    let width: Double
    let height: Double

    init(_ args: [String]) throws {
        guard args.count == 6, let display = UInt32(args[0]), let pid = Int32(args[1]), pid > 0,
              let x = Double(args[2]), let y = Double(args[3]),
              let width = Double(args[4]), let height = Double(args[5]),
              [x, y, width, height].allSatisfy({ $0.isFinite }),
              x >= 0, y >= 0, width > 0, height > 0,
              x + width <= 100.000001, y + height <= 100.000001
        else { throw CaptureError.message("选区参数无效") }
        self.displayID = display
        self.excludedPID = pid
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    func pixels(in contentSize: CGSize, scale: CGFloat) -> CGRect {
        let width = (contentSize.width * scale).rounded()
        let height = (contentSize.height * scale).rounded()
        let left = floor(x * width / 100)
        let top = floor(y * height / 100)
        let right = min(width, ceil((x + self.width) * width / 100))
        let bottom = min(height, ceil((y + self.height) * height / 100))
        return CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }
}

struct FrameTarget {
    let displayID: UInt32
    let excludedPID: Int32

    init(_ args: [String]) throws {
        guard args.count == 2, let display = UInt32(args[0]), let pid = Int32(args[1]), pid > 0
        else { throw CaptureError.message("屏幕参数无效") }
        self.displayID = display
        self.excludedPID = pid
    }
}

enum CaptureError: Error {
    case message(String)
}

struct EncodedFrame {
    let data: Data
    let width: Int
    let height: Int
    let mime: String
}

private func encodeImage(_ image: CGImage, jpeg: Bool) -> Data? {
    let data = NSMutableData()
    let uti = (jpeg ? UTType.jpeg : UTType.png).identifier as CFString
    guard let destination = CGImageDestinationCreateWithData(data, uti, 1, nil) else { return nil }
    let options: CFDictionary? = jpeg
        ? [kCGImageDestinationLossyCompressionQuality: 0.94] as CFDictionary
        : nil
    CGImageDestinationAddImage(destination, image, options)
    guard CGImageDestinationFinalize(destination) else { return nil }
    return data as Data
}

@available(macOS 14.0, *)
actor CaptureSession {
    private var cachedContent: SCShareableContent?
    private var cachedAt: CFAbsoluteTime = 0
    private let cacheTTL: CFAbsoluteTime = 3.0

    func warm() async throws {
        cachedContent = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        cachedAt = CFAbsoluteTimeGetCurrent()
    }

    private func resolveFilter(displayID: UInt32, excludedPID: Int32) async throws -> SCContentFilter {
        let now = CFAbsoluteTimeGetCurrent()
        if let cached = cachedContent, now - cachedAt < cacheTTL,
           let display = cached.displays.first(where: { $0.displayID == displayID })
        {
            let apps = cached.applications.filter { $0.processID == excludedPID }
            if !apps.isEmpty {
                return SCContentFilter(display: display, excludingApplications: apps, exceptingWindows: [])
            }
        }
        let fresh = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        cachedContent = fresh
        cachedAt = CFAbsoluteTimeGetCurrent()
        guard let display = fresh.displays.first(where: { $0.displayID == displayID })
        else { throw CaptureError.message("来源显示器已断开") }
        let apps = fresh.applications.filter { $0.processID == excludedPID }
        guard !apps.isEmpty else { throw CaptureError.message("无法排除截屏工具窗口，请重新截屏") }
        return SCContentFilter(display: display, excludingApplications: apps, exceptingWindows: [])
    }

    func captureFullFrame(_ target: FrameTarget) async throws -> EncodedFrame {
        let filter = try await resolveFilter(displayID: target.displayID, excludedPID: target.excludedPID)
        let scale = CGFloat(filter.pointPixelScale)
        let width = Int((filter.contentRect.size.width * scale).rounded())
        let height = Int((filter.contentRect.size.height * scale).rounded())
        guard scale > 0, width >= 8, height >= 8 else { throw CaptureError.message("来源显示器尺寸无效") }
        let config = SCStreamConfiguration()
        config.width = width
        config.height = height
        config.showsCursor = false
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        guard let bytes = encodeImage(image, jpeg: true)
        else { throw CaptureError.message("无法编码屏幕画面，请重试") }
        return EncodedFrame(data: bytes, width: image.width, height: image.height, mime: "image/jpeg")
    }

    func captureRegion(_ region: Region) async throws -> EncodedFrame {
        let filter = try await resolveFilter(displayID: region.displayID, excludedPID: region.excludedPID)
        let scale = CGFloat(filter.pointPixelScale)
        let rect = region.pixels(in: filter.contentRect.size, scale: scale)
        guard scale > 0, rect.width >= 8, rect.height >= 8 else { throw CaptureError.message("选区太小，请重新框选") }
        let config = SCStreamConfiguration()
        config.sourceRect = rect.applying(CGAffineTransform(scaleX: 1 / scale, y: 1 / scale))
        config.width = Int(rect.width)
        config.height = Int(rect.height)
        config.showsCursor = false
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        guard let bytes = encodeImage(image, jpeg: false)
        else { throw CaptureError.message("选区太小或无法读取，请重新框选") }
        return EncodedFrame(data: bytes, width: image.width, height: image.height, mime: "image/png")
    }
}

private func writePacket(header: [String: Any], payload: Data) {
    guard let headerData = try? JSONSerialization.data(withJSONObject: header) else { return }
    var length = UInt32(headerData.count).bigEndian
    var packet = Data(bytes: &length, count: 4)
    packet.append(headerData)
    packet.append(payload)
    FileHandle.standardOutput.write(packet)
}

@main
struct ScreenCapture {
    static func main() async {
        do {
            let args = Array(CommandLine.arguments.dropFirst())
            if args == ["--self-test"] {
                let region = try Region(["1", "123", "25", "20", "50", "40"])
                let size = CGSize(width: 1920, height: 1080)
                guard region.pixels(in: size, scale: 1) == CGRect(x: 480, y: 216, width: 960, height: 432),
                      region.pixels(in: size, scale: 2) == CGRect(x: 960, y: 432, width: 1920, height: 864)
                else { throw CaptureError.message("选区映射失败") }
                for values in [["-1", "0", "20", "20"], ["0", "nan", "20", "20"], ["95", "0", "20", "20"]] {
                    guard (try? Region(["1", "123"] + values)) == nil else { throw CaptureError.message("无效选区被接受") }
                }
                let target = try FrameTarget(["1", "123"])
                guard target.displayID == 1, target.excludedPID == 123 else {
                    throw CaptureError.message("屏幕参数映射失败")
                }
                print("screen-capture self-test passed")
                return
            }
            guard #available(macOS 14.0, *) else { throw CaptureError.message("无闪烁截屏需要 macOS 14 或更高版本") }
            if args == ["--request-access"] {
                let granted = CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess()
                print(granted ? "granted" : "denied")
                return
            }
            if args == ["--daemon"] {
                await runDaemon()
                return
            }
            let session = CaptureSession()
            if args.first == "--frame" {
                let target = try FrameTarget(Array(args.dropFirst()))
                let frame = try await session.captureFullFrame(target)
                FileHandle.standardOutput.write(frame.data)
                return
            }
            let region = try Region(args)
            let frame = try await session.captureRegion(region)
            FileHandle.standardOutput.write(frame.data)
        } catch {
            let message: String
            if case CaptureError.message(let text) = error { message = text }
            else { message = "无法截取选区，请检查屏幕录制权限：\(error.localizedDescription)" }
            FileHandle.standardError.write(Data(message.utf8))
            exit(1)
        }
    }

    @available(macOS 14.0, *)
    static func runDaemon() async {
        let session = CaptureSession()
        while let line = readLine(strippingNewline: true) {
            let parts = line.split(separator: " ").map(String.init)
            guard parts.count >= 2 else { continue }
            let cmd = parts[0]
            let id = parts[1]
            let rest = Array(parts.dropFirst(2))
            do {
                switch cmd {
                case "warm":
                    try await session.warm()
                    writePacket(header: ["id": id, "ok": true, "bytesLen": 0], payload: Data())
                case "access":
                    let granted = CGPreflightScreenCaptureAccess()
                    writePacket(header: ["id": id, "ok": true, "granted": granted, "bytesLen": 0], payload: Data())
                case "frame":
                    let target = try FrameTarget(rest)
                    let frame = try await session.captureFullFrame(target)
                    writePacket(
                        header: [
                            "id": id,
                            "ok": true,
                            "width": frame.width,
                            "height": frame.height,
                            "mime": frame.mime,
                            "bytesLen": frame.data.count,
                        ],
                        payload: frame.data
                    )
                case "crop":
                    let region = try Region(rest)
                    let frame = try await session.captureRegion(region)
                    writePacket(
                        header: [
                            "id": id,
                            "ok": true,
                            "width": frame.width,
                            "height": frame.height,
                            "mime": frame.mime,
                            "bytesLen": frame.data.count,
                        ],
                        payload: frame.data
                    )
                default:
                    writePacket(header: ["id": id, "ok": false, "error": "未知命令", "bytesLen": 0], payload: Data())
                }
            } catch {
                let message: String
                if case CaptureError.message(let text) = error { message = text }
                else { message = "无法读取屏幕画面，请检查屏幕录制权限：\(error.localizedDescription)" }
                writePacket(header: ["id": id, "ok": false, "error": message, "bytesLen": 0], payload: Data())
            }
        }
    }
}
