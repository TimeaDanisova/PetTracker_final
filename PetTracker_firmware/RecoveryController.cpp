#include "RecoveryController.h"

#include "Config.h"
#include "CommunicationController.h"

RecoveryController::RecoveryController() {
}

void RecoveryController::begin(unsigned long now, bool networkConnected, bool mqttConnected) {
  _lastHealthCheckAt = now;
  _lastRecoveryAt = 0;

  // Nastaví čas posledného funkčného spojenia podľa stavu pri štarte
  _lastNetworkOkAt = networkConnected ? now : 0;
  _lastMqttOkAt = mqttConnected ? now : 0;

  // Vynuluje všetky počítadlá chýb
  _networkFailureCount = 0;
  _mqttFailureCount = 0;
  _publishFailureCount = 0;
  _modemRecoveryCount = 0;
}

void RecoveryController::markNetworkOk(unsigned long now) {
  _lastNetworkOkAt = now;
  _networkFailureCount = 0;
}

void RecoveryController::markMqttOk(unsigned long now) {
  _lastMqttOkAt = now;
  _mqttFailureCount = 0;
}

void RecoveryController::noteNetworkFailure() {
  incrementCounter(_networkFailureCount);

  Serial.print("Network connect failure count: ");
  Serial.println(_networkFailureCount);
}

void RecoveryController::noteMqttFailure() {
  incrementCounter(_mqttFailureCount);

  Serial.print("MQTT connect failure count: ");
  Serial.println(_mqttFailureCount);
}

void RecoveryController::notePublishResult(bool ok, unsigned long now) {
  if (ok) {
    // Ak sa odoslanie podarilo, vynuluje chyby publish a uloží čas úspechu
    _publishFailureCount = 0;
    _lastMqttOkAt = now;
    return;
  }

  incrementCounter(_publishFailureCount);

  Serial.print("MQTT publish failure count: ");
  Serial.println(_publishFailureCount);
}

void RecoveryController::tick(
  unsigned long now,
  bool networkConnected,
  bool mqttConnected,
  uint32_t telemetryIntervalMs,
  CommunicationController& comm
) {
  // Kontrolu stavu robí len v nastavenom intervale
  if (now - _lastHealthCheckAt < Config::HEALTHCHECK_INTERVAL_MS) {
    return;
  }
  _lastHealthCheckAt = now;

  // Ak je príliš veľa chýb siete, skúsi obnovu komunikácie
  if (_networkFailureCount >= Config::MAX_NETWORK_FAILURES_BEFORE_MODEM_RESET) {
    recoverDeviceComms("too many network failures", now, comm);
    return;
  }

  // Ak je príliš veľa chýb MQTT pripojenia, skúsi obnovu
  if (_mqttFailureCount >= Config::MAX_MQTT_FAILURES_BEFORE_MODEM_RESET) {
    recoverDeviceComms("too many MQTT connect failures", now, comm);
    return;
  }

  if (_publishFailureCount >= Config::MAX_PUBLISH_FAILURES_BEFORE_MODEM_RESET) {
    recoverDeviceComms("too many MQTT publish failures", now, comm);
    return;
  }

  // Ak sieť dlhší čas nefunguje, spustí obnovu
  if (!networkConnected &&
      _lastNetworkOkAt > 0 &&
      now - _lastNetworkOkAt >= Config::NETWORK_STALE_RECOVERY_AFTER_MS) {
    recoverDeviceComms("network stale for too long", now, comm);
    return;
  }

  // Čas pre obnovu MQTT sa prispôsobí intervalu telemetrie
  unsigned long mqttStaleAfterMs = telemetryIntervalMs * 3UL;
  if (mqttStaleAfterMs < Config::MQTT_STALE_RECOVERY_AFTER_MS) {
    mqttStaleAfterMs = Config::MQTT_STALE_RECOVERY_AFTER_MS;
  }
  if (mqttStaleAfterMs > 1800000UL) {
    mqttStaleAfterMs = 1800000UL; // 30 min cap
  }

  // Ak sieť funguje, ale MQTT nie, a trvá to príliš dlho, spustí obnovu
  if (networkConnected &&
      !mqttConnected &&
      _lastMqttOkAt > 0 &&
      now - _lastMqttOkAt >= mqttStaleAfterMs) {
    recoverDeviceComms("MQTT stale for too long", now, comm);
    return;
  }
}

bool RecoveryController::recoverDeviceComms(
  const char* reason,
  unsigned long now,
  CommunicationController& comm
) {
  // Zabráni tomu, aby sa obnova spúšťala príliš často za sebou
  if (now - _lastRecoveryAt < Config::MODEM_RECOVERY_COOLDOWN_MS) {
    Serial.println("Recovery skipped due to cooldown.");
    return false;
  }

  _lastRecoveryAt = now;

  Serial.println("=== DEVICE COMM RECOVERY ===");
  Serial.print("Reason: ");
  Serial.println(reason);

  const bool modemRecovered = comm.recoverModem();

  // Po pokuse o obnovu vynuluje počítadlá chýb
  _networkFailureCount = 0;
  _mqttFailureCount = 0;
  _publishFailureCount = 0;
  _lastNetworkOkAt = 0;
  _lastMqttOkAt = 0;

  incrementCounter(_modemRecoveryCount);

  Serial.print("Modem recovery count: ");
  Serial.println(_modemRecoveryCount);

  // Ak je obnov príliš veľa, reštartuje ESP
  if (_modemRecoveryCount >= Config::MAX_MODEM_RECOVERIES_BEFORE_ESP_RESTART) {
    Serial.println("Too many modem recoveries. Restarting ESP...");
    delay(1000);
    ESP.restart();
  }

  if (!modemRecovered) {
    Serial.println("Modem recovery failed.");
    return false;
  }

  Serial.println("Modem recovery finished.");
  return true;
}

void RecoveryController::incrementCounter(uint8_t& value) {
  if (value < 255) {
    value++;
  }
}