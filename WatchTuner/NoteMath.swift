import Foundation

/// A single resolved pitch reading: which note it is and how far off (in cents).
struct NoteReading: Equatable {
    let frequency: Double      // smoothed detected frequency, Hz
    let noteName: String       // e.g. "E", "A#"
    let octave: Int            // scientific pitch octave, e.g. 2 for low-E (E2)
    let cents: Double          // deviation from the nearest note, roughly -50...+50
    let midi: Int              // nearest MIDI note number

    var isInTune: Bool { abs(cents) <= 5 }
    var displayName: String { "\(noteName)\(octave)" }
}

/// One string of the guitar in standard tuning.
struct GuitarString: Identifiable, Equatable {
    let id: Int                // 1 = high E ... 6 = low E (kept simple as index)
    let label: String          // "E", "A", "D", "G", "B", "e"
    let frequency: Double      // target frequency, Hz
}

enum NoteMath {
    static let noteNames = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
    static let a4: Double = 440.0

    /// Standard tuning, low-to-high as drawn left-to-right.
    static let standardTuning: [GuitarString] = [
        GuitarString(id: 6, label: "E", frequency: 82.41),   // low E (E2)
        GuitarString(id: 5, label: "A", frequency: 110.00),  // A2
        GuitarString(id: 4, label: "D", frequency: 146.83),  // D3
        GuitarString(id: 3, label: "G", frequency: 196.00),  // G3
        GuitarString(id: 2, label: "B", frequency: 246.94),  // B3
        GuitarString(id: 1, label: "e", frequency: 329.63),  // high E (E4)
    ]

    /// Convert a raw frequency into the nearest note plus cents deviation.
    static func reading(for frequency: Double) -> NoteReading {
        let midiFloat = 69 + 12 * log2(frequency / a4)
        let midi = Int(midiFloat.rounded())
        let nearestFreq = a4 * pow(2, Double(midi - 69) / 12.0)
        let cents = 1200 * log2(frequency / nearestFreq)
        let name = noteNames[((midi % 12) + 12) % 12]
        let octave = midi / 12 - 1
        return NoteReading(frequency: frequency,
                           noteName: name,
                           octave: octave,
                           cents: cents,
                           midi: midi)
    }

    /// Which open string is this frequency closest to (by cents distance)?
    static func closestString(to frequency: Double) -> GuitarString? {
        standardTuning.min { a, b in
            abs(1200 * log2(frequency / a.frequency)) < abs(1200 * log2(frequency / b.frequency))
        }
    }
}
