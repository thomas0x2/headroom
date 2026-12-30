import HeadroomKit
import SwiftUI

/// Weekly sets drawn as plates on a barbell sleeve. The collar marks the limit, and the empty sleeve before it is headroom.
struct SleeveBar: View {
    var done: Double
    var planned: Double
    var limit: Double
    /// Sets that fit across the full width. Use the same value for bars that are read together.
    var scale: Double = 26

    var body: some View {
        Canvas { context, size in
            let unit = size.width / scale
            let middle = size.height / 2
            let total = done + planned
            context.fill(Path(CGRect(x: 0, y: middle - 2, width: size.width, height: 4)), with: .color(.shaft))

            var x = 0.0
            while x < total - 0.01 {
                let width = min(1, total - x)
                let height = size.height * 0.74
                let rect = CGRect(x: x * unit + 0.75, y: middle - height / 2, width: max(1.5, width * unit - 1.5), height: height)
                let plate = Path(roundedRect: rect, cornerRadius: min(2.5, rect.width / 2))
                let color: Color = x >= limit ? .plateRed : .plateBlue
                if x < done - 0.01 {
                    context.fill(plate, with: .color(color))
                } else {
                    context.fill(plate, with: .color(.surface))
                    context.stroke(plate, with: .color(color), lineWidth: 1.5)
                }
                x += width
            }
            let collar = CGRect(x: min(size.width - 5, limit * unit + 1), y: 0, width: 5, height: size.height)
            context.fill(Path(roundedRect: collar, cornerRadius: 1.5), with: .color(.ink))
        }
        .frame(height: 30)
        .accessibilityHidden(true)
    }
}

struct MuscleBar: View {
    let muscle: Muscle
    var done: Double
    var planned: Double
    var limit: RecoveryLimit
    var caption: String?

    var body: some View {
        let room = Double(limit.ceiling) - done - planned
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(muscle.name).font(.headline).foregroundStyle(Color.ink)
                Spacer()
                Text("\((done + planned).formatted(.number.precision(.fractionLength(0...1)))) of \(limit.ceiling)")
                    .font(.figure).foregroundStyle(room < 0 ? Color.plateRed : .ink)
            }
            SleeveBar(done: done, planned: planned, limit: Double(limit.ceiling))
            if let caption { Text(caption).font(.footnote).foregroundStyle(Color.steel) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(muscle.name): \(setCount(done)) done, \(setCount(planned)) planned, limit \(limit.ceiling). \(caption ?? "")")
    }
}
