#include "RuntimeConfig.h"
#include "Config.h"

#include <Preferences.h>
#include <string.h>

RuntimeConfig::RuntimeConfig()
  : _telemetryIntervalMs(Config::DEFAULT_TELEMETRY_INTERVAL_MS),
    _gpsPollIntervalMs(Config::DEFAULT_GPS_POLL_INTERVAL_MS),
    _batteryPollIntervalMs(Config::DEFAULT_BATTERY_POLL_INTERVAL_MS),
    _networkReconnectIntervalMs(Config::DEFAULT_NETWORK_RECONNECT_INTERVAL_MS),
    _mqttReconnectIntervalMs(Config::DEFAULT_MQTT_RECONNECT_INTERVAL_MS) {
}

void RuntimeConfig::begin() {
  // Načíta uložené intervaly z pamäte
  load();
}

uint32_t RuntimeConfig::telemetryIntervalMs() const {
  return _telemetryIntervalMs;
}

uint32_t RuntimeConfig::gpsPollIntervalMs() const {
  return _gpsPollIntervalMs;
}

uint32_t RuntimeConfig::batteryPollIntervalMs() const {
  return _batteryPollIntervalMs;
}

uint32_t RuntimeConfig::networkReconnectIntervalMs() const {
  return _networkReconnectIntervalMs;
}

uint32_t RuntimeConfig::mqttReconnectIntervalMs() const {
  return _mqttReconnectIntervalMs;
}

bool RuntimeConfig::isValidTelemetrySeconds(uint32_t seconds) const {
  return seconds >= 1 && seconds <= 86400;
}

bool RuntimeConfig::isValidGpsSeconds(uint32_t seconds) const {
  return seconds >= 1 && seconds <= 3600;
}

bool RuntimeConfig::isValidBatterySeconds(uint32_t seconds) const {
  return seconds >= 1 && seconds <= 3600;
}

bool RuntimeConfig::isValidNetworkReconnectSeconds(uint32_t seconds) const {
  return seconds >= 1 && seconds <= 300;
}

bool RuntimeConfig::isValidMqttReconnectSeconds(uint32_t seconds) const {
  return seconds >= 1 && seconds <= 300;
}

bool RuntimeConfig::setTelemetryIntervalSeconds(uint32_t seconds, bool persist) {
  if (!isValidTelemetrySeconds(seconds)) {
    return false;
  }

  _telemetryIntervalMs = seconds * 1000UL;

  if (persist) {
    saveAll();
  }

  return true;
}

bool RuntimeConfig::setGpsPollIntervalSeconds(uint32_t seconds, bool persist) {
  if (!isValidGpsSeconds(seconds)) {
    return false;
  }

  _gpsPollIntervalMs = seconds * 1000UL;

  if (persist) {
    saveAll();
  }

  return true;
}

bool RuntimeConfig::setBatteryPollIntervalSeconds(uint32_t seconds, bool persist) {
  if (!isValidBatterySeconds(seconds)) {
    return false;
  }

  _batteryPollIntervalMs = seconds * 1000UL;

  if (persist) {
    saveAll();
  }

  return true;
}

bool RuntimeConfig::setNetworkReconnectIntervalSeconds(uint32_t seconds, bool persist) {
  if (!isValidNetworkReconnectSeconds(seconds)) {
    return false;
  }

  _networkReconnectIntervalMs = seconds * 1000UL;

  if (persist) {
    saveAll();
  }

  return true;
}

bool RuntimeConfig::setMqttReconnectIntervalSeconds(uint32_t seconds, bool persist) {
  if (!isValidMqttReconnectSeconds(seconds)) {
    return false;
  }

  _mqttReconnectIntervalMs = seconds * 1000UL;

  if (persist) {
    saveAll();
  }

  return true;
}

bool RuntimeConfig::setIntervalSeconds(const char* target, uint32_t seconds, bool persist) {
  if (target == nullptr) {
    return false;
  }

  // Podľa názvu zmení správny interval
  if (strcmp(target, "telemetry") == 0) {
    return setTelemetryIntervalSeconds(seconds, persist);
  }

  if (strcmp(target, "gps") == 0) {
    return setGpsPollIntervalSeconds(seconds, persist);
  }

  if (strcmp(target, "battery") == 0) {
    return setBatteryPollIntervalSeconds(seconds, persist);
  }

  if (strcmp(target, "network_reconnect") == 0) {
    return setNetworkReconnectIntervalSeconds(seconds, persist);
  }

  if (strcmp(target, "mqtt_reconnect") == 0) {
    return setMqttReconnectIntervalSeconds(seconds, persist);
  }

  return false;
}

void RuntimeConfig::load() {
  Preferences prefs;

  // Otvorí pamäť len na čítanie
  if (!prefs.begin(PREF_NAMESPACE, true)) {
    return;
  }

  // Načíta uložené hodnoty, alebo použije predvolené
  uint32_t telemMs = prefs.getULong(KEY_TELEM_MS, Config::DEFAULT_TELEMETRY_INTERVAL_MS);
  uint32_t gpsMs   = prefs.getULong(KEY_GPS_MS, Config::DEFAULT_GPS_POLL_INTERVAL_MS);
  uint32_t battMs  = prefs.getULong(KEY_BATT_MS, Config::DEFAULT_BATTERY_POLL_INTERVAL_MS);
  uint32_t netMs   = prefs.getULong(KEY_NET_MS, Config::DEFAULT_NETWORK_RECONNECT_INTERVAL_MS);
  uint32_t mqttMs  = prefs.getULong(KEY_MQTT_MS, Config::DEFAULT_MQTT_RECONNECT_INTERVAL_MS);

  prefs.end();

  // Skontroluje, či sú uložené hodnoty platné
  _telemetryIntervalMs = isValidTelemetrySeconds(telemMs / 1000UL)
    ? telemMs
    : Config::DEFAULT_TELEMETRY_INTERVAL_MS;

  _gpsPollIntervalMs = isValidGpsSeconds(gpsMs / 1000UL)
    ? gpsMs
    : Config::DEFAULT_GPS_POLL_INTERVAL_MS;

  _batteryPollIntervalMs = isValidBatterySeconds(battMs / 1000UL)
    ? battMs
    : Config::DEFAULT_BATTERY_POLL_INTERVAL_MS;

  _networkReconnectIntervalMs = isValidNetworkReconnectSeconds(netMs / 1000UL)
    ? netMs
    : Config::DEFAULT_NETWORK_RECONNECT_INTERVAL_MS;

  _mqttReconnectIntervalMs = isValidMqttReconnectSeconds(mqttMs / 1000UL)
    ? mqttMs
    : Config::DEFAULT_MQTT_RECONNECT_INTERVAL_MS;
}

void RuntimeConfig::saveAll() {
  Preferences prefs;

  // Otvorí pamäť na zápis
  if (!prefs.begin(PREF_NAMESPACE, false)) {
    return;
  }

  // Uloží všetky intervaly naraz
  prefs.putULong(KEY_TELEM_MS, _telemetryIntervalMs);
  prefs.putULong(KEY_GPS_MS, _gpsPollIntervalMs);
  prefs.putULong(KEY_BATT_MS, _batteryPollIntervalMs);
  prefs.putULong(KEY_NET_MS, _networkReconnectIntervalMs);
  prefs.putULong(KEY_MQTT_MS, _mqttReconnectIntervalMs);

  prefs.end();
}