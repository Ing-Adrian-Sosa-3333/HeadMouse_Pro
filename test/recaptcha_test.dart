import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:headmouse_pro/services/recaptcha_service.dart';
import 'package:headmouse_pro/widgets/recaptcha_check.dart';

import 'fake_recaptcha_service.dart';

void main() {
  group('mensajes de recaptcha.html', () {
    test('lee el objeto de la web y el JSON de Android', () {
      final web = RecaptchaEvent.parse({'tipo': 'token', 'token': 'abc'});
      expect(web?.type, 'token');
      expect(web?.token, 'abc');

      final android = RecaptchaEvent.parse('{"tipo":"vencido"}');
      expect(android?.type, 'vencido');
      expect(android?.token, isNull);
    });

    test('ignora lo que no viene de la página', () {
      expect(RecaptchaEvent.parse('no es json'), isNull);
      expect(RecaptchaEvent.parse({'otra': 'cosa'}), isNull);
      expect(RecaptchaEvent.parse(42), isNull);
    });
  });

  group('casilla', () {
    late FakeRecaptchaService service;
    late ValueNotifier<bool> checked;

    setUp(() {
      service = FakeRecaptchaService();
      RecaptchaService.instance = service;
      checked = ValueNotifier(false);
    });
    tearDown(() => RecaptchaCheck.frameOverride = null);

    Future<void> show(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: ValueListenableBuilder<bool>(
                valueListenable: checked,
                builder: (context, value, _) => RecaptchaCheck(
                  value: value,
                  onChanged: (v) => checked.value = v,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    /// La casilla de Google de mentira: un botón que la "resuelve".
    void fakeGoogle() {
      RecaptchaCheck.frameOverride = (dark, onEvent) => TextButton(
        onPressed: () => onEvent(const RecaptchaEvent('token', 'tok-123')),
        child: const Text('Resolver'),
      );
    }

    testWidgets('simulada: dice "simulado" y se marca sola', (tester) async {
      await show(tester);
      expect(find.text('simulado'), findsOneWidget);

      await tester.tap(find.text('No soy un robot'));
      await tester.pump();
      expect(find.text('Verificando…'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(checked.value, isTrue);
      expect(service.calls, isEmpty);
    });

    testWidgets('real: abre la casilla de Google y valida en el servidor', (
      tester,
    ) async {
      service.real = true;
      fakeGoogle();
      await show(tester);
      expect(find.text('simulado'), findsNothing);

      await tester.tap(find.text('No soy un robot'));
      await tester.pumpAndSettle();
      expect(find.text('Verificación'), findsOneWidget);

      await tester.tap(find.text('Resolver'));
      await tester.pumpAndSettle();
      expect(find.text('Verificación'), findsNothing);
      expect(checked.value, isTrue);
      expect(service.calls, ['verificar tok-123']);
    });

    testWidgets('real: si el servidor no la acepta, avisa y no se marca', (
      tester,
    ) async {
      service
        ..real = true
        ..accept = false;
      fakeGoogle();
      await show(tester);

      await tester.tap(find.text('No soy un robot'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Resolver'));
      await tester.pumpAndSettle();
      expect(checked.value, isFalse);
      expect(
        find.text('Google no confirmó la verificación. Probá de nuevo.'),
        findsOneWidget,
      );
    });

    testWidgets('real: en un celular de 360 px la casilla de Google entra', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(360, 740)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      service.real = true;
      Size? frame;
      RecaptchaCheck.frameOverride = (dark, onEvent) => LayoutBuilder(
        builder: (context, constraints) {
          frame = constraints.biggest;
          return const SizedBox.expand();
        },
      );
      await show(tester);

      await tester.tap(find.text('No soy un robot'));
      await tester.pumpAndSettle();
      // La casilla mide 304 px de ancho; el cuadro de imágenes, 300 × 480.
      expect(frame!.width, greaterThanOrEqualTo(304));
      expect(frame!.height, greaterThanOrEqualTo(480));
    });

    testWidgets('real: cancelar no marca nada', (tester) async {
      service.real = true;
      fakeGoogle();
      await show(tester);

      await tester.tap(find.text('No soy un robot'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(checked.value, isFalse);
      expect(service.calls, isEmpty);
      expect(find.text('No soy un robot'), findsOneWidget);
    });
  });
}
