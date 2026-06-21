import SwiftUI

struct ContentView: View {
    @StateObject private var tuner = TunerEngine()

    var body: some View {
        Group {
            if tuner.permissionDenied {
                PermissionView()
            } else if let reading = tuner.reading, tuner.hasSignal {
                TunerDisplay(reading: reading, nearestString: tuner.nearestString)
            } else {
                ListeningView(level: tuner.level)
            }
        }
        .onAppear { tuner.start() }
        .onDisappear { tuner.stop() }
    }
}

// MARK: - Main tuner readout

private struct TunerDisplay: View {
    let reading: NoteReading
    let nearestString: GuitarString?

    private var tint: Color { reading.isInTune ? .green : .orange }

    var body: some View {
        VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(reading.noteName)
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .foregroundStyle(tint)
                Text("\(reading.octave)")
                    .font(.system(size: 18, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            }

            CentsGauge(cents: reading.cents, inTune: reading.isInTune)

            Text(String(format: "%.1f Hz", reading.frequency))
                .font(.system(.caption2, design: .monospaced))
                .foregroundStyle(.secondary)

            StringRow(active: nearestString, inTune: reading.isInTune)
        }
        .padding(.horizontal, 6)
    }
}

// MARK: - Cents needle gauge

private struct CentsGauge: View {
    let cents: Double          // expected ~ -50...+50
    let inTune: Bool

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let clamped = max(-50, min(50, cents))
            let x = width / 2 + CGFloat(clamped / 50) * (width / 2 - 8)

            ZStack(alignment: .leading) {
                // Track
                Capsule()
                    .fill(.gray.opacity(0.25))
                    .frame(height: 6)
                // Center "in tune" target
                Rectangle()
                    .fill(.green.opacity(0.6))
                    .frame(width: 2, height: 16)
                    .position(x: width / 2, y: geo.size.height / 2)
                // Moving indicator
                Circle()
                    .fill(inTune ? Color.green : Color.orange)
                    .frame(width: 14, height: 14)
                    .position(x: x, y: geo.size.height / 2)
                    .animation(.easeOut(duration: 0.08), value: cents)
            }
        }
        .frame(height: 18)
        .overlay(alignment: .bottom) {
            HStack {
                Text("♭").foregroundStyle(.secondary)
                Spacer()
                Text(centsLabel).foregroundStyle(inTune ? .green : .secondary)
                Spacer()
                Text("♯").foregroundStyle(.secondary)
            }
            .font(.system(size: 11, weight: .semibold))
            .offset(y: 14)
        }
        .padding(.bottom, 12)
    }

    private var centsLabel: String {
        inTune ? "in tune" : String(format: "%+.0f¢", cents)
    }
}

// MARK: - Guitar string row

private struct StringRow: View {
    let active: GuitarString?
    let inTune: Bool

    var body: some View {
        HStack(spacing: 4) {
            ForEach(NoteMath.standardTuning) { string in
                let isActive = string.id == active?.id
                Text(string.label)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .frame(width: 18, height: 22)
                    .background(
                        Capsule().fill(
                            isActive
                                ? (inTune ? Color.green : Color.orange).opacity(0.85)
                                : Color.gray.opacity(0.2)
                        )
                    )
                    .foregroundStyle(isActive ? .black : .secondary)
            }
        }
    }
}

// MARK: - Idle / listening state

private struct ListeningView: View {
    let level: Float

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "guitars")
                .font(.system(size: 30))
                .foregroundStyle(.secondary)
            Text("Pluck a string")
                .font(.headline)
            Capsule()
                .fill(.green.opacity(0.7))
                .frame(width: max(8, CGFloat(level) * 80), height: 4)
                .animation(.easeOut(duration: 0.1), value: level)
        }
    }
}

// MARK: - Permission denied

private struct PermissionView: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "mic.slash")
                .font(.system(size: 28))
                .foregroundStyle(.red)
            Text("Microphone access needed")
                .font(.footnote)
                .multilineTextAlignment(.center)
            Text("Enable it in Settings › Privacy")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
    }
}

#Preview {
    ContentView()
}
