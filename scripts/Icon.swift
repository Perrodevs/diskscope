import AppKit

// Vector master rendered into the system iconset sizes during packaging.
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let px = points * scale
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let graphics = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = graphics
    let c = graphics.cgContext
    c.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
    let rect = CGRect(x: 52, y: 50, width: 920, height: 920)
    let tile = CGPath(roundedRect: rect, cornerWidth: 212, cornerHeight: 212, transform: nil)
    c.addPath(tile)
    c.clip()
    let rgb = CGColorSpaceCreateDeviceRGB()
    let bg = CGGradient(
      colorsSpace: rgb,
      colors: [
        CGColor(red: 0.22, green: 0.19, blue: 0.34, alpha: 1),
        CGColor(red: 0.045, green: 0.046, blue: 0.09, alpha: 1),
      ] as CFArray, locations: [0, 1])!
    c.drawLinearGradient(
      bg, start: CGPoint(x: 200, y: 980), end: CGPoint(x: 820, y: 60), options: [])
    let colors = [(0.70, 0.60, 1.0), (0.40, 0.78, 0.98), (0.41, 0.90, 0.76), (1, 0.67, 0.48)]
    func arc(_ radius: CGFloat, _ start: Double, _ end: Double, _ width: CGFloat, _ index: Int) {
      let v = colors[index]
      c.setStrokeColor(CGColor(red: v.0, green: v.1, blue: v.2, alpha: 1))
      c.setLineWidth(width)
      c.setLineCap(.butt)
      c.addArc(
        center: CGPoint(x: 512, y: 515), radius: radius, startAngle: start * .pi / 180,
        endAngle: end * .pi / 180, clockwise: false)
      c.strokePath()
    }
    for (start, end, color) in [(4.0, 139.0, 0), (143, 228, 1), (232, 301, 2), (305, 360, 3)] {
      arc(285, start, end, 70, color)
      arc(199, start, end - 14, 76, color)
    }
    c.setFillColor(CGColor(gray: 0.80, alpha: 1))
    c.fillEllipse(in: CGRect(x: 442, y: 445, width: 140, height: 140))
    c.setFillColor(CGColor(gray: 0.12, alpha: 1))
    c.fillEllipse(in: CGRect(x: 477, y: 480, width: 70, height: 70))
    NSGraphicsContext.restoreGraphicsState()
    let name = "icon_\(points)x\(points)" + (scale == 2 ? "@2x" : "") + ".png"
    try bitmap.representation(using: .png, properties: [:])!.write(
      to: folder.appendingPathComponent(name))
  }
}
