import SwiftUI

enum LucideIconType {
    case plus, minus, crosshair, coffee, chevronLeft, chevronRight,
         utensils, x, droplet, shoppingBag, cup, glass
}

struct LucideIcon: View {
    let type: LucideIconType
    var size: CGFloat = 20
    var strokeWidth: CGFloat = 1.75
    var color: Color = .primary

    var body: some View {
        Canvas { ctx, sz in
            let s = sz.width / 24.0
            let style = StrokeStyle(lineWidth: strokeWidth, lineCap: .round, lineJoin: .round)
            drawIcon(in: &ctx, scale: s, style: style)
        }
        .frame(width: size, height: size)
    }

    private func drawIcon(in ctx: inout GraphicsContext, scale s: CGFloat, style: StrokeStyle) {
        switch type {
        case .plus:
            var path = Path()
            path.move(to: pt(12, 5, s)); path.addLine(to: pt(12, 19, s))
            path.move(to: pt(5, 12, s)); path.addLine(to: pt(19, 12, s))
            ctx.stroke(path, with: .color(color), style: style)

        case .minus:
            var path = Path()
            path.move(to: pt(5, 12, s)); path.addLine(to: pt(19, 12, s))
            ctx.stroke(path, with: .color(color), style: style)

        case .crosshair:
            let outer = Path(ellipseIn: CGRect(x: 2*s, y: 2*s, width: 20*s, height: 20*s))
            let inner = Path(ellipseIn: CGRect(x: 8*s, y: 8*s, width: 8*s, height: 8*s))
            ctx.stroke(outer, with: .color(color), style: style)
            ctx.stroke(inner, with: .color(color), style: style)
            var lines = Path()
            lines.move(to: pt(22, 12, s)); lines.addLine(to: pt(18, 12, s))
            lines.move(to: pt(6, 12, s)); lines.addLine(to: pt(2, 12, s))
            lines.move(to: pt(12, 6, s)); lines.addLine(to: pt(12, 2, s))
            lines.move(to: pt(12, 22, s)); lines.addLine(to: pt(12, 18, s))
            ctx.stroke(lines, with: .color(color), style: style)

        case .coffee:
            var cup = Path()
            cup.move(to: pt(4, 8, s))
            cup.addLine(to: pt(4, 17, s))
            cup.addQuadCurve(to: pt(8, 21, s), control: pt(4, 21, s))
            cup.addLine(to: pt(12, 21, s))
            cup.addQuadCurve(to: pt(16, 17, s), control: pt(16, 21, s))
            cup.addLine(to: pt(16, 8, s))
            cup.addLine(to: pt(4, 8, s))
            ctx.stroke(cup, with: .color(color), style: style)
            var handle = Path()
            handle.move(to: pt(16, 10, s))
            handle.addQuadCurve(to: pt(16, 16, s), control: pt(21, 13, s))
            ctx.stroke(handle, with: .color(color), style: style)
            var steam = Path()
            steam.move(to: pt(8, 2, s))
            steam.addQuadCurve(to: pt(8, 6, s), control: pt(6, 4, s))
            steam.move(to: pt(12, 2, s))
            steam.addQuadCurve(to: pt(12, 6, s), control: pt(10, 4, s))
            ctx.stroke(steam, with: .color(color), style: style)

        case .chevronLeft:
            var path = Path()
            path.move(to: pt(15, 18, s))
            path.addLine(to: pt(9, 12, s))
            path.addLine(to: pt(15, 6, s))
            ctx.stroke(path, with: .color(color), style: style)

        case .chevronRight:
            var path = Path()
            path.move(to: pt(9, 18, s))
            path.addLine(to: pt(15, 12, s))
            path.addLine(to: pt(9, 6, s))
            ctx.stroke(path, with: .color(color), style: style)

        case .utensils:
            var fork = Path()
            fork.move(to: pt(5, 2, s))
            fork.addLine(to: pt(5, 10, s))
            fork.addQuadCurve(to: pt(9, 10, s), control: pt(7, 13, s))
            fork.addLine(to: pt(9, 2, s))
            fork.move(to: pt(7, 2, s)); fork.addLine(to: pt(7, 9, s))
            fork.move(to: pt(7, 13, s)); fork.addLine(to: pt(7, 22, s))
            ctx.stroke(fork, with: .color(color), style: style)
            var knife = Path()
            knife.move(to: pt(17, 2, s))
            knife.addQuadCurve(to: pt(17, 12, s), control: pt(13, 7, s))
            knife.addLine(to: pt(17, 22, s))
            ctx.stroke(knife, with: .color(color), style: style)

        case .x:
            var path = Path()
            path.move(to: pt(18, 6, s)); path.addLine(to: pt(6, 18, s))
            path.move(to: pt(6, 6, s)); path.addLine(to: pt(18, 18, s))
            ctx.stroke(path, with: .color(color), style: style)

        case .droplet:
            var path = Path()
            path.move(to: pt(12, 2.5, s))
            path.addCurve(to: pt(5, 15, s), control1: pt(8, 7, s), control2: pt(5, 11, s))
            path.addQuadCurve(to: pt(19, 15, s), control: pt(12, 24, s))
            path.addCurve(to: pt(12, 2.5, s), control1: pt(19, 11, s), control2: pt(16, 7, s))
            ctx.stroke(path, with: .color(color), style: style)

        case .shoppingBag:
            var bag = Path()
            bag.addRoundedRect(in: CGRect(x: 3*s, y: 8*s, width: 18*s, height: 14*s),
                               cornerSize: CGSize(width: 2*s, height: 2*s))
            ctx.stroke(bag, with: .color(color), style: style)
            var handle = Path()
            handle.move(to: pt(8, 8, s))
            handle.addLine(to: pt(8, 6, s))
            handle.addQuadCurve(to: pt(16, 6, s), control: pt(12, 1.5, s))
            handle.addLine(to: pt(16, 8, s))
            ctx.stroke(handle, with: .color(color), style: style)

        case .cup:
            var cup = Path()
            cup.move(to: pt(4, 6, s))
            cup.addLine(to: pt(4, 17, s))
            cup.addQuadCurve(to: pt(14, 17, s), control: pt(9, 22, s))
            cup.addLine(to: pt(14, 6, s))
            cup.addLine(to: pt(4, 6, s))
            ctx.stroke(cup, with: .color(color), style: style)
            var handle = Path()
            handle.move(to: pt(14, 9, s))
            handle.addQuadCurve(to: pt(14, 14, s), control: pt(19, 11.5, s))
            ctx.stroke(handle, with: .color(color), style: style)

        case .glass:
            var path = Path()
            path.move(to: pt(6, 3, s))
            path.addLine(to: pt(18, 3, s))
            path.addLine(to: pt(16, 21, s))
            path.addLine(to: pt(8, 21, s))
            path.addLine(to: pt(6, 3, s))
            ctx.stroke(path, with: .color(color), style: style)
            var level = Path()
            level.move(to: pt(7, 8, s))
            level.addLine(to: pt(17, 8, s))
            ctx.stroke(level, with: .color(color), style: style)
        }
    }

    private func pt(_ x: CGFloat, _ y: CGFloat, _ s: CGFloat) -> CGPoint {
        CGPoint(x: x * s, y: y * s)
    }
}
