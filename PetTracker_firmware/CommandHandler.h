#ifndef COMMAND_HANDLER_H
#define COMMAND_HANDLER_H

#include <Arduino.h>
#include <ArduinoJson.h>

#include "LedController.h"
#include "RuntimeConfig.h"

// Výsledok spracovania príkazu
struct CommandResult {
  const char* result;
  String command;
  String requestId;
  bool shouldPublishStatus;

  CommandResult()
    : result("unknown_error"),
      shouldPublishStatus(false) {
  }
};

// Spracúva MQTT príkazy prijaté zo servera
class CommandHandler {
public:
  CommandHandler(LedController& led, RuntimeConfig& runtimeConfig);

  // Podľa JSON správy vyberie a vykoná príkaz
  CommandResult handle(const JsonDocument& doc);

private:
  LedController& _led;
  RuntimeConfig& _runtimeConfig;

  // Jednotlivé funkcie pre konkrétne príkazy
  CommandResult handlePing(const JsonDocument& doc);
  CommandResult handleToggleLed(const JsonDocument& doc);
  CommandResult handleSetLed(const JsonDocument& doc);
  CommandResult handleSetTelemetryInterval(const JsonDocument& doc);
  CommandResult handleSetInterval(const JsonDocument& doc);
  CommandResult handleGetStatus(const JsonDocument& doc);

  // Načíta request_id z JSON správy
  String extractRequestId(const JsonDocument& doc) const;
};

#endif