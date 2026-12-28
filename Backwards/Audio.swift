import AVFoundation
import Foundation
import Combine

enum AudioError: LocalizedError {
    case permission, failed, empty, tooLong
    var errorDescription: String? {
        switch self {
        case .permission: return "Microphone access is off. Enable it in Settings → Privacy & Security → Microphone."
        case .failed: return "Audio could not be recorded or played. Please try again."
        case .empty: return "That recording is too short. Try speaking for at least half a second."
        case .tooLong: return "This recording is too long."
        }
    }
}

enum AudioReverse {
    static func reverseFrames<T>(_ values: [T], channels: Int) -> [T] {
        guard channels > 0, values.count % channels == 0 else { return values }
        var result: [T] = []
        result.reserveCapacity(values.count)
        for frame in (0..<(values.count / channels)).reversed() {
            result.append(contentsOf: values[(frame * channels)..<((frame + 1) * channels)])
        }
        return result
    }

    static func file(_ source: URL, to destination: URL) throws {
        let input = try AVAudioFile(forReading: source, commonFormat: .pcmFormatFloat32, interleaved: false)
        guard input.length > 0, input.length <= 960_000 else { throw AudioError.tooLong }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: input.processingFormat, frameCapacity: AVAudioFrameCount(input.length)) else { throw AudioError.failed }
        try input.read(into: buffer)
        let frames = Int(buffer.frameLength)
        guard frames > 0, let data = buffer.floatChannelData else { throw AudioError.empty }
        for channel in 0..<Int(buffer.format.channelCount) {
            let samples = data[channel]
            for i in 0..<(frames / 2) {
                let j = frames - 1 - i
                let temp = samples[i]
                samples[i] = samples[j]
                samples[j] = temp
            }
        }
        let output = try AVAudioFile(forWriting: destination, settings: buffer.format.settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        try output.write(from: buffer)
    }
}

@MainActor
final class AudioEngine: NSObject, ObservableObject, AVAudioRecorderDelegate, AVAudioPlayerDelegate {
    @Published private(set) var recording = false
    @Published private(set) var playing = false
    @Published private(set) var elapsed: TimeInterval = 0
    @Published private(set) var level: Float = 0
    private var recorder: AVAudioRecorder?
    private var player: AVAudioPlayer?
    private var timer: Timer?
    private var completion: ((Result<URL, Error>) -> Void)?
    private let session = AVAudioSession.sharedInstance()

    func start(url: URL, completion: @escaping (Result<URL, Error>) -> Void) async throws {
        guard !recording else { throw AudioError.failed }
        let allowed = await AVAudioApplication.requestRecordPermission()
        guard allowed else { throw AudioError.permission }
        try Task.checkCancellation()
        stopPlayback()
        try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
        try session.setActive(true)
        do {
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false
            ]
            let rec = try AVAudioRecorder(url: url, settings: settings)
            rec.delegate = self
            rec.isMeteringEnabled = true
            guard rec.record(forDuration: 15) else { throw AudioError.failed }
            recorder = rec
            self.completion = completion
            recording = true
            elapsed = 0
            timer = Timer.scheduledTimer(withTimeInterval: 0.06, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    guard let self, let rec = self.recorder, self.recording else { return }
                    rec.updateMeters()
                    self.elapsed = rec.currentTime
                    self.level = min(1, max(0, (rec.averagePower(forChannel: 0) + 60) / 60))
                }
            }
        } catch {
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            throw error
        }
    }

    func finishRecording() { recorder?.stop() }

    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        let url = recorder.url
        Task { @MainActor [weak self] in
            guard let self, self.recorder?.url == url else { return }
            let callback = self.completion
            self.cleanupRecording()
            if !flag { callback?(.failure(AudioError.failed)); return }
            do {
                let file = try AVAudioFile(forReading: url)
                guard Double(file.length) / file.fileFormat.sampleRate >= 0.5 else { throw AudioError.empty }
                callback?(.success(url))
            } catch { callback?(.failure(error)) }
        }
    }

    private func cleanupRecording() {
        timer?.invalidate(); timer = nil
        recorder = nil; completion = nil
        recording = false; level = 0
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }

    func cancelRecording() {
        let url = recorder?.url
        completion = nil
        recorder?.delegate = nil
        recorder?.stop()
        if recording { cleanupRecording() }
        if let url { try? FileManager.default.removeItem(at: url) }
    }

    func play(_ url: URL, slow: Bool = false) throws {
        guard !recording else { return }
        stopPlayback()
        try session.setCategory(.playback, mode: .default)
        try session.setActive(true)
        do {
            let p = try AVAudioPlayer(contentsOf: url)
            p.delegate = self
            p.enableRate = true
            p.rate = slow ? 0.7 : 1
            guard p.play() else { throw AudioError.failed }
            player = p; playing = true
        } catch {
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            throw error
        }
    }

    func stopPlayback() {
        guard player != nil else { return }
        player?.delegate = nil
        player?.stop()
        player = nil; playing = false
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        // Ignore completion from a player superseded by another playback.
        let identity = ObjectIdentifier(player)
        Task { @MainActor [weak self] in
            guard let self, let active = self.player, ObjectIdentifier(active) == identity else { return }
            self.stopPlayback()
        }
    }

    func stopAll() { cancelRecording(); stopPlayback() }
}
