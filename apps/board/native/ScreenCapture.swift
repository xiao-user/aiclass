import AppKit
import ScreenCaptureKit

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

enum CaptureError: Error {
    case message(String)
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
                print("screen-capture self-test passed")
                return
            }
            guard #available(macOS 14.0, *) else { throw CaptureError.message("无闪烁截屏需要 macOS 14 或更高版本") }
            if args == ["--request-access"] {
                let granted = CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess()
                print(granted ? "granted" : "denied")
                return
            }
            let region = try Region(args)
            try await capture(region)
        } catch {
            let message: String
            if case CaptureError.message(let text) = error { message = text }
            else { message = "无法截取选区，请检查屏幕录制权限：\(error.localizedDescription)" }
            FileHandle.standardError.write(Data(message.utf8))
            exit(1)
        }
    }

    @available(macOS 14.0, *)
    static func capture(_ region: Region) async throws {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == region.displayID })
        else { throw CaptureError.message("来源显示器已断开") }
        let apps = content.applications.filter { $0.processID == region.excludedPID }
        guard !apps.isEmpty else { throw CaptureError.message("无法排除截屏工具窗口，请重新截屏") }
        let filter = SCContentFilter(display: display, excludingApplications: apps, exceptingWindows: [])
        let scale = CGFloat(filter.pointPixelScale)
        let rect = region.pixels(in: filter.contentRect.size, scale: scale)
        guard scale > 0, rect.width >= 8, rect.height >= 8 else { throw CaptureError.message("选区太小，请重新框选") }
        let config = SCStreamConfiguration()
        config.sourceRect = rect.applying(CGAffineTransform(scaleX: 1 / scale, y: 1 / scale))
        config.width = Int(rect.width)
        config.height = Int(rect.height)
        config.showsCursor = false
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        guard let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { throw CaptureError.message("选区太小或无法读取，请重新框选") }
        FileHandle.standardOutput.write(png)
    }
}
