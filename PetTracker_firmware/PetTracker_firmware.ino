#include "DeviceController.h"

// Hlavná inštancia, ktorá riadi celý firmvér zariadenia
DeviceController device;

void setup() {
  // Spustí sériovú komunikáciu pre výpisy
  Serial.begin(115200);

  delay(1000);

  // pustí všetky hlavné časti zariadenia
  device.begin();
}

void loop() {
  // Spustí hlavnú slučku zariadenia
  device.loop();
}