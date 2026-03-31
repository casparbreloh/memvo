import SwiftUI

struct WaveformView: View {
    let level: CGFloat

    private let barCount = 7
    private let barWidth: CGFloat = 2.5
    private let maxHeight: CGFloat = 16
    private let restHeight: CGFloat = 3
    private let spacing: CGFloat = 2.5

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(0 ..< barCount, id: \.self) { i in
                let variation = barVariation(index: i)
                let height = restHeight + (maxHeight - restHeight) * level * variation
                RoundedRectangle(cornerRadius: barWidth / 2)
                    .fill(.white.opacity(0.9))
                    .frame(width: barWidth, height: height)
                    .animation(.easeOut(duration: 0.08), value: level)
            }
        }
        .frame(height: maxHeight)
    }

    private func barVariation(index: Int) -> CGFloat {
        let pattern: [CGFloat] = [0.6, 0.85, 1.0, 0.7, 0.95, 0.8, 0.65]
        return pattern[index % pattern.count]
    }
}
