import CoreGraphics

/// Tracés dessinés à la main, repris des SVG du site (web/src/icons.ts), étirés dans un cadre.
enum Shapes {
    /// Mot entouré : ellipse irrégulière (viewBox 100 × 40), à poser sur le cadre du mot agrandi.
    static func circle(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        let p = mapper(rect, viewBox: CGSize(width: 100, height: 40))
        // M8 22 C6 9 40 3 66 5 s30 10 28 19 -30 14 -56 12 S4 30 14 16, en coordonnées absolues.
        path.move(to: p(8, 22))
        path.addCurve(to: p(66, 5), control1: p(6, 9), control2: p(40, 3))
        path.addCurve(to: p(94, 24), control1: p(92, 7), control2: p(96, 15))
        path.addCurve(to: p(38, 36), control1: p(92, 33), control2: p(64, 38))
        path.addCurve(to: p(14, 16), control1: p(12, 34), control2: p(4, 30))
        return path
    }

    /// Mot souligné : trait ondulé (viewBox 100 × 10).
    static func underline(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        let p = mapper(rect, viewBox: CGSize(width: 100, height: 10))
        path.move(to: p(2, 6))
        path.addCurve(to: p(98, 3), control1: p(25, 2), control2: p(50, 8))
        return path
    }

    /// Flèche du Polaroid (viewBox 60 × 50).
    static func arrow(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        let p = mapper(rect, viewBox: CGSize(width: 60, height: 50))
        path.move(to: p(14, 46))
        path.addCurve(to: p(30, 6), control1: p(10, 30), control2: p(16, 16))
        path.move(to: p(19, 8))
        path.addLine(to: p(30, 5))
        path.addLine(to: p(29, 16))
        return path
    }

    static func line(from start: CGPoint, to end: CGPoint) -> CGPath {
        let path = CGMutablePath()
        path.move(to: start)
        path.addLine(to: end)
        return path
    }

    static func rect(_ rect: CGRect, radius: CGFloat = 0) -> CGPath {
        radius > 0 ? CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil) : CGPath(rect: rect, transform: nil)
    }

    private static func mapper(_ rect: CGRect, viewBox: CGSize) -> (CGFloat, CGFloat) -> CGPoint {
        { x, y in
            CGPoint(x: rect.minX + x / viewBox.width * rect.width, y: rect.minY + y / viewBox.height * rect.height)
        }
    }
}
