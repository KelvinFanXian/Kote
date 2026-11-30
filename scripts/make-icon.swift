import AppKit
import Foundation

guard let output = CommandLine.arguments.dropFirst().first else {
    fatalError("需要输出 PNG 路径")
}

let size = NSSize(width: 1024, height: 1024)
let image = NSImage(size: size, flipped: false) { rect in
    let cover = NSBezierPath(roundedRect: rect.insetBy(dx: 52, dy: 52), xRadius: 204, yRadius: 204)
    let ink = NSColor(srgbRed: 0.13, green: 0.28, blue: 0.24, alpha: 1)
    NSGradient(starting: NSColor(srgbRed: 0.33, green: 0.48, blue: 0.40, alpha: 1), ending: ink)!
        .draw(in: cover, angle: -45)

    // The two paper edges stay distinct even at Dock sizes.
    NSColor(srgbRed: 0.10, green: 0.23, blue: 0.20, alpha: 0.62).setFill()
    NSBezierPath(roundedRect: NSRect(x: 248, y: 158, width: 572, height: 631), xRadius: 58, yRadius: 58).fill()
    NSColor(srgbRed: 0.78, green: 0.67, blue: 0.47, alpha: 1).setFill()
    NSBezierPath(roundedRect: NSRect(x: 228, y: 176, width: 565, height: 626), xRadius: 57, yRadius: 57).fill()

    let page = NSBezierPath()
    page.move(to: NSPoint(x: 246, y: 216))
    page.curve(to: NSPoint(x: 188, y: 274), controlPoint1: NSPoint(x: 214, y: 216), controlPoint2: NSPoint(x: 188, y: 242))
    page.line(to: NSPoint(x: 188, y: 783))
    page.curve(to: NSPoint(x: 246, y: 841), controlPoint1: NSPoint(x: 188, y: 815), controlPoint2: NSPoint(x: 214, y: 841))
    page.line(to: NSPoint(x: 605, y: 841))
    page.line(to: NSPoint(x: 776, y: 670))
    page.line(to: NSPoint(x: 776, y: 274))
    page.curve(to: NSPoint(x: 718, y: 216), controlPoint1: NSPoint(x: 776, y: 242), controlPoint2: NSPoint(x: 750, y: 216))
    page.close()
    NSGradient(starting: NSColor(srgbRed: 1, green: 0.98, blue: 0.90, alpha: 1),
               ending: NSColor(srgbRed: 0.94, green: 0.89, blue: 0.77, alpha: 1))!
        .draw(in: page, angle: -90)

    let fold = NSBezierPath()
    fold.move(to: NSPoint(x: 605, y: 841))
    fold.line(to: NSPoint(x: 776, y: 670))
    fold.curve(to: NSPoint(x: 625, y: 688), controlPoint1: NSPoint(x: 711, y: 679), controlPoint2: NSPoint(x: 645, y: 650))
    fold.curve(to: NSPoint(x: 605, y: 841), controlPoint1: NSPoint(x: 602, y: 727), controlPoint2: NSPoint(x: 615, y: 790))
    fold.close()
    NSGradient(starting: NSColor(srgbRed: 0.94, green: 0.86, blue: 0.68, alpha: 1),
               ending: NSColor(srgbRed: 0.79, green: 0.66, blue: 0.45, alpha: 1))!
        .draw(in: fold, angle: -45)

    let rules = NSBezierPath()
    rules.lineWidth = 32
    rules.lineCapStyle = .round
    let lineEnds: [(x: CGFloat, y: CGFloat)] = [(562, 600), (640, 495), (540, 390)]
    for end in lineEnds {
        rules.move(to: NSPoint(x: 314, y: end.y))
        rules.line(to: NSPoint(x: end.x, y: end.y))
    }
    ink.withAlphaComponent(0.74).setStroke()
    rules.stroke()
    return true
}

guard let tiff = image.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: tiff),
      let png = bitmap.representation(using: .png, properties: [:]) else {
    fatalError("图标生成失败")
}
try png.write(to: URL(fileURLWithPath: output))
