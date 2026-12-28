import SwiftUI

extension Color {
  static let sea = Color(red: 0.33, green: 0.94, blue: 0.76)
  static let ink = Color(red: 0.045, green: 0.097, blue: 0.12)
  static let slate = Color(red: 0.083, green: 0.148, blue: 0.174)
  static let fern = Color(red: 0.01, green: 0.40, blue: 0.33)
}
struct Mark: View {
  var body: some View {
    GeometryReader { g in
      let s = g.size.width
      ZStack {
        RoundedRectangle(cornerRadius: s * 0.23).fill(
          LinearGradient(
            colors: [.sea, Color(red: 0.17, green: 0.78, blue: 0.68)], startPoint: .topLeading,
            endPoint: .bottomTrailing))
        Path { p in
          p.move(to: .init(x: s * 0.19, y: s * 0.19))
          p.addLine(to: .init(x: s * 0.82, y: s * 0.45))
          p.addLine(to: .init(x: s * 0.54, y: s * 0.53))
          p.addLine(to: .init(x: s * 0.43, y: s * 0.82))
          p.closeSubpath()
        }.fill(Color.ink)
        Path { p in
          p.move(to: .init(x: s * 0.63, y: s * 0.63))
          p.addLine(to: .init(x: s * 0.77, y: s * 0.77))
        }.stroke(Color.ink, style: .init(lineWidth: s * 0.094, lineCap: .round))
      }
    }
  }
}
struct RouteArt: View {
  let active: Bool
  let hid: Bool
  var body: some View {
    Canvas { ctx, size in
      let w = size.width
      let h = size.height
      let center = CGPoint(x: w / 2, y: h * 0.47)
      for i in 0..<Int(w / 16) {
        for j in 0..<Int(h / 16) {
          ctx.fill(
            Path(
              ellipseIn: CGRect(
                x: CGFloat(i) * 16 + 7, y: CGFloat(j) * 16 + 6, width: 1.3, height: 1.3)),
            with: .color(.white.opacity(0.11)))
        }
      }
      for i in [36, 54, 74, 98] {
        let r = CGFloat(i)
        ctx.stroke(
          Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)),
          with: .color(.sea.opacity(0.13)), lineWidth: 1)
      }
      var cable = Path()
      cable.move(to: CGPoint(x: w * 0.24, y: center.y))
      cable.addLine(to: CGPoint(x: w * 0.76, y: center.y))
      ctx.stroke(
        cable, with: .color(.sea.opacity(0.8)),
        style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 7]))
      for right in [false, true] {
        let x = w * (right ? 0.76 : 0.24)
        let y = center.y
        let rect = CGRect(x: x - 58, y: y - 42, width: 116, height: 77)
        let lit = right == active
        let edge: Color = lit ? .sea : Color(red: 0.58, green: 0.72, blue: 0.84)
        let glass = Path(roundedRect: rect, cornerRadius: 8)
        ctx.fill(glass, with: .color(.ink))
        ctx.stroke(glass, with: .color(edge), lineWidth: 2.2)
        let screen = Path(roundedRect: rect.insetBy(dx: 5, dy: 5), cornerRadius: 4)
        ctx.fill(
          screen,
          with: .linearGradient(
            Gradient(colors: [edge.opacity(0.43), edge.opacity(0.08)]), startPoint: rect.origin,
            endPoint: CGPoint(x: x + 45, y: y + 31)))
        var layer = ctx
        layer.clip(to: screen)
        for n in 0..<4 {
          var wave = Path()
          let shift = CGFloat(n) * 10
          wave.move(to: CGPoint(x: x - 65, y: y + shift - 5))
          wave.addCurve(
            to: CGPoint(x: x + 64, y: y - 28 + shift),
            control1: CGPoint(x: x - 14, y: y + 38 + shift),
            control2: CGPoint(x: x + 34, y: y - 56 + shift))
          layer.stroke(wave, with: .color(edge.opacity(0.48)), lineWidth: 1.1)
        }
        if !right {
          ctx.fill(
            Path(roundedRect: CGRect(x: x - 6, y: y + 36, width: 12, height: 10), cornerRadius: 1),
            with: .color(edge))
        }
        let foot: CGFloat = right ? 132 : 44
        ctx.fill(
          Path(
            roundedRect: CGRect(x: x - foot / 2, y: y + (right ? 37 : 45), width: foot, height: 4),
            cornerRadius: 2), with: .color(edge))
        if lit {
          ctx.draw(
            Text(Image(systemName: "cursorarrow")).font(.system(size: 25, weight: .bold))
              .foregroundColor(.white), at: CGPoint(x: x - 2, y: y - 6))
        }
        ctx.draw(
          Text(right ? (hid ? "HID HOST" : "RECEIVER") : "SENDER").font(
            .system(size: 10, weight: .bold, design: .monospaced)
          ).foregroundColor(edge), at: CGPoint(x: x, y: y + 66))
      }
      ctx.fill(
        Path(ellipseIn: CGRect(x: center.x - 22, y: center.y - 22, width: 44, height: 44)),
        with: .color(.sea))
      ctx.draw(
        Text(Image(systemName: active ? "arrow.right" : "arrow.left.arrow.right")).font(
          .system(size: 18, weight: .bold)
        ).foregroundColor(.ink), at: center)
    }.background(
      LinearGradient(colors: [.slate, .ink], startPoint: .topLeading, endPoint: .bottomTrailing)
    ).clipShape(RoundedRectangle(cornerRadius: 20))
  }
}
