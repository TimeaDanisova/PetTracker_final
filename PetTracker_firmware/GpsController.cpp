#include "GpsController.h"

GpsController::GpsController(TinyGsm& modem)
  : _modem(modem) {
}

void GpsController::begin() {
  // Zabráni opakovanej inicializácii
  if (_begun) {
    return;
  }

  _begun = true;

  Serial.println("=== GPS BEGIN ===");

  // Skúsi zapnúť GPS v modeme
  _gpsEnabled = enableGps();

  Serial.print("GPS enabled: ");
  Serial.println(_gpsEnabled ? "YES" : "NO");
}

void GpsController::setPollIntervalMs(uint32_t intervalMs) {
  _pollIntervalMs = intervalMs;
}

uint32_t GpsController::pollIntervalMs() const {
  return _pollIntervalMs;
}

bool GpsController::isGpsEnabled() const {
  return _gpsEnabled;
}

const GpsController::Fix& GpsController::fix() const {
  return _fix;
}

bool GpsController::hasFix() const {
  // Ak ešte nikdy neprišla platná poloha, vráti false
  if (!_fix.valid) {
    return false;
  }

  // Starú polohu po určitom čase neberie ako platnú
  return (millis() - _fix.updatedAtMs) <= Config::GPS_FIX_STALE_AFTER_MS;
}

bool GpsController::enableGps() {
  // Zapne napájanie GPS časti modemu
  _modem.sendAT("+SGPIO=0,4,1,1");
  _modem.waitResponse(1000L);

  // Zapne GPS cez TinyGSM
  bool ok = _modem.enableGPS();

  Serial.print("enableGPS(): ");
  Serial.println(ok ? "OK" : "FAILED");

  return ok;
}

bool GpsController::update() {
  // Ak GPS ešte nebolo spustené, nič nerobí
  if (!_begun) {
    return false;
  }

  // Ak GPS nie je zapnuté, skúsi ho zapnúť znova
  if (!_gpsEnabled) {
    _gpsEnabled = enableGps();
    if (!_gpsEnabled) {
      return false;
    }
  }

  // Dodrží nastavený interval čítania GPS
  const unsigned long now = millis();
  if (now - _lastPollAt < _pollIntervalMs) {
    return false;
  }
  _lastPollAt = now;

  // Premenné, do ktorých sa načíta GPS poloha
  float lat = 0.0f;
  float lon = 0.0f;
  float speed = 0.0f;
  float alt = 0.0f;
  float accuracy = 0.0f;

  int vsat = 0;
  int usat = 0;

  int year = 0;
  int month = 0;
  int day = 0;
  int hour = 0;
  int minute = 0;
  int second = 0;

  // Skúsi získať novú GPS polohu z modemu
  bool ok = _modem.getGPS(
    &lat,
    &lon,
    &speed,
    &alt,
    &vsat,
    &usat,
    &accuracy,
    &year,
    &month,
    &day,
    &hour,
    &minute,
    &second
  );

  if (!ok) {
    Serial.println("GPS poll: no fresh fix.");

    // Ak GPS nevrátilo polohu, vypíše surové GPS dáta
    String raw = _modem.getGPSraw();
    Serial.print("GPS raw: ");
    Serial.println(raw);

    return false;
  }

  // Uloží novú GPS polohu do vnútornej štruktúry
  _fix.valid = true;
  _fix.latitude = lat;
  _fix.longitude = lon;
  _fix.speedKmph = speed;
  _fix.altitudeM = alt;
  _fix.accuracyM = accuracy;
  _fix.visibleSatellites = vsat;
  _fix.usedSatellites = usat;
  _fix.year = year;
  _fix.month = month;
  _fix.day = day;
  _fix.hour = hour;
  _fix.minute = minute;
  _fix.second = second;
  _fix.updatedAtMs = millis();

  Serial.print("GPS fix: ");
  Serial.print(_fix.latitude, 6);
  Serial.print(", ");
  Serial.print(_fix.longitude, 6);
  Serial.println();

  return true;
}