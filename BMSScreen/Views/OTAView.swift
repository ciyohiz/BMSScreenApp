import SwiftUI
import UniformTypeIdentifiers

struct OTAView: View {
    @EnvironmentObject private var central: BLECentral
    @ObservedObject var updater: SUOTAUpdater

    @State private var showPicker = false
    @State private var firmware: FirmwareFile?
    @State private var errorText = ""

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("连接状态")) {
                    HStack {
                        Text(central.isConnected ? "已连接 \(central.connectedName)" : "未连接，先去「设备」页连上")
                            .foregroundColor(central.isConnected ? .primary : .secondary)
                        Spacer()
                        Text("可写 \(central.writeLimit)B")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                }

                Section(header: Text("固件文件"),
                        footer: Text("只推 fw_image_1*.img。整包 fw_multi_part_spi.bin 是整片烧录镜像，不能用这里推。")) {
                    Button(firmware == nil ? "选择固件文件" : "重新选择") {
                        showPicker = true
                    }
                    if let firmware = firmware {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(firmware.name)
                            Text("\(firmware.sizeText) · \(firmware.data.count) B · \(firmware.blockCount(chunk: chunkSize)) 块")
                                .font(.footnote)
                                .foregroundColor(.secondary)
                            Text(String(format: "文件头 %@ · 尾部 XOR 0x%02X",
                                        firmware.hasValidMagic ? "70 51 ✓" : "不是 70 51 ✗",
                                        firmware.xorByte))
                                .font(.footnote)
                                .foregroundColor(firmware.hasValidMagic ? .secondary : .red)
                        }
                        if !firmware.isImgFile {
                            Text("扩展名不是 .img，确认这是 SUOTA 镜像")
                                .font(.footnote)
                                .foregroundColor(.orange)
                        }
                        if firmware.isSuspicious {
                            Text("大小或文件头看着不对，发之前再核对一下")
                                .font(.footnote)
                                .foregroundColor(.orange)
                        }
                    }
                    if !errorText.isEmpty {
                        Text(errorText)
                            .font(.footnote)
                            .foregroundColor(.red)
                    }
                }

                Section(header: Text("进度")) {
                    HStack {
                        Text(updater.phase.rawValue)
                            .font(.headline)
                        Spacer()
                        Text(String(format: "%.0f%%", updater.progress * 100))
                            .font(.headline)
                    }
                    ProgressView(value: min(max(updater.progress, 0), 1))
                    if updater.totalBytes > 0 {
                        Text("\(updater.sentBytes) / \(updater.totalBytes) B（含尾部 XOR）　\(updater.speedText)")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                    Text(updater.message)
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }

                Section {
                    if updater.isRunning {
                        Button("取消升级") {
                            updater.cancel()
                        }
                        .foregroundColor(.red)
                    } else {
                        Button("开始升级") {
                            startUpload()
                        }
                        .disabled(!central.isConnected || firmware == nil)
                    }
                }

                Section(header: Text("这次升级会做什么"),
                        footer: Text("顺序：写 SPI 引脚映射 0x05060300 → 等 1.8 秒让屏幕断电池熄屏 → 请求写入 SPI flash bank 0 → 分块传输 → 结束并校验 CRC。屏幕约 1.5 秒后自动重启。")) {
                    Text("每块 \(chunkSize) 字节，使用系统协商的 MTU")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                    Text("失败时会尝试退出 SUOTA 服务，把面板还给固件；旧镜像仍保留")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
            }
            .listStyle(GroupedListStyle())
            .navigationTitle("固件升级")
            .sheet(isPresented: $showPicker) {
                FirmwarePicker { url in
                    load(url)
                }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private var chunkSize: Int {
        return min(SUOTAProfile().maxChunk, max(20, central.writeLimit))
    }

    private func load(_ url: URL) {
        errorText = ""
        do {
            let file = try FirmwareFile.load(url: url)
            firmware = file
            central.log.add("已选固件 \(file.name)，\(file.data.count) B，XOR 0x\(String(format: "%02X", file.xorByte))")
        } catch {
            errorText = "读取失败：\(error.localizedDescription)"
        }
    }

    private func startUpload() {
        guard let firmware = firmware else { return }
        errorText = ""
        updater.start(image: firmware.data, name: firmware.name, profile: SUOTAProfile())
    }
}

struct FirmwarePicker: UIViewControllerRepresentable {
    let onPick: (URL) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        // .data alone makes some Files providers grey out an unknown .img,
        // especially when it was just downloaded from WeChat/AirDrop. Add the
        // explicit firmware UTI plus its dynamic type so the file stays
        // selectable, and copy it into the app sandbox on pick.
        var types: [UTType] = [.data]
        if let firmware = UTType(filenameExtension: "img") {
            types.append(firmware)
        }
        if let binary = UTType(filenameExtension: "bin") {
            types.append(binary)
        }

        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        picker.allowsMultipleSelection = false
        picker.shouldShowFileExtensions = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        return Coordinator(onPick: onPick)
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let onPick: (URL) -> Void

        init(onPick: @escaping (URL) -> Void) {
            self.onPick = onPick
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            if let url = urls.first {
                onPick(url)
            }
        }
    }
}
