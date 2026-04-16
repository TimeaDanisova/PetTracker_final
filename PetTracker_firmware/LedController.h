#ifndef LED_CONTROLLER_H
#define LED_CONTROLLER_H

#include <Arduino.h>


class LedController {
public:
  LedController(uint8_t pin, bool activeLow);

  void begin(bool initialState = false);

  void set(bool on);

  void toggle();

  bool isOn() const;

private:
  uint8_t _pin;
  bool _activeLow;
  bool _isOn;

  uint8_t outputLevelFor(bool on) const;
};

#endif