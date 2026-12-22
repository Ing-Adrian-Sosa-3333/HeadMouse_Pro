import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:headmouse_pro/screens/admin_plans_screen.dart';
import 'package:headmouse_pro/screens/billing_screen.dart';
import 'package:headmouse_pro/screens/checkout_screen.dart';
import 'package:headmouse_pro/screens/device_history_screen.dart';
import 'package:headmouse_pro/screens/receipt_screen.dart';
import 'package:headmouse_pro/services/admin_service.dart';
import 'package:headmouse_pro/services/auth_service.dart';
import 'package:headmouse_pro/services/billing_service.dart';
import 'package:headmouse_pro/services/care_service.dart';
import 'package:headmouse_pro/services/device_service.dart';
import 'package:headmouse_pro/widgets/filter_chips.dart';
import 'package:headmouse_pro/widgets/gradient_button.dart';
import 'package:headmouse_pro/widgets/payment_tile.dart';

import 'fake_admin_service.dart';
import 'fake_billing_service.dart';
import 'fake_care_service.dart';
import 'fake_device_service.dart';

void main() {
  group('datos', () {
    test('montos en guaraníes', () {
      expect(formatGs(1550000), 'Gs. 1.550.000');
      expect(formatGs(200000), 'Gs. 200.000');
      expect(formatGs(999), 'Gs. 999');
      expect(parseGs('1.550.000'), 1550000);
      expect(parseGs('Gs 200000'), 200000);
      expect(parseGs(''), isNull);
      expect(parseGs('0'), isNull);
    });

    test('sumar un mes respeta el fin de mes', () {
      expect(addMonth(DateTime(2026, 1, 31)), DateTime(2026, 2, 28, 12));
      expect(addMonth(DateTime(2028, 1, 31)), DateTime(2028, 2, 29, 12));
      expect(addMonth(DateTime(2026, 12, 15)), DateTime(2027, 1, 15, 12));
    });

    test('estado del plan según la fecha de pago', () {
      final due = DateTime(2026, 11, 20, 12);
      final plan = PremiumPlan(
        idPaciente: 'p1',
        activo: true,
        proximoPago: due,
      );
      // El día del vencimiento todavía es Premium.
      expect(plan.statusOn(DateTime(2026, 11, 20, 23)), PlanStatus.premium);
      expect(plan.statusOn(DateTime(2026, 11, 21)), PlanStatus.vencido);

      final cancelled = PremiumPlan(
        idPaciente: 'p1',
        activo: true,
        cancelado: true,
        proximoPago: due,
      );
      expect(cancelled.statusOn(DateTime(2026, 11, 19)), PlanStatus.premium);
      expect(cancelled.statusOn(DateTime(2026, 11, 21)), PlanStatus.sinPlan);
      expect(
        const PremiumPlan(idPaciente: 'p1').statusOn(DateTime(2026)),
        PlanStatus.sinPlan,
      );
    });

    test('pagar un mes suma a lo ya pagado o cuenta desde hoy', () {
      final plan = PremiumPlan(
        idPaciente: 'p1',
        activo: true,
        proximoPago: DateTime(2026, 11, 20, 12),
      );
      expect(
        plan.nextDueAfterPayment(now: DateTime(2026, 11, 13)),
        DateTime(2026, 12, 20, 12),
      );
      // Vencido: se cuenta desde hoy.
      expect(
        plan.nextDueAfterPayment(now: DateTime(2026, 12, 5)),
        DateTime(2027, 1, 5, 12),
      );
      expect(
        const PremiumPlan(
          idPaciente: 'p1',
        ).nextDueAfterPayment(now: DateTime(2026, 11, 13, 18)),
        DateTime(2026, 12, 13, 12),
      );
    });

    test('tarifas por segmento y cambios para Auditoría', () {
      const tariffs = Tariffs();
      expect(tariffs.amountFor(PaymentConcept.premium, Segment.b2c), 200000);
      expect(tariffs.amountFor(PaymentConcept.premium, Segment.b2b), 500000);
      expect(
        tariffs.amountFor(PaymentConcept.capacitacion, Segment.b2c),
        350000,
      );
      final after = tariffs.copyWith(Tariff.premiumB2C, 250000);
      expect(after.changesFrom(tariffs), [
        'Plan Premium B2C: Gs. 200.000 → Gs. 250.000',
      ]);
      // Un monto inválido en Firestore no se usa.
      expect(
        Tariffs.fromMap({
          'premium_B2C': 250000,
          'soporte_B2C': 0,
        }).of(Tariff.soporteB2C),
        210000,
      );
    });

    test('número de comprobante', () {
      expect(
        receiptNumber('abcde12345', DateTime(2026, 11, 13)),
        'HM-20261113-ABCDE',
      );
    });
  });

  group('pantallas', () {
    late FakeBillingService billing;

    setUp(() {
      billing = FakeBillingService();
      BillingService.instance = billing;
      CareService.instance = FakeCareService();
      AdminService.instance = FakeAdminService();
      DeviceService.instance = FakeDeviceService();
    });
    tearDown(() => AuthService.instance.current = null);

    Future<void> show(WidgetTester tester, Widget screen) async {
      tester.view.physicalSize = const Size(360 * 3, 740 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: screen));
      await tester.pumpAndSettle();
    }

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    testWidgets('se paga solo por transferencia o en efectivo (sin QR)', (
      tester,
    ) async {
      billing.plans.clear();
      billing.payments.clear();
      await show(tester, const BillingScreen());
      expect(find.text('Sin plan'), findsOneWidget);
      expect(find.text('Todavía no hay pagos registrados.'), findsOneWidget);
      expect(find.text('QR Bancard'), findsNothing);

      await tap(tester, find.text('Activar Plan Premium'));
      expect(find.text('Gs. 200.000'), findsOneWidget);
      expect(find.text('Transferencia bancaria'), findsOneWidget);
      expect(find.text('Pago en efectivo'), findsOneWidget);
      expect(find.text('QR Bancard'), findsNothing);
      expect(find.text('Pagar con QR'), findsNothing);
      // Arranca en transferencia.
      expect(find.text('Enviar comprobante'), findsOneWidget);
    });

    testWidgets('la transferencia pide el número de operación', (tester) async {
      billing.payments.clear();
      await show(tester, const BillingScreen());
      await tap(tester, find.text('Pagar el dispositivo'));
      expect(find.text('Gs. 1.550.000'), findsOneWidget);

      await tap(tester, find.text('Transferencia bancaria'));
      await tap(tester, find.text('Enviar comprobante'));
      expect(
        find.text('Escribí el número de operación que te dio el banco.'),
        findsOneWidget,
      );
      expect(billing.calls, isEmpty);

      await tester.enterText(
        find.widgetWithText(
          TextFormField,
          'N° de operación de la transferencia',
        ),
        '778899',
      );
      await tap(tester, find.text('Enviar comprobante'));
      expect(find.text('Comprobante enviado'), findsOneWidget);
      expect(billing.calls, ['informar dispositivo transferencia 778899']);
    });

    testWidgets('con un pago pendiente no se ofrece pagar otra vez', (
      tester,
    ) async {
      await show(tester, const BillingScreen());
      expect(find.text('Activo'), findsOneWidget);
      expect(
        find.textContaining('Pago pendiente de confirmación'),
        findsOneWidget,
      );
      expect(find.text('Pagar el próximo mes'), findsNothing);
      expect(find.text('Pagado'), findsOneWidget);
      expect(find.text('Plan Premium'), findsWidgets);
    });

    testWidgets('cancelar la renovación pide confirmación', (tester) async {
      billing.payments.removeWhere((p) => p.pendiente);
      await show(tester, const BillingScreen());
      await tap(tester, find.text('Cancelar la renovación'));
      expect(find.text('¿Cancelar la renovación?'), findsOneWidget);

      await tap(tester, find.text('Cancelar renovación'));
      expect(billing.calls, ['renovación p1 cancelado=true']);
    });

    testWidgets('el cuidador ve la facturación de su paciente', (tester) async {
      await show(tester, const BillingScreen(caregiverNav: true));
      expect(find.text('Paciente: Juan Paredes'), findsOneWidget);
      expect(find.text('Activo'), findsOneWidget);
    });

    testWidgets('el administrador confirma y rechaza pagos pendientes', (
      tester,
    ) async {
      await show(tester, const AdminPlansScreen());
      expect(find.text('PAGOS POR CONFIRMAR (1)'), findsOneWidget);

      await tap(tester, find.text('Confirmar pago'));
      expect(find.text('¿Confirmar el pago?'), findsOneWidget);
      await tap(tester, find.text('Confirmar pago').last);
      expect(billing.calls, ['confirmar pay3 p1']);

      await tap(tester, find.text('Rechazar'));
      await tester.enterText(find.byType(TextField).last, 'No llegó');
      await tap(tester, find.text('Rechazar pago'));
      expect(billing.calls.last, 'rechazar pay3 No llegó');
    });

    testWidgets('el administrador registra un pago en efectivo', (
      tester,
    ) async {
      await show(tester, const AdminPlansScreen());
      expect(find.text('Juan Paredes'), findsOneWidget);
      expect(find.text('HeadMouse Pro · #0231'), findsOneWidget);

      await tap(tester, find.text('Registrar pago'));
      expect(find.text('Monto según tarifas'), findsOneWidget);
      await tap(tester, find.widgetWithText(GradientButton, 'Registrar pago'));
      expect(billing.calls, ['registrar p1 premium efectivo 200000']);
      expect(find.textContaining('queda Premium hasta el'), findsOneWidget);
    });

    testWidgets('el administrador da de baja y cambia el segmento', (
      tester,
    ) async {
      await show(tester, const AdminPlansScreen());
      await tap(tester, find.text('Dar de baja'));
      await tap(tester, find.text('Dar de baja').last);
      await tap(tester, find.text('Pasar a B2B'));
      await tap(tester, find.text('Pasar a B2B').last);
      expect(billing.calls, ['baja p1', 'segmento p1 B2B']);
    });

    testWidgets('el administrador guarda las tarifas', (tester) async {
      await show(tester, const AdminPlansScreen());
      final premium = find.widgetWithText(TextField, '200.000');
      await tester.ensureVisible(premium);
      await tester.enterText(premium, '250.000');
      await tap(tester, find.text('Guardar tarifas'));
      expect(billing.calls, [
        'tarifas Plan Premium B2C: Gs. 200.000 → Gs. 250.000',
      ]);
    });

    testWidgets('sin Premium, recuperar una configuración avisa', (
      tester,
    ) async {
      billing.plans.clear();
      await show(
        tester,
        const DeviceHistoryScreen(
          patientUid: 'p1',
          patientName: 'Juan Paredes',
          canRestore: true,
        ),
      );
      expect(find.text('Usar esta configuración · Premium'), findsNWidgets(2));

      await tap(tester, find.text('Usar esta configuración · Premium').first);
      expect(find.text('Función del Plan Premium'), findsOneWidget);
    });

    // ---- Cada botón de Facturación, Pagar y Planes hace lo que dice ----

    DateTime day(int fromToday) {
      final now = DateTime.now();
      return DateTime(now.year, now.month, now.day + fromToday, 12);
    }

    testWidgets('el plan vencido se paga con "Pagar y reactivar"', (
      tester,
    ) async {
      billing.plans['p1'] = PremiumPlan(
        idPaciente: 'p1',
        nombrePaciente: 'Juan Paredes',
        activo: true,
        proximoPago: day(-5),
      );
      billing.payments.removeWhere((p) => p.pendiente);
      await show(tester, const BillingScreen());
      expect(find.textContaining('Venció el pago'), findsOneWidget);
      expect(find.text('Cancelar la renovación'), findsNothing);

      await tap(tester, find.text('Pagar y reactivar'));
      expect(find.byType(CheckoutScreen), findsOneWidget);
      expect(find.text('Plan Premium'), findsOneWidget);
      expect(find.text('Gs. 200.000'), findsOneWidget);
    });

    testWidgets('reanudar la renovación no pide confirmación', (tester) async {
      billing.plans['p1'] = PremiumPlan(
        idPaciente: 'p1',
        nombrePaciente: 'Juan Paredes',
        activo: true,
        cancelado: true,
        proximoPago: day(10),
      );
      billing.payments.removeWhere((p) => p.pendiente);
      await show(tester, const BillingScreen());
      expect(find.textContaining('No se va a renovar'), findsOneWidget);

      await tap(tester, find.text('Reanudar la renovación'));
      expect(find.text('¿Cancelar la renovación?'), findsNothing);
      expect(billing.calls, ['renovación p1 cancelado=false']);
      expect(
        find.text('Listo. El Plan Premium se renueva de nuevo.'),
        findsOneWidget,
      );
    });

    testWidgets('en efectivo se genera la orden y se ve el comprobante', (
      tester,
    ) async {
      billing.payments.clear();
      await show(tester, const BillingScreen());
      await tap(tester, find.text('Pagar el dispositivo'));
      await tap(tester, find.text('Pago en efectivo'));
      expect(find.text('Generar orden de pago'), findsOneWidget);
      expect(find.text('Enviar comprobante'), findsNothing);
      expect(
        find.widgetWithText(
          TextFormField,
          'N° de operación de la transferencia',
        ),
        findsNothing,
      );

      await tap(tester, find.text('Generar orden de pago'));
      expect(billing.calls, ['informar dispositivo efectivo ']);
      expect(find.text('Orden de pago generada'), findsOneWidget);

      await tap(tester, find.text('Ver comprobante'));
      expect(find.byType(ReceiptScreen), findsOneWidget);
      expect(find.text('N° HM-20261113-NUEVO'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tap(tester, find.text('Volver a Facturación'));
      expect(find.byType(CheckoutScreen), findsNothing);
      expect(find.textContaining('Pago informado'), findsOneWidget);
    });

    testWidgets('la flecha de volver en Pagar', (tester) async {
      billing.payments.clear();
      await show(tester, const BillingScreen());

      // Sin pagar: vuelve sin hacer nada.
      await tap(tester, find.text('Pagar el dispositivo'));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(CheckoutScreen), findsNothing);
      expect(find.textContaining('Pago informado'), findsNothing);
      expect(billing.calls, isEmpty);

      // Después de pagar: vuelve y avisa que quedó pendiente.
      await tap(tester, find.text('Pagar el dispositivo'));
      await tester.enterText(
        find.widgetWithText(
          TextFormField,
          'N° de operación de la transferencia',
        ),
        '123',
      );
      await tap(tester, find.text('Enviar comprobante'));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(CheckoutScreen), findsNothing);
      expect(find.textContaining('Pago informado'), findsOneWidget);
    });

    testWidgets('los comprobantes se abren desde la lista y el dispositivo', (
      tester,
    ) async {
      await show(tester, const BillingScreen());
      await tap(tester, find.text('Ver comprobante'));
      expect(find.text('N° HM-20260804-PAY01'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      final tiles = find.byType(PaymentTile);
      expect(tiles, findsNWidgets(3));
      await tap(tester, tiles.at(1));
      expect(find.text('N° HM-20261103-PAY02'), findsOneWidget);
    });

    testWidgets('el cuidador con dos pacientes cambia de uno a otro', (
      tester,
    ) async {
      (CareService.instance as FakeCareService).links.add(
        const CareAssignment(
          idCuidador: 'c1',
          idPaciente: 'p2',
          nombreCuidador: 'María González',
          nombrePaciente: 'Lucía Fernández',
          parentesco: 'Madre',
          responsabilidad: Responsibility.principal,
          permisos: CarePermissions(),
        ),
      );
      await show(tester, const BillingScreen(caregiverNav: true));
      expect(find.text('Activo'), findsOneWidget);

      await tap(
        tester,
        find.descendant(
          of: find.byType(FilterChips),
          matching: find.text('Lucía Fernández'),
        ),
      );
      expect(find.text('Sin plan'), findsOneWidget);
      expect(find.text('Activar Plan Premium'), findsOneWidget);
      expect(find.text('Todavía no hay pagos registrados.'), findsOneWidget);
    });

    testWidgets('el administrador filtra pacientes y abre comprobantes', (
      tester,
    ) async {
      await show(tester, const AdminPlansScreen());
      // Juan Paredes es el único paciente activo: Premium, B2C.
      for (final (chip, shown) in [
        ('Sin plan', false),
        ('Vencidos', false),
        ('B2B', false),
        ('Premium', true),
        ('B2C', true),
        ('Todos', true),
      ]) {
        await tap(
          tester,
          find.descendant(
            of: find.byType(FilterChips),
            matching: find.text(chip),
          ),
        );
        expect(
          find.text('HeadMouse Pro · #0231'),
          shown ? findsOneWidget : findsNothing,
          reason: chip,
        );
        expect(
          find.text('Ningún paciente con este filtro.'),
          shown ? findsNothing : findsOneWidget,
          reason: chip,
        );
      }

      await tap(tester, find.widgetWithText(TextButton, 'Ver').first);
      expect(find.text('N° HM-20261112-PAY03'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tap(tester, find.byType(PaymentTile).last);
      expect(find.text('N° HM-20260804-PAY01'), findsOneWidget);
    });

    testWidgets('cancelar el rechazo no rechaza el pago', (tester) async {
      await show(tester, const AdminPlansScreen());
      await tap(tester, find.text('Rechazar'));
      expect(find.text('¿Rechazar el pago?'), findsOneWidget);

      await tap(tester, find.text('Cancelar').last);
      expect(find.text('¿Rechazar el pago?'), findsNothing);
      expect(billing.calls, isEmpty);
    });
  });
}
