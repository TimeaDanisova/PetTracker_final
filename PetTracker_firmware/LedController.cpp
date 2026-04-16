#include "LedController.h"

LedController::LedController(uint8_t pin, bool activeLow)
  : _pin(pin), _activeLow(activeLow), _isOn(false) {
}

void LedController::begin(bool initialState) {

  pinMode(_pin, OUTPUT);
  set(initialState);
}

void LedController::set(bool on) {
  
  _isOn = on;
  digitalWrite(_pin, outputLevelFor(on));
}

void LedController::toggle() {
  
  set(!_isOn);
}

bool LedController::isOn() const {
  return _isOn;
}

uint8_t LedController::outputLevelFor(bool on) const {
 
  if (_activeLow) {
    return on ? LOW : HIGH;
  }
  return on ? HIGH : LOW;
}