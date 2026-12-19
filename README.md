# 🔋 Mac Mini Battery Mods (Internal Stock-Case Mod & Handheld Cyberdeck)

Open-source hardware files, wiring references, Bill of Materials (BOM), ESP32-S3 telemetry firmware, and macOS Swift menu bar apps for running Apple Silicon Mac minis completely off-grid on internal battery power.

> **Build Guide Note:** For step-by-step assembly, soldering, and enclosure fitment procedures, please watch the full build videos below.

---

## 📺 Build Videos

* **Build 1 — Battery-Powered Touchscreen M6 Mac mini (Internal Stock-Case Mod + Wireless BLE Telemetry):**  
  👉 [Watch on YouTube](https://youtu.be) *(Replace with your M6 video link once live)*
* **Build 2 — Future-Proof Handheld Mac Mini Cyberdeck (Modular Cartridge + Wired USB Telemetry + Joy-Con Rails):**  
  👉 [Watch on YouTube](https://youtu.be/NgJWuodh8H4?si=6wr1ccEiUCeu8s_M)

---

## 📁 Repository Structure

```text
Mac-Mini-Battery-Mods/
├── .gitignore
├── README.md
├── assets/
│   ├── common/                  # Shared telemetry wiring, UPS comparison & threshold resistor photos
│   ├── power-mod/               # M6 Mac mini internal mod protoboard assembly photos
│   └── cyberdeck/               # Handheld Mac mini Cyberdeck photos
├── M6-Mac-mini-Internal-Mod/
│   ├── firmware/                # ESP32-S3 BLE telemetry Arduino sketch (.ino)
│   ├── macos-app/               # macOS Swift menu bar BLE battery monitor (Xcode project)
│   └── cad/                     # 3D-printable rear USB-C & switch bracket (.step / .stl)
└── Mac-mini-Cyberdeck/
    ├── firmware/                # ESP32-S3 USB serial telemetry Arduino sketch (.ino)
    ├── macos-app/               # macOS Swift menu bar USB battery monitor (Xcode project)
    └── cad/                     # Cyberdeck enclosure & cartridge STL/STEP files
```

---

## 🖼️ Hardware & Wiring References

### Battery Telemetry — Physical Wiring Reference
![Battery Telemetry Physical Wiring Reference](assets/common/physical_wiring_reference.jpg)

### UPS Module — Stock vs. Modded Comparison
![UPS Stock vs Modded Comparison](assets/common/ups_stock_vs_modded.jpg)

### UPS Module — Fixed Resistor Values (Trigger & Cutoff Thresholds)
![UPS Fixed Resistor Values](assets/common/ups_fixed_resistors_values.jpg)

### M6 Mac mini Internal Mod — Protoboard Assembly
1. **Component Placement (Before Soldering):**
![Protoboard Component Placement](assets/power-mod/protoboard_1_before_soldering.jpg)

2. **Completed Protoboard (Front):**
![Protoboard Completed Front](assets/power-mod/protoboard_2_completed_front.jpg)

3. **Completed Protoboard (Back / Solder Traces):**
![Protoboard Completed Back](assets/power-mod/protoboard_3_completed_back.jpg)

---

## 🛠️ Bill of Materials (BOM)

### 1. Common Core Power & Telemetry Parts (Used in Both Builds)

| Component | Key Specs / Notes | Link |
| :--- | :--- | :--- |
| **Microcontroller** | Seeed Studio XIAO ESP32-S3 | [AliExpress](https://aliexpress.com) |
| **Wattmeter / Fuel Gauge** | DFRobot INA219 Current & Voltage Sensor | [AliExpress](https://aliexpress.com) |
| **Temperature Sensors (x2)** | NTC Thermistor (3950, 50kΩ) + 50kΩ series resistors | [AliExpress](https://aliexpress.com) |
| **UPS Module** | 1A, 16.8V (4S) UPS Board *(modified for high-current load & shaved height)* | [AliExpress](https://aliexpress.com) |
| **USB-C PD Trigger** | USB Decoy Board (`PDT006-20V`, 20V fixed request) | [AliExpress](https://aliexpress.com) |
| **USB-C Charging Port** | USB-C Female Connector (6-Pin) | [AliExpress](https://aliexpress.com) |
| **Main Power Switch** | High-Current Slide Switch | [AliExpress](https://aliexpress.com) |
| **USB-C Male Plug** | USB-C Male Connector (PD 100W) | [AliExpress](https://aliexpress.com) |
| **Decoupling Capacitor** | Solid Electrolytic Capacitor | [AliExpress](https://aliexpress.com) |
| **Heatsink & Thermal Pad** | No-Pin SIL Heatsink (35mm) + Thermal Pad | [Heatsink](https://aliexpress.com) / [Pad](https://aliexpress.com) |

---

### 2. M6 Mac mini Internal Battery Mod — Build-Specific Parts
*(Initial BOM — remaining part links & details being updated shortly)*

| Component | Key Specs / Notes | Link / Search Term |
| :--- | :--- | :--- |
| **LiPo Battery Cells (x4)** | 1,000mAh 3.7V LiPo Pouch Cells (wired in 4S, 14.8V nominal) | *(Updating link)* |
| **4S BMS Protection Board** | 4S Li-ion/LiPo BMS (prevents UPS parasitic standby drain) | *(Updating link)* |
| **13A Buck Converter** | Aluminum-backed step-down converter *(modded to 12.6V output)* | *(Updating link)* |
| **USB-C Power + Data Splitter** | Keeps iPad Pro from drawing power from the Mac mini | *(Updating link)* |
| **External Display & Mount** | 11-inch M2 iPad Pro + Electric Suction MagSafe Mount | *(Updating link)* |
| **Keyboard** | Split Mechanical Keyboard | *(Updating link)* |

---

### 3. Handheld Mac mini Cyberdeck — Build-Specific Parts

| Component | Key Specs / Notes | Link |
| :--- | :--- | :--- |
| **18650 Li-ion Cells (x4)** | High-drain 18650 cells (4S configuration, ~36Wh) | *(Standard 18650 cells)* |
| **Cell Protection BMS** | 1S BMS (10A) per cell / pair *(blocks 3.4mA UPS parasitic drain)* | [AliExpress](https://aliexpress.com) |
| **Display** | 7-inch 120Hz IPS Touchscreen (Narrow side) | [AliExpress](https://aliexpress.com) |
| **Keyboard** | K809 Backlit QWERTY Keyboard with Touchpad *(modded to USB bus-powered)* | [Amazon](https://amazon.com) |
| **Joy-Con Rails & PCB** | Official Nintendo Switch Joy-Con Charging Stand / Grip PCB | [Nintendo Store](https://nintendo.com) |
| **Joy-Con Ribbon Extension** | 15-pin FPC Extension Board + 11-pin FPC Connector + 150mm 11-pin FW Cable | [Board](https://aliexpress.com) / [Conn](https://aliexpress.com) / [Cable](https://aliexpress.com) |
| **Internal USB Hub** | USB 1-to-2 Splitters (x2 stacked into 1-to-3 hub) + Hub Cables/Connectors | [Splitter](https://aliexpress.com) / [Cables](https://aliexpress.com) |
| **Internal FPC & Extension Cables** | USB-C Extension Cable (`T2B-T4A`, 15cm) + 3.5mm Audio Cable | [USB-C](https://aliexpress.com) / [Audio](https://aliexpress.com) |
| **Custom Flat USB Cables** | USB 3.2 FPC Cable + USB FPC Power Cable | [USB 3.2](https://cssbuy.com) / [Power](https://cssbuy.com) |

---

## 💻 Firmware & macOS Menu Bar App Setup

### 1. ESP32-S3 Firmware (`firmware/`)
1. Open the `.ino` sketch inside **Arduino IDE** (install the `esp32 by Espressif Systems` board package and `DFRobot_INA219` library).
2. Select **XIAO_ESP32S3** as your board and flash via USB-C.
   * **M6 Mac mini Internal Mod:** Broadcasts battery voltage, current, power, percentage, and dual NTC temperatures over **Bluetooth Low Energy (BLE)**.
   * **Mac mini Cyberdeck:** Streams telemetry directly over **USB CDC Serial**.

### 2. macOS Menu Bar App (`macos-app/`)
1. Open the `.xcodeproj` file in **Xcode** on macOS.
2. Under **Signing & Capabilities**, select your Apple ID / **Sign to Run Locally**, then press **`Cmd + R`** to build and run.

---

## ⚠️ Disclaimer
This repository is provided for educational and entertainment purposes only. Modifying power supplies, lithium-ion/LiPo batteries, and desktop computers carries risk of electrical short circuits, fire, or hardware damage. Proceed at your own risk.
