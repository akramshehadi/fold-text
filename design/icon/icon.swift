import AppKit
func hex(_ h: UInt32, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: CGFloat((h>>16)&255)/255, green: CGFloat((h>>8)&255)/255, blue: CGFloat(h&255)/255, alpha: a) }
func squircle(_ r: CGRect, _ n: CGFloat = 5) -> CGPath {
  let p = CGMutablePath(); let a = r.width/2, b = r.height/2
  for i in 0...720 { let t = CGFloat(i)/720 * 2 * .pi; let c = cos(t), s = sin(t)
    let x = r.midX + a * pow(abs(c), 2/n) * (c < 0 ? -1 : 1), y = r.midY + b * pow(abs(s), 2/n) * (s < 0 ? -1 : 1)
    if i == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) } }
  p.closeSubpath(); return p
}
func draw(_ S: Int, _ file: String) {
  let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: S, pixelsHigh: S, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  let ctx = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
  let u = CGFloat(S) / 1024
  ctx.translateBy(x: 0, y: CGFloat(S)); ctx.scaleBy(x: u, y: -u)
  let body = CGRect(x: 100, y: 100, width: 824, height: 824)
  let shape = squircle(body)
  ctx.saveGState(); ctx.setShadow(offset: CGSize(width: 0, height: -12 * u), blur: 28 * u, color: hex(0x000000, 0.32))
  ctx.addPath(shape); ctx.setFillColor(hex(0xF3EDE0)); ctx.fillPath(); ctx.restoreGState()
  ctx.saveGState(); ctx.addPath(shape); ctx.clip()
  let grad = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [hex(0xFAF6EC), hex(0xE9E0CD)] as CFArray, locations: [0, 1])!
  ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: 100), end: CGPoint(x: 0, y: 924), options: [])
  let ink = hex(0x1E1A15), red = hex(0xD4432A)
  let left: CGFloat = 232, h: CGFloat = 46
  let rows: [(CGFloat, [CGFloat])] = [(258, [560]), (350, [560]), (442, [250, 232]), (534, [470]), (626, [180, 210])]
  for (y, parts) in rows {
    var x = left
    for (i, w) in parts.enumerated() {
      if i > 0 { ctx.setFillColor(red); ctx.fillEllipse(in: CGRect(x: x + 22, y: y + h/2 - 17, width: 34, height: 34)); x += 78 }
      ctx.setFillColor(ink); ctx.addPath(CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: h/2, cornerHeight: h/2, transform: nil)); ctx.fillPath()
      x += w
    }
  }
  ctx.setStrokeColor(hex(0x1E1A15, 0.55)); ctx.setLineWidth(20); ctx.setLineCap(.round)
  for d in [70.0, 130.0, 190.0] as [CGFloat] {
    ctx.move(to: CGPoint(x: 852, y: 852 - d)); ctx.addLine(to: CGPoint(x: 852 - d, y: 852)); ctx.strokePath() }
  ctx.restoreGState()
  ctx.addPath(shape); ctx.setStrokeColor(hex(0xFFFFFF, 0.5)); ctx.setLineWidth(3); ctx.strokePath()
  try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: file))
}
let out = CommandLine.arguments[1]
for (s, n) in [(16,"16"),(32,"16@2x"),(32,"32"),(64,"32@2x"),(128,"128"),(256,"128@2x"),(256,"256"),(512,"256@2x"),(512,"512"),(1024,"512@2x")] { draw(s, "\(out)/icon_\(n).png") }
