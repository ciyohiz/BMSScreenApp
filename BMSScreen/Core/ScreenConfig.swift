import Foundation
import Combine
import CoreBluetooth

/// 屏幕设置：七个 1 字节开关（FE01~FE09）+ 两个只读诊断（FE06 / FE07）。
/// 写入立即生效并保存到屏幕 flash，重启后保持。
final class ScreenConfig: ObservableObject {

    @Published private(set) var values: [UInt16: Bool] = [:]
    @Published private(set) var recordHex = ""
    @Published private(set) var otaDiagHex = ""
    @Published private(set) var lastResult = ""
    @Published private(set) var synced = false

    private let central: BLECentral

    init(central: BLECentral) {
        self.central = central
    }

    func readAll() {
        guard central.isConnected else {
            lastResult = "未连接"
            return
        }
        synced = false
        lastResult = "读取中…"
        var missing: [String] = []

        for item in ScreenSwitch.all {
            let uuid = ScreenConfigProfile.characteristic(item.id)
            guard let characteristic = central.characteristic(uuid) else {
                missing.append(name(item.id))
                continue
            }
            central.observe(uuid) { [weak self] data in
                guard let self = self, let value = data.first else { return }
                self.values[item.id] = value != 0
            }
            central.peripheral?.readValue(for: characteristic)
        }

        for (uuid, isRecord) in [(ScreenConfigProfile.diagRecordUUID, true),
                                 (ScreenConfigProfile.diagOtaUUID, false)] {
            guard let characteristic = central.characteristic(uuid) else {
                missing.append(uuid.uuidString)
                continue
            }
            central.observe(uuid) { [weak self] data in
                guard let self = self else { return }
                let text = data.map { String(format: "%02X", $0) }.joined(separator: " ")
                if isRecord {
                    self.recordHex = text
                } else {
                    self.otaDiagHex = text
                }
            }
            central.peripheral?.readValue(for: characteristic)
        }

        synced = true
        if missing.isEmpty {
            lastResult = "已读取当前设置"
            central.log.add("已读取屏幕设置")
        } else {
            lastResult = "缺少特征：" + missing.joined(separator: "、")
            central.log.add("读取设置缺特征：\(missing.joined(separator: "、"))")
        }
    }

    func set(_ id: UInt16, on: Bool) {
        values[id] = on
        guard central.isConnected else {
            lastResult = "未连接"
            return
        }
        let uuid = ScreenConfigProfile.characteristic(id)
        guard let characteristic = central.characteristic(uuid) else {
            lastResult = "固件里没有 \(name(id))"
            central.log.add(lastResult)
            return
        }
        central.write(Data([on ? 0x01 : 0x00]), to: characteristic) { [weak self] error in
            guard let self = self else { return }
            if let error = error {
                self.lastResult = "\(self.name(id)) 写入失败：\(error.localizedDescription)"
                self.central.log.add(self.lastResult)
            } else {
                self.lastResult = "\(self.name(id)) = \(on ? 1 : 0) 已写入"
                self.central.log.add("写入 \(self.name(id)) = \(on ? 1 : 0)")
            }
        }
    }

    private func name(_ id: UInt16) -> String {
        if let item = ScreenSwitch.all.first(where: { $0.id == id }) {
            return "\(item.title)(\(String(format: "0x%04X", id)))"
        }
        return String(format: "0x%04X", id)
    }
}
