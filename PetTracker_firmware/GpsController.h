#ifndef GPS_CONTROLLER_H
#define GPS_CONTROLLER_H

#include <Arduino.h>

#include "Config.h"

#include <TinyGsmClient.h>

// Stará sa o GPS v modeme a pravidelné čítanie polohy
class GpsController {
public:
  // Jedna uložená GPS poloha
  struct Fix {
    bool valid = false;

    float latitude = 0.0f;
    float longitude = 0.0f;
    float speedKmph = 0.0f;
    float altitudeM = 0.0f;
    float accuracyM = 0.0f;

    int visibleSatellites = 0;
    int usedSatellites = 0;

    int year = 0;
    int month = 0;
    int day = 0;
    int hour = 0;
    int minute = 0;
    int second = 0;

    // Čas v millis(), kedy bola poloha naposledy uložená
    unsigned long updatedAtMs = 0;
  };

  explicit GpsController(TinyGsm& modem);

  // Spustí GPS časť
  void begin();

  // Skúsi načítať novú GPS polohu
  // Vráti true len vtedy, keď prišla nová poloha
  bool update();

  // Nastaví, ako často sa má GPS čítať
  void setPollIntervalMs(uint32_t intervalMs);
  uint32_t pollIntervalMs() const;

  // Informácie o stave GPS
  bool isGpsEnabled() const;
  bool hasFix() const;
  const Fix& fix() const;

private:
  TinyGsm& _modem;

  bool _begun = false;
  bool _gpsEnabled = false;

  unsigned long _lastPollAt = 0;
  uint32_t _pollIntervalMs = Config::DEFAULT_GPS_POLL_INTERVAL_MS;

  Fix _fix;

  // Zapne GPS v modeme
  bool enableGps();
};

#endif