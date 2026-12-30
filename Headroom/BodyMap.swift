import HeadroomKit
import SwiftUI

/// A front or back view of the body, drawn from outlines. Points are for the right half of the picture, measured from the
/// middle line, and the other half mirrors them.
enum BodySide: CaseIterable {
    case front, back

    var name: String { self == .front ? "Front" : "Back" }

    static let size = CGSize(width: 190, height: 440)

    /// Every part a muscle has in this view.
    var muscles: [(muscle: Muscle, outline: [CGPoint])] {
        (self == .front ? Self.frontMuscles : Self.backMuscles).map { ($0.0, Self.points($0.1)) }
    }

    /// Head, torso, arm, hand, leg and foot. The torso reaches past the middle so its halves overlap.
    static let silhouette: [[CGPoint]] = [
        [0, 8, 11, 11, 18, 23, 18, 38, 14, 52, 6, 61, 0, 63, -6, 61, -14, 52, -18, 38, -18, 23, -11, 11],
        [-2, 50, 11, 54, 13, 70, 28, 79, 46, 85, 53, 102, 47, 128, 42, 152, 37, 172, 37, 188, 42, 206, 45, 226, 20, 236, -2, 234],
        [36, 83, 52, 86, 63, 98, 66, 122, 70, 148, 76, 170, 80, 196, 83, 220, 74, 222, 66, 198, 58, 178, 53, 158, 48, 134, 42, 110],
        [74, 217, 83, 217, 89, 230, 89, 246, 83, 257, 77, 249, 74, 234],
        [1, 224, 22, 216, 45, 218, 48, 246, 45, 278, 39, 306, 37, 324, 40, 346, 38, 370, 31, 398, 30, 416, 18, 416, 17, 398, 11, 370, 9, 346, 12, 324, 9, 300, 4, 264],
        [17, 408, 30, 408, 37, 424, 34, 433, 18, 433, 14, 424],
    ].map(points)

    private static let frontMuscles: [(Muscle, [Double])] = [
        (.chest, [2, 93, 20, 88, 37, 92, 46, 105, 43, 119, 31, 128, 14, 129, 2, 123]),
        (.shoulders, [39, 86, 52, 88, 61, 98, 64, 114, 59, 122, 52, 114, 47, 100]),
        (.biceps, [51, 121, 59, 126, 65, 134, 69, 150, 66, 164, 59, 160, 53, 144]),
        (.abs, [2, 133, 15, 134, 17, 142, 15, 149, 2, 149]),
        (.abs, [2, 152, 15, 152, 16, 160, 14, 167, 2, 167]),
        (.abs, [2, 170, 14, 170, 15, 178, 13, 185, 2, 185]),
        (.abs, [2, 188, 13, 188, 14, 200, 9, 214, 2, 222]),
        (.abs, [21, 134, 38, 128, 42, 138, 36, 164, 34, 184, 37, 200, 26, 206, 18, 194, 19, 160]),
        (.quads, [26, 226, 42, 222, 45, 246, 42, 278, 36, 304, 29, 309, 25, 284, 22, 252]),
        (.quads, [18, 246, 22, 274, 26, 300, 23, 313, 16, 308, 11, 288, 12, 264]),
        (.calves, [33, 332, 37, 346, 36, 368, 30, 390, 29, 366, 31, 346]),
        (.calves, [13, 334, 17, 348, 19, 370, 19, 388, 13, 368, 11, 348]),
    ]

    private static let backMuscles: [(Muscle, [Double])] = [
        (.back, [1, 62, 9, 64, 13, 76, 28, 83, 38, 88, 26, 97, 16, 118, 7, 140, 1, 148]),
        (.back, [27, 100, 35, 99, 46, 112, 46, 130, 41, 152, 35, 172, 21, 164, 12, 142, 19, 120]),
        (.back, [2, 154, 9, 146, 18, 168, 19, 188, 11, 199, 2, 201]),
        (.shoulders, [42, 87, 53, 89, 61, 98, 64, 114, 58, 118, 48, 109, 37, 96]),
        (.triceps, [51, 118, 61, 121, 66, 134, 69, 150, 65, 164, 58, 158, 53, 142]),
        (.glutes, [2, 208, 15, 201, 33, 198, 43, 214, 44, 234, 31, 246, 12, 246, 2, 238]),
        (.hamstrings, [27, 251, 44, 243, 45, 268, 40, 296, 34, 317, 28, 306, 25, 280]),
        (.hamstrings, [7, 251, 23, 251, 22, 280, 24, 304, 17, 317, 13, 296, 9, 274]),
        (.calves, [27, 331, 34, 333, 39, 348, 37, 368, 31, 386, 26, 372, 25, 350]),
        (.calves, [15, 331, 22, 335, 23, 356, 22, 384, 15, 376, 10, 358, 11, 344]),
    ]

    private static func points(_ values: [Double]) -> [CGPoint] {
        stride(from: 0, to: values.count, by: 2).map { CGPoint(x: values[$0], y: values[$0 + 1]) }
    }
}

extension Path {
    /// A smooth closed curve through the points, on one side of the middle line or mirrored to the other.
    init(bodyOutline points: [CGPoint], mirrored: Bool) {
        let middle = BodySide.size.width / 2
        let p = points.map { CGPoint(x: middle + (mirrored ? -$0.x : $0.x), y: $0.y) }
        self.init()
        move(to: p[0])
        for i in p.indices {
            let a = p[(i + p.count - 1) % p.count], b = p[i], c = p[(i + 1) % p.count], d = p[(i + 2) % p.count]
            // The middle line stays straight, so the two halves meet without a gap.
            if points[i].x < 3, points[(i + 1) % p.count].x < 3 { addLine(to: c); continue }
            addCurve(to: c, control1: CGPoint(x: b.x + (c.x - a.x) / 6, y: b.y + (c.y - a.y) / 6),
                     control2: CGPoint(x: c.x - (d.x - b.x) / 6, y: c.y - (d.y - b.y) / 6))
        }
        closeSubpath()
    }
}

/// One view of the body with each muscle coloured by its fatigue. Tapping picks the nearest muscle.
struct BodyFigure: View {
    let side: BodySide
    let fatigue: [Muscle: Double]
    @Binding var selected: Muscle?

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / BodySide.size.width, y: size.height / BodySide.size.height)
            for mirrored in [false, true] {
                for part in BodySide.silhouette { context.fill(Path(bodyOutline: part, mirrored: mirrored), with: .color(.bodyBase)) }
            }
            for mirrored in [false, true] {
                for (muscle, outline) in side.muscles {
                    let path = Path(bodyOutline: outline, mirrored: mirrored)
                    context.fill(path, with: .color(Fatigue.Level(fatigue[muscle] ?? 0).color))
                    if muscle == selected { context.stroke(path, with: .color(.ink), lineWidth: 2) }
                }
            }
        }
        .aspectRatio(BodySide.size, contentMode: .fit)
        .overlay {
            GeometryReader { space in
                Color.clear.contentShape(.rect).onTapGesture { point in
                    let hit = muscle(at: CGPoint(x: point.x * BodySide.size.width / space.size.width,
                                                 y: point.y * BodySide.size.height / space.size.height))
                    selected = hit == selected ? nil : hit
                }
            }
        }
    }

    /// The muscle under a point, or the closest one within a fingertip of it.
    private func muscle(at point: CGPoint) -> Muscle? {
        let local = CGPoint(x: abs(point.x - BodySide.size.width / 2), y: point.y)
        let middle = CGPoint(x: BodySide.size.width / 2 + local.x, y: local.y)
        if let hit = side.muscles.last(where: { Path(bodyOutline: $0.outline, mirrored: false).contains(middle) }) { return hit.muscle }
        let near = side.muscles.map { part in (part.muscle, part.outline.map { hypot($0.x - local.x, $0.y - local.y) }.min()!) }
            .min { $0.1 < $1.1 }
        return near.flatMap { $0.1 < 24 ? $0.0 : nil }
    }
}
