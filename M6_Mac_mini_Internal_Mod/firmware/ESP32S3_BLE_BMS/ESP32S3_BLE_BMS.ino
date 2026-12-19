#include <Wire.h>
#include "DFRobot_INA219.h"
#include <math.h>
#include <BLEDevice.h>
#include <BLEUtils.h>
#include <BLEServer.h>
#include "esp_sleep.h"
#include "soc/usb_serial_jtag_reg.h"

DFRobot_INA219_IIC ina219(&Wire, INA219_I2C_ADDRESS4);

// --- BLE UUIDs (Matches your macOS Swift App) ---
#define SERVICE_UUID        "4fafc201-1fb5-459e-8fcc-c5c9c331914b"

// --- RTC Memory (Survives Deep Sleep) ---
RTC_DATA_ATTR bool  rtcInitialized      = false;
RTC_DATA_ATTR float rtcCurrentCapacity  = 0.0;
RTC_DATA_ATTR int   rtcLowCurrentCycles = 0;

// --- XIAO ESP32-S3 Hardware Pins & Constants ---
const int NTC_PIN_1 = A10;
const int NTC_PIN_2 = A9;

float ina219Reading_mA   = 1006.0;
float extMeterReading_mA = 998.0;
const float CURRENT_OFFSET_MA = 0.0;

const float R_NOMINAL = 50000.0;
const float T_NOMINAL = 25.0;
const float B_COEF    = 3950.0;
const float R_SERIES  = 49900.0;

// --- Battery Pack Constants (4S Li-ion) ---
const float MAX_CAPACITY_MAH  = 1050.0;
const float R_INTERNAL_OHMS   = 0.18;
const float CHARGE_EFFICIENCY = 0.985;


// --- Smart Thresholds & Timing Constants ---
const float         ACTIVE_CURRENT_THRESHOLD_MA = 70.0;       // |I| >= 70mA = active charge/discharge
const int           MAX_LOW_CURRENT_CYCLES      = 60;         // 60 cycles * 1.0s = 60 seconds timeout
const uint64_t      ACTIVE_SLEEP_US             = 905000ULL;  // 870 ms Deep Sleep + 130 ms awake = 1.0s cycle
const uint64_t      SILENT_STANDBY_SLEEP_US     = 2000000ULL; // 2.0s silent Deep Sleep when Mac is off

// --- 18-Byte Manufacturer Data Packet (2-byte Company ID + 16-byte Telemetry) ---
struct __attribute__((packed)) BeaconPacket {
  uint16_t companyId   = 0xFFFF; // Standard custom/test manufacturer ID
  uint8_t  startMarker = 0xAA;
  uint16_t voltage_cV;
  int16_t  current_mA;
  uint16_t power_cW;
  int16_t  temp1_dC;
  int16_t  temp2_dC;
  uint16_t capacity_mAh;
  uint16_t percentage_dP;
  uint8_t  endMarker = 0xBB;
};

BeaconPacket packet;

float getTemperature(int pin) {
  float adcValue = analogReadMilliVolts(pin);
  if (adcValue <= 0.0) return -273.15;

  float resistance = R_SERIES * ((3300.0 / adcValue) - 1.0);
  float steinhart = log(resistance / R_NOMINAL) / B_COEF;
  steinhart += 1.0 / (T_NOMINAL + 273.15);
  return (1.0 / steinhart) - 273.15;
}

float estimateCapacity(float V, float I_mA) {
  float current_A = I_mA / 1000.0;
  float v_ocv = V + (current_A * R_INTERNAL_OHMS);
  float mah = 0.0;

  if (v_ocv >= 14.825) {
    mah = (285.0 * v_ocv) - 3687.0;
  } else if (v_ocv >= 13.775) {
    mah = (435.0 * v_ocv) - 5911.0;
  } else if (v_ocv >= 12.225) {
    mah = (52.5 * v_ocv) - 641.0;
  } else {
    mah = 0.0;
  }

  return constrain(mah, 0.0, MAX_CAPACITY_MAH);
}

void setup() {
  setCpuFrequencyMhz(80);

  Wire.begin(SDA, SCL);
  while (!ina219.begin()) {
    delay(50);
  }
  ina219.linearCalibrate(ina219Reading_mA, extMeterReading_mA);
  analogReadResolution(12);

  // 1. First Cold Boot Only: Estimate initial capacity from OCV
  if (!rtcInitialized) {
    float voltSum = 0.0;
    float ampSum  = 0.0;
    for (int i = 0; i < 5; i++) {
      voltSum += ina219.getBusVoltage_V();
      ampSum  += (ina219.getCurrent_mA() - CURRENT_OFFSET_MA);
      delay(50);
    }
    rtcCurrentCapacity  = estimateCapacity(voltSum / 5.0, ampSum / 5.0);
    rtcLowCurrentCycles = 0;
    rtcInitialized      = true;

    // 12-second grace delay on very first power-on for easy USB uploads
    delay(12000);
  }

  CLEAR_PERI_REG_MASK(USB_SERIAL_JTAG_CONF0_REG, USB_SERIAL_JTAG_USB_PAD_ENABLE);

  // 2. Read INA219 & Update RTC Coulomb Counter (~1.5s or ~2.0s elapsed per wakeup)
  float rawCurrent = ina219.getCurrent_mA() - CURRENT_OFFSET_MA;
  float busVoltage = ina219.getBusVoltage_V();
  float rawPowerW  = ina219.getPower_mW() / 1000.0;


// 2. Update dtSeconds in Step 2 to match the 1.0s active cycle:
  float dtSeconds = (rtcLowCurrentCycles >= MAX_LOW_CURRENT_CYCLES) ? 2.02 : 1.00;
  float deltaHours = dtSeconds / 3600.0;

  if (rawCurrent >= 0.0) {
    rtcCurrentCapacity -= (rawCurrent * deltaHours);
  } else {
    rtcCurrentCapacity -= (rawCurrent * CHARGE_EFFICIENCY * deltaHours);
  }

  if (busVoltage >= 16.65 && rawCurrent <= 20.0 && rawCurrent > -25.0) {
    rtcCurrentCapacity = MAX_CAPACITY_MAH;
  } else if (busVoltage < 12.20 && rawCurrent < 500.0) {
    rtcCurrentCapacity = 0.0;
  }
  rtcCurrentCapacity = constrain(rtcCurrentCapacity, 0.0, MAX_CAPACITY_MAH);

 // 3. Check if active (|I| >= 70mA)
  bool isHighCurrent = (abs(rawCurrent) >= ACTIVE_CURRENT_THRESHOLD_MA);
  if (isHighCurrent) {
    rtcLowCurrentCycles = 0;
  } else {
    rtcLowCurrentCycles++;
  }

  // 4. Silent Standby: If |I| < 70mA for > 60s, skip BLE completely & sleep 2.0s
  if (!isHighCurrent && rtcLowCurrentCycles > MAX_LOW_CURRENT_CYCLES) {
    esp_sleep_enable_timer_wakeup(SILENT_STANDBY_SLEEP_US);
    esp_deep_sleep_start();
  }


  // 5. Pack Telemetry directly into BLE Advertising Manufacturer Data (Zero connection needed!)
  float t1 = getTemperature(NTC_PIN_1);
  float t2 = getTemperature(NTC_PIN_2);

  packet.voltage_cV    = (uint16_t)constrain(round(busVoltage * 100.0), 0, 65535);
  packet.current_mA    = (int16_t)constrain(round(rawCurrent), -32768, 32767);
  packet.power_cW      = (uint16_t)constrain(round(abs(rawPowerW) * 100.0), 0, 65535);
  packet.temp1_dC      = (int16_t)constrain(round(t1 * 10.0), -32768, 32767);
  packet.temp2_dC      = (int16_t)constrain(round(t2 * 10.0), -32768, 32767);
  packet.capacity_mAh  = (uint16_t)constrain(round(rtcCurrentCapacity), 0, 65535);
  packet.percentage_dP = (uint16_t)constrain(round((rtcCurrentCapacity / MAX_CAPACITY_MAH) * 1000.0), 0, 1000);


  BLEDevice::init("MacMiniBatteryStatus");
  BLEDevice::setPower(ESP_PWR_LVL_N3);

  BLEAdvertising *pAdvertising = BLEDevice::getAdvertising();
  BLEAdvertisementData advData;
  advData.setFlags(0x06); // General Discoverable + BR/EDR Not Supported
  advData.setCompleteServices(BLEUUID(SERVICE_UUID));
  pAdvertising->setAdvertisementData(advData);

  // Put the 18-byte telemetry packet in Scan Response Manufacturer Data
  BLEAdvertisementData scanRespData;
  scanRespData.setManufacturerData(String((char*)&packet, sizeof(packet)));
  pAdvertising->setScanResponseData(scanRespData);
  pAdvertising->setScanResponse(true);

  pAdvertising->setMinInterval(0x0020); // 20 ms fast beacon
  pAdvertising->setMaxInterval(0x0020);
  BLEDevice::startAdvertising();

  // Broadcast for just 90ms (sends ~4 beacons), then immediately enter Deep Sleep!
  delay(90);

  esp_sleep_enable_timer_wakeup(ACTIVE_SLEEP_US);
  esp_deep_sleep_start();
}

void loop() {
  // Never reached because setup() ends with esp_deep_sleep_start()
}