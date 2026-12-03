import SwiftUI

struct ScanView: View {
    @EnvironmentObject private var central: BLECentral
    @StateObject private var deviceInfo = DeviceInfo()
    @State private var connectingID: UUID?
    @State private var errorText = ""
    @State private var onlyBMS = false

    var body: some View {
        NavigationView {
            List {
                Section(header: Text("当前设备")) {
                    if central.isConnected {
                        connectedRow
                    } else {
                        Text("未连接")
                            .foregroundColor(.secondary)
                        Text("屏幕平时负责扫电池，只在上电后的广播窗口里能被手机连；搜不到就给屏断电重上电。")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                }

                if central.isConnected {
                    Section(header: Text("设备信息"),
                            footer: Text("版本来自设备标准 DIS 服务（0x180A）。")) {
                        if central.ready {
                            infoRow("固件版本", deviceInfo.firmwareVersion,
                                    monospaced: true, emphasized: true)
                            infoRow("软件版本", deviceInfo.softwareVersion, monospaced: true)
                            infoRow("型号", deviceInfo.modelNumber)
                            infoRow("硬件版本", deviceInfo.hardwareVersion, monospaced: true)
                            infoRow("制造商", deviceInfo.manufacturer)
                            if deviceInfo.serialNumber != "不支持" {
                                infoRow("序列号", deviceInfo.serialNumber, monospaced: true)
                            }
                        } else {
                            HStack(spacing: 8) {
                                ProgressView()
                                Text("正在读取设备信息…")
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }

                Section(header: Text("附近设备（\(filtered.count)）")) {
                    Toggle("只看 BMS-OTA", isOn: $onlyBMS)
                        .font(.footnote)
                    if filtered.isEmpty {
                        Text(central.isScanning ? "扫描中…" : "还没有发现设备")
                            .foregroundColor(.secondary)
                    }
                    ForEach(filtered) { device in
                        row(for: device)
                    }
                }

                if central.isConnected {
                    OTAView(updater: central.updater)
                }

                if !errorText.isEmpty {
                    Section(header: Text("错误")) {
                        Text(errorText)
                            .font(.footnote)
                            .foregroundColor(.red)
                    }
                }
            }
            .listStyle(GroupedListStyle())
            .navigationTitle("BMS屏幕设置")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(central.isScanning ? "停止" : "扫描") {
                        if central.isScanning {
                            central.stopScan()
                        } else {
                            central.startScan()
                        }
                    }
                }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .onAppear {
            if central.ready {
                deviceInfo.readAll(using: central)
            }
        }
        .onChange(of: central.ready) { ready in
            if ready {
                deviceInfo.readAll(using: central)
            } else {
                deviceInfo.reset()
            }
        }
        .onChange(of: central.isConnected) { connected in
            if !connected {
                deviceInfo.reset()
            }
        }
    }

    private var filtered: [DiscoveredDevice] {
        let list = onlyBMS ? central.devices.filter { $0.hasSUOTA || $0.name.uppercased().contains("BMS") } : central.devices
        return list.sorted { a, b in
            if a.hasSUOTA != b.hasSUOTA { return a.hasSUOTA }
            return a.rssi > b.rssi
        }
    }

    private func infoRow(_ title: String,
                         _ value: String,
                         monospaced: Bool = false,
                         emphasized: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
            Spacer(minLength: 12)
            Text(value)
                .font(monospaced
                      ? Font.system(size: 13, weight: emphasized ? .semibold : .regular, design: .monospaced)
                      : Font.body)
                .foregroundColor(emphasized ? .primary : .secondary)
                .multilineTextAlignment(.trailing)
        }
    }

    private var connectedRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.green)
                Text(central.connectedName.isEmpty ? "已连接" : central.connectedName)
                    .font(.headline)
            }
            Text("特征数 \(central.characteristicCount) · 单次可写 \(central.writeLimit) 字节")
                .font(.footnote)
                .foregroundColor(.secondary)
            Button("断开连接") {
                central.disconnect()
            }
            .font(.footnote)
        }
    }

    private func row(for device: DiscoveredDevice) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(device.name)
                    if device.hasSUOTA {
                        Text("OTA")
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Color.blue.opacity(0.15))
                            .foregroundColor(.blue)
                            .cornerRadius(3)
                    }
                }
                Text(device.id.uuidString)
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            Spacer()
            Text("\(device.rssi) dBm")
                .font(.caption)
                .foregroundColor(.secondary)
            if connectingID == device.id {
                ProgressView()
            } else {
                Button("连接") {
                    connect(device)
                }
                .buttonStyle(BorderlessButtonStyle())
            }
        }
    }

    private func connect(_ device: DiscoveredDevice) {
        errorText = ""
        connectingID = device.id
        central.connect(device) { result in
            connectingID = nil
            if case .failure(let error) = result {
                errorText = error.localizedDescription
            }
        }
    }
}
