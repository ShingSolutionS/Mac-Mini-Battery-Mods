//
//  MacMiniBatteryMonitorBLE.swift
//  MacMiniBatteryBLE
//
//  Created by Shing Solutions and Gemini on 18/11/2026.
//

import SwiftUI
import Foundation
import Combine
import CoreBluetooth

// MARK: - Passive BLE Beacon Reader (Zero Connection Delay)
class BLEReader: NSObject, ObservableObject, CBCentralManagerDelegate {
    @Published var percentage: Float = 0
    @Published var voltage: Float = 0
    @Published var current: Float = 0
    @Published var power: Float = 0
    @Published var temp1: Float = 0
    @Published var temp2: Float = 0
    @Published var remainingCapacityMah: Float = 0
    @Published var isConnected: Bool = false
    @Published var assumedFullCharge: Bool = false
    @Published var debugStatus: String = "Searching BLE..."

    private let serviceUUID = CBUUID(string: "4fafc201-1fb5-459e-8fcc-c5c9c331914b")
    private var centralManager: CBCentralManager!
    private var disconnectTimer: Timer?
    private var fullChargeFallbackTimer: Timer?
    private var hasReceivedAnyPacket: Bool = false

    private let alpha: Float = 0.20
    private var isFirstPacket: Bool = true
    private var lastWasCharging: Bool? = nil

    override init() {
        super.init()
        centralManager = CBCentralManager(delegate: self, queue: .main)
    }

    // True when actively receiving 1s beacons OR latched/inferred full charge on AC power
    var isDisplayingActiveState: Bool {
            return isConnected || assumedFullCharge
        }
    
    var averageTemp: Float {
        if temp1 < -100 { return temp2 }
        if temp2 < -100 { return temp1 }
        return (temp1 + temp2) / 2.0
    }

    var timeRemainingString: String {
        let liveCurrent = abs(current)
        guard liveCurrent > 5.0, percentage >= 0, percentage <= 100 else { return "--" }

        var calculatedHours: Float = 0.0

        if current < 0 {
            let estimatedMaxMah = percentage > 1.0 ? (remainingCapacityMah / (percentage / 100.0)) : 1050.0
            let neededMah = max(0.0, estimatedMaxMah - remainingCapacityMah)
            let baseHours = neededMah / (liveCurrent * 0.985)

            if percentage >= 90 {
                let cvModifier = 1.0 + ((percentage - 90.0) / 10.0)
                calculatedHours = baseHours * cvModifier
            } else {
                calculatedHours = baseHours
            }
        } else if current > 0 {
            calculatedHours = remainingCapacityMah / liveCurrent
        } else {
            return "--"
        }

        guard calculatedHours > 0, calculatedHours < 100 else { return "--" }

        let totalMinutes = Int(round(calculatedHours * 60))
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60

        return hours > 0 ? "\(hours)h \(minutes)m" : "\(minutes)m"
    }

    
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
            if central.state == .poweredOn {
                debugStatus = "Searching BLE..."
                let options: [String: Any] = [CBCentralManagerScanOptionAllowDuplicatesKey: true]
                centralManager.scanForPeripherals(withServices: [serviceUUID], options: options)
                startFullChargeFallbackTimer()
            } else {
                isConnected = false
                assumedFullCharge = false
                debugStatus = "Bluetooth Off"
                fullChargeFallbackTimer?.invalidate()
            }
        }

    // If Mac is awake on AC power and no BLE signal arrives for 60s, assume ESP32 is sleeping at 100%
        private func startFullChargeFallbackTimer() {
            fullChargeFallbackTimer?.invalidate()
            fullChargeFallbackTimer = Timer.scheduledTimer(withTimeInterval: 60.0, repeats: false) { [weak self] _ in
                guard let self = self, !self.isConnected else { return }
                self.assumedFullCharge = true
                self.percentage = 100.0
                self.current = 0.0
            }
        }
    
    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        // Read the 18-byte telemetry packet directly from Manufacturer Data!
        guard let mfgData = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data else { return }
        guard mfgData.count == 18, mfgData[2] == 0xAA, mfgData[17] == 0xBB else { return }

        parseBeaconPacket(data: mfgData)
    }
    
    private func extractUInt16(from data: Data, offset: Int) -> UInt16 {
        var value: UInt16 = 0
        _ = withUnsafeMutableBytes(of: &value) { ptr in
            data.copyBytes(to: ptr, from: offset..<(offset + 2))
        }
        return UInt16(littleEndian: value)
    }

    private func extractInt16(from data: Data, offset: Int) -> Int16 {
        var value: Int16 = 0
        _ = withUnsafeMutableBytes(of: &value) { ptr in
            data.copyBytes(to: ptr, from: offset..<(offset + 2))
        }
        return Int16(littleEndian: value)
    }
    
    private func parseBeaconPacket(data: Data) {
            self.hasReceivedAnyPacket = true
            self.isConnected = true
            self.assumedFullCharge = false
            fullChargeFallbackTimer?.invalidate()

            disconnectTimer?.invalidate()
            disconnectTimer = Timer.scheduledTimer(withTimeInterval: 8.0, repeats: false) { [weak self] _ in
                guard let self = self else { return }
                self.isConnected = false

                // If the last live packet showed full charge (>=99.5% & >=16.55V), latch immediately;
                // otherwise wait 60s before assuming silent full-charge sleep
                if self.percentage >= 99.5 && self.voltage >= 16.55 {
                    self.assumedFullCharge = true
                    self.percentage = 100.0
                    self.current = 0.0
                } else {
                    self.debugStatus = "Searching BLE..."
                    self.startFullChargeFallbackTimer()
                }
            }

            // Offset +2 skips the 2-byte Company ID (0xFFFF)
            let v        = Float(extractUInt16(from: data, offset: 3)) / 100.0
            let i        = Float(extractInt16(from: data, offset: 5))
            let rawPower = Float(extractUInt16(from: data, offset: 7)) / 100.0
            let t1       = Float(extractInt16(from: data, offset: 9)) / 10.0
            let t2       = Float(extractInt16(from: data, offset: 11)) / 10.0
            var cap      = Float(extractUInt16(from: data, offset: 13))
            var perc     = Float(extractUInt16(from: data, offset: 15)) / 10.0

        // Swift-Side Low-Voltage Safety Ceiling (prevents dying at "24%" around 12.2V)
             // Compensates for 0.18 ohm pack internal resistance
             let vOcv = v + ((i / 1000.0) * 0.18)
             if i > 0 && v > 1.0 && vOcv < 13.40 {
                 let maxAllowedPerc = max(0.0, ((vOcv - 12.30) / (13.40 - 12.30)) * 15.0)
                 if perc > maxAllowedPerc {
                     let ratio = perc > 0 ? (maxAllowedPerc / perc) : 0.0
                     perc = maxAllowedPerc
                     cap  = cap * ratio
                 }
             }
        
            self.voltage              = v
            self.current              = i
            self.temp1                = t1
            self.temp2                = t2
            self.remainingCapacityMah = cap
            self.percentage           = perc

            let isChargingNow = i < 0
            if isFirstPacket || (lastWasCharging != nil && lastWasCharging != isChargingNow) {
                self.power = rawPower
                isFirstPacket = false
            } else {
                self.power = (alpha * rawPower) + ((1.0 - alpha) * self.power)
            }
            lastWasCharging = isChargingNow
        }
}




// MARK: - Menu Bar App UI
@main
struct MacMiniBatteryBLE: App {
    @StateObject var bleReader = BLEReader()

    var body: some Scene {
        MenuBarExtra(content: {
                    VStack(alignment: .leading, spacing: 0) {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("Battery Status").font(.headline)
                                Spacer()
                                Circle()
                                    //.fill(bleReader.isConnected ? Color.green : Color.orange)
                                    .fill(bleReader.isDisplayingActiveState ? Color.green : Color.orange)
                                    .frame(width: 8, height: 8)
                            }
                            
                            
                            if bleReader.assumedFullCharge || (bleReader.isConnected && bleReader.current <= 20 && bleReader.current >= -10 && bleReader.percentage >= 99.5) {
                                                    Text("Status: Fully Charged").foregroundColor(.secondary).font(.caption.bold())
                                                } else if !bleReader.isConnected {
                                                    Text("Status: \(bleReader.debugStatus)").foregroundColor(.orange).font(.caption.bold())
                                                } else if bleReader.current < 0 {
                                                    HStack(spacing: 4) {
                                                        Text("Status: Charging").foregroundColor(.green)
                                                        Text("(\(bleReader.timeRemainingString))").foregroundColor(.green)
                                                    }.font(.caption.bold())
                                                } else {
                                                    HStack(spacing: 4) {
                                                        Text("Status: Discharging").foregroundColor(.red)
                                                        Text("(\(bleReader.timeRemainingString))").foregroundColor(.red)
                                                    }.font(.caption.bold())
                                                }
                            
                            if bleReader.isConnected {
                                Divider()
                                
                                // The data rows
                                VStack(alignment: .leading, spacing: 8) {
                                    dataRow(label: "Voltage", value: String(format: "%.2f V", bleReader.voltage))
                                    dataRow(label: "Current", value: String(format: "%.0f mA", abs(bleReader.current) < 4 ? 0.0 : abs(bleReader.current)))
                                    dataRow(label: "Power", value: String(format: "%.2f W", abs(bleReader.power) < 0.1 ? 0.0 : abs(bleReader.power)))
                                    dataRow(label: "Temp", value: String(format: "%.1f °C", bleReader.averageTemp))
                                }
                                .font(.system(.body, design: .monospaced).monospacedDigit())
                            }
                        }
                        .padding(15)
                        
                        Divider()
                        
                        
                        // OUR CUSTOM HOVER BUTTON
                        HoverQuitButton()
                        .padding(.vertical, 4)}.frame(width: 180) // Locks the width to prevent all shifting
                    
                }, label: {
                    HStack(spacing: 4) {
                        // Only show the text if percentage is greater than 0
                        if bleReader.isDisplayingActiveState && bleReader.percentage >= 0 {
                            Text(String(format: "%.0f%%", bleReader.percentage))
                                .font(.system(.body).monospacedDigit())
                        }
                        Image(systemName: getBatteryIcon(percentage: bleReader.percentage, current: bleReader.current)).foregroundStyle(bleReader.isDisplayingActiveState ? BatteryColorI : .secondary, bleReader.isDisplayingActiveState ? BatteryColorO : .secondary)
                    }
                })
                .menuBarExtraStyle(.window) // Forces a fixed-size popover window instead of a standard menu
            }
    
    
    func dataRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(value)
        }
    }
    
    func getBatteryIcon(percentage: Float, current: Float) -> String {
        // If current is negative, show the charging bolt icon
        if bleReader.assumedFullCharge { return "battery.100.bolt" }
        if current < 0 {return "battery.100.bolt"}
        if (current < 5  && percentage == 100) {return "battery.100.bolt"}
        // Otherwise, show standard battery levels
        if percentage >= 85 { return "battery.100" }
        if percentage >= 60 { return "battery.75" }
        if percentage >= 35 { return "battery.50" }
        if percentage >= 1 { return "battery.25" }
        return "battery.50"
    }
    
    var BatteryColorO: Color {
        if bleReader.current < -5 {return .green}
        return .primary
    }
    
    var BatteryColorI: Color {
        if (bleReader.percentage <= 10) && (bleReader.percentage > 0) && (bleReader.current > 0) {return .red}
        return .primary
    }
    
    // MARK: - Custom Hover Button View
    struct HoverQuitButton: View {
        @State private var isHovering = false
        
        var body: some View {
            Button(action: {
                NSApplication.shared.terminate(nil)
            }) {
                Text("Quit")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle()) // Ensures the whole row registers the mouse
            }
            .buttonStyle(.plain) // Removes standard button borders
            .padding(.vertical, 6)
            .padding(.horizontal, 15)
            // Changes background to your Mac's accent color (usually blue) when hovering
            .background(isHovering ? Color.accentColor : Color.clear)
            // Changes text to white when hovering
            .foregroundColor(isHovering ? .white : .primary)
            // Tracks mouse entry and exit
            .onHover { hovering in
                isHovering = hovering
            }
        }
    }
}

