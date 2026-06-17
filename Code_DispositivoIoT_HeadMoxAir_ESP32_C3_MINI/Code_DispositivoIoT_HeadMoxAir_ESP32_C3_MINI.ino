#include <Wire.h>
#include <BleMouse.h>
#include <MPU6050.h>

// Crear objeto para el mouse BLE y el MPU6050
BleMouse bleMouse("HeadMouse C3", "ESP32", 100);
MPU6050 mpu;

// Pin del botón
const int buttonPin = 10;
const int buttonPin2 = 5;

void setup() {
  Serial.begin(115200);
  //delay(500);
  // Inicializar mouse BLE
  bleMouse.begin();
  // Inicializar I2C
  Wire.begin(8, 9); // SDA=8, SCL=9 para ESP32-C3

  // Inicializar el MPU6050
  mpu.initialize();
  if (!mpu.testConnection()) {
    Serial.println("MPU6050 connection failed!");
    while (1);
  } else {
    Serial.println("MPU6050 connected.");
  }

  // Configurar botón con pull-up interno
  pinMode(buttonPin, INPUT_PULLUP);
  pinMode(buttonPin2, INPUT_PULLUP);


}

void loop() {

  if (bleMouse.isConnected()) {

    // =========================
    // 1. LECTURA DEL SENSOR
    // =========================

    // Leer aceleración
    int16_t ax, ay, az;
    mpu.getAcceleration(&ax, &ay, &az);

    // =========================
    // 2. MAPEO A MOVIMIENTO
    // =========================

    // Escalar el movimiento a valores útiles para el mouse
    int8_t moveX = map(ax, -17000, 17000, -22, 22);
    int8_t moveY = map(-ay, -17000, 17000, -22, 22);//El negativo invierte el eje

    // =========================
    // 3. DETECCIÓN DE DIRECCIÓN
    // =========================
    String direccion = "CENTRO";

    int umbral = 3; // evita ruido

    if (abs(moveX) < umbral && abs(moveY) < umbral) {
      direccion = "CENTRO";
    }
    else if (abs(moveX) > abs(moveY)) {
      if (moveX > 0) direccion = "DERECHA";
      else direccion = "IZQUIERDA";
    }
    else if (abs(moveY) > abs(moveX)) {
      if (moveY > 0) direccion = "ABAJO";
      else direccion = "ARRIBA";
    }
    else {
      // Diagonales
      if (moveX > 0 && moveY < 0) direccion = "ARRIBA-DERECHA";
      else if (moveX < 0 && moveY < 0) direccion = "ARRIBA-IZQUIERDA";
      else if (moveX > 0 && moveY > 0) direccion = "ABAJO-DERECHA";
      else if (moveX < 0 && moveY > 0) direccion = "ABAJO-IZQUIERDA";
    }

    // Mostrar dirección en monitor serial
    Serial.println(direccion);

    // =========================
    // 4. MOVIMIENTO DEL CURSOR
    // =========================

    // Mover el cursor
    if (abs(moveX) > 1 || abs(moveY) > 1) {
      bleMouse.move(moveX, -moveY); // Invertir eje Y si necesario
    }


    // Verificar botón MOUSE_LEFT
    if (digitalRead(buttonPin) == LOW) {
      bleMouse.press(MOUSE_LEFT);
      //Serial.println("PRESIONADO");
    } else {
      bleMouse.release(MOUSE_LEFT);
      //Serial.println("NO PRESIONADO");
    }

    // Verificar botón MOUSE_RIGHT
    if (digitalRead(buttonPin2) == LOW) {
      //bleMouse.press(MOUSE_BACK);
      bleMouse.press(MOUSE_RIGHT);
    } else {
      bleMouse.release(MOUSE_RIGHT);
    }
    /////////////////////////////////////

  }

  delay(13.5); // Pequeño retardo para suavizar el movimiento - 12 lo ideal - Estabilidad
}
