#include <Wire.h>
#include "DFRobot_INA219.h"
#include <math.h>

// INA219 I2C Address for your Cyberdeck board
DFRobot_INA219_IIC ina219(&Wire, INA219_I2C_ADDRESS1);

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

// --- Battery Pack Constants (4S NCR18650B, 2320 mAh usable) ---
const float MAX_CAPACITY_MAH  = 2320.0;
const float R_INTERNAL_OHMS   = 0.18;
const float CHARGE_EFFICIENCY = 0.985;

// --- Timing & Watchdog Constants ---
const unsigned long SAMPLE_INTERVAL_MS     = 250;   // 4 Hz internal current sampling
const unsigned long SERIAL_INTERVAL_MS     = 1000;  // 1 Hz USB Serial telemetry packets
const unsigned long SERIAL_REBOOT_DELAY_MS = 30000; // Wait 30s after DTR drop before self-restart

float currentCapacity = 0.0;
unsigned long prevSerialMillis = 0;
unsigned long lastUpdate = 0;
float filteredCurrent = 0.0;
float busVoltage = 0.0;
const float EMA_ALPHA = 0.20;

int zeroSensorCount = 0;
bool wasSerialConnected = false;
unsigned long serialLostMillis = 0;
unsigned long lastMacPingMillis = 0;

// --- Binary Protocol Structure (30 bytes, matches MacCyberdeckBatteryStatusApp.swift) ---
struct __attribute__((packed)) DataPacket {
  uint8_t startMarker = 0xAA;
  float voltage;
  float current;
  float power;
  float temp1;
  float temp2;
  float capacity;
  float percentage;
  uint8_t endMarker = 0xBB;
};

DataPacket packet;

// --- NTC Temperature Calculation ---
float getTemperature(int pin) {
  float adcValue = analogReadMilliVolts(pin);
  if (adcValue <= 0.0) return -273.15;

  float resistance = R_SERIES * ((3300.0 / adcValue) - 1.0);
  float steinhart = log(resistance / R_NOMINAL) / B_COEF;
  steinhart += 1.0 / (T_NOMINAL + 273.15);
  return (1.0 / steinhart) - 273.15;
}

// --- Single IR-Compensated Piecewise OCV Estimator (Scaled to 2320 mAh 4S NCR18650B) ---
// Works whether cold-booting under Discharging (+mA), Charging (-mA), or Idle (~0mA)
float estimateCapacity(float V, float I_mA) {
  float current_A = I_mA / 1000.0;
  float v_ocv = V + (current_A * R_INTERNAL_OHMS);
  float mah = 0.0;

  if (v_ocv >= 14.825) {
    mah = (629.7 * v_ocv) - 8146.5;
  } else if (v_ocv >= 13.775) {
    mah = (961.1 * v_ocv) - 13060.5;
  } else if (v_ocv >= 12.225) {
    mah = (116.0 * v_ocv) - 1416.3;
  } else {
    mah = 0.0;
  }

  return constrain(mah, 0.0, MAX_CAPACITY_MAH);
}

void setup() {
  // 1. Lock CPU clock at 80MHz for low heat inside enclosure (keeps USB Serial 100% active)
  setCpuFrequencyMhz(80);

  // 2. Initialize USB Serial & I2C INA219
  Serial.begin(115200);
  Wire.begin(SDA, SCL);
  while (!ina219.begin()) {
    delay(100);
  }
  ina219.linearCalibrate(ina219Reading_mA, extMeterReading_mA);
  analogReadResolution(12);

  // 3. Cold-Boot Stabilization & Initial Capacity Estimation (10 samples over 1.0s)
  const int INIT_SAMPLES = 10;
  float voltSum = 0.0;
  float ampSum  = 0.0;

  for (int i = 0; i < INIT_SAMPLES; i++) {
    voltSum += ina219.getBusVoltage_V();
    ampSum  += (ina219.getCurrent_mA() - CURRENT_OFFSET_MA);
    delay(100);
  }

  float avgVolt = voltSum / INIT_SAMPLES;
  float avgAmp  = ampSum / INIT_SAMPLES;

  currentCapacity = estimateCapacity(avgVolt, avgAmp);
  filteredCurrent = avgAmp;

  // 4. Initialize timers right before entering loop()
  lastUpdate = millis();
  prevSerialMillis = millis();
}

void loop() {
  unsigned long now = millis();
  float dt = (now - lastUpdate) / 1000.0;
  lastUpdate = now;

  // 1. Read Current & Update EMA Filter + Coulomb Counter (4 Hz)
  float rawCurrent = ina219.getCurrent_mA() - CURRENT_OFFSET_MA;
  filteredCurrent = (EMA_ALPHA * rawCurrent) + (1.0 - EMA_ALPHA) * filteredCurrent;

  float deltaHours = dt / 3600.0;
  if (filteredCurrent >= 0.0) {
    currentCapacity -= (filteredCurrent * deltaHours);
  } else {
    currentCapacity -= (filteredCurrent * CHARGE_EFFICIENCY * deltaHours);
  }
  currentCapacity = constrain(currentCapacity, 0.0, MAX_CAPACITY_MAH);

  // 2. Periodic Anchor Checks & USB Serial Binary Packet Transmission (1 Hz)
  if (now - prevSerialMillis >= SERIAL_INTERVAL_MS) {
    prevSerialMillis = now;
    busVoltage = ina219.getBusVoltage_V();

    // Top-of-Charge Anchor
    if (busVoltage >= 16.65 && rawCurrent <= 20.0 && rawCurrent > -25.0) {
      currentCapacity = MAX_CAPACITY_MAH;
    }
    // Bottom-Cutoff Anchor
    else if (busVoltage < 12.20 && rawCurrent < 500.0) {
      currentCapacity = 0.0;
    }

    currentCapacity = constrain(currentCapacity, 0.0, MAX_CAPACITY_MAH);

    packet.voltage    = busVoltage;
    packet.current    = rawCurrent;
    packet.power      = ina219.getPower_mW() / 1000.0;
    packet.temp1      = getTemperature(NTC_PIN_1);
    packet.temp2      = getTemperature(NTC_PIN_2);
    packet.capacity   = currentCapacity;
    packet.percentage = (currentCapacity / MAX_CAPACITY_MAH) * 100.0;

    // Transmit 30-byte binary packet over USB Serial
    Serial.write((uint8_t*)&packet, sizeof(packet));
    Serial.flush();

    // Watchdog 1: Restart if INA219 freezes at exact 0.0 for 10 consecutive seconds
    if (packet.current == 0.0 && packet.power == 0.0) {
      zeroSensorCount++;
      if (zeroSensorCount >= 10) {
        ESP.restart();
      }
    } else {
      zeroSensorCount = 0;
    }

   // 1. Drain any incoming 0x55 heartbeat pings from the Mac app
    while (Serial.available() > 0) {
      if (Serial.read() == 0x55) {
        wasSerialConnected = true;
        lastMacPingMillis  = now;
      }
    }

    // 2. Send 30-byte telemetry packet
    Serial.write((uint8_t*)&packet, sizeof(packet));
    Serial.flush();

    // 3. Watchdog 2: If Mac was connected, and stops sending 0x55 pings for 20s (e.g. macOS update), self-restart!
    if (wasSerialConnected && (now - lastMacPingMillis >= 20000)) {
      ESP.restart();
    }
  }

  delay(SAMPLE_INTERVAL_MS);
}
