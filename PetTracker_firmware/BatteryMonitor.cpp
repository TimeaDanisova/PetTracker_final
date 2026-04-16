#include "BatteryMonitor.h"

#include <esp_adc_cal.h>

BatteryMonitor::BatteryMonitor(uint8_t adcPin, float emptyVoltage, float fullVoltage)
  : _adcPin(adcPin), _emptyVoltage(emptyVoltage), _fullVoltage(fullVoltage) {
}

void BatteryMonitor::begin() {
  // Nastaví ADC na 12 bitov
  analogReadResolution(12);

  analogSetPinAttenuation(_adcPin, ADC_11db);

  // Kalibrácia ACD
  esp_adc_cal_characteristics_t adcChars;
  esp_adc_cal_value_t valueType = esp_adc_cal_characterize(
    ADC_UNIT_1,
    ADC_ATTEN_DB_11,
    ADC_WIDTH_BIT_12,
    1100,
    &adcChars
  );

  (void)valueType;

  // Uloží kalibrované referenčné napätie
  _vrefMv = adcChars.vref;

  // Hneď po štarte urobí prvé meranie batérie
  update();
}

void BatteryMonitor::update() {
  
  _raw = analogRead(_adcPin);

  // Pri napájaní cez USB môže byť hodnota 0
  // Vtedy sa meranie batérie neberie ako platné
  if (_raw == 0) {
    _voltage = 0.0f;
    _percent = -1;
    return;
  }

  // Prepočíta ADC hodnotu na napätie batérie
  _voltage = ((float)_raw / 4095.0f) * 2.0f * 3.3f * ((float)_vrefMv / 1000.0f);

  // Prepočíta napätie na približné percentá batérie
  _percent = calculatePercent(_voltage);
}

uint16_t BatteryMonitor::raw() const {
  return _raw;
}

float BatteryMonitor::voltage() const {
  return _voltage;
}

int BatteryMonitor::percent() const {
  return _percent;
}

bool BatteryMonitor::isUsbPowered() const {
  // Ak je hodnota 0 alebo veľmi nízka, zariadenie berieme ako napájané cez USB
  return _raw == 0 || _voltage < 0.05f;
}

int BatteryMonitor::calculatePercent(float voltage) const {
  // Veľmi nízke napätie znamená neplatné meranie alebo napájanie cez USB
  if (voltage <= 0.05f) {
    return -1;
  }

  // Prepočet napätia na percentá medzi minimom a maximom
  float pct = ((voltage - _emptyVoltage) / (_fullVoltage - _emptyVoltage)) * 100.0f;


  if (pct < 0.0f) pct = 0.0f;
  if (pct > 100.0f) pct = 100.0f;


  return (int)(pct + 0.5f);
}