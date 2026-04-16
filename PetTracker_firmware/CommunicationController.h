#ifndef COMMUNICATION_CONTROLLER_H
#define COMMUNICATION_CONTROLLER_H

#include <Arduino.h>
#include <HardwareSerial.h>

#include "Config.h"

#include <TinyGsmClient.h>
#include <PubSubClient.h>

// Stará sa o modem, dátové spojenie, TLS a MQTT komunikáciu
class CommunicationController {
public:
  CommunicationController(HardwareSerial& serialAt, TinyGsm& modem);

  // Spustí sériovú komunikáciu, modem a MQTT klienta
  void begin();

  // Zabezpečí pripojenie modemu do siete a vytvorenie dátového spojenia
  bool ensureNetworkConnection();
  bool isModemReady() const;
  bool isNetworkConnected() const;

  // Funkcie pre MQTT spojenie
  bool mqttConnect(const String& subscribeTopic, int qos = 1);
  bool mqttConnected();
  bool mqttDisconnect();
  bool mqttPublish(const String& topic, const String& payload, int qos = 0, bool retain = false);
  void mqttLoop();

  //  Vráti jednu prijatú MQTT správu z fronty
  bool popMqttMessage(String& topic, String& payload);  

  // Pokúsi sa obnoviť komunikáciu s modemom po opakovaných chybách
  bool recoverModem();

  // Uložené informácie o sieti
  String ipAddress() const;
  String operatorName() const;
  int signalQuality() const;
  int signalDbm() const;
  const char* networkType() const;

private:
  // Malá fronta pre prijaté MQTT správy
  struct PendingMqttMessage {
    String topic;
    String payload;
  };

  HardwareSerial& _serialAt;
  TinyGsm& _modem;
  TinyGsmClientSecure _secureClient;
  PubSubClient _mqtt;

  bool _begun = false;
  bool _modemReady = false;
  bool _networkReady = false;
  bool _mqttTlsReady = false;
  bool _mqttOnline = false;

  unsigned long _lastNetworkInfoRefreshAt = 0;

  String _ipAddress;
  String _operatorName;
  int _signalQuality = 99;
  int _signalDbm = -999;

  PendingMqttMessage _mqttQueue[Config::MQTT_RX_QUEUE_SIZE];
  size_t _mqttQueueHead = 0;
  size_t _mqttQueueTail = 0;
  size_t _mqttQueueCount = 0;

  // Statický most medzi callbackom knižnice a triedou
  static CommunicationController* _instance;
  static void staticMqttCallback(char* topic, byte* payload, unsigned int length);
  void onMqttMessage(char* topic, byte* payload, unsigned int length);

  // Pomocné funkcie pre modem
  void preparePins();
  void flushAT();
  void drainSerial(uint32_t durationMs = 20);

  void powerKeyPulseActiveLow();
  void hardResetPulse();

  bool tryBasicAT(uint8_t tries = 5);
  bool ensureModemReadyInternal();
  bool waitForSimReady(uint32_t timeoutMs);
  bool configureModemForNbiot();
  bool connectPacketData();
  bool disconnectPacketData();
  bool queryPacketDataIp(String& ip);
  void refreshNetworkInfo();
  int csqToDbm(int csq) const;

  // Pomocné funkcie pre TLS a certifikát
  String trimPem(const char* pem) const;
  String atReadFinal(uint32_t timeoutMs);
  bool atCmd(
    const char* label,
    const String& cmd,
    String* response = nullptr,
    uint32_t timeoutMs = Config::AT_MEDIUM_TIMEOUT_MS,
    bool allowError = false
  );
  bool atWriteFileRaw(const String& filename, const String& data);
  bool modemHasCaFile(const char* fileName);
  bool provisionCaFileIfMissing();
  bool ensureMqttTlsAssets();

  // Uloží prijatú MQTT správu do fronty
  void enqueueMqttMessage(const String& topic, const String& payload);
};

#endif