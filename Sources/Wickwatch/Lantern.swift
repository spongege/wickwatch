import SwiftUI

// All lantern geometry is drawn in a 120-point square.
struct Lantern: View {
    var lit: Bool
    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 120
            var c = context
            c.translateBy(x: (size.width - 120 * scale) / 2, y: (size.height - 120 * scale) / 2)
            c.scaleBy(x: scale, y: scale)
            let bronze = Color(red: 0.75, green: 0.50, blue: 0.29)
            let metal = Color(red: 0.17, green: 0.26, blue: 0.26)
            let edge = Color(red: 0.58, green: 0.69, blue: 0.64)
            let amber = Color(red: 1, green: 0.72, blue: 0.29)
            func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> Path {
                Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r)
            }
            func line(_ points: [CGPoint]) -> Path {
                Path { p in p.addLines(points) }
            }
            if lit {
                c.fill(Path(ellipseIn: CGRect(x: 3, y: 3, width: 114, height: 114)),
                       with: .radialGradient(Gradient(colors: [amber.opacity(0.6), amber.opacity(0)]),
                                             center: CGPoint(x: 60, y: 65), startRadius: 6, endRadius: 57))
            }
            var bail = Path()
            bail.move(to: CGPoint(x: 39, y: 37))
            bail.addQuadCurve(to: CGPoint(x: 81, y: 37), control: CGPoint(x: 60, y: -11))
            c.stroke(bail, with: .color(metal), style: StrokeStyle(lineWidth: 7, lineCap: .round))
            c.stroke(bail, with: .color(edge), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            let glass = rect(37, 42, 46, 47, 13)
            c.fill(glass, with: .linearGradient(Gradient(colors: lit ? [.init(red: 1, green: 0.87, blue: 0.53), amber] : [edge, metal]),
                                               startPoint: CGPoint(x: 34, y: 42), endPoint: CGPoint(x: 83, y: 85)))
            c.stroke(glass, with: .color(metal), lineWidth: 3)
            if lit {
                var flame = Path()
                flame.move(to: CGPoint(x: 63, y: 53))
                flame.addQuadCurve(to: CGPoint(x: 53, y: 78), control: CGPoint(x: 45, y: 70))
                flame.addQuadCurve(to: CGPoint(x: 65, y: 77), control: CGPoint(x: 59, y: 84))
                flame.addQuadCurve(to: CGPoint(x: 63, y: 53), control: CGPoint(x: 72, y: 68))
                c.fill(flame, with: .color(.white.opacity(0.96)))
            } else {
                c.stroke(line([.init(x: 53,y: 69), .init(x: 58,y: 72), .init(x: 63,y: 72), .init(x: 68,y: 69)]),
                         with: .color(metal), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            }
            for x: CGFloat in [32, 88] {
                c.stroke(line([.init(x: x,y: 47), .init(x: x + (x < 60 ? -3 : 3),y: 76), .init(x: x,y: 90)]),
                         with: .color(bronze), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            }
            for (x,y,w,h) in [(39,31,42,11),(29,39,62,8),(33,85,54,9),(30,93,60,9)] {
                let band = rect(CGFloat(x),CGFloat(y),CGFloat(w),CGFloat(h),4)
                c.fill(band, with: .color(metal))
                c.stroke(band, with: .color(edge), lineWidth: 1.6)
            }
            c.fill(rect(52,87,16,4,2), with: .color(bronze))
        }.accessibilityHidden(true)
    }
}

struct AppArtwork: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 228)
                .fill(LinearGradient(colors: [.init(red: 0.11,green: 0.25,blue: 0.24), .init(red: 0.04,green: 0.10,blue: 0.13)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            Lantern(lit: true).padding(48)
        }.padding(52).frame(width: 1024, height: 1024)
    }
}

@MainActor
func writeArtwork(to path: String) throws {
    let renderer = ImageRenderer(content: AppArtwork())
    guard let image = renderer.cgImage,
          let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
        throw CocoaError(.fileWriteUnknown)
    }
    try data.write(to: URL(fileURLWithPath: path))
}
