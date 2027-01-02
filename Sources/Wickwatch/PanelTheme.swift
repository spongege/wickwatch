import SwiftUI

func ink(_ rgb: UInt32) -> Color {
    Color(.sRGB, red: Double((rgb >> 16) & 255) / 255,
          green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
}

struct PanelPalette {
    let theme: WickwatchTheme
    let paper, card, chrome, border: Color
    let accent, onAccent, selection, motif: Color
    let positive, caution, privacy: Color
    let headerStart, headerEnd: Color
    let cardRadius, controlRadius: CGFloat
    let titleDesign: Font.Design

    init(theme: WickwatchTheme, scheme: ColorScheme) {
        self.theme = theme
        let dark = scheme == .dark
        onAccent = dark ? ink(0x142025) : .white
        switch theme {
        case .classic:
            paper = Color(nsColor: .windowBackgroundColor)
            card = Color(nsColor: .controlBackgroundColor)
            chrome = paper
            border = Color(nsColor: .separatorColor)
            accent = dark ? ink(0x73CFBF) : ink(0x1C6B61)
            selection = card
            motif = ink(0xC78D55)
            positive = .green
            caution = .orange
            privacy = .indigo
            headerStart = ink(0x12242B)
            headerEnd = ink(0x1F3D40)
            cardRadius = 12
            controlRadius = 8
            titleDesign = .rounded
        case .spongeBob:
            paper = dark ? ink(0x102D30) : ink(0xE4F3E9)
            card = dark ? ink(0x163A3E) : ink(0xF8FCED)
            chrome = dark ? ink(0x123539) : ink(0xCDE9DC)
            border = dark ? ink(0x4B7674) : ink(0x89B4A9)
            accent = dark ? ink(0x8CE6D1) : ink(0x11625F)
            selection = dark ? ink(0x235354) : ink(0xC5E8D5)
            motif = dark ? ink(0xF7D769) : ink(0x8A670F)
            positive = dark ? ink(0xA1E3C2) : ink(0x26613D)
            caution = dark ? ink(0xF5C982) : ink(0x824D15)
            privacy = dark ? ink(0x9ACFF8) : ink(0x315B85)
            headerStart = ink(0x0A4249)
            headerEnd = ink(0x187079)
            cardRadius = 17
            controlRadius = 11
            titleDesign = .rounded
        case .onePiece:
            paper = dark ? ink(0x13232D) : ink(0xF2EDDF)
            card = dark ? ink(0x1A313D) : ink(0xFFFCF3)
            chrome = dark ? ink(0x192C35) : ink(0xE9E3D3)
            border = dark ? ink(0x536264) : ink(0xB9AA8A)
            accent = dark ? ink(0x8BD4D9) : ink(0x16576A)
            selection = dark ? ink(0x2A4952) : ink(0xD3E3DF)
            motif = dark ? ink(0xDEB56F) : ink(0x916828)
            positive = dark ? ink(0x8CD8BD) : ink(0x236D59)
            caution = dark ? ink(0xF4CF83) : ink(0x875116)
            privacy = dark ? ink(0xADC5FF) : ink(0x405F96)
            headerStart = ink(0x102D40)
            headerEnd = ink(0x20576A)
            cardRadius = 10
            controlRadius = 8
            titleDesign = .serif
        case .naruto:
            paper = dark ? ink(0x242221) : ink(0xEEE7DB)
            card = dark ? ink(0x302D2A) : ink(0xFCF6E9)
            chrome = dark ? ink(0x2C2826) : ink(0xE7DECF)
            border = dark ? ink(0x66594B) : ink(0xBAA996)
            accent = dark ? ink(0xFFAE84) : ink(0x99452F)
            selection = dark ? ink(0x503730) : ink(0xF0D6C6)
            motif = dark ? ink(0xE98960) : ink(0xA14E34)
            positive = dark ? ink(0xB4CE9A) : ink(0x4E693C)
            caution = dark ? ink(0xEDC785) : ink(0x805518)
            privacy = dark ? ink(0xD1B8E6) : ink(0x6E4B81)
            headerStart = ink(0x242629)
            headerEnd = ink(0x633329)
            cardRadius = 4
            controlRadius = 4
            titleDesign = .default
        case .titan:
            paper = dark ? ink(0x1B2523) : ink(0xE5E7DE)
            card = dark ? ink(0x25312C) : ink(0xF7F6ED)
            chrome = dark ? ink(0x202C27) : ink(0xDAE0D1)
            border = dark ? ink(0x617064) : ink(0xA0AC97)
            accent = dark ? ink(0xB5CC9D) : ink(0x35553F)
            selection = dark ? ink(0x34483B) : ink(0xD7E2CD)
            motif = dark ? ink(0xD2B878) : ink(0x826836)
            positive = dark ? ink(0xADD3B5) : ink(0x356342)
            caution = dark ? ink(0xF1CA87) : ink(0x79501C)
            privacy = dark ? ink(0xABCDEA) : ink(0x365976)
            headerStart = ink(0x172620)
            headerEnd = ink(0x385446)
            cardRadius = 7
            controlRadius = 5
            titleDesign = .serif
        case .bleach:
            paper = dark ? ink(0x211F26) : ink(0xEEEBEB)
            card = dark ? ink(0x2B2930) : ink(0xFFFBF6)
            chrome = dark ? ink(0x26242B) : ink(0xE0DCDD)
            border = dark ? ink(0x685E68) : ink(0xB5AAAC)
            accent = dark ? ink(0xFFAD91) : ink(0x983B32)
            selection = dark ? ink(0x4C3134) : ink(0xF1D9D1)
            motif = dark ? ink(0xE9947F) : ink(0x933C32)
            positive = dark ? ink(0xA7D4BA) : ink(0x3D644F)
            caution = dark ? ink(0xF2CA8B) : ink(0x80591A)
            privacy = dark ? ink(0xC8BFE6) : ink(0x604F82)
            headerStart = ink(0x161720)
            headerEnd = ink(0x37303A)
            cardRadius = 5
            controlRadius = 5
            titleDesign = .serif
        }
    }
}

private struct PanelPaletteKey: EnvironmentKey {
    static let defaultValue = PanelPalette(theme: .classic, scheme: .light)
}

extension EnvironmentValues {
    var panelPalette: PanelPalette {
        get { self[PanelPaletteKey.self] }
        set { self[PanelPaletteKey.self] = newValue }
    }
}

// Vector art is drawn only in visible headers and theme thumbnails. The designs share
// the same coordinate space so compact previews can reuse them without image resources.
struct HeaderIllustration: View {
    let theme: WickwatchTheme

    var body: some View {
        Canvas { context, size in
            let scale = size.height / 100
            guard scale > 0 else { return }
            var drawing = context
            drawing.translateBy(x: size.width - 213 * scale, y: 0)
            drawing.scaleBy(x: scale, y: scale)
            switch theme {
            case .spongeBob: lagoon(in: drawing)
            case .onePiece: seaChart(in: drawing)
            case .naruto: ridgePrint(in: drawing)
            case .titan: ramparts(in: drawing)
            case .bleach: inkMoon(in: drawing)
            case .classic: break
            }
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // Bikini Bottom's flower-shaped sky, reflected light and sandbank.
    private func lagoon(in context: GraphicsContext) {
        let seafoam = ink(0xAAE8D7)
        for (x, y, size) in [(67.0, 32.0, 16.0), (151.0, -1.0, 25.0), (202.0, 55.0, 13.0)] {
            var flower = context
            flower.translateBy(x: x, y: y)
            flower.scaleBy(x: size, y: size)
            var outline = Path()
            // Repeat one rounded petal around the central ring.
            for petal in 0..<5 {
                let a = Double(petal) * .pi * 2 / 5
                func point(_ angle: Double, _ radius: Double) -> CGPoint {
                    CGPoint(x: cos(a + angle) * radius, y: sin(a + angle) * radius)
                }
                if petal == 0 { outline.move(to: point(0, 0.42)) }
                outline.addCurve(to: point(.pi * 2 / 5, 0.42),
                                 control1: point(0.15, 1.23), control2: point(1.10, 1.23))
            }
            outline.closeSubpath()
            outline.addEllipse(in: CGRect(x: -0.17, y: -0.17, width: 0.34, height: 0.34))
            flower.stroke(outline, with: .color(seafoam.opacity(0.55)), lineWidth: 1.15 / size)
        }
        for bubble in [CGRect(x: 109, y: 47, width: 11, height: 11),
                       CGRect(x: 118, y: 39, width: 4, height: 4), CGRect(x: 32, y: 66, width: 7, height: 7)] {
            context.stroke(Path(ellipseIn: bubble), with: .color(seafoam.opacity(0.62)), lineWidth: 0.9)
        }
        var bank = Path()
        bank.move(to: CGPoint(x: 13, y: 101))
        bank.addCurve(to: CGPoint(x: 220, y: 79), control1: CGPoint(x: 66, y: 71), control2: CGPoint(x: 144, y: 106))
        bank.addLine(to: CGPoint(x: 220, y: 103))
        bank.closeSubpath()
        context.fill(bank, with: .color(ink(0xD9CA77).opacity(0.30)))
    }

    private func inkMoon(in context: GraphicsContext) {
        var crescent = Path()
        crescent.move(to: CGPoint(x: 98, y: 2))
        crescent.addQuadCurve(to: CGPoint(x: 196, y: 82), control: CGPoint(x: 83, y: 111))
        crescent.addQuadCurve(to: CGPoint(x: 98, y: 2), control: CGPoint(x: 99, y: 98))
        crescent.closeSubpath()
        context.fill(crescent, with: .color(ink(0xEDE5DA).opacity(0.64)))
        var strokes = Path()
        strokes.move(to: CGPoint(x: 14, y: 104))
        strokes.addLines([CGPoint(x: 191, y: -7), CGPoint(x: 150, y: 29), CGPoint(x: 179, y: 15),
                          CGPoint(x: 57, y: 92), CGPoint(x: 82, y: 71)])
        strokes.closeSubpath()
        context.fill(strokes, with: .color(ink(0xC94E3B).opacity(0.68)))
        var dryBrush = Path()
        for offset in [0, 4, 11] {
            dryBrush.move(to: CGPoint(x: 80 + offset, y: 98))
            dryBrush.addLine(to: CGPoint(x: 202 + offset, y: 16))
        }
        context.stroke(dryBrush, with: .color(ink(0xDDD5CB).opacity(0.43)), lineWidth: 0.7)
    }

    // Three concentric defensive walls above a crenellated limestone parapet.
    private func ramparts(in context: GraphicsContext) {
        let limestone = ink(0xD2D4B7)
        let brass = ink(0xB7A275)
        for (index, radius) in [119, 94, 68].enumerated() {
            let r = CGFloat(radius)
            let rect = CGRect(x: 162 - r, y: 107 - r, width: r * 2, height: r * 2)
            let wall = Path(ellipseIn: rect)
            context.stroke(wall, with: .color(limestone.opacity(0.20)), lineWidth: 4)
            context.stroke(Path(ellipseIn: rect.insetBy(dx: 2, dy: 2)),
                           with: .color(brass.opacity(0.65)), lineWidth: 0.7)
            var bastions = Path()
            for spoke in 0..<12 {
                let angle = (.pi * Double(spoke) / 6) + Double(index) * 0.12
                let dx = CGFloat(cos(angle)), dy = CGFloat(sin(angle))
                let x = 162 + r * dx, y = 107 + r * dy
                bastions.move(to: CGPoint(x: x - dy * 3, y: y + dx * 3))
                bastions.addLine(to: CGPoint(x: x + dx * 4, y: y + dy * 4))
                bastions.addLine(to: CGPoint(x: x + dy * 3, y: y - dx * 3))
            }
            context.stroke(bastions, with: .color(limestone.opacity(0.65)), lineWidth: 0.8)
        }
        var parapet = Path()
        parapet.move(to: CGPoint(x: 32, y: 102))
        for x in stride(from: 32, through: 208, by: 16) {
            let y = CGFloat(98 - (x - 32) / 9)
            parapet.addLine(to: CGPoint(x: CGFloat(x), y: y - 4))
            parapet.addLine(to: CGPoint(x: CGFloat(x + 7), y: y - 5))
            parapet.addLine(to: CGPoint(x: CGFloat(x + 7), y: y - 1))
            parapet.addLine(to: CGPoint(x: CGFloat(x + 16), y: y - 2))
        }
        parapet.addLine(to: CGPoint(x: 224, y: 104))
        parapet.closeSubpath()
        context.fill(parapet, with: .color(ink(0x172A22).opacity(0.85)))
        context.stroke(parapet, with: .color(limestone.opacity(0.48)), lineWidth: 0.7)
    }

    private func seaChart(in context: GraphicsContext) {
        let brass = ink(0xF1D399)
        let center = CGPoint(x: 167, y: 50)
        var compass = Path()
        for radius: CGFloat in [40, 44, 70] {
            compass.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius,
                                          width: 2 * radius, height: 2 * radius))
        }
        for spoke in 0..<12 {
            let angle = Double(spoke) * .pi / 6
            let dx = CGFloat(cos(angle)), dy = CGFloat(sin(angle))
            let full = spoke.isMultiple(of: 3)
            compass.move(to: CGPoint(x: center.x + dx * (full ? 35 : 40), y: center.y + dy * (full ? 35 : 40)))
            compass.addLine(to: CGPoint(x: center.x + dx * (full ? 76 : 45), y: center.y + dy * (full ? 76 : 45)))
        }
        context.stroke(compass, with: .color(brass.opacity(0.50)), lineWidth: 0.7)

        var coast = Path()
        for offset: CGFloat in [0, 5, 11] {
            coast.move(to: CGPoint(x: -22, y: 95 + offset))
            coast.addQuadCurve(to: CGPoint(x: 24, y: 79 + offset), control: CGPoint(x: 6, y: 82 + offset))
            coast.addCurve(to: CGPoint(x: 78, y: 58 + offset),
                           control1: CGPoint(x: 61, y: 77 + offset), control2: CGPoint(x: 45, y: 58 + offset))
            coast.addQuadCurve(to: CGPoint(x: 105, y: 25 + offset), control: CGPoint(x: 101, y: 58 + offset))
            coast.addQuadCurve(to: CGPoint(x: 141, y: -7 + offset), control: CGPoint(x: 118, y: 5 + offset))
        }
        context.stroke(coast, with: .color(ink(0xB4DDDB).opacity(0.32)), lineWidth: 0.7)
        var route = Path()
        route.move(to: CGPoint(x: 37, y: 101))
        route.addQuadCurve(to: CGPoint(x: 114, y: 65), control: CGPoint(x: 69, y: 64))
        route.addQuadCurve(to: CGPoint(x: 167, y: 50), control: CGPoint(x: 147, y: 66))
        context.stroke(route, with: .color(brass.opacity(0.70)), style: StrokeStyle(lineWidth: 1, dash: [2, 4]))
    }

    private func ridgePrint(in context: GraphicsContext) {
        let sun = CGRect(x: 122, y: 6, width: 84, height: 84)
        context.fill(Path(ellipseIn: sun), with: .color(ink(0xBC5B3E).opacity(0.72)))
        context.stroke(Path(ellipseIn: sun.insetBy(dx: -5, dy: -5)),
                       with: .color(ink(0xF8BB97).opacity(0.48)), lineWidth: 0.6)
        var ridge = Path()
        ridge.move(to: CGPoint(x: -14, y: 102))
        ridge.addLines([CGPoint(x: 29, y: 86), CGPoint(x: 47, y: 87), CGPoint(x: 83, y: 62),
                        CGPoint(x: 99, y: 67), CGPoint(x: 134, y: 40), CGPoint(x: 162, y: 63),
                        CGPoint(x: 184, y: 53), CGPoint(x: 220, y: 77), CGPoint(x: 220, y: 103)])
        ridge.closeSubpath()
        context.fill(ridge, with: .color(ink(0x2D2B2A).opacity(0.83)))

        var brush = Path()
        brush.move(to: CGPoint(x: 11, y: 100))
        brush.addLines([CGPoint(x: 67, y: 86), CGPoint(x: 79, y: 86), CGPoint(x: 134, y: 49),
                        CGPoint(x: 108, y: 74), CGPoint(x: 95, y: 79), CGPoint(x: 72, y: 95)])
        brush.closeSubpath()
        context.fill(brush, with: .color(ink(0xD6AF91).opacity(0.28)))
        var mist = Path()
        mist.move(to: CGPoint(x: 58, y: 94))
        mist.addQuadCurve(to: CGPoint(x: 214, y: 84), control: CGPoint(x: 128, y: 76))
        mist.move(to: CGPoint(x: 89, y: 98))
        mist.addQuadCurve(to: CGPoint(x: 214, y: 94), control: CGPoint(x: 141, y: 83))
        context.stroke(mist, with: .color(ink(0xE3BE9D).opacity(0.36)), lineWidth: 0.8)
    }
}

struct ThemeChooser: View {
    @Binding var selection: WickwatchTheme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        PanelCard {
            Text(tr("Interface theme", "界面主题"))
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 7) {
                ForEach(WickwatchTheme.allCases, id: \.self) { theme in
                    let selected = selection == theme
                    let palette = PanelPalette(theme: theme, scheme: scheme)
                    let outline = contrast == .increased ? Color.primary : palette.motif
                    Button {
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) { selection = theme }
                    } label: {
                        VStack(spacing: 0) {
                            ZStack {
                                LinearGradient(colors: [palette.headerStart, palette.headerEnd],
                                               startPoint: .topLeading, endPoint: .bottomTrailing)
                                if theme != .classic { HeaderIllustration(theme: theme) }
                                Lantern(lit: true, theme: theme)
                                    .frame(width: 34, height: 34)
                            }
                            .frame(height: 38)
                            HStack(spacing: 4) {
                                Text(theme.title).lineLimit(1)
                                if selected { Image(systemName: "checkmark").font(.caption2.bold()) }
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(selected ? palette.accent : Color.primary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(palette.card)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: palette.controlRadius))
                        .overlay {
                            RoundedRectangle(cornerRadius: palette.controlRadius)
                                .strokeBorder(selected ? palette.accent : outline, lineWidth: selected ? 2 : 1)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(theme.title)
                    .accessibilityIdentifier("theme-" + theme.rawValue)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }
}

struct CardCornerMark: Shape {
    let theme: WickwatchTheme

    func path(in rect: CGRect) -> Path {
        var path = Path()
        switch theme {
        case .spongeBob:
            path.addEllipse(in: CGRect(x: rect.maxX - 6, y: rect.minY, width: 5, height: 5))
            path.addEllipse(in: CGRect(x: rect.minX + 1, y: rect.maxY - 3.5, width: 2.5, height: 2.5))
        case .bleach:
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.maxX - 3, y: rect.minY))
            path.move(to: CGPoint(x: rect.midX + 2, y: rect.maxY - 1))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + 3))
        case .onePiece:
            // Two brass registration ticks from the printed chart.
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX - 3, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + 3))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        case .naruto:
            for x in [rect.midX, rect.maxX - 1] {
                path.move(to: CGPoint(x: x - 4, y: rect.minY + 4))
                path.addLine(to: CGPoint(x: x, y: rect.minY))
            }
        case .titan:
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY - 1))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.move(to: CGPoint(x: rect.midX - 2, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX + 2, y: rect.minY))
        case .classic: break
        }
        return path
    }
}

struct PanelActionStyle: ViewModifier {
    let palette: PanelPalette

    @ViewBuilder func body(content: Content) -> some View {
        if palette.theme == .classic {
            content.buttonStyle(.borderedProminent)
        } else {
            content.buttonStyle(ThemedActionButton(palette: palette))
        }
    }
}

private struct ThemedActionButton: ButtonStyle {
    let palette: PanelPalette
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(palette.onAccent)
            .padding(.vertical, 7)
            .padding(.horizontal, 8)
            .background {
                RoundedRectangle(cornerRadius: palette.controlRadius, style: .continuous)
                    .fill(palette.accent)
                    .brightness(configuration.isPressed ? -0.10 : 0)
            }
            .contentShape(RoundedRectangle(cornerRadius: palette.controlRadius))
            .opacity(isEnabled ? 1 : 0.48)
    }
}
