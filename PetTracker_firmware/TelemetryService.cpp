#include "TelemetryService.h"
#include <string.h>

TelemetryService::TelemetryService(
  LedController& led,
  BatteryMonitor& battery,
  GpsController& gps,
  CommunicationController& comm,
  RuntimeConfig& runtimeConfig
)
  : _led(led),
    _battery(battery),
    _gps(gps),
    _comm(comm),
    _runtimeConfig(runtimeConfig) {
}

void TelemetryService::buildTelemetry(JsonDocument& doc) const {
  // Základné údaje o zariadení a stave systému
  doc["device"] = Config::DEVICE_ID;
  doc["fw"] = Config::FW_VERSION;
  doc["uptime_ms"] = millis();
  doc["heap_free"] = ESP.getFreeHeap();

  // Údaje o sieti a signále
  doc["network_type"] = _comm.networkType();
  doc["network_connected"] = _comm.isNetworkConnected();
  doc["mqtt_connected"] = _comm.mqttConnected();
  doc["signal_csq"] = _comm.signalQuality();

  if (_comm.signalDbm() > -200) {
    doc["signal_dbm"] = _comm.signalDbm();
  }

  if (_comm.ipAddress().length() > 0) {
    doc["ip"] = _comm.ipAddress();
  }

  if (_comm.operatorName().length() > 0) {
    doc["operator"] = _comm.operatorName();
  }

  doc["led"] = _led.isOn();

  // Aktuálne nastavené intervaly
  doc["telemetry_interval_ms"] = _runtimeConfig.telemetryIntervalMs();
  doc["gps_poll_interval_ms"] = _runtimeConfig.gpsPollIntervalMs();
  doc["battery_poll_interval_ms"] = _runtimeConfig.batteryPollIntervalMs();
  doc["network_reconnect_interval_ms"] = _runtimeConfig.networkReconnectIntervalMs();
  doc["mqtt_reconnect_interval_ms"] = _runtimeConfig.mqttReconnectIntervalMs();

  // Údaje o batérii
  doc["battery_raw"] = _battery.raw();
  doc["battery_v"] = _battery.voltage();
  doc["battery_percentage"] = _battery.percent();
  doc["battery_usb"] = _battery.isUsbPowered();

  // GPS údaje
  JsonObject gps = doc["gps"].to<JsonObject>();
  gps["modem_ready"] = _comm.isModemReady();
  gps["enabled"] = _gps.isGpsEnabled();
  gps["fix"] = _gps.hasFix();

  if (_gps.hasFix()) {
    const auto& fix = _gps.fix();

    gps["latitude"] = fix.latitude;
    gps["longitude"] = fix.longitude;
    gps["speed_kmph"] = fix.speedKmph;
    gps["altitude_m"] = fix.altitudeM;
    gps["accuracy_m"] = fix.accuracyM;
    gps["visible_satellites"] = fix.visibleSatellites;
    gps["used_satellites"] = fix.usedSatellites;

    // Vytvorí čas GPS polohy vo formáte podobnom ISO
    char fixTime[25];
    snprintf(
      fixTime,
      sizeof(fixTime),
      "%04d-%02d-%02dT%02d:%02d:%02dZ",
      fix.year,
      fix.month,
      fix.day,
      fix.hour,
      fix.minute,
      fix.second
    );
    gps["fix_time_utc"] = fixTime;
  }
}

void TelemetryService::buildLocation(JsonDocument& doc) const {
  // Menšia správa určená len pre polohu
  doc["device"] = Config::DEVICE_ID;
  doc["fw"] = Config::FW_VERSION;
  doc["uptime_ms"] = millis();
  doc["gps_poll_interval_ms"] = _runtimeConfig.gpsPollIntervalMs();

  doc["gps_fix"] = _gps.hasFix();

  if (!_gps.hasFix()) {
    return;
  }

  const auto& fix = _gps.fix();

  doc["latitude"] = fix.latitude;
  doc["longitude"] = fix.longitude;
  doc["speed_kmph"] = fix.speedKmph;
  doc["altitude_m"] = fix.altitudeM;
  doc["accuracy_m"] = fix.accuracyM;
  doc["visible_satellites"] = fix.visibleSatellites;
  doc["used_satellites"] = fix.usedSatellites;

  char fixTime[25];
  snprintf(
    fixTime,
    sizeof(fixTime),
    "%04d-%02d-%02dT%02d:%02d:%02dZ",
    fix.year,
    fix.month,
    fix.day,
    fix.hour,
    fix.minute,
    fix.second
  );
  doc["fix_time_utc"] = fixTime;
}

void TelemetryService::buildStatus(JsonDocument& doc, const char* status) const {
  // Menšia správa o stave zariadenia
  doc["device"] = Config::DEVICE_ID;
  doc["fw"] = Config::FW_VERSION;
  doc["status"] = status;
  doc["uptime_ms"] = millis();
  doc["heap_free"] = ESP.getFreeHeap();

  doc["led"] = _led.isOn();

  doc["telemetry_interval_ms"] = _runtimeConfig.telemetryIntervalMs();
  doc["gps_poll_interval_ms"] = _runtimeConfig.gpsPollIntervalMs();
  doc["battery_poll_interval_ms"] = _runtimeConfig.batteryPollIntervalMs();
  doc["network_reconnect_interval_ms"] = _runtimeConfig.networkReconnectIntervalMs();
  doc["mqtt_reconnect_interval_ms"] = _runtimeConfig.mqttReconnectIntervalMs();

  doc["network_type"] = _comm.networkType();
  doc["network_connected"] = _comm.isNetworkConnected();
  doc["mqtt_connected"] = _comm.mqttConnected();
  doc["signal_csq"] = _comm.signalQuality();

  if (_comm.signalDbm() > -200) {
    doc["signal_dbm"] = _comm.signalDbm();
  }

  if (_comm.ipAddress().length() > 0) {
    doc["ip"] = _comm.ipAddress();
  }

  if (_comm.operatorName().length() > 0) {
    doc["operator"] = _comm.operatorName();
  }

  doc["gps_modem_ready"] = _comm.isModemReady();
  doc["gps_enabled"] = _gps.isGpsEnabled();
  doc["gps_fix"] = _gps.hasFix();
}

void TelemetryService::buildAck(JsonDocument& doc, const char* result, const char* command, const char* requestId) const {
  // Správa ACK ako potvrdenie spracovania príkazu
  doc["device"] = Config::DEVICE_ID;
  doc["result"] = result;
  doc["led"] = _led.isOn();

  // Pridá aktuálne nastavené intervaly
  doc["telemetry_interval_ms"] = _runtimeConfig.telemetryIntervalMs();
  doc["gps_poll_interval_ms"] = _runtimeConfig.gpsPollIntervalMs();
  doc["battery_poll_interval_ms"] = _runtimeConfig.batteryPollIntervalMs();
  doc["network_reconnect_interval_ms"] = _runtimeConfig.networkReconnectIntervalMs();
  doc["mqtt_reconnect_interval_ms"] = _runtimeConfig.mqttReconnectIntervalMs();

  if (command != nullptr) {
    doc["command"] = command;
  }

  if (requestId != nullptr && strlen(requestId) > 0) {
    doc["request_id"] = requestId;
  }
}