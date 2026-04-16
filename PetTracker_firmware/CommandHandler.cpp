#include "CommandHandler.h"

CommandHandler::CommandHandler(LedController& led, RuntimeConfig& runtimeConfig)
  : _led(led), _runtimeConfig(runtimeConfig) {
}

CommandResult CommandHandler::handle(const JsonDocument& doc) {
  CommandResult res;

  // Načíta request_id, aby sa dalo poslať správne potvrdenie
  res.requestId = extractRequestId(doc);

  // Načíta názov príkazu z JSON správy
  const char* command = doc["command"];
  if (command == nullptr) {
    res.result = "missing_command";
    return res;
  }

  res.command = command;

  // Podľa názvu vyberie správny príkaz
  if (strcmp(command, "ping") == 0) {
    return handlePing(doc);
  }

  if (strcmp(command, "toggle_led") == 0) {
    return handleToggleLed(doc);
  }

  if (strcmp(command, "set_led") == 0) {
    return handleSetLed(doc);
  }

  if (strcmp(command, "set_telemetry_interval") == 0) {
    return handleSetTelemetryInterval(doc);
  }

  if (strcmp(command, "set_interval") == 0) {
    return handleSetInterval(doc);
  }

  if (strcmp(command, "get_status") == 0) {
    return handleGetStatus(doc);
  }

  res.result = "unknown_command";
  return res;
}

CommandResult CommandHandler::handlePing(const JsonDocument& doc) {
  CommandResult res;
  res.result = "ok";
  res.command = "ping";
  res.requestId = extractRequestId(doc);
  return res;
}

CommandResult CommandHandler::handleToggleLed(const JsonDocument& doc) {
  CommandResult res;
  res.result = "ok";
  res.command = "toggle_led";
  res.requestId = extractRequestId(doc);

  _led.toggle();

  
  res.shouldPublishStatus = true;
  return res;
}

CommandResult CommandHandler::handleSetLed(const JsonDocument& doc) {
  CommandResult res;
  res.command = "set_led";
  res.requestId = extractRequestId(doc);

  // Skontroluje, či správa obsahuje správne údaje
  JsonVariantConst data = doc["data"];
  if (data.isNull() || !data["state"].is<bool>()) {
    res.result = "invalid_payload";
    return res;
  }

  _led.set(data["state"].as<bool>());
  res.result = "ok";
  res.shouldPublishStatus = true;
  return res;
}

CommandResult CommandHandler::handleSetTelemetryInterval(const JsonDocument& doc) {
  CommandResult res;
  res.command = "set_telemetry_interval";
  res.requestId = extractRequestId(doc);

  JsonVariantConst data = doc["data"];
  if (data.isNull() || !data["seconds"].is<uint32_t>()) {
    res.result = "invalid_payload";
    return res;
  }

  // Načíta nový interval a informáciu, či sa má uložiť natrvalo
  uint32_t seconds = data["seconds"].as<uint32_t>();
  bool persist = data["persist"].is<bool>() ? data["persist"].as<bool>() : false;


  if (!_runtimeConfig.setTelemetryIntervalSeconds(seconds, persist)) {
    res.result = "invalid_interval";
    return res;
  }

  res.result = "ok";
  res.shouldPublishStatus = true;
  return res;
}

CommandResult CommandHandler::handleSetInterval(const JsonDocument& doc) {
  CommandResult res;
  res.command = "set_interval";
  res.requestId = extractRequestId(doc);

  // Skontroluje údaje pre všeobecnú zmenu intervalu
  JsonVariantConst data = doc["data"];
  if (data.isNull() || !data["target"].is<const char*>() || !data["seconds"].is<uint32_t>()) {
    res.result = "invalid_payload";
    return res;
  }

  const char* target = data["target"];
  uint32_t seconds = data["seconds"].as<uint32_t>();
  bool persist = data["persist"].is<bool>() ? data["persist"].as<bool>() : false;

  // Podľa názvu nastaví správny interval
  if (!_runtimeConfig.setIntervalSeconds(target, seconds, persist)) {
    res.result = "invalid_interval";
    return res;
  }

  res.result = "ok";
  res.shouldPublishStatus = true;
  return res;
}

CommandResult CommandHandler::handleGetStatus(const JsonDocument& doc) {
  CommandResult res;
  res.result = "ok";
  res.command = "get_status";
  res.requestId = extractRequestId(doc);

  res.shouldPublishStatus = true;
  return res;
}

String CommandHandler::extractRequestId(const JsonDocument& doc) const {
  const char* requestId = doc["request_id"];
  return requestId != nullptr ? String(requestId) : String();
}