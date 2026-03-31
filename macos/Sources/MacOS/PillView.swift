import SwiftUI

enum PillState: Equatable {
    case recording
    case locked
    case processing(String)
    case done
    case error(String)
}

struct PillView: View {
    let state: PillState
    let audioLevel: CGFloat
    let duration: TimeInterval
    var onCancel: (() -> Void)?
    var onStop: (() -> Void)?

    private var appear: AnyTransition {
        .asymmetric(
            insertion: .opacity.animation(.easeIn(duration: 0.04).delay(0.08)),
            removal: .opacity.animation(.easeOut(duration: 0.04))
        )
    }

    var body: some View {
        HStack(spacing: state == .locked ? 8 : 10) {
            if state == .locked {
                PillActionButton(symbol: "xmark") { onCancel?() }
                    .transition(appear)
            }

            if state == .recording || state == .locked {
                WaveformView(level: audioLevel)
                durationText
            }

            if state == .locked {
                PillActionButton(symbol: "checkmark") { onStop?() }
                    .transition(appear)
            }

            if case let .processing(label) = state {
                ProgressView()
                    .controlSize(.mini)
                    .tint(.white)
                    .frame(height: 16)
                    .transition(appear)
                Text(label)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                    .transition(appear)
            }

            if state == .done {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(.green)
                    .frame(height: 16)
                    .transition(appear)
                Text("Pasted")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.8))
                    .transition(appear)
            }

            if case let .error(message) = state {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(.red)
                    .frame(height: 16)
                    .transition(appear)
                Text(message)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.red.opacity(0.9))
                    .lineLimit(2)
                    .transition(appear)
            }
        }
        .padding(.horizontal, state == .locked ? 6 : 12)
        .padding(.vertical, 6)
        .background(
            Capsule()
                .fill(.black.opacity(0.75))
                .background(.ultraThinMaterial.opacity(0.5))
                .clipShape(Capsule())
        )
        .clipShape(Capsule())
        .fixedSize()
        .animation(.easeOut(duration: 0.12), value: state)
    }

    private var durationText: some View {
        Text(formatDuration(duration))
            .font(.system(size: 12, weight: .medium).monospacedDigit())
            .foregroundStyle(.white.opacity(0.7))
    }

    private func formatDuration(_ t: TimeInterval) -> String {
        let mins = Int(t) / 60
        let secs = Int(t) % 60
        return String(format: "%d:%02d", mins, secs)
    }
}

private struct PillActionButton: View {
    let symbol: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.7))
                .frame(width: 20, height: 20)
                .background(isHovered ? Color.white.opacity(0.15) : .clear)
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}
