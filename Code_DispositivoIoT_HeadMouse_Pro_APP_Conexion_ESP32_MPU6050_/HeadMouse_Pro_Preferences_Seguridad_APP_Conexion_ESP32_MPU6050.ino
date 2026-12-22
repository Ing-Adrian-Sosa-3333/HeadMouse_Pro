/*
   HeadMouse Pro - Firmware ESP32-C3
   Versión con enlace BLE protegido (Secure Connections + PIN + bonding)

   https://www.uuidgenerator.net/
*/
#include <Wire.h>
#include <BleMouse.h>
#include <MPU6050.h>
#include "esp_mac.h"
#include "esp_err.h"
#include <Preferences.h>

// =========================
// BLE PARA FLUTTER
// =========================

#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
#include <BLE2902.h>
#include <BLESecurity.h>

// ======================================================
// SEGURIDAD DEL ENLACE BLE
// ======================================================
//
// LE Secure Connections (ECDH P-256) + passkey estática + bonding.
// El dispositivo no tiene pantalla ni teclado, así que "muestra"
// un PIN fijo impreso en la etiqueta. El teléfono y la PC lo piden
// la primera vez que se emparejan; después la clave queda guardada
// (bonding) y las conexiones siguientes se cifran solas (AES-CCM).

const uint32_t PIN_EMPAREJAMIENTO = 304050;

// Permisos: solo con enlace cifrado y autenticado (MITM)
const esp_gatt_perm_t PERM_LECTURA_SEGURA = ESP_GATT_PERM_READ_ENC_MITM;
const esp_gatt_perm_t PERM_ESCRITURA_SEGURA = ESP_GATT_PERM_WRITE_ENC_MITM;
const esp_gatt_perm_t PERM_LECT_ESCR_SEGURA =
    ESP_GATT_PERM_READ_ENC_MITM | ESP_GATT_PERM_WRITE_ENC_MITM;

// Descriptor de notificaciones (CCCD) protegido: sin esto, un
// teléfono no vinculado podría suscribirse y recibir la telemetría.
BLE2902 *crearCCCDSeguro() {
  BLE2902 *descriptor = new BLE2902();
  descriptor->setAccessPermissions(PERM_LECT_ESCR_SEGURA);
  return descriptor;
}

// ======================================================
// UUID DEL SERVICIO HEADMOUSE_PRO
// ======================================================

#define SERVICE_UUID "a1fa9db1-821e-4b8b-bc99-ac78ef017e1e"

// Leer porcentaje batería
#define BATTERY_UUID "1e0d5187-8d4d-41a9-a72d-47634f08e598"

// Leer AX y AY originales
#define SENSOR_RAW_UUID "c15d05d6-0cdf-48ce-a00f-145591116dfa"

// Leer AX y AY después de calibración
#define SENSOR_CALIBRADO_UUID "a1c7b6d8-8afc-492b-8a8c-0ac2a9eda796"

// Estado MPU6050
#define SENSOR_STATUS_UUID "839327bd-a162-4672-93b6-4994b77cd80d"

// Leer MAC BLE
#define MAC_UUID "e62a626a-574e-4991-b4e3-f74d4b13f135"

// Leer/escribir configuración
#define CONFIG_UUID "d49e7f5f-6099-4ede-ad3a-5d2c9adf8572"

// Solicitar calibración manual
#define CALIBRATE_UUID "2a2a0501-645d-4a4e-9d8f-5eb88d3095ba"

// Activar/desactivar modo configuración
#define CONFIG_MODE_UUID "a8dbb497-199e-4a57-a8a9-be03415baf36"

// Leer centro de calibración (centroAX, centroAY)
#define SENSOR_CENTRO_UUID "348a3921-f000-4239-b2c8-42e930879839"

// =========================
// CARACTERÍSTICAS BLE
// =========================

BLEServer *pServer = nullptr;

BLECharacteristic *pBatteryCharacteristic = nullptr;
BLECharacteristic *pSensorRawCharacteristic = nullptr;
BLECharacteristic *pSensorCalibradoCharacteristic = nullptr;
BLECharacteristic *pSensorStatusCharacteristic = nullptr;
BLECharacteristic *pMacCharacteristic = nullptr;
BLECharacteristic *pConfigCharacteristic = nullptr;
BLECharacteristic *pCalibrateCharacteristic = nullptr;
BLECharacteristic *pConfigModeCharacteristic = nullptr;
BLECharacteristic *pSensorCentroCharacteristic = nullptr;

// =========================
// OBJETOS
// =========================

BleMouse *bleMouse = nullptr;
MPU6050 mpu;

// Memoria local del ESP32.
// Acá guardo la última configuración válida para no perderla
// si el dispositivo se apaga o se reinicia.
Preferences preferences;

// =========================
// PINES
// =========================

const int buttonPin = 10;
const int buttonPin2 = 5;

const int PIN_BATERIA = 0;

const int LED_PIN = 8;

// LEDs externos (pin -> resistencia 220-330 ohm -> LED -> GND)
// HIGH = prendido
const int LED_CALIBRACION = 3;  // LED 1: parpadea calibrando, fijo al terminar
const int LED_CONEXION = 4;     // LED 2: fijo con cliente, parpadea sin cliente

const unsigned long PARPADEO_CALIBRACION_MS = 100;  // rápido
const unsigned long PARPADEO_CONEXION_MS = 500;     // lento

// =========================
// CONFIGURACIÓN BATERÍA
// =========================

const float FACTOR_DIVISOR = 2.0;

const float VOLTAJE_MAX = 4.20;
const float VOLTAJE_MIN = 3.00;

const int MUESTRAS_BATERIA = 20;

const unsigned long INTERVALO_BATERIA_MS = 30000;

unsigned long tiempoAnteriorBateria = 0;

int porcentajeBateria = 0;

// =========================
// CONFIGURACIÓN MOVIMIENTO
// =========================

// AHORA NO SON CONST
// porque Flutter podrá modificarlos

int VELOCIDAD_MAX = 20;

// 3 = más sensible
// 4 = recomendado
// 5 o 6 = más estable
int UMBRAL_MOVIMIENTO = 3;

// Suavizado
int DELAY_MOVIMIENTO = 13;

// =========================
// ASIGNACIÓN DE BOTONES
// =========================

// Valores iniciales

uint8_t BOTON_1_ACCION = MOUSE_LEFT;
uint8_t BOTON_2_ACCION = MOUSE_RIGHT;

// =========================
// CALIBRACIÓN MPU6050
// =========================

long centroAX = 0;
long centroAY = 0;

const int MUESTRAS_CALIBRACION = 200;

// =========================
// DATOS DEL SENSOR
// =========================

// Valores originales RAW

int16_t ultimoAX = 0;
int16_t ultimoAY = 0;

// Valores después de calibrar

long ultimoAXCalibrado = 0;
long ultimoAYCalibrado = 0;

// =========================
// ESTADO MPU6050
// =========================

// 0 = ERROR
// 1 = LISTO
// 2 = CALIBRANDO

uint8_t estadoSensor = 0;

bool sensorDisponible = false;

volatile bool calibracionManualSolicitada = false;

volatile bool calibrando = false;

// =========================
// MODO CONFIGURACIÓN
// =========================

// Cuando Flutter se conecta:
//
// true = pausa movimiento y botones
// false = mouse funciona normalmente

volatile bool modoConfiguracion = false;

// =========================
// MAC BLE
// =========================

String macBLE = "";

// =========================
// ENVÍO SENSOR A FLUTTER
// =========================

unsigned long tiempoAnteriorSensorBLE = 0;

const unsigned long INTERVALO_SENSOR_BLE = 100;

// ======================================================
// PROTOTIPOS
// ======================================================

void calibrarMPU6050();

void actualizarBLEBateria();

void actualizarBLESensorRaw();

void actualizarBLESensorCalibrado();

void actualizarBLECentro();

void actualizarBLEEstadoSensor();

void actualizarBLEConfiguracion();

bool botonValido(uint8_t boton);

void cargarConfiguracionLocal();

void guardarConfiguracionLocal();

void actualizarLedConexion();

void parpadearLedCalibracion();

// ======================================================
// CONFIGURACIÓN LOCAL EN MEMORIA
// ======================================================
//
// La configuración se guarda en la memoria NVS del ESP32.
// Si el dispositivo se apaga o se reinicia, al volver a iniciar
// recupera los últimos valores que configuré desde la app.
//
// Firestore queda como copia en la nube y lo actualiza Flutter.
// El ESP32 conserva su copia local con Preferences.
//

void cargarConfiguracionLocal() {
  preferences.begin("headmouse", true);

  int umbralGuardado = preferences.getInt("umbral", UMBRAL_MOVIMIENTO);

  int velocidadGuardada = preferences.getInt("velmax", VELOCIDAD_MAX);

  int delayGuardado = preferences.getInt("delay", DELAY_MOVIMIENTO);

  uint8_t boton1Guardado = preferences.getUChar("boton1", BOTON_1_ACCION);

  uint8_t boton2Guardado = preferences.getUChar("boton2", BOTON_2_ACCION);

  preferences.end();

  // Solo recupero valores válidos.

  if (umbralGuardado >= 3 && umbralGuardado <= 6) {
    UMBRAL_MOVIMIENTO = umbralGuardado;
  }

  if (velocidadGuardada >= 1 && velocidadGuardada <= 20) {
    VELOCIDAD_MAX = velocidadGuardada;
  }

  if (delayGuardado >= 7 && delayGuardado <= 16) {
    DELAY_MOVIMIENTO = delayGuardado;
  }

  if (botonValido(boton1Guardado)) {
    BOTON_1_ACCION = boton1Guardado;
  }

  if (botonValido(boton2Guardado)) {
    BOTON_2_ACCION = boton2Guardado;
  }

  Serial.println("Configuración local recuperada");

  Serial.print("Umbral: ");
  Serial.println(UMBRAL_MOVIMIENTO);

  Serial.print("Velocidad: ");
  Serial.println(VELOCIDAD_MAX);

  Serial.print("Delay: ");
  Serial.println(DELAY_MOVIMIENTO);

  Serial.print("Botón 1: ");
  Serial.println(BOTON_1_ACCION);

  Serial.print("Botón 2: ");
  Serial.println(BOTON_2_ACCION);
}

void guardarConfiguracionLocal() {
  preferences.begin("headmouse", false);

  preferences.putInt("umbral", UMBRAL_MOVIMIENTO);

  preferences.putInt("velmax", VELOCIDAD_MAX);

  preferences.putInt("delay", DELAY_MOVIMIENTO);

  preferences.putUChar("boton1", BOTON_1_ACCION);

  preferences.putUChar("boton2", BOTON_2_ACCION);

  preferences.end();

  Serial.println("Configuración guardada en memoria local");
}

// ======================================================
// VALIDAR BOTÓN
// ======================================================

bool botonValido(uint8_t boton) {
  return boton == MOUSE_LEFT || boton == MOUSE_RIGHT || boton == MOUSE_BACK ||
         boton == MOUSE_FORWARD;
}

// ======================================================
// CALLBACK CONFIGURACIÓN DESDE FLUTTER
// ======================================================
//
// Flutter debe enviar 5 bytes:
//
// BYTE 0 = UMBRAL_MOVIMIENTO 3-6
// BYTE 1 = VELOCIDAD_MAX 1-20
// BYTE 2 = DELAY_MOVIMIENTO 7-16
// BYTE 3 = BOTÓN 1
// BYTE 4 = BOTÓN 2
//
// Botones:
//
// 1  = MOUSE_LEFT
// 2  = MOUSE_RIGHT
// 8  = MOUSE_BACK
// 16 = MOUSE_FORWARD
//

class ConfigCallbacks : public BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic *pCharacteristic) override {
    // Por seguridad, la configuración solamente puede cambiar
    // cuando yo activo el modo configuración desde Flutter.
    if (!modoConfiguracion) {
      Serial.println("Cambio de configuración rechazado: modo configuración desactivado");

      return;
    }

    auto value = pCharacteristic->getValue();

    if (value.length() < 5) {
      Serial.println("Configuración BLE incompleta");

      return;
    }

    // =========================
    // UMBRAL
    // =========================

    int nuevoUmbral = (uint8_t)value[0];

    if (nuevoUmbral >= 3 && nuevoUmbral <= 6) {
      UMBRAL_MOVIMIENTO = nuevoUmbral;
    }

    // =========================
    // VELOCIDAD
    // =========================

    int nuevaVelocidad = (uint8_t)value[1];

    if (nuevaVelocidad >= 1 && nuevaVelocidad <= 20) {
      VELOCIDAD_MAX = nuevaVelocidad;
    }

    // =========================
    // DELAY
    // =========================

    int nuevoDelay = (uint8_t)value[2];

    if (nuevoDelay >= 7 && nuevoDelay <= 16) {
      DELAY_MOVIMIENTO = nuevoDelay;
    }

    // =========================
    // BOTÓN 1
    // =========================

    uint8_t nuevoBoton1 = (uint8_t)value[3];

    if (botonValido(nuevoBoton1)) {
      BOTON_1_ACCION = nuevoBoton1;
    }

    // =========================
    // BOTÓN 2
    // =========================

    uint8_t nuevoBoton2 = (uint8_t)value[4];

    if (botonValido(nuevoBoton2)) {
      BOTON_2_ACCION = nuevoBoton2;
    }

    // Después de validar los valores recibidos, guardo la
    // configuración en la memoria local del ESP32.
    guardarConfiguracionLocal();

    Serial.println("Configuración recibida desde Flutter");

    Serial.print("Umbral: ");
    Serial.println(UMBRAL_MOVIMIENTO);

    Serial.print("Velocidad: ");
    Serial.println(VELOCIDAD_MAX);

    Serial.print("Delay: ");
    Serial.println(DELAY_MOVIMIENTO);

    Serial.print("Botón 1: ");
    Serial.println(BOTON_1_ACCION);

    Serial.print("Botón 2: ");
    Serial.println(BOTON_2_ACCION);

    actualizarBLEConfiguracion();
  }
};

// ======================================================
// CALLBACK CALIBRACIÓN MANUAL
// ======================================================
//
// Flutter debe escribir:
//
// 1 = CALIBRAR
//

class CalibrateCallbacks : public BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic *pCharacteristic) override {
    auto value = pCharacteristic->getValue();

    if (value.length() > 0 && (uint8_t)value[0] == 1) {
      calibracionManualSolicitada = true;

      Serial.println("Calibración manual solicitada desde Flutter");
    }
  }
};

// ======================================================
// CALLBACK MODO CONFIGURACIÓN
// ======================================================
//
// Flutter escribe:
//
// 1 = entrar modo configuración
// 0 = salir modo configuración
//

class ConfigModeCallbacks : public BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic *pCharacteristic) override {
    auto value = pCharacteristic->getValue();

    if (value.length() == 0) {
      return;
    }

    if ((uint8_t)value[0] == 1) {
      modoConfiguracion = true;

      Serial.println("MODO CONFIGURACIÓN ACTIVADO");

    } else {
      modoConfiguracion = false;

      Serial.println("MODO CONFIGURACIÓN DESACTIVADO");
    }

    uint8_t estado = modoConfiguracion ? 1 : 0;

    pConfigModeCharacteristic->setValue(&estado, 1);

    pConfigModeCharacteristic->notify();
  }
};

// ======================================================
// CLASE BLE MOUSE PERSONALIZADA
// ======================================================
//
// BleMouse ya crea:
// BLEDevice
// BLEServer
// HID
//
// Nosotros solamente agregamos
// el servicio personalizado de Flutter.
//

class HeadMoxBleMouse : public BleMouse {
public:
  HeadMoxBleMouse(std::string nombre, std::string fabricante, uint8_t bateria)
      : BleMouse(nombre, fabricante, bateria) {
  }

protected:
  void onStarted(BLEServer *server) override {
    // Guardar referencia al servidor
    pServer = server;

    // =========================
    // SEGURIDAD DEL ENLACE BLE
    // =========================
    //
    // BleMouse deja por defecto "Just Works" (sin PIN).
    // Esta configuración lo reemplaza antes de anunciar.
    BLESecurity *seguridad = new BLESecurity();

    // PIN fijo (en core 3.x usar: seguridad->setPassKey(true, PIN_EMPAREJAMIENTO);)
    seguridad->setStaticPIN(PIN_EMPAREJAMIENTO);

    // Va DESPUÉS de setStaticPIN, porque esa función cambia
    // el modo de autenticación internamente.
    seguridad->setAuthenticationMode(ESP_LE_AUTH_REQ_SC_MITM_BOND);

    // El dispositivo "muestra" el PIN (impreso en la etiqueta)
    seguridad->setCapability(ESP_IO_CAP_OUT);

    seguridad->setInitEncryptionKey(ESP_BLE_ENC_KEY_MASK | ESP_BLE_ID_KEY_MASK);

    Serial.println("Seguridad BLE: Secure Connections + PIN + bonding");

    // =========================
    // CREAR SERVICIO
    // =========================

    // IMPORTANTE: createService() reserva solo 15 "handles" por
    // defecto. Cada característica usa 2 y cada descriptor BLE2902
    // usa 1 más. Este servicio necesita 26, así que con 15 las
    // últimas características (CONFIG, CALIBRATE, CONFIG_MODE y
    // CENTRO) no se creaban y la app no podía conectarse.
    // Se reservan 40 para tener margen si agrego más.
    BLEService *pService = server->createService(BLEUUID(SERVICE_UUID), 40);

    // =========================
    // BATERÍA
    // =========================

    pBatteryCharacteristic = pService->createCharacteristic(
        BATTERY_UUID,
        BLECharacteristic::PROPERTY_READ | BLECharacteristic::PROPERTY_NOTIFY);

    pBatteryCharacteristic->setAccessPermissions(PERM_LECTURA_SEGURA);

    pBatteryCharacteristic->addDescriptor(crearCCCDSeguro());

    // =========================
    // SENSOR RAW AX / AY
    // =========================

    pSensorRawCharacteristic = pService->createCharacteristic(
        SENSOR_RAW_UUID,
        BLECharacteristic::PROPERTY_READ | BLECharacteristic::PROPERTY_NOTIFY);

    pSensorRawCharacteristic->setAccessPermissions(PERM_LECTURA_SEGURA);

    pSensorRawCharacteristic->addDescriptor(crearCCCDSeguro());

    // =========================
    // SENSOR CALIBRADO
    // =========================

    pSensorCalibradoCharacteristic = pService->createCharacteristic(
        SENSOR_CALIBRADO_UUID,
        BLECharacteristic::PROPERTY_READ | BLECharacteristic::PROPERTY_NOTIFY);

    pSensorCalibradoCharacteristic->setAccessPermissions(PERM_LECTURA_SEGURA);

    pSensorCalibradoCharacteristic->addDescriptor(crearCCCDSeguro());

    // =========================
    // ESTADO SENSOR
    // =========================

    pSensorStatusCharacteristic = pService->createCharacteristic(
        SENSOR_STATUS_UUID,
        BLECharacteristic::PROPERTY_READ | BLECharacteristic::PROPERTY_NOTIFY);

    pSensorStatusCharacteristic->setAccessPermissions(PERM_LECTURA_SEGURA);

    pSensorStatusCharacteristic->addDescriptor(crearCCCDSeguro());

    // =========================
    // MAC
    // =========================

    pMacCharacteristic =
        pService->createCharacteristic(MAC_UUID, BLECharacteristic::PROPERTY_READ);

    pMacCharacteristic->setAccessPermissions(PERM_LECTURA_SEGURA);

    // =========================
    // CONFIGURACIÓN
    // =========================

    pConfigCharacteristic = pService->createCharacteristic(
        CONFIG_UUID, BLECharacteristic::PROPERTY_READ |
                         BLECharacteristic::PROPERTY_WRITE |
                         BLECharacteristic::PROPERTY_NOTIFY);

    pConfigCharacteristic->setAccessPermissions(PERM_LECT_ESCR_SEGURA);

    pConfigCharacteristic->addDescriptor(crearCCCDSeguro());

    pConfigCharacteristic->setCallbacks(new ConfigCallbacks());

    // =========================
    // CALIBRACIÓN
    // =========================

    pCalibrateCharacteristic =
        pService->createCharacteristic(CALIBRATE_UUID, BLECharacteristic::PROPERTY_WRITE);

    pCalibrateCharacteristic->setAccessPermissions(PERM_ESCRITURA_SEGURA);

    pCalibrateCharacteristic->setCallbacks(new CalibrateCallbacks());

    // =========================
    // MODO CONFIGURACIÓN
    // =========================

    pConfigModeCharacteristic = pService->createCharacteristic(
        CONFIG_MODE_UUID, BLECharacteristic::PROPERTY_READ |
                              BLECharacteristic::PROPERTY_WRITE |
                              BLECharacteristic::PROPERTY_NOTIFY);

    pConfigModeCharacteristic->setAccessPermissions(PERM_LECT_ESCR_SEGURA);

    pConfigModeCharacteristic->addDescriptor(crearCCCDSeguro());

    pConfigModeCharacteristic->setCallbacks(new ConfigModeCallbacks());

    // =========================
    // CENTRO DE CALIBRACIÓN
    // =========================

    pSensorCentroCharacteristic = pService->createCharacteristic(
        SENSOR_CENTRO_UUID,
        BLECharacteristic::PROPERTY_READ | BLECharacteristic::PROPERTY_NOTIFY);
    pSensorCentroCharacteristic->setAccessPermissions(PERM_LECTURA_SEGURA);
    pSensorCentroCharacteristic->addDescriptor(crearCCCDSeguro());

    // =========================
    // MAC INICIAL
    // =========================

    pMacCharacteristic->setValue((uint8_t *)macBLE.c_str(), macBLE.length());

    // =========================
    // VALORES INICIALES
    // =========================

    actualizarBLEBateria();

    actualizarBLESensorRaw();

    actualizarBLESensorCalibrado();

    actualizarBLECentro();

    actualizarBLEEstadoSensor();

    actualizarBLEConfiguracion();

    uint8_t modoInicial = 0;

    pConfigModeCharacteristic->setValue(&modoInicial, 1);

    // =========================
    // INICIAR SERVICIO
    // =========================

    pService->start();

    // Agregar UUID al advertising
    server->getAdvertising()->addServiceUUID(SERVICE_UUID);

    Serial.println("Servicio BLE Flutter iniciado");
  }
};

// ======================================================
// MOSTRAR MAC BLE
// ======================================================

void mostrarMacBLE() {
  uint8_t mac[6];

  esp_err_t resultado = esp_read_mac(mac, ESP_MAC_BT);

  if (resultado == ESP_OK) {
    char textoMac[18];

    snprintf(textoMac, sizeof(textoMac), "%02X:%02X:%02X:%02X:%02X:%02X", mac[0], mac[1],
             mac[2], mac[3], mac[4], mac[5]);

    macBLE = String(textoMac);

    Serial.print("Bluetooth BLE MAC: ");

    Serial.println(macBLE);

  } else {
    Serial.print("Error leyendo MAC BLE: ");

    Serial.println(esp_err_to_name(resultado));
  }
}

// ======================================================
// ACTUALIZAR BATERÍA PARA FLUTTER
// ======================================================

void actualizarBLEBateria() {
  if (pBatteryCharacteristic == nullptr) {
    return;
  }

  uint8_t bateria = (uint8_t)porcentajeBateria;

  pBatteryCharacteristic->setValue(&bateria, 1);

  if (bleMouse != nullptr && bleMouse->isConnected()) {
    pBatteryCharacteristic->notify();
  }
}

// ======================================================
// ACTUALIZAR SENSOR RAW
// ======================================================
//
// Envía 4 bytes:
//
// AX = int16_t
// AY = int16_t
//

void actualizarBLESensorRaw() {
  if (pSensorRawCharacteristic == nullptr) {
    return;
  }

  uint8_t datos[4];

  memcpy(&datos[0], &ultimoAX, sizeof(int16_t));

  memcpy(&datos[2], &ultimoAY, sizeof(int16_t));

  pSensorRawCharacteristic->setValue(datos, sizeof(datos));

  if (bleMouse != nullptr && bleMouse->isConnected()) {
    pSensorRawCharacteristic->notify();
  }
}

// ======================================================
// ACTUALIZAR SENSOR CALIBRADO
// ======================================================
//
// Envía 8 bytes:
//
// AX calibrado = int32
// AY calibrado = int32
//

void actualizarBLESensorCalibrado() {
  if (pSensorCalibradoCharacteristic == nullptr) {
    return;
  }

  int32_t ax = ultimoAXCalibrado;

  int32_t ay = ultimoAYCalibrado;

  uint8_t datos[8];

  memcpy(&datos[0], &ax, sizeof(int32_t));

  memcpy(&datos[4], &ay, sizeof(int32_t));

  pSensorCalibradoCharacteristic->setValue(datos, sizeof(datos));

  if (bleMouse != nullptr && bleMouse->isConnected()) {
    pSensorCalibradoCharacteristic->notify();
  }
}

// ======================================================
// ACTUALIZAR CENTRO DE CALIBRACIÓN
// ======================================================
//
// Envía 8 bytes:
//
// centroAX = int32
// centroAY = int32
//

void actualizarBLECentro() {
  if (pSensorCentroCharacteristic == nullptr)
    return;

  int32_t cx = centroAX;
  int32_t cy = centroAY;
  uint8_t datos[8];
  memcpy(&datos[0], &cx, sizeof(int32_t));
  memcpy(&datos[4], &cy, sizeof(int32_t));

  pSensorCentroCharacteristic->setValue(datos, sizeof(datos));

  if (bleMouse != nullptr && bleMouse->isConnected()) {
    pSensorCentroCharacteristic->notify();
  }
}

// ======================================================
// ACTUALIZAR ESTADO SENSOR
// ======================================================

void actualizarBLEEstadoSensor() {
  if (pSensorStatusCharacteristic == nullptr) {
    return;
  }

  pSensorStatusCharacteristic->setValue(&estadoSensor, 1);

  if (bleMouse != nullptr && bleMouse->isConnected()) {
    pSensorStatusCharacteristic->notify();
  }
}

// ======================================================
// ACTUALIZAR CONFIGURACIÓN
// ======================================================
//
// Flutter recibe:
//
// [0] Umbral
// [1] Velocidad
// [2] Delay
// [3] Botón 1
// [4] Botón 2
//

void actualizarBLEConfiguracion() {
  if (pConfigCharacteristic == nullptr) {
    return;
  }

  uint8_t datos[5] = {

      (uint8_t)UMBRAL_MOVIMIENTO,

      (uint8_t)VELOCIDAD_MAX,

      (uint8_t)DELAY_MOVIMIENTO,

      BOTON_1_ACCION,

      BOTON_2_ACCION};

  pConfigCharacteristic->setValue(datos, sizeof(datos));

  if (bleMouse != nullptr && bleMouse->isConnected()) {
    pConfigCharacteristic->notify();
  }
}

// ======================================================
// LED 2: CONEXIÓN
// ======================================================
//
// Cliente conectado         -> fijo prendido
// Sin cliente / al iniciar  -> parpadea
//

void actualizarLedConexion() {
  static unsigned long tAnterior = 0;
  static bool estado = false;

  bool hayCliente = bleMouse != nullptr && bleMouse->isConnected();

  if (hayCliente) {
    estado = true;
    digitalWrite(LED_CONEXION, HIGH);
    return;
  }

  if (millis() - tAnterior >= PARPADEO_CONEXION_MS) {
    tAnterior = millis();
    estado = !estado;
    digitalWrite(LED_CONEXION, estado ? HIGH : LOW);
  }
}

// ======================================================
// LED 1: CALIBRACIÓN (parpadeo mientras calibra)
// ======================================================

void parpadearLedCalibracion() {
  static unsigned long tAnterior = 0;
  static bool estado = false;

  if (millis() - tAnterior >= PARPADEO_CALIBRACION_MS) {
    tAnterior = millis();
    estado = !estado;
    digitalWrite(LED_CALIBRACION, estado ? HIGH : LOW);
  }
}

// ======================================================
// FUNCIÓN CALIBRAR SENSOR
// ======================================================

void calibrarMPU6050() {
  if (!sensorDisponible) {
    estadoSensor = 0;

    // Sin sensor no hay calibración: LED 1 apagado
    digitalWrite(LED_CALIBRACION, LOW);

    actualizarBLEEstadoSensor();

    return;
  }

  calibrando = true;

  estadoSensor = 2;

  actualizarBLEEstadoSensor();

  Serial.println();

  Serial.println("================================");

  Serial.println("Calibrando MPU6050...");

  Serial.println("Dejá el sensor quieto en posición CENTRO");

  Serial.println("================================");

  long sumaAX = 0;
  long sumaAY = 0;

  int16_t ax;
  int16_t ay;
  int16_t az;

  // Espera 1 segundo antes de medir, sin congelar los LEDs
  unsigned long inicioEspera = millis();

  while (millis() - inicioEspera < 1000) {
    parpadearLedCalibracion();
    actualizarLedConexion();
    delay(5);
  }

  for (int i = 0; i < MUESTRAS_CALIBRACION; i++) {
    mpu.getAcceleration(&ax, &ay, &az);

    sumaAX += ax;

    sumaAY += ay;

    if (i % 20 == 0) {
      digitalWrite(LED_PIN, !digitalRead(LED_PIN));
    }

    parpadearLedCalibracion();
    actualizarLedConexion();

    delay(5);
  }

  centroAX = sumaAX / MUESTRAS_CALIBRACION;

  centroAY = sumaAY / MUESTRAS_CALIBRACION;

  // Después de calibrar
  // la posición actual pasa a ser 0,0

  ultimoAXCalibrado = 0;

  ultimoAYCalibrado = 0;

  calibrando = false;

  estadoSensor = 1;

  digitalWrite(LED_PIN, LOW);

  // LED 1 fijo: calibración lista
  digitalWrite(LED_CALIBRACION, HIGH);

  actualizarBLESensorCalibrado();

  actualizarBLECentro();

  actualizarBLEEstadoSensor();

  Serial.println("Calibración terminada.");

  Serial.print("Centro AX: ");

  Serial.println(centroAX);

  Serial.print("Centro AY: ");

  Serial.println(centroAY);

  Serial.println("================================");

  Serial.println();
}

// ======================================================
// FUNCIÓN LEER BATERÍA
// ======================================================

int leerPorcentajeBateria() {
  float suma_milivoltios = 0;

  for (int i = 0; i < MUESTRAS_BATERIA; i++) {
    suma_milivoltios += analogReadMilliVolts(PIN_BATERIA);

    delay(3);
  }

  float voltios_pin = (suma_milivoltios / MUESTRAS_BATERIA)

                      / 1000.0;

  float voltaje_bateria = voltios_pin * FACTOR_DIVISOR;

  float porcentaje = ((voltaje_bateria - VOLTAJE_MIN) / (VOLTAJE_MAX - VOLTAJE_MIN))

                     * 100.0;

  if (porcentaje > 100.0) {
    porcentaje = 100.0;
  }

  if (porcentaje < 0.0) {
    porcentaje = 0.0;
  }

  Serial.print("Voltaje batería: ");

  Serial.print(voltaje_bateria, 2);

  Serial.print(" V | Batería: ");

  Serial.print(porcentaje, 0);

  Serial.println("%");

  return (int)porcentaje;
}

// ======================================================
// ACTUALIZAR BATERÍA BLE
// ======================================================

void actualizarBateriaBLE(bool forzar = false) {
  unsigned long tiempoActual = millis();

  if (forzar || tiempoActual - tiempoAnteriorBateria >= INTERVALO_BATERIA_MS) {
    tiempoAnteriorBateria = tiempoActual;

    porcentajeBateria = leerPorcentajeBateria();

    // Batería del mouse HID

    if (bleMouse != nullptr) {
      bleMouse->setBatteryLevel((uint8_t)porcentajeBateria);
    }

    // Batería para Flutter

    actualizarBLEBateria();
  }
}

// ======================================================
// SETUP
// ======================================================

void setup() {
  Serial.begin(115200);

  // =========================
  // CONFIGURACIÓN GUARDADA
  // =========================
  //
  // Si nunca configuré el dispositivo desde Flutter,
  // se mantienen los valores por defecto.
  //
  // Si ya lo configuré anteriormente, recupero la última
  // configuración guardada aunque el ESP32 se haya apagado
  // o reiniciado.
  //

  cargarConfiguracionLocal();

  // =========================
  // LED
  // =========================

  pinMode(LED_PIN, OUTPUT);

  digitalWrite(LED_PIN, LOW);

  // LEDs externos
  pinMode(LED_CALIBRACION, OUTPUT);
  digitalWrite(LED_CALIBRACION, LOW);

  pinMode(LED_CONEXION, OUTPUT);
  digitalWrite(LED_CONEXION, LOW);

  // =========================
  // BOTONES
  // =========================

  pinMode(buttonPin, INPUT_PULLUP);

  pinMode(buttonPin2, INPUT_PULLUP);

  // =========================
  // ADC
  // =========================

  analogReadResolution(12);

  analogSetPinAttenuation(PIN_BATERIA, ADC_11db);

  // =========================
  // BATERÍA
  // =========================

  porcentajeBateria = leerPorcentajeBateria();

  // =========================
  // MAC
  // =========================
  //
  // Se obtiene antes de crear
  // el servicio BLE Flutter.
  //

  mostrarMacBLE();

  // =========================
  // I2C
  // =========================

  Wire.begin(6, 7);

  // =========================
  // MPU6050
  // =========================

  mpu.initialize();

  sensorDisponible = mpu.testConnection();

  if (!sensorDisponible) {
    estadoSensor = 0;

    Serial.println("MPU6050 connection failed!");

  } else {
    estadoSensor = 1;

    Serial.println("MPU6050 connected.");

    // =========================
    // CALIBRACIÓN AUTOMÁTICA
    // =========================

    calibrarMPU6050();
  }

  // =========================
  // CREAR BLE MOUSE
  // =========================
  //
  // La clase personalizada
  // también crea el servicio
  // para Flutter.
  //

  bleMouse = new HeadMoxBleMouse("HeadMouse Pro", "ESP32", porcentajeBateria);

  // =========================
  // INICIAR BLUETOOTH
  // =========================

  bleMouse->begin();

  bleMouse->setBatteryLevel((uint8_t)porcentajeBateria);

  Serial.println("Buscá el dispositivo como: HeadMouse Pro");

  Serial.print("PIN de emparejamiento: ");
  Serial.println(PIN_EMPAREJAMIENTO);
}

// ======================================================
// LOOP
// ======================================================

void loop() {
  static bool conexionAnterior = false;

  static bool esperaConexion = false;

  static unsigned long tiempoConexion = 0;

  bool conectado = bleMouse != nullptr && bleMouse->isConnected();

  // ====================================================
  // NUEVA CONEXIÓN
  // ====================================================
  //
  // Esperar 1.5 segundos.
  //
  // Si es Flutter:
  // Flutter activa MODO_CONFIG.
  //
  // Si es PC:
  // después de 1.5 segundos
  // comienza a funcionar el mouse.
  //

  // Alguien se acaba de conectar (PC o app)
  if (conectado && !conexionAnterior) {
    esperaConexion = true;
    tiempoConexion = millis();
  }

  // Pasó el tiempo de espera: el mouse ya puede funcionar
  if (esperaConexion && millis() - tiempoConexion >= 1500) {
    esperaConexion = false;
  }

  // ====================================================
  // DESCONEXIÓN
  // ====================================================

  if (!conectado && conexionAnterior) {
    modoConfiguracion = false;

    esperaConexion = false;

    // Volver a anunciar
    // HeadMouse Pro

    if (pServer != nullptr) {
      delay(200);

      pServer->startAdvertising();

      Serial.println("BLE advertising reiniciado");
    }
  }

  conexionAnterior = conectado;

  // ====================================================
  // LED 2: ESTADO DE CONEXIÓN
  // ====================================================

  actualizarLedConexion();

  // ====================================================
  // BATERÍA
  // ====================================================

  actualizarBateriaBLE();

  // ====================================================
  // CALIBRACIÓN MANUAL DESDE FLUTTER
  // ====================================================

  if (calibracionManualSolicitada) {
    calibracionManualSolicitada = false;

    // Liberar todos los botones

    bleMouse->release(MOUSE_LEFT | MOUSE_RIGHT | MOUSE_BACK | MOUSE_FORWARD);

    calibrarMPU6050();
  }

  // ====================================================
  // 1. LEER SENSOR
  // ====================================================

  if (sensorDisponible && !calibrando) {
    int16_t az;

    mpu.getAcceleration(&ultimoAX, &ultimoAY, &az);

    // ==================================================
    // 2. APLICAR CALIBRACIÓN
    // ==================================================

    ultimoAXCalibrado = ultimoAX - centroAX;

    ultimoAYCalibrado = ultimoAY - centroAY;
  }

  // ====================================================
  // ENVIAR AX / AY A FLUTTER
  // ====================================================
  //
  // 10 veces por segundo
  //

  if (conectado && millis() - tiempoAnteriorSensorBLE >= INTERVALO_SENSOR_BLE) {
    tiempoAnteriorSensorBLE = millis();

    actualizarBLESensorRaw();

    actualizarBLESensorCalibrado();

    actualizarBLEEstadoSensor();
  }

  // ====================================================
  // FUNCIONAMIENTO COMO MOUSE
  // ====================================================

  if (conectado && sensorDisponible && !calibrando && !modoConfiguracion &&
      !esperaConexion) {
    // =========================
    // MAPEO A MOVIMIENTO
    // =========================

    int moveX = map(ultimoAXCalibrado, -17000, 17000, -VELOCIDAD_MAX, VELOCIDAD_MAX);

    int moveY = map(-ultimoAYCalibrado, -17000, 17000, -VELOCIDAD_MAX, VELOCIDAD_MAX);

    moveX = constrain(moveX, -VELOCIDAD_MAX, VELOCIDAD_MAX);

    moveY = constrain(moveY, -VELOCIDAD_MAX, VELOCIDAD_MAX);

    // =========================
    // ELIMINAR TEMBLOR
    // =========================

    if (abs(moveX) < UMBRAL_MOVIMIENTO) {
      moveX = 0;
    }

    if (abs(moveY) < UMBRAL_MOVIMIENTO) {
      moveY = 0;
    }

    // =========================
    // MOVIMIENTO CURSOR
    // =========================

    if (moveX != 0 || moveY != 0) {
      bleMouse->move(moveX, -moveY);
    }

    // =========================
    // CLIP 1
    // =========================

    if (digitalRead(buttonPin) == LOW) {
      bleMouse->press(BOTON_1_ACCION);

    } else {
      bleMouse->release(BOTON_1_ACCION);
    }

    // =========================
    // CLIP 2
    // =========================

    if (digitalRead(buttonPin2) == LOW) {
      bleMouse->press(BOTON_2_ACCION);

    } else {
      bleMouse->release(BOTON_2_ACCION);
    }

  } else if (conectado) {
    // Mientras Flutter configura
    // no permitir clics HID

    bleMouse->release(MOUSE_LEFT | MOUSE_RIGHT | MOUSE_BACK | MOUSE_FORWARD);
  }

  // ====================================================
  // SUAVIZADO
  // ====================================================

  delay(DELAY_MOVIMIENTO);
}
