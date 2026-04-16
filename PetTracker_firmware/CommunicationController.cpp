#include "CommunicationController.h"
#include "Certificates.h"

CommunicationController* CommunicationController::_instance = nullptr;

CommunicationController::CommunicationController(HardwareSerial& serialAt, TinyGsm& modem)
  : _serialAt(serialAt),
    _modem(modem),
    _secureClient(_modem),   // Zabezpečený klient pre TLS komunikáciu
    _mqtt(_secureClient) {   // MQTT beží nad týmto zabezpečeným spojením
}

void CommunicationController::begin() {
  if (_begun) {
    return;
  }

  _begun = true;
  _instance = this;

  Serial.println("=== COMMUNICATION BEGIN ===");

  // Pripraví piny modemu ešte pred spustením UART komunikácie
  preparePins();

  // Spustí sériovú komunikáciu s modemom SIM7000G
  _serialAt.begin(
    Config::MODEM_UART_BAUD,
    SERIAL_8N1,
    Config::MODEM_RX_PIN,
    Config::MODEM_TX_PIN
  );

  delay(Config::MODEM_INIT_WAIT_MS);


  _modemReady = ensureModemReadyInternal();

  if (!_modemReady) {
    Serial.println("Modem init failed.");
    return;
  }


  flushAT();
  _serialAt.println("ATE0");
  delay(300);

 
  flushAT();
  _serialAt.println("AT+CMEE=2");
  delay(300);

  // Nastaví základné parametre MQTT klienta
  _mqtt.setServer(Config::MQTT_HOST, Config::MQTT_PORT);
  _mqtt.setKeepAlive(Config::MQTT_KEEPALIVE_SECONDS);
  _mqtt.setSocketTimeout(Config::MQTT_SOCKET_TIMEOUT_SECONDS);
  _mqtt.setBufferSize(Config::MQTT_BUFFER_SIZE);
  _mqtt.setCallback(CommunicationController::staticMqttCallback);

  Serial.print("Modem ready: ");
  Serial.println(_modemReady ? "YES" : "NO");
}

bool CommunicationController::isModemReady() const {
  return _modemReady;
}

bool CommunicationController::isNetworkConnected() const {
  return _networkReady;
}

bool CommunicationController::mqttConnected() {
  const bool connected = _mqtt.connected();

  // Upraví vnútorný stav podľa reálneho stavu MQTT spojenia
  if (!connected) {
    _mqttOnline = false;
  }

  return _mqttOnline && connected;
}

String CommunicationController::ipAddress() const {
  return _ipAddress;
}

String CommunicationController::operatorName() const {
  return _operatorName;
}

int CommunicationController::signalQuality() const {
  return _signalQuality;
}

int CommunicationController::signalDbm() const {
  return _signalDbm;
}

const char* CommunicationController::networkType() const {
  return "nbiot";
}

void CommunicationController::preparePins() {
  // Udrží modem prebudený
  pinMode(Config::MODEM_DTR_PIN, OUTPUT);
  digitalWrite(Config::MODEM_DTR_PIN, LOW);

  // Nastaví piny pre zapnutie a reset modemu
  pinMode(Config::MODEM_PWR_PIN, OUTPUT);
  digitalWrite(Config::MODEM_PWR_PIN, HIGH);

  pinMode(Config::MODEM_RST_PIN, OUTPUT);
  digitalWrite(Config::MODEM_RST_PIN, HIGH);
}

void CommunicationController::flushAT() {
  // Vyčistí všetky čakajúce dáta zo sériovej linky
  while (_serialAt.available()) {
    _serialAt.read();
  }
}

void CommunicationController::drainSerial(uint32_t durationMs) {
  const unsigned long start = millis();

  while (millis() - start < durationMs) {
    while (_serialAt.available()) {
      _serialAt.read();
    }
    delay(2);
  }
}

void CommunicationController::powerKeyPulseActiveLow() {
  Serial.println("Trying PWRKEY active-low boot...");

  // Skúsi zapnúť modem cez PWRKEY pin
  digitalWrite(Config::MODEM_PWR_PIN, HIGH);
  delay(100);
  digitalWrite(Config::MODEM_PWR_PIN, LOW);
  delay(Config::MODEM_BOOT_PULSE_MS);
  digitalWrite(Config::MODEM_PWR_PIN, HIGH);
  delay(Config::MODEM_BOOT_WAIT_MS);
}

void CommunicationController::hardResetPulse() {
  Serial.println("Trying modem reset pulse...");

  // Skúsi hardvérový reset modemu
  digitalWrite(Config::MODEM_RST_PIN, HIGH);
  delay(100);
  digitalWrite(Config::MODEM_RST_PIN, LOW);
  delay(300);
  digitalWrite(Config::MODEM_RST_PIN, HIGH);
  delay(Config::MODEM_BOOT_WAIT_MS);
}

bool CommunicationController::tryBasicAT(uint8_t tries) {
  for (uint8_t i = 0; i < tries; i++) {
    flushAT();
    _serialAt.println("AT");

    unsigned long start = millis();
    String resp;

    while (millis() - start < 1200) {
      while (_serialAt.available()) {
        resp += (char)_serialAt.read();
      }
    }

    if (resp.indexOf("OK") >= 0) {
      Serial.println("Modem responded to AT.");
      return true;
    }

    delay(500);
  }

  return false;
}

bool CommunicationController::ensureModemReadyInternal() {
  // Najprv skúsi obyčajný AT príkaz
  if (tryBasicAT()) {
    return true;
  }

  // Ak to nepomôže, skúsi zapnutie cez PWRKEY
  powerKeyPulseActiveLow();
  if (tryBasicAT()) {
    return true;
  }

  // Nakoniec skúsi hardvérový reset
  hardResetPulse();
  if (tryBasicAT()) {
    return true;
  }

  return false;
}

bool CommunicationController::waitForSimReady(uint32_t timeoutMs) {
  const unsigned long start = millis();

  // Čaká, kým bude SIM karta pripravená
  while (millis() - start < timeoutMs) {
    flushAT();
    _serialAt.println("AT+CPIN?");

    unsigned long t = millis();
    String resp;

    while (millis() - t < 2000) {
      while (_serialAt.available()) {
        resp += (char)_serialAt.read();
      }
    }

    if (resp.indexOf("+CPIN: READY") >= 0) {
      return true;
    }

    delay(1500);
  }

  return false;
}

bool CommunicationController::configureModemForNbiot() {
  // Nastaví modem pre NB-IoT / LTE režim
  _modem.sendAT("+CNMP=38");
  _modem.waitResponse(3000L);

  _modem.sendAT("+CMNB=2");
  _modem.waitResponse(3000L);

  // Nastaví APN pre dátové spojenie
  _modem.sendAT("+CGDCONT=1,\"IP\",\"", Config::APN, "\"");
  _modem.waitResponse(3000L);

  // Zapne plný režim funkcií modemu
  _modem.sendAT("+CFUN=1");
  _modem.waitResponse(3000L);

  return true;
}

bool CommunicationController::queryPacketDataIp(String& ip) {
  // IP adresu má zmysel zisťovať len pri aktívnom dátovom spojení
  if (!_modem.isGprsConnected()) {
    return false;
  }

  IPAddress localIp = _modem.localIP();
  ip = localIp.toString();
  ip.trim();

  return ip.length() > 0 && ip != "0.0.0.0";
}

bool CommunicationController::disconnectPacketData() {
  _modem.gprsDisconnect();
  _networkReady = false;
  _mqttOnline = false;
  _ipAddress = "";
  return true;
}

bool CommunicationController::connectPacketData() {
  
  if (!waitForSimReady(Config::SIM_READY_TIMEOUT_MS)) {
    Serial.println("SIM not ready.");
    return false;
  }

  configureModemForNbiot();

  Serial.println("Waiting for network registration...");
  if (!_modem.waitForNetwork(Config::NETWORK_REGISTRATION_TIMEOUT_MS)) {
    Serial.println("waitForNetwork failed.");
    return false;
  }

  if (!_modem.isNetworkConnected()) {
    Serial.println("Modem reports network not connected.");
    return false;
  }

  Serial.println("Connecting PDP/APN...");
  if (!_modem.gprsConnect(Config::APN, "", "")) {
    Serial.println("gprsConnect failed.");
    return false;
  }

  // Skontroluje, či modem dostal IP adresu
  String currentIp;
  if (!queryPacketDataIp(currentIp)) {
    Serial.println("No IP after gprsConnect.");
    return false;
  }

  _ipAddress = currentIp;
  return true;
}

void CommunicationController::refreshNetworkInfo() {
  // Ak nie je spojenie aktívne, vymaže uložené údaje o sieti
  if (!_modemReady || !_networkReady) {
    _ipAddress = "";
    _operatorName = "";
    _signalQuality = 99;
    _signalDbm = -999;
    return;
  }

  String ip;
  if (queryPacketDataIp(ip)) {
    _ipAddress = ip;
  }

  _operatorName = _modem.getOperator();

  int csq = _modem.getSignalQuality();
  _signalQuality = csq;
  _signalDbm = csqToDbm(csq);

  _lastNetworkInfoRefreshAt = millis();
}

int CommunicationController::csqToDbm(int csq) const {
  // Hodnota 99 znamená, že signál nie je známy
  if (csq < 0 || csq > 31 || csq == 99) {
    return -999;
  }

  return -113 + (2 * csq);
}

bool CommunicationController::ensureNetworkConnection() {
  if (!_begun) {
    return false;
  }

  // Ak modem neodpovedá, skúsi ho znovu pripraviť
  if (!_modemReady) {
    _modemReady = ensureModemReadyInternal();
    if (!_modemReady) {
      _networkReady = false;
      return false;
    }
  }

  // Ak už modem hlási funkčné spojenie a má IP, použije ho
  String ip;
  if (_modem.isNetworkConnected() && _modem.isGprsConnected() && queryPacketDataIp(ip)) {
    _networkReady = true;
    _ipAddress = ip;

    if (millis() - _lastNetworkInfoRefreshAt >= Config::NETWORK_INFO_REFRESH_INTERVAL_MS || _ipAddress.length() == 0) {
      refreshNetworkInfo();
    }

    return true;
  }

  // Inak sa pokúsi vytvoriť celé spojenie znova
  _networkReady = connectPacketData();

  if (_networkReady) {
    refreshNetworkInfo();
  } else {
    _ipAddress = "";
    _operatorName = "";
    _signalQuality = 99;
    _signalDbm = -999;
    _mqttOnline = false;
  }

  return _networkReady;
}

String CommunicationController::trimPem(const char* pem) const {
  String s = pem ? String(pem) : String();
  s.trim();
  return s;
}

String CommunicationController::atReadFinal(uint32_t timeoutMs) {
  String resp;
  const uint32_t start = millis();


  while (millis() - start < timeoutMs) {
    while (_serialAt.available()) {
      const char c = static_cast<char>(_serialAt.read());
      resp += c;

      if (resp.indexOf("\r\nOK\r\n") >= 0 ||
          resp.indexOf("\r\nERROR\r\n") >= 0 ||
          resp.indexOf("+CME ERROR:") >= 0) {
        return resp;
      }
    }
    delay(10);
  }

  return resp;
}

bool CommunicationController::atCmd(
  const char* label,
  const String& cmd,
  String* response,
  uint32_t timeoutMs,
  bool allowError
) {
  flushAT();

  
  Serial.print("[AT] ");
  Serial.println(label);
  Serial.print("[AT>] ");
  Serial.println(cmd);

  _serialAt.print(cmd);
  _serialAt.print("\r");

  const String resp = atReadFinal(timeoutMs);

  Serial.print("[AT<] ");
  Serial.println(resp);

  if (response != nullptr) {
    *response = resp;
  }

  const bool ok = resp.indexOf("\r\nOK\r\n") >= 0;
  const bool err =
    resp.indexOf("\r\nERROR\r\n") >= 0 ||
    resp.indexOf("+CME ERROR:") >= 0;

  if (ok) {
    return true;
  }

  if (allowError && err) {
    return true;
  }

  return false;
}

bool CommunicationController::atWriteFileRaw(const String& filename, const String& data) {
  flushAT();

  const String cmd =
    "AT+CFSWFILE=3,\"" + filename + "\",0," + String(data.length()) + ",10000";

  Serial.println("[AT] Write CA file");
  Serial.print("[AT>] ");
  Serial.println(cmd);

  _serialAt.print(cmd);
  _serialAt.print("\r");

  delay(150);


  String early;
  const uint32_t t0 = millis();
  while (millis() - t0 < 500) {
    while (_serialAt.available()) {
      early += static_cast<char>(_serialAt.read());
    }
    delay(5);
  }

  if (early.length() > 0) {
    Serial.print("[AT<early] ");
    Serial.println(early);
  }

  if (early.indexOf("ERROR") >= 0 || early.indexOf("+CME ERROR:") >= 0) {
    return false;
  }

  Serial.print("[AT-DATA] sending bytes: ");
  Serial.println(data.length());

  // Zapíše obsah certifikátu do súboru v modeme
  _serialAt.write(reinterpret_cast<const uint8_t*>(data.c_str()), data.length());

  const String resp = atReadFinal(Config::FILE_UPLOAD_TIMEOUT_MS);

  Serial.print("[AT<] ");
  Serial.println(resp);

  return resp.indexOf("\r\nOK\r\n") >= 0;
}

bool CommunicationController::modemHasCaFile(const char* fileName) {
  String resp;

  if (!atCmd("FS init", "AT+CFSINIT")) {
    return false;
  }

  const bool ok = atCmd(
    "FS get file size",
    "AT+CFSGFIS=3,\"" + String(fileName) + "\"",
    &resp,
    5000,
    true
  );

  atCmd("FS term", "AT+CFSTERM", nullptr, 5000, true);

  if (!ok) {
    return false;
  }

  return resp.indexOf("+CFSGFIS:") >= 0 && resp.indexOf("\r\nOK\r\n") >= 0;
}

bool CommunicationController::provisionCaFileIfMissing() {
  if (!USE_BROKER_CA) {
    return true;
  }

  const String pem = trimPem(MQTT_CA_CERT);
  if (pem.length() < 100) {
    Serial.println("MQTT_CA_CERT looks empty or invalid.");
    return false;
  }

  
  if (modemHasCaFile(Config::MQTT_CA_FILE_NAME)) {
    Serial.print("CA file already present: ");
    Serial.println(Config::MQTT_CA_FILE_NAME);
    return true;
  }

  Serial.print("CA file missing, provisioning: ");
  Serial.println(Config::MQTT_CA_FILE_NAME);
  Serial.print("PEM length: ");
  Serial.println(pem.length());

  if (!atCmd("Enable verbose CME", "AT+CMEE=2")) {
    return false;
  }

  if (!atCmd("FS init", "AT+CFSINIT")) {
    return false;
  }

  // Ak je tam starý súbor, najprv ho zmaže
  if (!atCmd(
        "Delete old CA file",
        "AT+CFSDFILE=3,\"" + String(Config::MQTT_CA_FILE_NAME) + "\"",
        nullptr,
        5000,
        true
      )) {
    atCmd("FS term after delete failure", "AT+CFSTERM", nullptr, 5000, true);
    return false;
  }

  // Zapíše nový certifikát do modemu
  if (!atWriteFileRaw(String(Config::MQTT_CA_FILE_NAME), pem)) {
    atCmd("FS term after write failure", "AT+CFSTERM", nullptr, 5000, true);
    return false;
  }

  // Skontroluje, či sa súbor naozaj uložil
  String verifyResp;
  if (!atCmd(
        "Verify CA file size",
        "AT+CFSGFIS=3,\"" + String(Config::MQTT_CA_FILE_NAME) + "\"",
        &verifyResp,
        5000
      )) {
    atCmd("FS term after verify failure", "AT+CFSTERM", nullptr, 5000, true);
    return false;
  }

  if (verifyResp.indexOf("+CFSGFIS:") < 0) {
    Serial.println("CA file verify did not return +CFSGFIS.");
    atCmd("FS term after bad verify", "AT+CFSTERM", nullptr, 5000, true);
    return false;
  }

  if (!atCmd("FS term", "AT+CFSTERM")) {
    return false;
  }

  // Prevedie certifikát do formy, ktorú vie modem použiť pri TLS
  if (!atCmd(
        "Convert CA certificate",
        "AT+CSSLCFG=\"convert\",2,\"" + String(Config::MQTT_CA_FILE_NAME) + "\"",
        nullptr,
        Config::AT_LONG_TIMEOUT_MS
      )) {
    return false;
  }

  Serial.println("CA file uploaded and converted successfully.");
  return true;
}

bool CommunicationController::ensureMqttTlsAssets() {
  if (_mqttTlsReady) {
    return true;
  }

  if (USE_BROKER_CA) {
    if (!provisionCaFileIfMissing()) {
      return false;
    }

    Serial.println("Binding CA certificate to TinyGSM secure client...");
    if (!_secureClient.setCertificate(Config::MQTT_CA_FILE_NAME)) {
      Serial.println("secureClient.setCertificate() failed.");
      return false;
    }
  }

  _mqttTlsReady = true;
  return true;
}

bool CommunicationController::mqttConnect(const String& subscribeTopic, int qos) {
  // MQTT sa môže pripojiť až po pripojení do siete
  if (!_networkReady && !ensureNetworkConnection()) {
    return false;
  }


  if (_mqtt.connected()) {
    _mqttOnline = true;
    return true;
  }

  // Pred pripojením pripraví TLS certifikát
  if (!ensureMqttTlsAssets()) {
    return false;
  }

  Serial.println("Connecting MQTTS...");

  const bool ok = _mqtt.connect(
    Config::CLIENT_ID,
    Config::MQTT_USER,
    Config::MQTT_PASS
  );

  if (!ok) {
    Serial.print("MQTT connect failed, state=");
    Serial.println(_mqtt.state());
    _mqttOnline = false;
    return false;
  }

  _mqttOnline = true;

  // QoS sa tu nepoužíva, lebo PubSubClient ho v tomto prípade nepodporuje
  (void)qos;
  const bool subOk = _mqtt.subscribe(subscribeTopic.c_str());

  // Ak subscribe vráti false, ale spojenie stále beží, pokračuje ďalej
  if (!subOk && _mqtt.connected()) {
    Serial.println("MQTT subscribe returned false, but session is alive. Continuing.");
    _mqttOnline = true;
    return true;
  }

  if (!subOk) {
    Serial.println("MQTT subscribe failed and session is no longer connected.");
    _mqttOnline = false;
    return false;
  }

  return true;
}

bool CommunicationController::mqttDisconnect() {
  _mqtt.disconnect();
  _mqttOnline = false;
  return true;
}

bool CommunicationController::mqttPublish(const String& topic, const String& payload, int qos, bool retain) {
  if (!_mqtt.connected()) {
    _mqttOnline = false;
    return false;
  }

  // V tomto prípade je podporované len QoS 0
  if (qos != 0) {
    Serial.println("PubSubClient publish supports QoS 0 only.");
    return false;
  }

  const bool ok = _mqtt.publish(topic.c_str(), payload.c_str(), retain);

  if (!ok) {
    // Niekedy publish zlyhá, ale spojenie stále ostane aktívne
    if (_mqtt.connected()) {
      _mqttOnline = true;
      return true;
    }

    Serial.println("MQTT publish failed and session is disconnected.");
    _mqttOnline = false;
    return false;
  }

  _mqttOnline = true;
  return true;
}

void CommunicationController::mqttLoop() {
  if (!_mqtt.connected()) {
    _mqttOnline = false;
    return;
  }

  _mqtt.loop();
  _mqttOnline = _mqtt.connected();
}

bool CommunicationController::popMqttMessage(String& topic, String& payload) {
  if (_mqttQueueCount == 0) {
    return false;
  }

  // Vráti najstaršiu správu z fronty
  topic = _mqttQueue[_mqttQueueHead].topic;
  payload = _mqttQueue[_mqttQueueHead].payload;

  // Vyčistí použité miesto vo fronte
  _mqttQueue[_mqttQueueHead].topic = "";
  _mqttQueue[_mqttQueueHead].payload = "";

  _mqttQueue[_mqttQueueHead] = PendingMqttMessage();
  _mqttQueueHead = (_mqttQueueHead + 1) % Config::MQTT_RX_QUEUE_SIZE;
  _mqttQueueCount--;

  return true;
}

void CommunicationController::staticMqttCallback(char* topic, byte* payload, unsigned int length) {
  if (_instance != nullptr) {
    _instance->onMqttMessage(topic, payload, length);
  }
}

void CommunicationController::onMqttMessage(char* topic, byte* payload, unsigned int length) {
  String topicStr = topic != nullptr ? String(topic) : String();
  String payloadStr;
  payloadStr.reserve(length);

  // Skopíruje prijaté dáta do Stringu, aby sa mohli spracovať neskôr
  for (unsigned int i = 0; i < length; i++) {
    payloadStr += static_cast<char>(payload[i]);
  }

  enqueueMqttMessage(topicStr, payloadStr);
}

void CommunicationController::enqueueMqttMessage(const String& topic, const String& payload) {
  // Ak je fronta plná, vyhodí najstaršiu správu
  if (_mqttQueueCount >= Config::MQTT_RX_QUEUE_SIZE) {
    _mqttQueueHead = (_mqttQueueHead + 1) % Config::MQTT_RX_QUEUE_SIZE;
    _mqttQueueCount--;
  }

  _mqttQueue[_mqttQueueTail].topic = topic;
  _mqttQueue[_mqttQueueTail].payload = payload;
  _mqttQueueTail = (_mqttQueueTail + 1) % Config::MQTT_RX_QUEUE_SIZE;
  _mqttQueueCount++;
}

bool CommunicationController::recoverModem() {
  Serial.println("=== MODEM RECOVERY START ===");

  // Najprv ukončí MQTT a vyčistí uložený stav
  if (_mqtt.connected()) {
    _mqtt.disconnect();
  }

  _mqttOnline = false;
  _networkReady = false;
  _mqttTlsReady = false;

  _ipAddress = "";
  _operatorName = "";
  _signalQuality = 99;
  _signalDbm = -999;

  // Vymaže všetky prijaté správy vo fronte
  _mqttQueueHead = 0;
  _mqttQueueTail = 0;
  _mqttQueueCount = 0;

  // Odpojí dátové spojenie a vyčistí sériovú linku
  disconnectPacketData();
  drainSerial(200);

  // Skúsi hardvérový reset modemu
  hardResetPulse();
  drainSerial(200);

  _modemReady = ensureModemReadyInternal();
  if (!_modemReady) {
    Serial.println("Modem recovery failed: modem not responding to AT.");
    return false;
  }

  //  Znovu nastaví základné AT nastavenia
  flushAT();
  _serialAt.println("ATE0");
  delay(300);

  flushAT();
  _serialAt.println("AT+CMEE=2");
  delay(300);

  Serial.println("=== MODEM RECOVERY DONE ===");
  return true;
}