import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import '../ble/headmouse_ble.dart';
import 'device_service.dart';

/// Datos que se suben a Realtime Database. Los que el HeadMouse todavía no
/// envió quedan afuera. El `timestamp` lo agrega quien escribe.
Map<String, Object> telemetryData({
  int? battery,
  AxisSample? raw,
  AxisSample? calibrado,
  SensorStatus? sensor,
  required bool configMode,
}) => {
  'bateria_porcentaje': ?battery,
  'ax_raw': ?raw?.ax,
  'ay_raw': ?raw?.ay,
  'ax_calibrado': ?calibrado?.ax,
  'ay_calibrado': ?calibrado?.ay,
  'estado_sensor': ?sensor?.code,
  'modo_configuracion': configMode,
};

/// Mientras el teléfono está conectado al HeadMouse, sube la última lectura a
/// `telemetria/{uid}/{idDispositivo}` en Realtime Database, una vez por
/// segundo y sin historial. Se inicia una vez en `main()`.
class TelemetrySync {
  TelemetrySync._();

  static const _interval = Duration(seconds: 1);

  static bool _started = false;
  static Timer? _timer;

  static void start() {
    if (_started) return;
    _started = true;
    HeadMouseBle.instance.addListener(_onChange);
  }

  static void _onChange() {
    if (HeadMouseBle.instance.isConnected) {
      _timer ??= Timer.periodic(_interval, (_) => _send());
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  static Future<void> _send() async {
    final ble = HeadMouseBle.instance;
    final mac = ble.mac;
    if (mac == null) return;
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;
      await FirebaseDatabase.instance
          .ref('telemetria/$uid/${deviceIdFor(mac)}')
          .set({
            ...telemetryData(
              battery: ble.battery,
              raw: ble.telemetry.value.raw,
              calibrado: ble.telemetry.value.calibrado,
              sensor: ble.sensorStatus,
              configMode: ble.configMode,
            ),
            'timestamp': ServerValue.timestamp,
          });
    } catch (_) {
      // Sin red o sin permiso: se intenta de nuevo en la próxima lectura.
    }
  }
}
