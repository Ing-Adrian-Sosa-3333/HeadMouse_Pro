//Ig: adrian_sosa3333
// Definir el pin analógico conectado al divisor de tensión
const int PIN_BATERIA = 0; 

// Factor del divisor (Multiplica por 2 si las resistencias son iguales)
const float FACTOR_DIVISOR = 2.0; 

// Límites de la ficha técnica
const float VOLTAJE_MAX = 4.2;  
const float VOLTAJE_MIN = 3.0;  

void setup() {
  Serial.begin(115200);
  analogReadResolution(12); 
}

void loop() {
  float suma_milivoltios = 0;
  const int MUESTRAS = 10;
  
  for (int i = 0; i < MUESTRAS; i++) {
    suma_milivoltios += analogReadMilliVolts(PIN_BATERIA);
    delay(5); 
  }
  
  float voltios_pin = (suma_milivoltios / MUESTRAS) / 1000.0;
  float voltaje_bateria = voltios_pin * FACTOR_DIVISOR;
  
  float porcentaje = ((voltaje_bateria - VOLTAJE_MIN) / (VOLTAJE_MAX - VOLTAJE_MIN)) * 100.0;
  
  if (porcentaje > 100.0) porcentaje = 100.0;
  if (porcentaje < 0.0) porcentaje = 0.0;

  Serial.print("Voltaje: ");
  Serial.print(voltaje_bateria, 2);
  Serial.print(" V | Capacidad: ");
  Serial.print(porcentaje, 0);
  Serial.println("%");

  delay(5000); 
}
