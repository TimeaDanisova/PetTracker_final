#ifndef CONFIG_H
#define CONFIG_H

#include <Arduino.h>

#ifndef TINY_GSM_MODEM_SIM7000SSL
#define TINY_GSM_MODEM_SIM7000SSL
#endif

#ifndef TINY_GSM_RX_BUFFER
#define TINY_GSM_RX_BUFFER 1024
#endif

namespace Config {
  constexpr char FW_VERSION[] = "1.0.0";

  constexpr char APN[] = "nbiot.telekom.sk";

  constexpr char MQTT_HOST[] = "mqtt.bakalarka.sk";
  constexpr uint16_t MQTT_PORT = 8883;

  constexpr char DEVICE_ID[] = "LARAVEL_DEVICE_ID";
  constexpr char MQTT_USER[] = "MQTT_SERVER_USER_ID";
  constexpr char MQTT_PASS[] = "MQTT_SERVER_PASSWORD";
  constexpr char CLIENT_ID[] = "LARAVEL_OWNER_ID";

  constexpr char MQTT_CA_FILE_NAME[] = "rootca.pem";

  constexpr unsigned long DEFAULT_TELEMETRY_INTERVAL_MS         = 10000;
  constexpr unsigned long DEFAULT_GPS_POLL_INTERVAL_MS          = 10000;
  constexpr unsigned long DEFAULT_BATTERY_POLL_INTERVAL_MS      = 30000;
  constexpr unsigned long DEFAULT_NETWORK_RECONNECT_INTERVAL_MS = 30000;
  constexpr unsigned long DEFAULT_MQTT_RECONNECT_INTERVAL_MS    = 5000;

  constexpr unsigned long GPS_FIX_STALE_AFTER_MS = 30000;

  constexpr unsigned long NETWORK_INFO_REFRESH_INTERVAL_MS = 30000;

  constexpr uint16_t MQTT_KEEPALIVE_SECONDS = 15;
  constexpr uint16_t MQTT_SOCKET_TIMEOUT_SECONDS = 30;
  constexpr size_t MQTT_BUFFER_SIZE = 1024;
  constexpr size_t MQTT_RX_QUEUE_SIZE = 4;

  constexpr uint8_t LED_PIN = 12;
  constexpr bool LED_ACTIVE_LOW = true;

  constexpr uint8_t BATTERY_ADC_PIN = 35;
  constexpr float BATTERY_EMPTY_V = 3.40f;
  constexpr float BATTERY_FULL_V  = 4.20f;

  constexpr uint32_t MODEM_UART_BAUD = 115200;
  constexpr uint8_t MODEM_TX_PIN = 27;
  constexpr uint8_t MODEM_RX_PIN = 26;
  constexpr uint8_t MODEM_PWR_PIN = 4;
  constexpr uint8_t MODEM_DTR_PIN = 25;
  constexpr uint8_t MODEM_RST_PIN = 5;

  constexpr unsigned long MODEM_BOOT_PULSE_MS = 1200;
  constexpr unsigned long MODEM_BOOT_WAIT_MS  = 5000;
  constexpr unsigned long MODEM_INIT_WAIT_MS  = 300;

  constexpr unsigned long SIM_READY_TIMEOUT_MS            = 30000;
  constexpr unsigned long NETWORK_REGISTRATION_TIMEOUT_MS = 180000;

  constexpr unsigned long AT_SHORT_TIMEOUT_MS    = 3000;
  constexpr unsigned long AT_MEDIUM_TIMEOUT_MS   = 8000;
  constexpr unsigned long AT_LONG_TIMEOUT_MS     = 20000;
  constexpr unsigned long FILE_UPLOAD_TIMEOUT_MS = 20000;

  constexpr unsigned long HEALTHCHECK_INTERVAL_MS              = 10000;
  constexpr unsigned long NETWORK_STALE_RECOVERY_AFTER_MS      = 600000;   
  constexpr unsigned long MQTT_STALE_RECOVERY_AFTER_MS         = 300000;   
  constexpr unsigned long MODEM_RECOVERY_COOLDOWN_MS           = 120000;   

  constexpr uint8_t MAX_NETWORK_FAILURES_BEFORE_MODEM_RESET    = 5;
  constexpr uint8_t MAX_MQTT_FAILURES_BEFORE_MODEM_RESET       = 5;
  constexpr uint8_t MAX_PUBLISH_FAILURES_BEFORE_MODEM_RESET    = 5;
  constexpr uint8_t MAX_MODEM_RECOVERIES_BEFORE_ESP_RESTART    = 3;
}

#endif