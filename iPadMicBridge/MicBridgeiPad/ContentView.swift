import SwiftUI

struct ContentView: View {
    @ObservedObject var sender: MicrophoneSender
    @State private var host = "macmini.local"
    @State private var errorMessage = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("MicBridge")
                .font(.largeTitle.bold())

            Text("把 iPad 麦克风发送到 Mac mini。")
                .foregroundStyle(.secondary)

            TextField("Mac 地址", text: $host)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textFieldStyle(.roundedBorder)

            Text(sender.status)
                .foregroundStyle(sender.isRunning ? .green : .secondary)

            if !errorMessage.isEmpty {
                Text(errorMessage)
                    .foregroundStyle(.red)
            }

            Button {
                toggleSending()
            } label: {
                Text(sender.isRunning ? "停止发送" : "开始发送")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(sender.status == "正在连接 Mac…")

            Text("开始后可以切到 Jump Desktop。请确认 Mac 接收程序正在运行，并已安装 BlackHole 2ch。")
                .font(.footnote)
                .foregroundStyle(.secondary)

            Spacer()
        }
        .padding(28)
    }

    private func toggleSending() {
        if sender.isRunning {
            sender.stop()
            return
        }

        errorMessage = ""
        Task {
            do {
                try await sender.start(host: host)
            } catch {
                errorMessage = error.localizedDescription
                sender.stop()
            }
        }
    }
}
