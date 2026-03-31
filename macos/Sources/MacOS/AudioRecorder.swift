import AVFoundation

@Observable
final class AudioRecorder {
    var currentLevel: CGFloat = 0
    var duration: TimeInterval = 0

    private var engine: AVAudioEngine?
    private var webSocket: URLSessionWebSocketTask?
    private var durationTimer: Timer?
    private var recordingStart: Date?

    private let apiURL: String = Bundle.main.object(forInfoDictionaryKey: "APIBaseURL") as? String
        ?? "ws://localhost:8787"

    func startRecording() {
        currentLevel = 0
        duration = 0

        let engine = AVAudioEngine()
        let inputNode = engine.inputNode
        let format = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: 16000,
            channels: 1,
            interleaved: true
        )!

        let url = URL(string: "\(apiURL)/stt")!
        webSocket = URLSession.shared.webSocketTask(with: url)
        webSocket?.resume()

        let recordingFormat = inputNode.outputFormat(forBus: 0)
        let converter = AVAudioConverter(from: recordingFormat, to: format)!

        inputNode.installTap(onBus: 0, bufferSize: 4096, format: recordingFormat) {
            [weak self] buffer, _ in
            guard let self, let ws = self.webSocket else { return }

            let frameCount = AVAudioFrameCount(
                Double(buffer.frameLength) * 16000.0 / buffer.format.sampleRate
            )
            guard let convertedBuffer = AVAudioPCMBuffer(
                pcmFormat: format, frameCapacity: frameCount
            ) else { return }

            converter.convert(to: convertedBuffer, error: nil) { _, status in
                status.pointee = .haveData
                return buffer
            }

            if let channelData = convertedBuffer.int16ChannelData {
                let data = Data(
                    bytes: channelData[0],
                    count: Int(convertedBuffer.frameLength) * 2
                )
                ws.send(.data(data)) { _ in }
            }

            let power = buffer.floatChannelData?[0]
            if let power {
                var sum: Float = 0
                for i in 0 ..< Int(buffer.frameLength) {
                    sum += power[i] * power[i]
                }
                let rms = sqrt(sum / Float(buffer.frameLength))
                let db = 20 * log10(max(rms, 1e-6))
                let level = max(0, min(1, CGFloat((db + 50) / 50)))
                DispatchQueue.main.async { self.currentLevel = level }
            }
        }

        do {
            try engine.start()
            self.engine = engine
        } catch {
            webSocket?.cancel(with: .normalClosure, reason: nil)
            webSocket = nil
            return
        }

        recordingStart = Date()
        durationTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) {
            [weak self] _ in
            guard let self, let start = self.recordingStart else { return }
            self.duration = Date().timeIntervalSince(start)
        }
    }

    func stopRecording() async throws -> String {
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        invalidateTimers()

        guard let ws = webSocket else { throw NSError(domain: "memvo", code: 1) }

        try await ws.send(.string("{\"type\":\"stop\"}"))

        let message = try await ws.receive()
        ws.cancel(with: .normalClosure, reason: nil)
        webSocket = nil

        switch message {
        case let .string(text):
            struct Response: Decodable {
                let type: String
                let text: String?
                let message: String?
            }
            let response = try JSONDecoder().decode(
                Response.self, from: Data(text.utf8)
            )
            if response.type == "error" {
                throw NSError(
                    domain: "memvo", code: 1,
                    userInfo: [
                        NSLocalizedDescriptionKey: response.message
                            ?? "Transcription failed",
                    ]
                )
            }
            return response.text ?? ""
        default:
            throw NSError(domain: "memvo", code: 1)
        }
    }

    func cancelRecording() {
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        webSocket?.cancel(with: .normalClosure, reason: nil)
        webSocket = nil
        invalidateTimers()
        currentLevel = 0
        duration = 0
    }

    private func invalidateTimers() {
        durationTimer?.invalidate()
        durationTimer = nil
    }
}
