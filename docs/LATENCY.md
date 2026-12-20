# 延迟测试记录

## 测试目标

MicBridge 的延迟主要来自三部分：

1. iPad 采集缓冲。
2. 网络传输。
3. Mac 接收与 BlackHole 输出。

这份记录用于区分“网络慢”和“音频缓冲积压”。

## 测试环境

- Mac mini
- iPad Pro
- macOS 13+
- iPadOS 17+
- BlackHole 2ch
- Tailscale

## 1. Tailscale 网络延迟

在 Mac 上执行：

```bash
tailscale ping <iPad-Tailscale-IP>
```

典型结果：

```text
pong from ipad via ... in 30ms
```

说明 Tailscale 往返约 30 ms。单独看网络，并不是数百毫秒的主要来源。

## 2. Mac 接收端到 BlackHole 输出

使用临时测试程序：

1. 从 Mac 本地连接接收端。
2. 发送一个已知脉冲音频帧。
3. 通过 BlackHole 录制输出。
4. 计算发送时刻到脉冲出现时刻的时间差。

连续发送 100 帧的三次结果：

| 测试 | 最少延迟 | 最大延迟 | 平均延迟 |
|---|---:|---:|---:|
| 1 | 25.67 ms | 47.00 ms | 37.51 ms |
| 2 | 15.83 ms | 47.83 ms | 34.82 ms |
| 3 | 17.08 ms | 43.75 ms | 29.95 ms |

100 个脉冲全部收到，没有断音。

## 3. 网络突发测试

模拟网络短暂卡顿后，音频帧集中到达：

- 一次发送 16 帧。
- 每帧 20 ms。
- 第一帧和最后一帧包含脉冲。
- 测量两个脉冲分别延迟多久出现。

### 修改前：1 秒缓冲

```text
first_impulse_ms=27.33
last_impulse_ms=327.33
burst_backlog_ms=300.00
```

说明一次 300 ms 的突发，会让最后一段声音延迟约 327 ms。

### 修改后：100 ms 缓冲

```text
first_impulse_ms=105.08
last_impulse_ms=105.08
burst_backlog_ms=0.00
```

过旧的帧被丢弃，最后一段声音约在 105 ms 后出现，不再继续累积。

## 4. 结论

- Tailscale 本身往返约 30 ms，不是主要瓶颈。
- Mac 接收端到 BlackHole 输出通常约 16–48 ms。
- 原来的 1 秒缓冲会在网络突发时造成明显积压。
- 将缓冲上限降到 100 ms 后，突发场景的最坏延迟从约 327 ms 降到约 105 ms。
- 连续发送测试没有出现丢帧或断音。

## 5. 仍然可能感觉慢的地方

MicBridge 之外的环节也会增加延迟：

- Mac 应用的音频缓冲。
- Jump Desktop 把 Mac 声音传回 iPad。
- 会议软件的降噪、回声消除和抖动缓冲。
- 使用外放时，声音经过空气传播也会产生延迟。

如果 MicBridge 已经达到上述水平，但目标应用仍然感觉慢，应继续检查该应用和 Jump Desktop 的音频设置。
