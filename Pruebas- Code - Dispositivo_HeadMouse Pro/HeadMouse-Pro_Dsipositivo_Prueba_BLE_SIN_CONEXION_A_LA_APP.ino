#include <Wire.h>
#include <BleMouse.h>
#include <MPU6050.h>
#include "esp_mac.h"
#include "esp_err.h"

// =========================
// OBJETOS
// =========================

BleMouse *bleMouse;
MPU6050 mpu;

// =========================
// PINES
// =========================

const int buttonPin = 10;
const int buttonPin2 = 5;

const int PIN_BATERIA = 0;   // GPIO 0 / ADC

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

const int VELOCIDAD_MAX = 20;

// 3 = más sensible
// 4 = recomendado
// 5 o 6 = más estable
const int UMBRAL_MOVIMIENTO = 3;

// =========================
// CALIBRACIÓN MPU6050
// =========================

long centroAX = 0;
long centroAY = 0;

const int MUESTRAS_CALIBRACION = 200;

// =========================
// FUNCIÓN DIRECCIÓN MAC
// =========================

void mostrarMacBLE() {
  uint8_t mac[6];

  esp_err_t resultado = esp_read_mac(mac, ESP_MAC_BT);

  if (resultado == ESP_OK) {
    Serial.print("Bluetooth BLE MAC: ");
    Serial.printf("%02X:%02X:%02X:%02X:%02X:%02X\n",
                  mac[0], mac[1], mac[2],
                  mac[3], mac[4], mac[5]);
  } else {
    Serial.print("Error leyendo MAC BLE: ");
    Serial.println(esp_err_to_name(resultado));
  }

}

// =========================
// FUNCIÓN CALIBRAR SENSOR
// =========================

void calibrarMPU6050() {
  Serial.println();
  Serial.println("================================");
  Serial.println("Calibrando MPU6050...");
  Serial.println("Dejá el sensor quieto en posición CENTRO");
  Serial.println("================================");

  long sumaAX = 0;
  long sumaAY = 0;

  int16_t ax, ay, az;

  // Pequeño tiempo para estabilizar el sensor
  delay(1000);

  for (int i = 0; i < MUESTRAS_CALIBRACION; i++) {
    mpu.getAcceleration(&ax, &ay, &az);

    sumaAX += ax;
    sumaAY += ay;

    // LED parpadea mientras calibra
    if (i % 20 == 0) {
      digitalWrite(8, !digitalRead(8));
    }

    delay(5);
  }

  centroAX = sumaAX / MUESTRAS_CALIBRACION;
  centroAY = sumaAY / MUESTRAS_CALIBRACION;

  // LED fijo cuando termina la calibración
  digitalWrite(8, LOW);

  Serial.println("Calibración terminada.");
  Serial.print("Centro AX: ");
  Serial.println(centroAX);
  Serial.print("Centro AY: ");
  Serial.println(centroAY);
  Serial.println("================================");
  Serial.println();
}

// =========================
// FUNCIÓN LEER BATERÍA
// =========================

int leerPorcentajeBateria() {
  float suma_milivoltios = 0;

  for (int i = 0; i < MUESTRAS_BATERIA; i++) {
    suma_milivoltios += analogReadMilliVolts(PIN_BATERIA);
    delay(3);
  }

  float voltios_pin = (suma_milivoltios / MUESTRAS_BATERIA) / 1000.0;
  float voltaje_bateria = voltios_pin * FACTOR_DIVISOR;

  float porcentaje = ((voltaje_bateria - VOLTAJE_MIN) / (VOLTAJE_MAX - VOLTAJE_MIN)) * 100.0;

  if (porcentaje > 100.0) porcentaje = 100.0;
  if (porcentaje < 0.0) porcentaje = 0.0;

  Serial.print("Voltaje batería: ");
  Serial.print(voltaje_bateria, 2);
  Serial.print(" V | Batería: ");
  Serial.print(porcentaje, 0);
  Serial.println("%");

  return (int)porcentaje;
}

// =========================
// ACTUALIZAR BATERÍA BLE
// =========================

void actualizarBateriaBLE(bool forzar = false) {
  unsigned long tiempoActual = millis();

  if (forzar || tiempoActual - tiempoAnteriorBateria >= INTERVALO_BATERIA_MS) {
    tiempoAnteriorBateria = tiempoActual;

    porcentajeBateria = leerPorcentajeBateria();

    if (bleMouse != nullptr) {
      bleMouse->setBatteryLevel((uint8_t)porcentajeBateria);
    }
  }
}

// =========================
// SETUP
// =========================

void setup() {
  Serial.begin(115200);
  //delay(500);

  pinMode(8, OUTPUT);
  digitalWrite(8, LOW);// Empieza apagado

  // Configuración ADC
  analogReadResolution(12);
  analogSetPinAttenuation(PIN_BATERIA, ADC_11db);

  // Leer batería real antes de crear el mouse BLE
  porcentajeBateria = leerPorcentajeBateria();

  // Crear mouse con batería real
  bleMouse = new BleMouse("HeadMoxAir", "ESP32", porcentajeBateria);

  // Ahora sí iniciar mouse BLE
  bleMouse->begin();

  // Actualizar nivel de batería BLE
  bleMouse->setBatteryLevel((uint8_t)porcentajeBateria);

  //Muestra la dirección MAC
  mostrarMacBLE();

  // Inicializar I2C
  Wire.begin(6, 7); //SDA=6, SCL=7 para ESP32-C3 Mini

  // Inicializar MPU6050
  mpu.initialize();

  if (!mpu.testConnection()) {
    Serial.println("MPU6050 connection failed!");
    while (1);
  } else {
    Serial.println("MPU6050 connected.");
  }

  // Calibrar sensor antes de iniciar el mouse BLE
  calibrarMPU6050();
  
  // Configurar botones con pull-up interno
  pinMode(buttonPin, INPUT_PULLUP);
  pinMode(buttonPin2, INPUT_PULLUP);
  
  Serial.println("Buscá el dispositivo como: HeadMoxAir");
}

// =========================
// LOOP
// =========================

void loop() {

  // Actualiza batería cada 30 segundos sin frenar el cursor
  actualizarBateriaBLE();

  if (bleMouse->isConnected()) {

    // =========================
    // 1. LECTURA DEL SENSOR
    // =========================

    int16_t ax, ay, az;
    mpu.getAcceleration(&ax, &ay, &az);

    // =========================
    // 2. APLICAR CALIBRACIÓN
    // =========================

    long axCalibrado = ax - centroAX;
    long ayCalibrado = ay - centroAY;

    // =========================
    // 3. MAPEO A MOVIMIENTO
    // =========================

    int moveX = map(axCalibrado, -17000, 17000, -VELOCIDAD_MAX, VELOCIDAD_MAX);
    int moveY = map(-ayCalibrado, -17000, 17000, -VELOCIDAD_MAX, VELOCIDAD_MAX);

    moveX = constrain(moveX, -VELOCIDAD_MAX, VELOCIDAD_MAX);
    moveY = constrain(moveY, -VELOCIDAD_MAX, VELOCIDAD_MAX);

    // =========================
    // 4. ELIMINAR TEMBLOR
    // =========================

    if (abs(moveX) < UMBRAL_MOVIMIENTO) {
      moveX = 0;
    }

    if (abs(moveY) < UMBRAL_MOVIMIENTO) {
      moveY = 0;
    }

    // =========================
    // 5. MOVIMIENTO DEL CURSOR
    // =========================

    if (moveX != 0 || moveY != 0) {
      bleMouse->move(moveX, -moveY);
    }

    // =========================
    // 6. BOTÓN IZQUIERDO
    // =========================

    if (digitalRead(buttonPin) == LOW) {
      bleMouse->press(MOUSE_LEFT);
    } else {
      bleMouse->release(MOUSE_LEFT);
    }

    // =========================
    // 7. BOTÓN DERECHO
    // =========================

    if (digitalRead(buttonPin2) == LOW) {
      bleMouse->press(MOUSE_RIGHT);
    } else {
      bleMouse->release(MOUSE_RIGHT);
    }
  }

  delay(13);

}
