import AudioToolbox
import Foundation
import Network

private func check(_ status: OSStatus, _ operation: String) throws {
    guard status == noErr else {
        throw NSError(domain: NSOSStatusErrorDomain, code: Int(status), userInfo: [NSLocalizedDescriptionKey: "\(operation)（错误码 \(status)）"])
    }
}

private func findAudioDevice(named name: String) -> AudioDeviceID? {
    var devicesAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDevices,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain
    )
    var dataSize: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(
        AudioObjectID(kAudioObjectSystemObject),
        &devicesAddress,
        0,
        nil,
        &dataSize
    ) == noErr else {
        return nil
    }

    let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
    var devices = [AudioDeviceID](repeating: 0, count: count)
    guard AudioObjectGetPropertyData(
        AudioObjectID(kAudioObjectSystemObject),
        &devicesAddress,
        0,
        nil,
        &dataSize,
        &devices
    ) == noErr else {
        return nil
    }

    for device in devices {
        var deviceName: CFString = "" as CFString
        var nameSize = UInt32(MemoryLayout<CFString>.size)
        var nameAddress = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = withUnsafeMutableBytes(of: &deviceName) { buffer in
            AudioObjectGetPropertyData(device, &nameAddress, 0, nil, &nameSize, buffer.baseAddress!)
        }
        guard status == noErr else {
            continue
        }
        if (deviceName as String) == name {
            return device
        }
    }
    return nil
}

final class BlackHoleOutput {
    private var audioUnit: AudioUnit?
    private let lock = NSLock()
    private var samples = [UInt8]()
    private var readIndex = 0
    private let capacity = 19_200 // 100 ms of stereo PCM16 at 48 kHz

    init(deviceName: String) throws {
        guard let deviceID = findAudioDevice(named: deviceName) else {
            throw NSError(
                domain: "MicBridgeReceiver",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "找不到音频设备：\(deviceName)。请先安装 BlackHole 2ch。"]
            )
        }

        var description = AudioComponentDescription(
            componentType: kAudioUnitType_Output,
            componentSubType: kAudioUnitSubType_HALOutput,
            componentManufacturer: kAudioUnitManufacturer_Apple,
            componentFlags: 0,
            componentFlagsMask: 0
        )
        guard let component = AudioComponentFindNext(nil, &description) else {
            throw NSError(domain: "MicBridgeReceiver", code: 2, userInfo: [NSLocalizedDescriptionKey: "找不到 HAL 音频输出单元。"])
        }

        var unit: AudioUnit?
        try check(AudioComponentInstanceNew(component, &unit), "创建音频输出单元失败")
        guard let unit else { return }
        audioUnit = unit

        var selectedDevice = deviceID
        try check(
            AudioUnitSetProperty(
                unit,
                kAudioOutputUnitProperty_CurrentDevice,
                kAudioUnitScope_Global,
                0,
                &selectedDevice,
                UInt32(MemoryLayout<AudioDeviceID>.size)
            ),
            "选择 BlackHole 输出设备失败"
        )
        var enableOutput: UInt32 = 1
        try check(
            AudioUnitSetProperty(
                unit,
                kAudioOutputUnitProperty_EnableIO,
                kAudioUnitScope_Output,
                0,
                &enableOutput,
                UInt32(MemoryLayout<UInt32>.size)
            ),
            "启用音频输出失败"
        )

        var format = AudioStreamBasicDescription(
            mSampleRate: 48_000,
            mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked,
            mBytesPerPacket: 4,
            mFramesPerPacket: 1,
            mBytesPerFrame: 4,
            mChannelsPerFrame: 2,
            mBitsPerChannel: 16,
            mReserved: 0
        )
        try check(
            AudioUnitSetProperty(
                unit,
                kAudioUnitProperty_StreamFormat,
                kAudioUnitScope_Input,
                0,
                &format,
                UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
            ),
            "设置音频格式失败"
        )

        var callback = AURenderCallbackStruct(
            inputProc: { context, _, _, _, frameCount, audioBufferList in
                guard let audioBufferList else { return noErr }
                Unmanaged<BlackHoleOutput>.fromOpaque(context).takeUnretainedValue().render(
                    frameCount: frameCount,
                    audioBufferList: audioBufferList
                )
                return noErr
            },
            inputProcRefCon: Unmanaged.passUnretained(self).toOpaque()
        )
        try check(
            AudioUnitSetProperty(
                unit,
                kAudioUnitProperty_SetRenderCallback,
                kAudioUnitScope_Input,
                0,
                &callback,
                UInt32(MemoryLayout<AURenderCallbackStruct>.size)
            ),
            "设置音频渲染回调失败"
        )
        try check(AudioUnitInitialize(unit), "初始化音频单元失败")
        try check(AudioOutputUnitStart(unit), "启动音频输出失败")
    }

    deinit {
        if let audioUnit {
            AudioOutputUnitStop(audioUnit)
            AudioUnitUninitialize(audioUnit)
            AudioComponentInstanceDispose(audioUnit)
        }
    }

    func enqueue(stereoData: Data) {
        lock.lock()
        samples.append(contentsOf: stereoData)
        if samples.count - readIndex > capacity {
            samples.removeFirst(samples.count - readIndex - capacity)
            readIndex = 0
        }
        lock.unlock()
    }

    private func render(frameCount: UInt32, audioBufferList: UnsafeMutablePointer<AudioBufferList>) {
        let bytesNeeded = Int(frameCount) * 4
        lock.lock()
        var sourceIndex = readIndex
        let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)

        for buffer in buffers {
            guard let destination = buffer.mData?.assumingMemoryBound(to: UInt8.self) else { continue }
            let byteCount = min(bytesNeeded, Int(buffer.mDataByteSize))
            for index in 0..<byteCount {
                destination[index] = sourceIndex < samples.count ? samples[sourceIndex] : 0
                sourceIndex += 1
            }
        }

        readIndex = min(sourceIndex, samples.count)
        if readIndex > capacity {
            samples.removeFirst(readIndex)
            readIndex = 0
        }
        lock.unlock()
    }
}

final class Receiver {
    private let output: BlackHoleOutput
    private let networkQueue = DispatchQueue(label: "MicBridgeReceiver.network")
    private var listener: NWListener?
    private var connection: NWConnection?

    init(output: BlackHoleOutput) {
        self.output = output
    }

    func start(port: UInt16) throws {
        guard let listenerPort = NWEndpoint.Port(rawValue: port) else {
            throw NSError(domain: "MicBridgeReceiver", code: 3, userInfo: [NSLocalizedDescriptionKey: "无效端口。"])
        }
        let listener = try NWListener(using: .tcp, on: listenerPort)
        self.listener = listener
        listener.newConnectionHandler = { [weak self] connection in
            self?.accept(connection)
        }
        listener.stateUpdateHandler = { state in
            switch state {
            case .ready:
                print("监听端口 \(port)，等待 iPad 连接")
            case .failed(let error):
                print("监听失败：\(error)")
            default:
                break
            }
        }
        listener.start(queue: networkQueue)
    }

    private func accept(_ connection: NWConnection) {
        self.connection?.cancel()
        self.connection = connection
        print("iPad 已连接")
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                self?.receiveHeader(on: connection)
            case .failed(let error):
                print("连接已断开：\(error)")
            case .cancelled:
                print("连接已取消")
            case .waiting(let error):
                print("等待连接：\(error)")
            default:
                break
            }
        }
        connection.start(queue: networkQueue)
    }

    private func receiveHeader(on connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 12, maximumLength: 12) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let error {
                print("接收数据头失败：\(error)")
                return
            }
            if isComplete {
                print("iPad 已断开")
                return
            }
            guard let data, data.count == 12 else {
                self.receiveHeader(on: connection)
                return
            }

            let magic = data.withUnsafeBytes { UInt32(bigEndian: $0.loadUnaligned(as: UInt32.self)) }
            let length = data.withUnsafeBytes { UInt32(bigEndian: $0.loadUnaligned(fromByteOffset: 8, as: UInt32.self)) }
            guard magic == 0x4D425231, length >= 20, length <= 9_600 else {
                print("收到无效数据帧")
                connection.cancel()
                return
            }
            self.receivePayload(length: Int(length), on: connection)
        }
    }

    private func receivePayload(length: Int, on connection: NWConnection) {
        connection.receive(minimumIncompleteLength: length, maximumLength: length) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let error {
                print("接收音频失败：\(error)")
                return
            }
            if isComplete {
                print("iPad 已断开")
                return
            }
            guard let data, data.count == length, data.count % 2 == 0 else {
                self.receiveHeader(on: connection)
                return
            }

            var stereo = Data(capacity: data.count * 2)
            for offset in stride(from: 0, to: data.count, by: 2) {
                let sample = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: Int16.self) }
                var bits = UInt16(bitPattern: sample).littleEndian
                withUnsafeBytes(of: &bits) { stereo.append(contentsOf: $0) }
                withUnsafeBytes(of: &bits) { stereo.append(contentsOf: $0) }
            }
            self.output.enqueue(stereoData: stereo)
            self.receiveHeader(on: connection)
        }
    }
}

let arguments = CommandLine.arguments
func value(for option: String, fallback: String) -> String {
    guard let index = arguments.firstIndex(of: option), index + 1 < arguments.count else { return fallback }
    return arguments[index + 1]
}

let deviceName = value(for: "--device", fallback: "BlackHole 2ch")
let port = UInt16(value(for: "--port", fallback: "45454")) ?? 45454

do {
    let output = try BlackHoleOutput(deviceName: deviceName)
    let receiver = Receiver(output: output)
    try receiver.start(port: port)
    print("音频输出设备：\(deviceName)")
    dispatchMain()
} catch {
    fputs("启动失败：\(error.localizedDescription)\n", stderr)
    exit(1)
}
