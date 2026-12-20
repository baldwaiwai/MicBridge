# 故障排查

## 一直显示“正在连接 Mac…”

按顺序检查：

1. Mac 接收端是否正在运行。
2. Mac 是否监听 TCP `45454`。
3. iPad 填写的地址是否正确。
4. iPad 和 Mac 是否在同一个局域网。
5. 异地使用时，Tailscale 是否都已连接。
6. Mac 防火墙是否阻止了 incoming 连接。

检查 Mac 端口：

```bash
lsof -nP -iTCP:45454 -sTCP:LISTEN
```

如果端口被旧进程占用，可以先停止旧进程，再重新运行启动脚本。

## Mac 提示找不到 BlackHole 2ch

安装 BlackHole 2ch，然后重新启动 MicBridge 接收端。

安装后可以在“系统设置 → 声音”中确认 BlackHole 2ch 存在。

## 设置音频格式失败，错误码 -10865

这通常表示 Audio Unit 的属性作用域设置不正确。

当前代码使用：

```swift
kAudioUnitScope_Input
```

设置 `kAudioUnitProperty_StreamFormat` 和 `kAudioUnitProperty_SetRenderCallback`。

不要随意把这两个属性改到 Output scope，否则可能再次出现 `-10865`。

## iPad 已连接，但 Mac 没有输入电平

1. 打开“系统设置 → 声音 → 输入”。
2. 确认输入设备是 BlackHole 2ch。
3. 确认 Mac 应用也选择了 BlackHole 2ch。
4. 确认 iPad 上 MicBridge 显示“正在发送麦克风声音”。
5. 确认 iPad 麦克风权限已开启。
6. 对着 iPad 说话，观察 Mac 输入电平。

## 有回声

常见原因是 Mac 的输出也被设置为 BlackHole 2ch。

建议：

- Mac 输出选择 Jump Desktop Audio、Mac mini 扬声器或真实耳机。
- 声音效果播放设备不要选择 BlackHole 2ch。
- 尽量使用耳机，避免麦克风再次录到扬声器声音。

## 切到 Jump Desktop 后没有声音

1. 确认 MicBridge 已经点击“开始发送”。
2. 确认状态显示“正在发送麦克风声音”。
3. 不要强制关闭 MicBridge，只要切到后台即可。
4. 回到 MicBridge，确认没有出现“连接已断开”。

## 异地无法连接

1. 确认 iPad 和 Mac 都打开 Tailscale。
2. 确认登录同一个 Tailscale 账号。
3. 确认两端设备状态为在线。
4. 在 MicBridge 中填写 Mac 的 Tailscale IP。
5. 在 Mac 上测试：

```bash
tailscale ping <iPad-Tailscale-IP>
```

## 延迟较大

1. 确认接收端缓冲上限仍为 100 ms。
2. 测试 Tailscale 延迟。
3. 检查 Mac 应用是否使用 BlackHole 作为输入。
4. 检查目标应用是否有更大的音频缓冲。
5. 如果通过 Jump Desktop 听到自己的声音，Jump Desktop 也会增加延迟。
6. 使用耳机可以减少声学回声和额外等待。

## iPad 提示“不受信任的开发者”

进入：

```text
设置 → 通用 → VPN与设备管理 → Apple Development → 信任
```

然后重新打开 MicBridge。

## 使用 Personal Team 安装后过几天打不开

免费 Personal Team 的签名有效期有限。重新用 Xcode 连接 iPad并 Run 一次即可。

## 接收端编译失败

确认已安装 Xcode Command Line Tools：

```bash
xcode-select --install
```

然后重新双击 `启动Mac接收端.command`。
