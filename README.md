# 🔋 Mac Mini Battery Mods (Internal Stock-Case Mod & Handheld Cyberdeck)

Open-source hardware files, wiring references, Bill of Materials (BOM), ESP32-S3 telemetry firmware, and macOS Swift menu bar apps for running Apple Silicon Mac minis completely off-grid on internal battery power.

> **Build Guide Note:** For step-by-step assembly, soldering, and enclosure fitment procedures, please watch the full build videos below.

---

## 📺 Build Videos

* **Build 1 — Battery-Powered Touchscreen M6 Mac mini (Internal Stock-Case Mod + Wireless BLE Telemetry):**  
  [![Watch M6 Mac mini Video](https://i.ytimg.com/vi/GiIQ7bV17IE/maxresdefault.jpg)](https://youtu.be/GiIQ7bV17IE)
* **Build 2 — Future-Proof Handheld Mac Mini Cyberdeck (Modular Cartridge + Wired USB Telemetry + Joy-Con Rails):**  
[![I Built a Future-Proof Handheld Mac Mini Cyberdeck](https://i.ytimg.com/vi/NgJWuodh8H4/maxresdefault.jpg)](https://youtu.be/NgJWuodh8H4)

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
    └──  macos-app/              # macOS Swift menu bar USB battery monitor (Xcode project)
```

---

## 🖼️ Hardware & Wiring References

### Battery Telemetry — Physical Wiring Reference
![Battery Telemetry Physical Wiring Reference](assets/common/Bettery_Telemetry_Wiring_Layout.png)

### UPS Module — Fixed Resistor Values (Trigger & Cutoff Thresholds)
![UPS Fixed Resistor Values](assets/common/ups_fixed_resistors_values.png)

### M6 Mac mini Internal Mod — Protoboard Assembly
1. **Component Placement (Before Soldering):**
![Protoboard Component Placement](assets/power-mod/protoboard_before_soldering.png)

2. **Completed Protoboard (Front):**
![Protoboard Completed Front](assets/power-mod/protoboard_completed_front.png)

---

## 🛠️ Bill of Materials (BOM)

### 1. Common Core Power & Telemetry Parts (Used in Both Builds)

| Component | Key Specs / Notes | Link |
| :--- | :--- | :--- |
| **Microcontroller** | Seeed Studio XIAO ESP32-S3 | [Seed Studio](https://www.seeedstudio.com/XIAO-ESP32S3-p-5627.html?srsltid=AY6E9638tvfov_A-4Q8Kyv1QwtnoPtOywabiJf_fMEAa-mMrZvxaxwf-) |
| **Wattmeter / Fuel Gauge** | DFRobot INA219 Current & Voltage Sensor | [DFRobot](https://www.dfrobot.com/product-1827.html?srsltid=AY6E960et5tpoT2r5nvh00mmKG5y7S42t7Wj2_wqfaHFYrFtBuOR3gSc) |
| **Temperature Sensors (x2)** | NTC Thermistor (3950, 50kΩ) + 50kΩ series resistors | [AliExpress](https://www.aliexpress.com/item/1005003778443066.html) |
| **UPS Module** | 1A, 16.8V (4S) UPS Board *(shaved height)* | [AliExpress](https://www.aliexpress.com/item/1005008318555663.html) |
| **USB-C PD Trigger** | USB Decoy Board (`PDT006-20V`, 20V fixed request) | [AliExpress](https://www.aliexpress.com/item/1005010592109677.html) |
| **Main Power Switch** | High-Current Slide Switch | [AliExpress](https://www.aliexpress.com/item/4000699849055.html) |
| **Capacitor** | Solid Electrolytic Capacitor | [AliExpress](https://www.aliexpress.com/item/1005009050155214.html) |
| **Heatsink & Thermal Pad** | No-Pin SIL Heatsink (35mm) + Thermal Pad | [Heatsink](https://www.aliexpress.com/item/1005012923743917.html) / [Pad](https://www.aliexpress.com/item/1005001726473691.html) |

---

### 2. M6 Mac mini Internal Battery Mod — Build-Specific Parts
*(Initial BOM — remaining part links & details being updated shortly)*

| Component | Key Specs / Notes | Link / Search Term |
| :--- | :--- | :--- |
| **ProtoBoard** | Flexible Single Sided ProtoBoard (18x30cm) | [DFRobot](https://www.dfrobot.com/product-1754.html)  |
| **LiPo Battery Cells (x4)** | `602080` (`6.0 × 20 × 80 mm`, smaller global alternative) or `602096` (`6.0 × 20 × 96 mm`, used in video) — 3.7V cells wired in 4S (14.8V) | [602080](https://aliexpress.com/item/3256809776753671.html) / [602096P15-2S](https://www.cssbuy.com/shop/goodsDetail?type=taobao&id=5VYMq2ZacJ1t_7OupHESHx8jK0xG4NpqvkLhEFuDAs6IJmoTyf1itDrPF29yLnQMWObNwbAuclo&t=1797696892427) |
| **4S BMS Protection Board** | 4S Li-ion/LiPo BMS (HX-4S-A01) | [AliExpress](https://www.aliexpress.us/item/3256802176925628.html) |
| **13A Buck Converter** | Black 30V Model 13A Aluminum Substrate 12V *(modded to 12.6V output)* | [CSSBUY](https://www.cssbuy.com/shop/goodsDetail?type=taobao&id=nF6qEaTUrSEIx_VMX-RbJVbL1jRG54AFoqsHSzBH-O-gqJZQeHmq9OLbr114OsLtaosolDMHJAE&t=1797694487011) |
| **USB-C Power + Data Splitter** | Keeps iPad Pro from drawing power from the Mac mini | *(Updating link)* |
| **iPad Mount** | Electric Suction MagSafe Mount | *(Updating link)* | 
| **1.0 mm Solid-Core Copper Wire (18 AWG)** | Doubled up (2× wires in parallel) for every wired power connection between the UPS, buck converter and INA219 | Standard electronics / hardware store (`1.0 mm` / `18 AWG` solid core) |
| **Tin-Plated Copper Standoffs (M2)** | 1× `M2×6.5×3.5 mm` + 3× `M2×5×3.5 mm` (UPS), **2× `M2×6.5×3.5 mm` + 2× `M2×5×3.5 mm` stacked together** (12.6V logic board terminal bridge), 5× `M2×5×3.0 mm` (4× protoboard, 1× INA219) | Search `tin plated copper PCB standoff M2` |
| **Tin-Plated Copper Standoffs (M1.4)** | 3× `M1.4×2.5×3.0 mm` (UPS 5V & INA219 wire joints), 4× `M1.4×3.5×3.0 mm` (reversed on buck converter pads for wire joints) | Search `tin plated copper PCB standoff M1.4` |
| **M2 × 4 mm Pan-Head Screws** | 11× minimum — secures all M2 threaded terminals | Standard hardware / electronics store |
| **M1.4 × ~2 mm Screw** | 1× (trimmed down from an `M1.4 × 3.5 mm` screw) — secures the solder lug on the ESP32 5V standoff | Trim `M1.4 × 3.5 mm` screw to ~2 mm |
| **Φ2.2 mm Copper Solder Lugs** | 37× minimum — 0.3 mm thick rings stacked 4× per M2 terminal (36×) + 1× on the reversed ESP32 5V M1.4 terminal | Search `M2.2 copper solder lug ring` |
| **0805 SMD Resistor (8.66 kΩ, ±1%)** | 1× — sets buck converter output to 12.6V | DigiKey / Mouser / LCSC (`0805 8.66k 1%`) |

---

### 3. Handheld Mac mini Cyberdeck — Build-Specific Parts

| Component | Key Specs / Notes | Link |
| :--- | :--- | :--- |
| **18650 Li-ion Cells (x4)** | High-drain 18650 cells (4S configuration, ~36Wh) | *(Standard 18650 cells)* |
| **Cell Protection BMS** | 1S BMS (10A) per cell / pair *(blocks 3.4mA UPS parasitic drain)* | [AliExpress](https://www.aliexpress.com/item/1005003093782029.html) |
| **USB-C Male Plug** | USB-C Male Connector (PD 100W) | [AliExpress](https://www.aliexpress.com/item/1005011810704355.html) |
| **USB-C Charging Port** | USB-C Female Connector (6-Pin) | [AliExpress](https://www.aliexpress.com/item/1005012109878776.html) |
| **Display** | 7-inch 120Hz IPS Touchscreen (Narrow side) | [AliExpress](https://www.aliexpress.com/item/1005012854006778.html) |
| **Keyboard** | K809 Backlit QWERTY Keyboard with Touchpad *(modded to USB bus-powered)* | [Amazon](https://www.amazon.com/K809-Keyboard-Touchpad-High-End-Aluminum/dp/B0H5QF72CZ/) |
| **Joy-Con Rails & PCB** | Official Nintendo Switch Joy-Con Charging Stand / Grip PCB | [Nintendo Store](https://www.nintendo.com/us/store/products/nintendo-switch-joy-con-charging-stand-two-way-120830/) |
| **Joy-Con Ribbon Extension** | 15-pin FPC Extension Board + 11-pin FPC Connector + 150mm 11-pin FW Cable | [Board](https://www.aliexpress.com/item/1005009209981833.html) / [Conn](https://www.aliexpress.com/item/1005005912461830.html) / [Cable](https://www.aliexpress.com/item/1005005879325403.html) |
| **Internal USB Hub** | USB 1-to-2 Splitters (x2 stacked into 1-to-3 hub) + Hub Cables/Connectors | [Splitter](https://www.aliexpress.com/item/1005006792470290.html) / [Cables](https://www.aliexpress.com/item/1005009301817400.html) |
| **Internal FPC & Extension Cables** | USB-C Extension Cable (`T2B-T4A`, 15cm) + 3.5mm Audio Cable | [USB-C](https://www.aliexpress.com/item/1005005642382549.html) / [Audio](https://www.aliexpress.com/item/3256812623945338.html) |
| **Custom Flat USB Cables** | USB 3.2 FPC Cable + USB FPC Power Cable | [USB 3.2](https://www.cssbuy.com/shop/goodsDetail?type=taobao&id=746605457333&t=1791286795483) / [Power](https://www.cssbuy.com/shop/goodsDetail?type=taobao&id=809252136961&t=1791286984750) |

---

## 💻 Firmware & macOS Menu Bar App Setup

### 1. ESP32-S3 Firmware (`firmware/`)
1. Open the `.ino` sketch inside **Arduino IDE** (install the `esp32 by Espressif Systems` board package and `DFRobot_INA219` library).
2. Select **XIAO_ESP32S3** as your board and flash via USB-C.
   * **M6 Mac mini Internal Mod:** Broadcasts battery voltage, current, power, percentage, and dual NTC temperatures over **Bluetooth Low Energy (BLE)**.
   * **Mac mini Cyberdeck:** Streams telemetry directly over **USB CDC Serial**.

### 2. macOS Menu Bar App (`macos-app/`)
1. Open the `.xcodeproj` file in **Xcode** on macOS.
2. Under **Signing & Capabilities**, select your Apple ID / **Sign to Run Locally**.
3. In the top menu bar, click **Product -> Archive** to build the release archive.
4. In the Organizer window that opens, click **Distribute App -> Custom -> Copy App** (or **Built Products**), export the `.app` bundle, and move it into your **Applications** folder.
5. Open **System Settings -> General -> Login Items & Extensions**, click **`+`** under **Open at Login**, and select the exported `.app` so the battery monitor starts automatically every time your Mac boots.


---

## ⚠️ Disclaimer
This repository is provided for educational and entertainment purposes only. Modifying power supplies, lithium-ion/LiPo batteries, and desktop computers carries risk of electrical short circuits, fire, or hardware damage. Proceed at your own risk.
