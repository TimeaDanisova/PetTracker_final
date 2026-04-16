#ifndef RUNTIME_CONFIG_H
#define RUNTIME_CONFIG_H

#include <Arduino.h>

// Ukladá nastaviteľné intervaly zariadenia
// Vie ich načítať a uložiť do pamäte ESP32
class RuntimeConfig {
public:
  RuntimeConfig();

  // Načíta uložené hodnoty z pamäte
  void begin();

  // Vráti aktuálne intervaly
  uint32_t telemetryIntervalMs() const;
  uint32_t gpsPollIntervalMs() const;
  uint32_t batteryPollIntervalMs() const;
  uint32_t networkReconnectIntervalMs() const;
  uint32_t mqttReconnectIntervalMs() const;

  // Nastaví intervaly v sekundách, prípadne ich uloží
  bool setTelemetryIntervalSeconds(uint32_t seconds, bool persist);
  bool setGpsPollIntervalSeconds(uint32_t seconds, bool persist);
  bool setBatteryPollIntervalSeconds(uint32_t seconds, bool persist);
  bool setNetworkReconnectIntervalSeconds(uint32_t seconds, bool persist);
  bool setMqttReconnectIntervalSeconds(uint32_t seconds, bool persist);

  // Nastaví interval podľa názvu
  bool setIntervalSeconds(const char* target, uint32_t seconds, bool persist);

private:
  // Intervaly uložené v milisekundách
  uint32_t _telemetryIntervalMs;
  uint32_t _gpsPollIntervalMs;
  uint32_t _batteryPollIntervalMs;
  uint32_t _networkReconnectIntervalMs;
  uint32_t _mqttReconnectIntervalMs;

  // Načíta všetky nastavenia z pamäte
  void load();

  // Uloží všetky nastavenia do pamäte
  void saveAll();

  // Kontrola platnosti jednotlivých hodnôt
  bool isValidTelemetrySeconds(uint32_t seconds) const;
  bool isValidGpsSeconds(uint32_t seconds) const;
  bool isValidBatterySeconds(uint32_t seconds) const;
  bool isValidNetworkReconnectSeconds(uint32_t seconds) const;
  bool isValidMqttReconnectSeconds(uint32_t seconds) const;

  // Názov priestoru v pamäti a kľúče
  static constexpr const char* PREF_NAMESPACE = "pettracker";
  static constexpr const char* KEY_TELEM_MS   = "telemetry_ms";
  static constexpr const char* KEY_GPS_MS     = "gps_ms";
  static constexpr const char* KEY_BATT_MS    = "battery_ms";
  static constexpr const char* KEY_NET_MS     = "network_ms";
  static constexpr const char* KEY_MQTT_MS    = "mqtt_ms";
};

#endif