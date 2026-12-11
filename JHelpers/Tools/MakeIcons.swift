// 把 SF Symbols 渲染成 Touch Bar 按钮用的白色 PNG（2 倍像素），风格和系统控制中心一致
//   用法：makeicons <输出目录> 名字=符号 ...
import AppKit

let out = CommandLine.arguments[1]
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
for arg in CommandLine.arguments.dropFirst(2) {
    let kv = arg.split(separator: "=").map(String.init)
    let cfg = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        .applying(.init(paletteColors: [.white]))
    guard let img = NSImage(systemSymbolName: kv[1], accessibilityDescription: nil)?.withSymbolConfiguration(cfg) else {
        print("missing symbol:", kv[1]); continue
    }
    let pt = img.size, scale: CGFloat = 2
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(ceil(pt.width * scale)), pixelsHigh: Int(ceil(pt.height * scale)),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = pt
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    img.draw(in: NSRect(origin: .zero, size: pt))
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/\(kv[0]).png"))
}
