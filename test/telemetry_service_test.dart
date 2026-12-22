import 'package:flutter_test/flutter_test.dart';
import 'package:headmouse_pro/ble/headmouse_protocol.dart';
import 'package:headmouse_pro/services/telemetry_service.dart';

void main() {
  test('arma la telemetría con los nombres acordados', () {
    expect(
      telemetryData(
        battery: 87,
        raw: const AxisSample(3100, -1400),
        calibrado: const AxisSample(75, 15),
        sensor: SensorStatus.ready,
        configMode: true,
      ),
      {
        'bateria_porcentaje': 87,
        'ax_raw': 3100,
        'ay_raw': -1400,
        'ax_calibrado': 75,
        'ay_calibrado': 15,
        'estado_sensor': 1,
        'modo_configuracion': true,
      },
    );
  });

  test('no incluye lo que el HeadMouse todavía no envió', () {
    expect(telemetryData(configMode: false), {'modo_configuracion': false});
  });
}
