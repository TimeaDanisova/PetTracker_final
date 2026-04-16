#ifndef RECOVERY_CONTROLLER_H
#define RECOVERY_CONTROLLER_H

#include <Arduino.h>

class CommunicationController;

// Sleduje stav komunikácie a pri chybách spúšťa obnovu
class RecoveryController {
public:
  RecoveryController();

  // Spustí sledovanie stavu a vynuluje počítadlá
  void begin(unsigned long now, bool networkConnected, bool mqttConnected);

  // Označí úspešné spojenie siete alebo MQTT
  void markNetworkOk(unsigned long now);
  void markMqttOk(unsigned long now);

  void noteNetworkFailure();
  void noteMqttFailure();
  void notePublishResult(bool ok, unsigned long now);

  // Pravidelne kontroluje stav komunikácie
  void tick(
    unsigned long now,
    bool networkConnected,
    bool mqttConnected,
    uint32_t telemetryIntervalMs,
    CommunicationController& comm
  );

private:
  unsigned long _lastHealthCheckAt = 0;
  unsigned long _lastNetworkOkAt = 0;
  unsigned long _lastMqttOkAt = 0;
  unsigned long _lastRecoveryAt = 0;

  uint8_t _networkFailureCount = 0;
  uint8_t _mqttFailureCount = 0;
  uint8_t _publishFailureCount = 0;
  uint8_t _modemRecoveryCount = 0;

  // Spustí obnovu komunikácie alebo prípadný reštart
  bool recoverDeviceComms(
    const char* reason,
    unsigned long now,
    CommunicationController& comm
  );

  void incrementCounter(uint8_t& value);
};

#endif