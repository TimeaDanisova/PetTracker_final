#ifndef TELEMETRY_SERVICE_H
#define TELEMETRY_SERVICE_H

#include <Arduino.h>
#include <ArduinoJson.h>
#include <esp_system.h>

#include "LedController.h"
#include "BatteryMonitor.h"
#include "GpsController.h"
#include "CommunicationController.h"
#include "RuntimeConfig.h"
#include "Config.h"

// Vytvára JSON správy pre telemetriu, status, ACK a polohu
class TelemetryService {
public:
  TelemetryService(
    LedController& led,
    BatteryMonitor& battery,
    GpsController& gps,
    CommunicationController& comm,
    RuntimeConfig& runtimeConfig
  );

  void buildTelemetry(JsonDocument& doc) const;
  void buildStatus(JsonDocument& doc, const char* status) const;
  void buildAck(JsonDocument& doc, const char* result, const char* command, const char* requestId = nullptr) const;
  void buildLocation(JsonDocument& doc) const;

private:
  LedController& _led;
  BatteryMonitor& _battery;
  GpsController& _gps;
  CommunicationController& _comm;
  RuntimeConfig& _runtimeConfig;
};

#endif