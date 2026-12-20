# 架构说明

## 1. 为什么需要 MicBridge

Jump Desktop 可以把 iPad 变成 Mac mini 的外接显示屏，并转发键鼠操作，但它不会把 iPad 的真实麦克风创建为 Mac 的音频输入设备。

因此，即使 iPad 本身有麦克风，Mac 上的语音输入、录音或会议软件仍然无法直接使用它。

MicBridge 的做法是：

1. iPad App 直接采集麦克风。
2. 通过 TCP 把 PCM 音频发送到 Mac。
3. Mac 接收程序把音频写入 BlackHole 2ch。
4. Mac 应用把 BlackHole 2ch 当作普通麦克风。

## 2. 两个独立方向

```mermaid
sequenceDiagram
    participant iPad
    participant Jump
    participant Mac
    participant App

    iPad->>Jump: 键鼠操作
    Jump->>Mac: 远程控制
    Mac->>Jump: 屏幕画面
    Jump->>iPad: 显示画面

    iPad->>Mac: MicBridge 麦克风音频
    Mac->>App: BlackHole 2ch 虚拟麦克风
    App->>Jump: Mac 应用声音
    Jump->>iPad: 播放声音
```

- **Jump Desktop**：Mac ↔ iPad 的屏幕、键鼠和 Mac 声音。
- **MicBridge**：iPad → Mac 的麦克风声音。

这两条链路互不替代。

## 3. iPad 端

核心文件：`iPadMicBridge/MicBridgeiPad/MicrophoneSender.swift`

### 音频采集

- 使用 `AVAudioEngine`
- 使用 `inputNode` 采集麦克风
- 目标采样率 48 kHz
- 单声道
- `installTap` 缓冲大小为 960 帧，约 20 ms

### 音频会话

使用 `.playAndRecord`，并启用：

- `.defaultToSpeaker`
- `.allowBluetoothHFP`
- `.mixWithOthers`

这样 MicBridge 可以与其他音频程序共存，切到 Jump Desktop 后不会因为音频会话冲突而立即停止。

### 后台运行

`Info.plist` 中配置：

```xml
<key>UIBackgroundModes</key>
<array>
    <string>audio</string>
</array>
```

这表示 App 需要在后台持续处理音频。用户开始发送后，可以切到 Jump Desktop。

### 网络发送

- 使用 Apple Network framework
- `NWConnection`
- TCP
- 目标端口 `45454`

每个音频帧包含：

```text
12-byte header + PCM16 payload
```

头部字段：

| 字段 | 类型 | 字节序 |
|---|---|---|
| Magic | UInt32 | big-endian |
| Sequence | UInt32 | big-endian |
| Payload length | UInt32 | big-endian |

## 4. 网络

### 局域网

iPad 和 Mac 在同一个网络时，可以填写：

- `macmini.local`
- Mac 的局域网 IP

### Tailscale

异地时，在两端安装 Tailscale 并登录同一账号，然后填写 Mac 的 Tailscale IP。

Tailscale 提供加密的虚拟局域网，因此不需要把 MicBridge 端口暴露到公网。

## 5. Mac 接收端

核心文件：`MacReceiver/Sources/MicBridgeReceiver/main.swift`

### 音频设备

程序启动时查找名为 `BlackHole 2ch` 的音频设备。

如果找不到，会直接报错：

```text
找不到音频设备：BlackHole 2ch。请先安装 BlackHole 2ch。
```

### Core Audio 输出

Mac 端使用 HAL Output AudioUnit：

- 输出设备：BlackHole 2ch
- 采样率：48 kHz
- 格式：PCM16
- 声道：立体声
- Render callback 从接收缓冲区读取音频

### 单声道转立体声

iPad 发送的是单声道 PCM16。Mac 接收后，把同一个样本复制到左右声道：

```text
left sample = right sample = iPad mono sample
```

### 缓冲策略

当前接收端最多保留约 100 ms 的立体声 PCM16 数据：

```swift
private let capacity = 19_200
```

计算方式：

```text
48,000 samples/sec × 4 bytes/sample × 0.1 sec = 19,200 bytes
```

如果网络突然抖动，音频帧集中到达，接收端会丢弃过旧的数据，避免声音延迟不断累积。

## 6. 为什么使用 BlackHole

BlackHole 是一个虚拟声卡，它在 macOS 中同时提供：

- 音频输入
- 音频输出

MicBridge 把声音写入 BlackHole 的输出，Mac 应用再从 BlackHole 的输入读取，于是 Mac 应用就把 MicBridge 当成了麦克风。

## 7. 连接生命周期

1. Mac 监听 TCP `45454`。
2. iPad 连接。
3. Mac 接受连接。
4. iPad 发送音频帧。
5. Mac 校验 Magic 和 Payload 长度。
6. Mac 把单声道音频转换为立体声。
7. 音频进入 BlackHole 输出缓冲区。
8. Core Audio Render callback 把音频写入 BlackHole。

当前只允许一个 iPad 连接。新连接建立时，旧连接会被取消。

## 8. 安全边界

MicBridge 的 TCP 协议没有应用层认证。任何能访问 Mac `45454` 端口的设备都可以连接并注入音频。

建议：

- 只在可信局域网使用。
- 异地使用时走 Tailscale。
- 不要把端口映射到公网。
- 不使用时关闭 Mac 接收端。
