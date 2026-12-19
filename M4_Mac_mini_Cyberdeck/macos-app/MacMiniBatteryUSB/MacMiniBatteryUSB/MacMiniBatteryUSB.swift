//
//  MacMiniBatteryUSB.swift
//  MacMiniBatteryUSB
//
//  Created by Shing Solutions with Gemini on 24/4/2026.
//

import SwiftUI
import Foundation
import Combine

// MARK: - Serial Data Reader
class SerialReader: ObservableObject {
    @Published var percentage: Float = 0
    @Published var voltage: Float = 0
    @Published var current: Float = 0
    @Published var power: Float = 0
    @Published var temp1: Float = 0
    @Published var temp2: Float = 0
    @Published var remainingCapacityMah: Float = 0
    @Published var isConnected: Bool = false

    private let alpha: Float = 0.20
    private var isFirstPacket: Bool = true
    private var lastWasCharging: Bool? = nil
    private var savedPortName: String = ""

    // Background Watchdog and Login Hook Automation
    private var watchDogTimer: Timer?
    private var lastPacketReceivedTime = Date()
    var isPortStalled: Bool = false
    var isInitialLoginCheck: Bool = true

    // Dynamic Time Formatting Engine using live mAh from the ESP32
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

    private var fileDescriptor: Int32 = -1
    private var readSource: DispatchSourceRead?
    private var buffer = Data()
    
    private func findESP32Port() -> String? {
        let devFiles = (try? FileManager.default.contentsOfDirectory(atPath: "/dev")) ?? []
        if let match = devFiles.first(where: { $0.hasPrefix("cu.usbmodem") }) {
            return "/dev/" + match
        }
        return nil
    }

    func connect(portName: String) {
        let targetPort = FileManager.default.fileExists(atPath: portName) ? portName : (findESP32Port() ?? portName)
        self.savedPortName = targetPort

        if fileDescriptor != -1 {
            readSource?.cancel()
            close(fileDescriptor)
            fileDescriptor = -1
        }

        fileDescriptor = open(portName, O_RDWR | O_NOCTTY | O_NONBLOCK)
        guard fileDescriptor != -1 else {
            print("Failed to open serial port interface: \(targetPort)")
            self.isPortStalled = true
            self.isConnected = false

            if isInitialLoginCheck {
                isInitialLoginCheck = false
                print("Login Hook: Connection dropped or driver frozen on boot. Escalating hard reset...")
                self.executeUSBSubsystemReset()
            } else {
                startWatchdog()
            }
            return
        }

        self.isPortStalled = false
        self.isInitialLoginCheck = false

        var settings = termios()
        tcgetattr(fileDescriptor, &settings)
        cfsetspeed(&settings, speed_t(B115200))
        settings.c_cflag |= tcflag_t(CS8 | CREAD | CLOCAL)
        tcsetattr(fileDescriptor, TCSANOW, &settings)

        readSource = DispatchSource.makeReadSource(fileDescriptor: fileDescriptor, queue: .global(qos: .userInteractive))
        readSource?.setEventHandler { [weak self] in
            self?.readData()
        }
        readSource?.resume()

        startWatchdog()
    }

    private func startWatchdog() {
        watchDogTimer?.invalidate()
        lastPacketReceivedTime = Date()

        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.watchDogTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
                guard let self = self else { return }

                if Date().timeIntervalSince(self.lastPacketReceivedTime) > 4.0 || self.fileDescriptor == -1 {
                    self.isPortStalled = true
                    self.isConnected = false
                    print("Watchdog: Serial stream stalled. Executing quiet background reconnect...")
                    self.connect(portName: self.savedPortName)
                }
            }
        }
    }

    private func executeUSBSubsystemReset() {
        let appleScriptCmd = """
        do shell script "killall -9 usbd" with administrator privileges
        """
        let task = Process()
        task.launchPath = "/usr/bin/osascript"
        task.arguments = ["-e", appleScriptCmd]

        do {
            try task.run()
            task.waitUntilExit()
            print("USB System Daemon successfully killed. Mac is re-scanning physical ports...")

            DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { [weak self] in
                guard let self = self else { return }
                self.connect(portName: self.savedPortName)
            }
        } catch {
            print("Failed to execute hardware re-scan: \(error)")
        }
    }

    private func readData() {
        let bufferSize = 1024
        var readBuffer = [UInt8](repeating: 0, count: bufferSize)
        let bytesRead = read(fileDescriptor, &readBuffer, bufferSize)

        if bytesRead > 0 {
            DispatchQueue.main.async {
                self.lastPacketReceivedTime = Date()
                self.buffer.append(contentsOf: readBuffer.prefix(bytesRead))
                self.processBuffer()
            }
        }
    }

    private func processBuffer() {
        let packetSize = 30

        while buffer.count >= packetSize {
            guard let firstByte = buffer.first, firstByte == 0xAA else {
                buffer.removeFirst()
                continue
            }

            // Check byte at index 29 (end of the 30-byte packet) rather than buffer.last
            if buffer[buffer.index(buffer.startIndex, offsetBy: packetSize - 1)] == 0xBB {
                let chunk = buffer.prefix(packetSize)
                let packetData = Data(chunk)

                self.parsePacket(data: packetData)
                buffer.removeFirst(packetSize)
            } else {
                buffer.removeFirst()
            }
        }
    }

    private func extractFloat(from data: Data, range: Range<Data.Index>) -> Float {
        var value: Float = 0
        _ = withUnsafeMutableBytes(of: &value) { ptr in
            data.copyBytes(to: ptr, from: range)
        }
        return value
    }

    private func parsePacket(data: Data) {
        self.isConnected = true
        // Send 1-byte heartbeat ping (0x55) back to ESP32 so it knows macOS is actively listening
        if fileDescriptor != -1 {
                    var ping: UInt8 = 0x55
                    write(fileDescriptor, &ping, 1)
                }

        let v        = extractFloat(from: data, range: 1..<5)
        let i        = extractFloat(from: data, range: 5..<9)
        let rawPower = extractFloat(from: data, range: 9..<13)
        let t1       = extractFloat(from: data, range: 13..<17)
        let t2       = extractFloat(from: data, range: 17..<21)
        var cap      = extractFloat(from: data, range: 21..<25)
        var perc     = extractFloat(from: data, range: 25..<29)

        // Low-Voltage Safety Ceiling (prevents dying at ~24% around 12.2V)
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

        // Direction-Aware EMA Filter for Power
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
struct MacMiniBatteryUSB: App {
    @StateObject var serialReader = SerialReader()

    
    init() {
            let reader = SerialReader()
            _serialReader = StateObject(wrappedValue: reader)
            
            // Wait 1.5 seconds after desktop login to let AppKit settle,
            // then fire the core login hook connection pass.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                reader.connect(portName: "/dev/cu.usbmodem2112201")
            }
        }


    var body: some Scene {
        MenuBarExtra(content: {
                    VStack(alignment: .leading, spacing: 0) {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("Battery Status").font(.headline)
                                Spacer()
                                Circle()
                                    .fill(serialReader.isConnected ? Color.green : Color.orange)
                                    .frame(width: 8, height: 8)
                            }
                            if !serialReader.isConnected {
                                Text("Status: Connecting USB...").foregroundColor(.orange).font(.caption.bold())
                            } else if (serialReader.current <= 20 && serialReader.current >= -10 && serialReader.percentage >= 99.5) {
                                Text("Status: Fully Charged").foregroundColor(.secondary).font(.caption.bold())
                            } else if serialReader.current < 0 {
                                HStack(spacing: 4) {
                                    Text("Status: Charging").foregroundColor(.green)
                                    Text("(\(serialReader.timeRemainingString))").foregroundColor(.green)
                                }.font(.caption.bold())
                            } else if serialReader.current >= 0 {
                                HStack(spacing: 4) {
                                    Text("Status: Discharging").foregroundColor(.red)
                                    Text("(\(serialReader.timeRemainingString))").foregroundColor(.red)
                                }.font(.caption.bold())
                            }
                            
                            if serialReader.isConnected {
                                Divider()
                                
                                // The data rows
                                VStack(alignment: .leading, spacing: 8) {
                                    dataRow(label: "Voltage", value: String(format: "%.2f V", serialReader.voltage))
                                    dataRow(label: "Current", value: String(format: "%.0f mA", abs(serialReader.current) < 4 ? 0.0 : abs(serialReader.current)))
                                    dataRow(label: "Power", value: String(format: "%.2f W", abs(serialReader.power) < 0.1 ? 0.0 : abs(serialReader.power)))
                                    dataRow(label: "Temp L", value: String(format: "%.1f °C", serialReader.temp1))
                                    dataRow(label: "Temp R", value: String(format: "%.1f °C", serialReader.temp2))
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
                    if serialReader.isConnected && serialReader.percentage >= 0{
                            Text(String(format: "%.0f%%", serialReader.percentage))
                                .font(.system(.body).monospacedDigit())
                        }
                        Image(systemName: getBatteryIcon(percentage: serialReader.percentage, current: serialReader.current))
                        .foregroundStyle(serialReader.isConnected ? BatteryColorI : .secondary, serialReader.isConnected ? BatteryColorO : .secondary)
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
        if current < 0 {return "battery.100.bolt"}
        if (current >= 0  && percentage >= 99.5) {return "battery.100.bolt"}
        // Otherwise, show standard battery levels
        if percentage >= 85 { return "battery.100" }
        if percentage >= 60 { return "battery.75" }
        if percentage >= 35 { return "battery.50" }
        if percentage >= 1 { return "battery.25" }
        return "battery.50"
    }
    
    var BatteryColorO: Color {
        if serialReader.current < 5 {return .green}
        return .primary
    }
    
    var BatteryColorI: Color {
        if (serialReader.percentage <= 10) && (serialReader.percentage > 0) && (serialReader.current > 0) {return .red}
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

