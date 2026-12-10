import Foundation
import AVFoundation

@MainActor
final class AudioEngine: NSObject, ObservableObject, AVAudioRecorderDelegate {
    static let shared = AudioEngine()

    @Published var isRecording: Bool = false
    @Published var elapsedSeconds: Double = 0

    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    private var activeOutputURL: URL?

    func startVoiceoverRecording() throws -> URL {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
        try session.setActive(true)

        let fileName = "voiceover_\(UUID().uuidString).m4a"
        let outputURL = DraftStore.shared.url(for: fileName)
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44100,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]

        recorder = try AVAudioRecorder(url: outputURL, settings: settings)
        recorder?.delegate = self
        recorder?.record()
        activeOutputURL = outputURL
        isRecording = true
        elapsedSeconds = 0

        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.elapsedSeconds += 0.1
            }
        }
        return outputURL
    }

    func stopVoiceoverRecording() -> (url: URL, duration: Double)? {
        timer?.invalidate()
        timer = nil
        recorder?.stop()
        let duration = elapsedSeconds
        isRecording = false
        guard let url = activeOutputURL else { return nil }
        activeOutputURL = nil
        return (url, max(0.2, duration))
    }
}
