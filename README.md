# MicBridge

让 iPad 的麦克风成为 Mac mini 的麦克风输入。

MicBridge 解决的是一个具体问题：你已经在用 Jump Desktop 把 iPad 当作 Mac mini 的外接显示屏和键鼠，但 Jump Desktop 不会把 iPad 的真实麦克风送到 Mac。MicBridge 在 iPad 上采集麦克风，通过网络发送到 Mac，再写入 BlackHole 2ch，让 Mac 应用像使用普通麦克风一样使用它。

> MicBridge 不替代 Jump Desktop。Jump Desktop 继续负责屏幕、键鼠和 Mac → iPad 的声音；MicBridge 只负责 iPad → Mac 的麦克风声音。

## 功能

- iPad 麦克风实时发送到 Mac
- 支持局域网和 Tailscale 异地网络
- iPad 切到后台后继续录音和发送
- Mac 端自动编译并启动接收程序
- 使用 BlackHole 2ch 作为虚拟麦克风
- 不依赖 SonoBus
- 音频不经过云端服务器
- 接收端限制缓冲上限，避免网络抖动造成声音越积越晚

## 整体链路

```mermaid
flowchart LR
    A[iPad 麦克风] --> B[MicBridge iPad App]
    B -->|TCP 45454<br/>PCM16 48 kHz| C{网络}
    C -->|局域网| D[MicBridge Mac 接收端]
    C -->|Tailscale| D
    D --> E[BlackHole 2ch]
    E --> F[Mac 应用<br/>语音输入 / 录音 / 会议]

    G[Jump Desktop] -->|屏幕 / 键鼠 / Mac 声音| H[iPad]
    F --> G
```

实际使用时，iPad 上通常同时运行两个程序：

1. **Jump Desktop**：显示和操作 Mac mini。
2. **MicBridge**：把 iPad 麦克风送到 Mac mini。

## 项目结构

```text
MicBridge/
├── README.md
├── .gitignore
├── 启动Mac接收端.command
├── MacReceiver/
│   ├── Package.swift
│   └── Sources/
│       └── MicBridgeReceiver/
│           └── main.swift
├── iPadMicBridge/
│   ├── MicBridgeiPad.xcodeproj/
│   └── MicBridgeiPad/
│       ├── MicBridgeiPadApp.swift
│       ├── ContentView.swift
│       ├── MicrophoneSender.swift
│       └── Info.plist
└── docs/
    ├── ARCHITECTURE.md
    ├── LATENCY.md
    └── TROUBLESHOOTING.md
```

## 环境要求

### Mac mini

- macOS 13 或更高版本
- Xcode Command Line Tools（启动脚本使用 `swiftc` 编译）
- [BlackHole 2ch](https://existential.audio/blackhole/) 虚拟声卡
- Jump Desktop Mac 端
- 异地使用时需要安装 Tailscale

### iPad

- iPadOS 17 或更高版本
- Jump Desktop iPad 端
- 从源码安装 MicBridge 时需要 Xcode 和 Apple 开发者账号
- 异地使用时需要安装 Tailscale

## 快速开始

### 1. 安装 BlackHole

在 Mac 上安装 BlackHole 2ch。安装后可以在“系统设置 → 声音”中看到它。

### 2. 启动 Mac 接收端

双击项目根目录的：

```text
启动Mac接收端.command
```

如果双击没有反应，可能是下载后脚本失去了可执行权限。在项目根目录打开终端，运行一次下面这行命令，再重新双击：

```bash
chmod +x 启动Mac接收端.command
```

脚本会：

1. 进入 `MacReceiver` 目录。
2. 使用 `swiftc` 编译接收程序。
3. 启动接收程序。
4. 监听 TCP 端口 `45454`。

如果第一次运行提示找不到 `swiftc`，先安装 Xcode Command Line Tools：

```bash
xcode-select --install
```

### 3. 设置 Mac 声音

打开“系统设置 → 声音”，建议设置为：

| 项目 | 推荐值 |
|---|---|
| 输入 | BlackHole 2ch |
| 输出 | Jump Desktop Audio、Mac mini 扬声器或其他真实输出设备 |
| 声音效果播放设备 | 不要选择 BlackHole 2ch |

原因：BlackHole 2ch 在这里是“虚拟麦克风”。如果把系统声音也播放到 BlackHole，提示音或应用声音可能被重新送回麦克风，造成回声。

### 4. 安装 iPad App

1. 用 Xcode 打开 `iPadMicBridge/MicBridgeiPad.xcodeproj`。
2. 在 Signing & Capabilities 中选择你的开发团队。
3. 如果 `com.example.MicBridgeiPad` 与已有 App 冲突，修改 Bundle Identifier。
4. 连接 iPad，选择目标设备，点击 Run。
5. 如果 iPad 提示“不受信任的开发者”，进入：
   `设置 → 通用 → VPN与设备管理 → Apple Development → 信任`

> 使用免费 Personal Team 签名时，App 可能在一段时间后失效，需要重新用 Xcode 安装。

### 5. 连接并发送麦克风

1. 确认 Mac 接收端正在运行。
2. 在 iPad 上打开 MicBridge。
3. 在“Mac 地址”中填写：
   - 局域网：`macmini.local` 或 Mac 的局域网 IP
   - Tailscale：Mac 的 Tailscale IP
4. 点击“开始发送”。
5. 看到“正在发送麦克风声音”后，切到 Jump Desktop 使用 Mac。
6. 在 Mac 应用中选择 BlackHole 2ch 作为麦克风输入。

iPad 的 `UIBackgroundModes = audio` 已开启，因此开始发送后可以切到 Jump Desktop，不需要一直停留在 MicBridge 界面。

## 异地使用：Tailscale

如果 iPad 和 Mac 不在同一个局域网：

1. 在 iPad 和 Mac 上安装 Tailscale。
2. 登录同一个 Tailscale 账号。
3. 确认两台设备都已连接。
4. 在 MicBridge 中填写 Mac 的 Tailscale IP，而不是局域网 IP。

可以在 Mac 上测试：

```bash
tailscale ping <iPad-Tailscale-IP>
```

Tailscale 会加密两台设备之间的网络流量。建议只通过 Tailscale 或可信局域网使用 MicBridge，不要把 TCP `45454` 直接暴露到公网。

## 音频格式

- 采样率：48 kHz
- 采集声道：单声道
- 格式：PCM16 little-endian
- 传输：TCP
- 端口：45454
- 大约码率：96 KB/s
- Mac 输出：复制为立体声 PCM16，写入 BlackHole 2ch

数据帧格式：

| 字段 | 长度 | 说明 |
|---|---:|---|
| Magic | 4 bytes | `0x4D425231`，big-endian |
| Sequence | 4 bytes | 帧序号，big-endian |
| Payload length | 4 bytes | 音频数据长度，big-endian |
| Payload | 可变 | PCM16 单声道音频 |

接收端只接受长度在 20–9600 bytes 之间的音频帧。

## 延迟表现

MicBridge 本身不是零延迟。根据实测：

- Tailscale 往返延迟约 30 ms。
- Mac 接收端到 BlackHole 输出约 16–48 ms。
- 接收端缓冲上限设置为 100 ms，避免网络突发时积压到 1 秒。

详细测试数据见 [docs/LATENCY.md](docs/LATENCY.md)。

如果你仍然觉得延迟很大，常见原因不在 MicBridge，而在：

- Mac 应用自身的音频缓冲。
- Jump Desktop 把 Mac 声音传回 iPad 时的延迟。
- 会议软件的回声消除、降噪和网络传输。
- 耳机外放造成的声学延迟。

## 安全与隐私

- MicBridge 不包含账号、云端服务或第三方分析。
- 麦克风音频只在 iPad 和 Mac 之间传输。
- TCP 协议本身没有应用层认证。
- 推荐在可信局域网或 Tailscale 网络中使用。
- 不要将端口 `45454` 直接映射到公网。

## 已知限制

- 同时只支持一个 iPad 连接；新连接会断开旧连接。
- 需要手动填写 Mac 地址，没有自动发现。
- Mac 接收端是命令行程序，没有菜单栏界面。
- 使用原始 PCM，流量比 Opus 等压缩格式大。
- 不提供预签名 IPA，需要自行用 Xcode 安装。
- 仍然需要 Jump Desktop 来完成远程显示和操作。

## 故障排查

先看 [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md)。

常见问题：

- 一直显示“正在连接 Mac…”
- Mac 提示找不到 BlackHole 2ch
- iPad 已连接但 Mac 没有输入电平
- 有回声
- 切到 Jump Desktop 后没有声音
- 延迟较大

## 许可证

本项目使用 [MIT License](LICENSE)。

## 从源码构建

### Mac 接收端

```bash
cd MacReceiver
swift run MicBridgeReceiver
```

也可以直接编译：

```bash
swiftc -O Sources/MicBridgeReceiver/main.swift -o MicBridgeReceiver
./MicBridgeReceiver
```

### iPad App

```bash
open iPadMicBridge/MicBridgeiPad.xcodeproj
```

然后在 Xcode 中选择开发团队和目标 iPad。

## 撤销接收端缓冲改动

当前接收端缓冲上限是 100 ms，位于：

```text
MacReceiver/Sources/MicBridgeReceiver/main.swift
```

搜索：

```swift
private let capacity = 19_200
```

如果希望恢复为约 1 秒缓冲，可以改回：

```swift
private let capacity = 48_000 * 4
```

但网络突发时可能再次出现数百毫秒的积压延迟。
