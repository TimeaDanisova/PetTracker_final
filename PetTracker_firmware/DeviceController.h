#ifndef DEVICE_CONTROLLER_H
#define DEVICE_CONTROLLER_H

#include <Arduino.h>
#include <ArduinoJson.h>
#include <HardwareSerial.h>

#include "Config.h"

#include <TinyGsmClient.h>

#include "LedController.h"
#include "BatteryMonitor.h"
#include "GpsController.h"
#include "CommunicationController.h"
#include "RuntimeConfig.h"
#include "CommandHandler.h"
#include "TelemetryService.h"
#include "RecoveryController.h"

// Hlavná inštancia, ktorá riadi celé zariadenie
// Správa sieťovej komunikácie, GPS, stavu batérie, telemetrie a riadiacich príkazov
class DeviceController {
public:
  DeviceController();

  void begin();

  void loop();

private:

  HardwareSerial _serialAt;
  TinyGsm _modem;

  LedController _led;
  BatteryMonitor _battery;
  GpsController _gps;
  CommunicationController _comm;

  RuntimeConfig _runtimeConfig;
  CommandHandler _commandHandler;
  TelemetryService _telemetryService;
  RecoveryController _recovery;

  // Časy posledných pravidelných akcií
  unsigned long _lastTelemetryAt;
  unsigned long _lastMqttReconnectAt;
  unsigned long _lastNetworkReconnectAt;
  unsigned long _lastBatteryPollAt;

  // Nastaví sa keď príde nová GPS poloha a má sa odoslať
  bool _locationPublishPending;

  // MQTT témy používané zariadením
  String _topicBase;
  String _topicTelemetry;
  String _topicStatus;
  String _topicCmd;
  String _topicAck;
  String _topicLocation;

  // Spracuje jednu prijatú MQTT správu
  void onMqttMessage(const String& topic, const String& payload);

  // Pomocné funkcie pre MQTT témy
  void setupTopics();
  String makeTopic(const char* suffix) const;

  // Kontrola a udržiavanie spojenia
  void ensureNetwork();
  bool connectNetworkAttempt();

  void ensureMQTT();
  bool connectMQTT();

  bool publishJson(const String& topic, JsonDocument& doc, bool retained = false);
  void publishAck(const CommandResult& result);
  void publishStatus(const char* status);
  void publishTelemetry();
  void publishLocation();
};

#endif