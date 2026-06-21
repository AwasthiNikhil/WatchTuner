import Foundation

/// Monophonic pitch detection using the YIN algorithm.
///
/// YIN is well suited to guitar because it stays accurate at low frequencies
/// (the low-E string is only ~82 Hz) where naive FFT-bin picking struggles.
struct PitchDetector {
    let sampleRate: Double

    /// Confidence threshold for the cumulative-mean-normalized difference.
    /// Lower = stricter (fewer false positives), higher = more permissive.
    var threshold: Float = 0.15

    /// Search bounds. We only care about guitar fundamentals, so clamp the
    /// range to reject hum (50/60 Hz) and high harmonics / octave errors.
    var minFrequency: Double = 60
    var maxFrequency: Double = 500

    func detect(_ buffer: [Float]) -> Double? {
        let n = buffer.count
        let tauMax = min(n / 2, Int(sampleRate / minFrequency))
        let tauMin = max(2, Int(sampleRate / maxFrequency))
        guard tauMax > tauMin + 1 else { return nil }

        // 1. Difference function d(tau).
        var diff = [Float](repeating: 0, count: tauMax)
        let window = n - tauMax
        guard window > 0 else { return nil }
        for tau in 1..<tauMax {
            var sum: Float = 0
            for j in 0..<window {
                let delta = buffer[j] - buffer[j + tau]
                sum += delta * delta
            }
            diff[tau] = sum
        }

        // 2. Cumulative mean normalized difference d'(tau).
        var cmnd = [Float](repeating: 1, count: tauMax)
        var runningSum: Float = 0
        for tau in 1..<tauMax {
            runningSum += diff[tau]
            cmnd[tau] = runningSum > 0 ? diff[tau] * Float(tau) / runningSum : 1
        }

        // 3. Absolute threshold: first dip below threshold, then walk to its
        //    local minimum.
        var tauEstimate = -1
        var tau = tauMin
        while tau < tauMax {
            if cmnd[tau] < threshold {
                while tau + 1 < tauMax && cmnd[tau + 1] < cmnd[tau] {
                    tau += 1
                }
                tauEstimate = tau
                break
            }
            tau += 1
        }
        guard tauEstimate != -1 else { return nil }

        // 4. Refine with parabolic interpolation around the chosen tau.
        let refined = parabolicInterpolation(cmnd, tauEstimate)
        guard refined > 0 else { return nil }
        return sampleRate / refined
    }

    private func parabolicInterpolation(_ a: [Float], _ tau: Int) -> Double {
        let x0 = tau > 0 ? tau - 1 : tau
        let x2 = tau + 1 < a.count ? tau + 1 : tau
        if x0 == tau { return Double(a[tau] <= a[x2] ? tau : x2) }
        if x2 == tau { return Double(a[tau] <= a[x0] ? tau : x0) }
        let s0 = a[x0], s1 = a[tau], s2 = a[x2]
        let denom = 2 * (2 * s1 - s2 - s0)
        guard denom != 0 else { return Double(tau) }
        return Double(tau) + Double((s2 - s0) / denom)
    }
}
