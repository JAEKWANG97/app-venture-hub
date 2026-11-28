import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

enum InvalidCapture: Error { case mismatch(String) }

let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let screens = [
    ("01-measurement", "manual input", "수동 입력"),
    ("02-presets-dli", "projected dli", "예상 DLI"),
    ("03-history", "monstera", "몬스테라"),
    ("04-paywall", "restore purchases", "구매 복원"),
]

func normalize(_ s: String) -> String {
    String(s.lowercased().filter { $0.isLetter || $0.isNumber })
}

for language in ["en-US", "ko"] {
    for (name, en, ko) in screens {
        let url = root.appendingPathComponent("\(language)/\(name).png")
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let input = CGImageSourceCreateImageAtIndex(source, 0, nil),
              input.width == 1320, input.height == 2868 else {
            throw InvalidCapture.mismatch("\(url.lastPathComponent): not a native 1320×2868 PNG")
        }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = language == "ko" ? ["ko-KR", "en-US"] : ["en-US"]
        try VNImageRequestHandler(cgImage: input).perform([request])
        let lines = request.results?.compactMap { $0.topCandidates(1).first?.string } ?? []
        let expected = normalize(language == "ko" ? ko : en)
        let found = normalize(lines.joined(separator: " "))
        print("\(language)/\(name).png — \(input.width)×\(input.height) | \(lines.joined(separator: " / "))")
        let forbidden = ["Plant Light Meter", "식물 조도계", "Try sample input", "예시 입력",
                         "Sample value, not a measurement", "예시 값이며 실측값이 아닙니다",
                         "Example US pricing", "미국 가격 예시", "No purchase is made",
                         "Apogee", "Example coefficient source", "환산 계수 출처", "예시 계수"]
        let sceneChecks: [String]
        switch name {
        case "01-measurement": sceneChecks = ["SproutGauge", "185.2"]
        case "02-presets-dli": sceneChecks = ["SproutGauge", "5400", "4.32", language == "ko" ? "Pro 구매 필요" : "Pro purchase required"]
        case "03-history": sceneChecks = ["SproutGauge", language == "ko" ? "기록 저장은 Pro 구매 필요" : "Saving readings requires Pro"]
        case "04-paywall": sceneChecks = ["SproutGauge Pro", "6.99", language == "ko" ? "기기 내 기록" : "On-device history"]
        default: sceneChecks = []
        }
        guard found.contains(expected), sceneChecks.allSatisfy({ found.contains(normalize($0)) }),
              !forbidden.contains(where: { found.contains(normalize($0)) }) else {
            throw InvalidCapture.mismatch("\(language)/\(name): expected \(expected), got \(found)")
        }
        // Export opaque RGB using the native frame dimensions, with no scaling or overlays.
        switch input.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: break
        default:
            guard let context = CGContext(data: nil, width: input.width, height: input.height,
                          bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
                throw InvalidCapture.mismatch("Could not create an opaque image context")
            }
            let bounds = CGRect(x: 0, y: 0, width: CGFloat(input.width), height: CGFloat(input.height))
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(bounds)
            context.draw(input, in: bounds)
            let temporary = url.appendingPathExtension("opaque")
            guard let output = context.makeImage(),
                  let destination = CGImageDestinationCreateWithURL(temporary as CFURL,
                      UTType.png.identifier as CFString, 1, nil) else {
                throw InvalidCapture.mismatch("Could not create opaque PNG")
            }
            CGImageDestinationAddImage(destination, output, nil)
            guard CGImageDestinationFinalize(destination) else {
                throw InvalidCapture.mismatch("Could not write opaque PNG")
            }
            _ = try FileManager.default.replaceItemAt(url, withItemAt: temporary)
        }
    }
}
