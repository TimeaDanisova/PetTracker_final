#include "DeviceController.h"

DeviceController::DeviceController()
  : _serialAt(1),                              
    _modem(_serialAt),                         
    _led(Config::LED_PIN, Config::LED_ACTIVE_LOW),
    _battery(Config::BATTERY_ADC_PIN, Config::BATTERY_EMPTY_V, Config::BATTERY_FULL_V),
    _gps(_modem),                              
    _comm(_serialAt, _modem),                  // Communication controller - rieši sieť, MQTT a TLS komunikáciu
    _runtimeConfig(),                          // Ukladá nastaviteľné intervaly
    _commandHandler(_led, _runtimeConfig),     // Spracúva prijaté príkazy
    _telemetryService(_led, _battery, _gps, _comm, _runtimeConfig),
    _recovery(),                               // Sleduje chyby a obnovuje spojenie
    _lastTelemetryAt(0),
    _lastMqttReconnectAt(0),
    _lastNetworkReconnectAt(0),
    _lastBatteryPollAt(0),
    _locationPublishPending(false) {
}

void DeviceController::begin() {
  // Vytvorí všetky MQTT témy
  setupTopics();

  // Načíta uložené intervaly z pamäte
  _runtimeConfig.begin();

  _led.begin(false);
  _battery.begin();

  // Spustí modem, TLS a MQTT komunikáciu
  _comm.begin();

  // Nastaví interval GPS a spustí GPS
  _gps.setPollIntervalMs(_runtimeConfig.gpsPollIntervalMs());
  _gps.begin();

  // Hneď po štarte skúsi pripojiť sieť a MQTT
  ensureNetwork();
  ensureMQTT();

  // Spustí sledovanie stavu komunikácie
  _recovery.begin(millis(), _comm.isNetworkConnected(), _comm.mqttConnected());
}

void DeviceController::loop() {
  unsigned long now = millis();

  _comm.mqttLoop();

  // Vyberie prijaté MQTT správy z fronty a spracuje ich
  String topic;
  String payload;
  while (_comm.popMqttMessage(topic, payload)) {
    _recovery.markMqttOk(millis());
    onMqttMessage(topic, payload);
  }

  // Umožní meniť GPS interval počas behu programu
  _gps.setPollIntervalMs(_runtimeConfig.gpsPollIntervalMs());

  // Skúsi načítať novú GPS polohu
  bool newGpsFix = _gps.update();
  if (newGpsFix) {
    _locationPublishPending = true;
  }

  // V nastavenom intervale obnoví stav batérie
  if (now - _lastBatteryPollAt >= _runtimeConfig.batteryPollIntervalMs()) {
    _lastBatteryPollAt = now;
    _battery.update();
  }

  // Kontroluje a udržiava pripojenie do siete
  ensureNetwork();
  if (_comm.isNetworkConnected()) {
    _recovery.markNetworkOk(now);
  }


  if (!_comm.isNetworkConnected()) {
    if (_comm.mqttConnected()) {
      _comm.mqttDisconnect();
    }

    _recovery.tick(
      now,
      _comm.isNetworkConnected(),
      _comm.mqttConnected(),
      _runtimeConfig.telemetryIntervalMs(),
      _comm
    );
    return;
  }

  ensureMQTT();
  if (_comm.mqttConnected()) {
    _recovery.markMqttOk(now);
  }

  if (!_comm.mqttConnected()) {
    _recovery.tick(
      now,
      _comm.isNetworkConnected(),
      _comm.mqttConnected(),
      _runtimeConfig.telemetryIntervalMs(),
      _comm
    );
    return;
  }

  _comm.mqttLoop();

  // Spracuje ďalšie prijaté správy
  while (_comm.popMqttMessage(topic, payload)) {
    _recovery.markMqttOk(millis());
    onMqttMessage(topic, payload);
  }

  // Ak prišla nová platná GPS poloha, odošle ju
  if (_locationPublishPending && _gps.hasFix()) {
    publishLocation();
    _locationPublishPending = false;
  }

  // V pravidelnom intervale odošle telemetriu
  if (now - _lastTelemetryAt >= _runtimeConfig.telemetryIntervalMs()) {
    _lastTelemetryAt = now;
    publishTelemetry();
  }

  // Skontroluje stav komunikácie a prípadne spustí obnovu
  _recovery.tick(
    now,
    _comm.isNetworkConnected(),
    _comm.mqttConnected(),
    _runtimeConfig.telemetryIntervalMs(),
    _comm
  );
}

void DeviceController::setupTopics() {
  
  _topicBase = String("pettracker/devices/") + Config::DEVICE_ID;

  // Vytvorí jednotlivé topic-y
  _topicTelemetry = makeTopic("telemetry");
  _topicStatus = makeTopic("status");
  _topicCmd = makeTopic("cmd");
  _topicAck = makeTopic("cmd/ack");
  _topicLocation = makeTopic("location");
}

String DeviceController::makeTopic(const char* suffix) const {
  return _topicBase + "/" + suffix;
}

void DeviceController::publishLocation() {
  JsonDocument doc;
  _telemetryService.buildLocation(doc);
  publishJson(_topicLocation, doc, false);
}

void DeviceController::ensureNetwork() {
  
  if (_comm.isNetworkConnected()) {
    return;
  }

  unsigned long now = millis();
  if (now - _lastNetworkReconnectAt < _runtimeConfig.networkReconnectIntervalMs()) {
    return;
  }

  _lastNetworkReconnectAt = now;
  connectNetworkAttempt();
}

bool DeviceController::connectNetworkAttempt() {
  Serial.println("NB-IoT connect attempt...");

  const bool ok = _comm.ensureNetworkConnection();

  if (ok) {
    _recovery.markNetworkOk(millis());
  } else {
    _recovery.noteNetworkFailure();
  }

  return ok;
}

void DeviceController::ensureMQTT() {
  
  if (_comm.mqttConnected()) {
    return;
  }

  
  unsigned long now = millis();
  if (now - _lastMqttReconnectAt < _runtimeConfig.mqttReconnectIntervalMs()) {
    return;
  }

  _lastMqttReconnectAt = now;
  connectMQTT();
}

bool DeviceController::connectMQTT() {
  
  if (!_comm.isNetworkConnected()) {
    return false;
  }

  Serial.println("Connecting MQTTS...");

  // CPripojí MQTT a začne odoberať príkazy pre toto zariadenie
  bool ok = _comm.mqttConnect(_topicCmd, 0);

  if (!ok) {
    _recovery.noteMqttFailure();
    Serial.println("MQTTS connect failed.");
    return false;
  }

  // Pri úspechu označí MQTT za funkčné a odošle online stav
  _recovery.markMqttOk(millis());
  publishStatus("online");
  return true;
}

bool DeviceController::publishJson(const String& topic, JsonDocument& doc, bool retained) {
  String payload;
  serializeJson(doc, payload);

  // Odošle JSON správu cez komunikačnú vrstvu
  const bool ok = _comm.mqttPublish(topic, payload, 0, retained);

  // Uloží výsledok odoslania do recovery logiky
  _recovery.notePublishResult(ok, millis());

  return ok;
}

void DeviceController::publishAck(const CommandResult& result) {
  JsonDocument doc;

  const char* requestId = result.requestId.length() > 0 ? result.requestId.c_str() : nullptr;
  const char* command = result.command.length() > 0 ? result.command.c_str() : nullptr;

  _telemetryService.buildAck(doc, result.result, command, requestId);
  publishJson(_topicAck, doc, false);
}

void DeviceController::publishStatus(const char* status) {
  JsonDocument doc;
  _telemetryService.buildStatus(doc, status);
  publishJson(_topicStatus, doc, true);
}

void DeviceController::publishTelemetry() {
  JsonDocument doc;
  _telemetryService.buildTelemetry(doc);
  publishJson(_topicTelemetry, doc, false);
}

void DeviceController::onMqttMessage(const String& topic, const String& payload) {
  Serial.println("=== MQTT MESSAGE RECEIVED ===");
  Serial.print("Topic: ");
  Serial.println(topic);
  Serial.print("Payload: ");
  Serial.println(payload);


  if (topic != _topicCmd) {
    Serial.println("Ignoring message on unexpected topic");
    return;
  }

  JsonDocument doc;
  DeserializationError err = deserializeJson(doc, payload);

  // Ak JSON nie je správny, odošle ACK s chybou
  if (err) {
    Serial.print("JSON parse failed: ");
    Serial.println(err.c_str());

    CommandResult res;
    res.result = "invalid_json";
    publishAck(res);
    return;
  }

  // Spracuje príkaz a odošle ACK
  CommandResult result = _commandHandler.handle(doc);
  publishAck(result);

  // Ak treba, po zmene odošle aj nový status
  if (result.shouldPublishStatus) {
    publishStatus("online");
  }
}