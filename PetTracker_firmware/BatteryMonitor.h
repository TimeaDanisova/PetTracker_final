#ifndef BATTERY_MONITOR_H
#define BATTERY_MONITOR_H

#include <Arduino.h>

// Stará sa o meranie batérie, výpočet napätia a približných percent
class BatteryMonitor {
public:
  // adcPin       = pin na meranie batérie
  // emptyVoltage = napätie, ktoré berieme ako 0 %
  // fullVoltage  = napätie, ktoré berieme ako 100 %
  BatteryMonitor(uint8_t adcPin, float emptyVoltage, float fullVoltage);

  // Nastaví ADC a urobí prvé meranie
  void begin();

  // Obnoví aktuálne meranie batérie
  void update();

  uint16_t raw() const;


  float voltage() const;

  // Vráti odhad percent batérie. -1 znamená neplatné meranie
  int percent() const;

  // Vráti true, ak je zariadenie pravdepodobne napájané cez USB
  bool isUsbPowered() const;

private:

  uint8_t _adcPin;

  // Napätia použité pri výpočte percent
  float _emptyVoltage;
  float _fullVoltage;

  // Referenčné napätie ADC po kalibrácii
  uint32_t _vrefMv = 1100;

  uint16_t _raw = 0;

  float _voltage = 0.0f;

  int _percent = -1;

  // Prepočíta napätie na percentá
  int calculatePercent(float voltage) const;
};

#endif