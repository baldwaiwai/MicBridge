import AVFAudio
import Foundation
import Network

final class MicrophoneSender: NSObject, ObservableObject {
    @Published private(set) var status = "未开始"
    @Published private(set) var isRunning = false

    private var engine: AVAudioEngine?
    private var connection: NWConnection?
    private let networkQueue = DispatchQueue(label: "MicBridgeiPad.network")
    private var sequence: UInt32 = 0

    func start(host: String) async throws {
        let granted = await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { allowed in
                continuation.resume(returning: allowed)
            }
        }
        guard granted else {
            throw NSError(domain: "MicBridgeiPad", code: 1, userInfo: [NSLocalizedDescriptionKey: "麦克风权限未开启。"])
        }

        let cleanHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanHost.isEmpty else {
            throw NSError(domain: "MicBridgeiPad", code: 2, userInfo: [NSLocalizedDescriptionKey: "请输入 Mac 的地址。"])
        }

        status = "正在连接 Mac…"
        try await connect(host: cleanHost)
        try startAudioEngine()
        isRunning = true
        status = "正在发送麦克风声音"
    }

    func stop() {
        connection?.cancel()
        connection = nil
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        sequence = 0
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        isRunning = false
        status = "已停止"
    }

    private func connect(host: String) async throws {
        guard let port = NWEndpoint.Port(rawValue: 45454) else { return }
        let connection = NWConnection(host: NWEndpoint.Host(host), port: port, using: .tcp)
        self.connection = connection

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    connection.stateUpdateHandler = nil
                    continuation.resume()
                case .failed(let error):
                    connection.stateUpdateHandler = nil
                    continuation.resume(throwing: error)
                case .cancelled:
                    connection.stateUpdateHandler = nil
                    continuation.resume(throwing: CancellationError())
                case .waiting(let error):
                    print("等待连接：\(error)")
                default:
                    break
                }
            }
            connection.start(queue: networkQueue)
        }

        connection.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .failed, .cancelled:
                self.stop()
                self.status = "连接已断开，请重新开始"
            default:
                break
            }
        }
    }

    private func startAudioEngine() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(
            .playAndRecord,
            mode: .default,
            options: [.defaultToSpeaker, .allowBluetoothHFP, .mixWithOthers]
        )
        try session.setPreferredSampleRate(48_000)
        try session.setPreferredIOBufferDuration(0.02)
        try session.setActive(true)

        let engine = AVAudioEngine()
        let input = engine.inputNode
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1) else {
            throw NSError(domain: "MicBridgeiPad", code: 3, userInfo: [NSLocalizedDescriptionKey: "无法创建音频格式。"])
        }

        input.installTap(onBus: 0, bufferSize: 960, format: format) { [weak self] buffer, _ in
            self?.send(buffer)
        }
        engine.prepare()
        try engine.start()
        self.engine = engine
    }

    private func send(_ buffer: AVAudioPCMBuffer) {
        guard let connection, let channelData = buffer.floatChannelData?[0] else { return }
        let sampleCount = Int(buffer.frameLength)
        var payload = Data(capacity: sampleCount * 2)

        for index in 0..<sampleCount {
            let sample = max(-1, min(1, channelData[index]))
            var value = Int16(sample * 32_767).littleEndian
            withUnsafeBytes(of: &value) { payload.append(contentsOf: $0) }
        }

        var frame = Data(capacity: 12 + payload.count)
        var magic = UInt32(0x4D425231).bigEndian
        var currentSequence = sequence.bigEndian
        var length = UInt32(payload.count).bigEndian
        withUnsafeBytes(of: &magic) { frame.append(contentsOf: $0) }
        withUnsafeBytes(of: &currentSequence) { frame.append(contentsOf: $0) }
        withUnsafeBytes(of: &length) { frame.append(contentsOf: $0) }
        frame.append(payload)
        sequence &+= 1

        connection.send(content: frame, completion: .contentProcessed { [weak self] error in
            if let error {
                DispatchQueue.main.async {
                    self?.status = "发送失败：\(error.localizedDescription)"
                }
            }
        })
    }
}
