import AppKit
import Foundation

// 黄色背景の角丸スクエアに ".md" の文字を描いたアイコン PNG を出力する。
// 使い方: swift make-icon.swift <出力PNG> <ピクセルサイズ>

guard CommandLine.arguments.count == 3,
      let size = Int(CommandLine.arguments[2]) else {
    FileHandle.standardError.write("usage: make-icon.swift <out.png> <size>\n".data(using: .utf8)!)
    exit(1)
}
let outPath = CommandLine.arguments[1]
let N = CGFloat(size)

let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: size, pixelsHigh: size,
    bitsPerSample: 8, samplesPerPixel: 4,
    hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0, bitsPerPixel: 0
)!
rep.size = NSSize(width: N, height: N)

NSGraphicsContext.saveGraphicsState()
let ctx = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.current = ctx
ctx.imageInterpolation = .high

// 透明背景
NSColor.clear.set()
NSRect(x: 0, y: 0, width: N, height: N).fill()

// 角丸スクエア（macOS 風に余白を取る）
let margin = N * 0.09
let artRect = NSRect(x: margin, y: margin, width: N - margin * 2, height: N - margin * 2)
let radius = artRect.width * 0.2237
let body = NSBezierPath(roundedRect: artRect, xRadius: radius, yRadius: radius)

// 黄色グラデーション（少し立体感）
let yellowTop = NSColor(calibratedRed: 1.00, green: 0.84, blue: 0.20, alpha: 1.0)   // #FFD633
let yellowBot = NSColor(calibratedRed: 1.00, green: 0.74, blue: 0.04, alpha: 1.0)   // #FFBD0A
let gradient = NSGradient(starting: yellowTop, ending: yellowBot)!
gradient.draw(in: body, angle: -90)

// ".md" テキスト
let text = ".md"
let fontSize = artRect.width * 0.40
let font = NSFont.systemFont(ofSize: fontSize, weight: .heavy)
let textColor = NSColor(calibratedRed: 0.12, green: 0.12, blue: 0.13, alpha: 1.0)   // ほぼ黒
let style = NSMutableParagraphStyle()
style.alignment = .center
let attrs: [NSAttributedString.Key: Any] = [
    .font: font,
    .foregroundColor: textColor,
    .paragraphStyle: style
]
let attr = NSAttributedString(string: text, attributes: attrs)
let textSize = attr.size()
let textRect = NSRect(
    x: artRect.midX - textSize.width / 2,
    y: artRect.midY - textSize.height / 2,
    width: textSize.width,
    height: textSize.height
)
attr.draw(in: textRect)

NSGraphicsContext.restoreGraphicsState()

guard let data = rep.representation(using: .png, properties: [:]) else {
    FileHandle.standardError.write("failed to encode png\n".data(using: .utf8)!)
    exit(1)
}
try! data.write(to: URL(fileURLWithPath: outPath))
