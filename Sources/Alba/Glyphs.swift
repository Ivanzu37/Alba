import AppKit
import CoreText
import SwiftUI

/// A line of text as one vector outline, so it can be filled, stroked, or cut
/// out of Liquid Glass. Coordinates start at the top left; `baseline` is the
/// distance from the top to the baseline.
nonisolated struct GlyphRun: Equatable {
    let path: Path
    let size: CGSize
    let baseline: CGFloat
    let fontSize: CGFloat

    init(_ text: String, size: CGFloat, weight: NSFont.Weight, tracking: CGFloat = 0) {
        let base = NSFont.systemFont(ofSize: size, weight: weight)
        let font = base.fontDescriptor.withDesign(.serif).flatMap { NSFont(descriptor: $0, size: size) } ?? base
        let attributed = NSAttributedString(string: text, attributes: [.font: font, .kern: tracking])
        let line = CTLineCreateWithAttributedString(attributed)
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        let width = CTLineGetTypographicBounds(line, &ascent, &descent, nil)

        let outline = CGMutablePath()
        for run in CTLineGetGlyphRuns(line) as? [CTRun] ?? [] {
            let runFont = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName] as! CTFont
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var positions = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(), &glyphs)
            CTRunGetPositions(run, CFRange(), &positions)
            for (glyph, position) in zip(glyphs, positions) {
                guard let letter = CTFontCreatePathForGlyph(runFont, glyph, nil) else { continue }
                // Core Text draws upward from the baseline; SwiftUI counts down from the top.
                let place = CGAffineTransform(translationX: position.x, y: ascent).scaledBy(x: 1, y: -1)
                outline.addPath(letter, transform: place)
            }
        }
        path = Path(outline)
        self.size = CGSize(width: ceil(width), height: ceil(ascent + descent))
        baseline = ascent
        fontSize = size
    }
}

nonisolated struct GlyphShape: Shape {
    let path: Path
    func path(in rect: CGRect) -> Path { path }
}

/// Text drawn from its outline in one of the clock styles, with an optional
/// translucent rim that lifts it off busy backgrounds.
struct GlyphLabel: View {
    let run: GlyphRun
    let style: TypeStyle
    let ink: Color
    /// Width of the translucent rim in points, or 0 for none.
    let rim: CGFloat

    var body: some View {
        let shape = GlyphShape(path: run.path)
        let depth = run.fontSize * 0.025
        ZStack(alignment: .topLeading) {
            if rim > 0 {
                shape
                    .stroke(.white.opacity(0.55), style: StrokeStyle(lineWidth: rim, lineJoin: .round))
                    .blur(radius: rim * 0.15)
            }
            switch style {
            case .solid:
                shape.fill(ink)
            case .glass:
                Color.clear
                    .glassEffect(.clear, in: shape)
                    .overlay { shape.stroke(.white.opacity(0.9), lineWidth: max(1, run.fontSize * 0.008)) }
                    .shadow(color: ink.opacity(0.35), radius: depth, y: depth * 0.6)
            case .tinted:
                Color.clear
                    .glassEffect(.regular.tint(ink.opacity(0.85)), in: shape)
                    .shadow(color: ink.opacity(0.3), radius: depth, y: depth * 0.6)
            }
        }
        .frame(width: run.size.width, height: run.size.height, alignment: .topLeading)
        .alignmentGuide(.lastTextBaseline) { _ in run.baseline }
        .alignmentGuide(.firstTextBaseline) { _ in run.baseline }
    }
}
