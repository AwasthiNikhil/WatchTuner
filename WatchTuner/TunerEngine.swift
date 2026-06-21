import Foundation
import AVFoundation
import Combine
import WatchKit

/// Owns the audio session + engine, pulls mic buffers, runs pitch detection on
/// a background queue, and publishes results for SwiftUI to render.
final class TunerEngine: ObservableObject {
    @Published var isRunning = false
    @Published var permissionDenied = false
    @Published var hasSignal = false
    @Published var reading: NoteReading?
    @Published var nearestString: GuitarString?
    @Published var level: Float = 0     // 0...1-ish RMS, for a "listening" meter

    private let engine = AVAudioEngine()
    private var detector: PitchDetector?
    private let analysisQueue = DispatchQueue(label: "com.tripcart.WatchTuner.analysis")

    private var ring = [Float]()
    private let windowSize = 2048           // ~43ms @48kHz; ≥2 periods of low-E
    private var smoothedFreq: Double = 0

    /// Haptic edge-detection state. We only buzz when the note *enters* the
    /// in-tune band, and require it to drift clearly out (hysteresis) before we
    /// arm the next buzz — otherwise cents hovering near ±5 would chatter.
    private var armedForHaptic = true
    private let inTuneCents: Double = 5
    private let rearmCents: Double = 12

    /// Below this RMS we treat the input as silence and show the idle state.
    private let signalFloor: Float = 0.015

    // MARK: - Lifecycle

    func start() {
        requestPermission { [weak self] granted in
            guard let self else { return }
            guard granted else {
                self.permissionDenied = true
                return
            }
            self.permissionDenied = false
            do {
                try self.beginCapture()
            } catch {
                print("TunerEngine start failed: \(error)")
            }
        }
    }

    func stop() {
        guard isRunning else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        isRunning = false
        hasSignal = false
        reading = nil
        nearestString = nil
        ring.removeAll()
        smoothedFreq = 0
        armedForHaptic = true
    }

    // MARK: - Setup

    private func requestPermission(_ completion: @escaping (Bool) -> Void) {
        let done: (Bool) -> Void = { granted in
            DispatchQueue.main.async { completion(granted) }
        }
        if #available(watchOS 11.0, *) {
            AVAudioApplication.requestRecordPermission(completionHandler: done)
        } else {
            AVAudioSession.sharedInstance().requestRecordPermission(done)
        }
    }

    private func beginCapture() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .measurement, options: [])
        try session.setActive(true, options: [])

        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        detector = PitchDetector(sampleRate: format.sampleRate)

        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            self?.handle(buffer)
        }

        engine.prepare()
        try engine.start()
        DispatchQueue.main.async { self.isRunning = true }
    }

    // MARK: - Audio processing

    /// Called on a real-time audio thread. Copy out the samples and hand off.
    private func handle(_ buffer: AVAudioPCMBuffer) {
        guard let channel = buffer.floatChannelData?[0] else { return }
        let count = Int(buffer.frameLength)
        guard count > 0 else { return }
        let samples = Array(UnsafeBufferPointer(start: channel, count: count))
        analysisQueue.async { [weak self] in
            self?.analyze(samples)
        }
    }

    private func analyze(_ samples: [Float]) {
        ring.append(contentsOf: samples)
        if ring.count > windowSize {
            ring.removeFirst(ring.count - windowSize)
        }
        guard ring.count == windowSize else { return }

        let window = ring
        var sumSquares: Float = 0
        for s in window { sumSquares += s * s }
        let rms = (sumSquares / Float(windowSize)).squareRoot()
        let loud = rms >= signalFloor

        let detected: Double? = loud ? detector?.detect(window) : nil

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.level = min(1, rms * 8)
            self.hasSignal = loud

            guard loud, let freq = detected, freq > 0 else {
                if !loud {
                    self.reading = nil
                    self.nearestString = nil
                    self.smoothedFreq = 0
                    self.armedForHaptic = true
                }
                return
            }

            // Exponential smoothing tames needle jitter without lagging much.
            self.smoothedFreq = self.smoothedFreq == 0
                ? freq
                : self.smoothedFreq * 0.7 + freq * 0.3

            let reading = NoteMath.reading(for: self.smoothedFreq)
            self.reading = reading
            self.nearestString = NoteMath.closestString(to: self.smoothedFreq)

            let magnitude = abs(reading.cents)
            if magnitude <= self.inTuneCents, self.armedForHaptic {
                WKInterfaceDevice.current().play(.success)
                self.armedForHaptic = false
            } else if magnitude > self.rearmCents {
                self.armedForHaptic = true
            }
        }
    }
}
