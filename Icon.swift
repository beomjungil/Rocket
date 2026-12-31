import AppKit

for style in ["Grid", "Launchpad"] {
  let dir = URL(fileURLWithPath: ".build/\(style).iconset")
  try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
  for n in [16, 32, 128, 256, 512] {
    for k in [1, 2] {
      let d = n * k
      let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: d, pixelsHigh: d, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
      )!
      NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
      let c = NSGraphicsContext.current!.cgContext
      c.scaleBy(x: CGFloat(d) / 1024, y: CGFloat(d) / 1024)
      let base = NSBezierPath(
        roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 192, yRadius: 192)
      c.saveGState()
      c.setShadow(
        offset: CGSize(width: 0, height: -14), blur: 22,
        color: NSColor.black.withAlphaComponent(0.3).cgColor)
      NSColor.systemIndigo.setFill()
      base.fill()
      c.restoreGState()
      NSGradient(colors: [
        NSColor(srgbRed: 0.13, green: 0.86, blue: 1, alpha: 1),
        NSColor(srgbRed: 0.19, green: 0.36, blue: 0.98, alpha: 1),
        NSColor(srgbRed: 0.4, green: 0.12, blue: 0.91, alpha: 1),
      ])!.draw(in: base, angle: -60)
      NSColor.white.withAlphaComponent(0.45).setStroke()
      base.lineWidth = 6
      base.stroke()
      if style == "Launchpad" {
        NSGradient(
          starting: NSColor(white: 0.99, alpha: 1), ending: NSColor(white: 0.76, alpha: 1))!.draw(
            in: base, angle: -90)
        let colors: [NSColor] = [
          .systemRed, .systemOrange, .systemYellow, .systemGreen, .systemTeal, .systemBlue,
          .systemIndigo, .systemPurple, .systemPink,
        ]
        for i in 0..<9 {
          let x = i % 3
          let y = 2 - i / 3
          let p = NSBezierPath(
            roundedRect: NSRect(x: 220 + x * 205, y: 220 + y * 205, width: 174, height: 174),
            xRadius: 40, yRadius: 40)
          let color = colors[i]
          NSGradient(
            starting: color.blended(withFraction: 0.18, of: .white) ?? color, ending: color)!.draw(
              in: p, angle: -90)
        }
      } else {
        for y in -1...1 {
          for x in -1...1 {
            let r = x == 1 && y == 1 ? 88 : 72
            let p = NSBezierPath(
              roundedRect: NSRect(
                x: 512 + x * 202 - r, y: 512 + y * 202 - r, width: 2 * r, height: 2 * r),
              xRadius: CGFloat(r) * 0.58, yRadius: CGFloat(r) * 0.58)
            NSColor.white.withAlphaComponent(0.98 - 0.11 * Double(2 - x - y)).setFill()
            p.fill()
          }
        }
      }
      NSGraphicsContext.current = nil
      try rep.representation(using: .png, properties: [:])!.write(
        to: dir.appendingPathComponent("icon_\(n)x\(n)\(k==2 ? "@2x" : "").png"))
    }
  }

}
