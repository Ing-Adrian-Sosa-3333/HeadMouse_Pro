// Verificación en dos pasos.
//
// Por correo, el código es REAL cuando `config/verificacion.correoReal` es
// true: lo genera y lo manda la Cloud Function `enviarCodigoVerificacion`
// (functions/index.js, plan Blaze) y lo verifica `verificarCodigo`; la app
// nunca lo conoce. Vence a los 10 minutos y se bloquea después de 5 intentos.
//
// Si ese interruptor no está, o el canal es SMS (mandar SMS cuesta por
// mensaje), el envío se SIMULA: la app genera el código, lo muestra como si
// hubiera llegado y lo verifica. Vence a los 5 minutos, mismo límite de
// intentos.
//
// Cada intento, bien o mal, queda en `accesos` (historial de accesos del
// administrador). Cada usuario elige el canal en su perfil
// (`usuarios/{uid}.verificacion`).

import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';

import 'audit.dart';
import 'auth_service.dart';
import 'records_service.dart' show Choice;

enum TwoFactorChannel implements Choice {
  correo('correo', 'Correo electrónico'),
  sms('sms', 'SMS al celular');

  const TwoFactorChannel(this.id, this.label);

  @override
  final String id;
  @override
  final String label;

  static TwoFactorChannel fromId(Object? id) => id == sms.id ? sms : correo;
}

/// Cómo recibe el código cada usuario. Sin datos, por correo.
@immutable
class TwoFactorSettings {
  const TwoFactorSettings({
    this.channel = TwoFactorChannel.correo,
    this.telefono = '',
  });

  factory TwoFactorSettings.fromMap(Object? data) => data is Map
      ? TwoFactorSettings(
          channel: TwoFactorChannel.fromId(data['metodo']),
          telefono: data['telefono'] is String
              ? data['telefono'] as String
              : '',
        )
      : const TwoFactorSettings();

  final TwoFactorChannel channel;
  final String telefono;

  bool get hasPhone => telefono.trim().isNotEmpty;

  /// SMS sin teléfono cargado no se puede: va por correo.
  TwoFactorChannel get effectiveChannel =>
      channel == TwoFactorChannel.sms && hasPhone
      ? TwoFactorChannel.sms
      : TwoFactorChannel.correo;

  Map<String, Object?> toMap() => {
    'metodo': channel.id,
    'telefono': telefono.trim(),
  };

  @override
  bool operator ==(Object other) =>
      other is TwoFactorSettings &&
      other.channel == channel &&
      other.telefono.trim() == telefono.trim();

  @override
  int get hashCode => Object.hash(channel, telefono.trim());
}

/// "maria@correo.com" → "ma•••@correo.com".
String maskEmail(String email) {
  final at = email.indexOf('@');
  if (at <= 0) return email;
  final visible = email.substring(0, min(2, at));
  return '$visible•••${email.substring(at)}';
}

/// "0981 234 567" → "••• ••• 567".
String maskPhone(String phone) {
  final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length < 3) return phone;
  return '••• ••• ${digits.substring(digits.length - 3)}';
}

enum VerifyResult {
  ok,
  wrong,
  expired,
  locked;

  /// Los nombres que devuelve la Cloud Function `verificarCodigo`.
  static VerifyResult fromId(Object? id) => VerifyResult.values.firstWhere(
    (r) => r.name == id,
    orElse: () => VerifyResult.wrong,
  );
}

/// Un código enviado y sus intentos.
class TwoFactorChallenge {
  TwoFactorChallenge({
    required this.code,
    required this.channel,
    required this.destination,
    required this.sentAt,
    this.lifetime = const Duration(minutes: 5),
    this.maxAttempts = 5,
  });

  /// El código, solo si el envío es simulado. Con correo real lo tiene
  /// únicamente el servidor y esto es `null`.
  final String? code;
  final TwoFactorChannel channel;

  bool get isSimulated => code != null;

  /// Teléfono o correo enmascarado: "••• ••• 567".
  final String destination;
  final DateTime sentAt;
  final Duration lifetime;
  final int maxAttempts;
  int _attempts = 0;
  bool _used = false;

  DateTime get expiresAt => sentAt.add(lifetime);
  int get remainingAttempts => max(0, maxAttempts - _attempts);

  /// Texto del SMS o del correo simulado.
  String get message =>
      'Tu código de HeadMouse Pro es $code. Vence en '
      '${lifetime.inMinutes} minutos. No lo compartas con nadie.';

  /// Verifica un código simulado (el real lo verifica el servidor).
  VerifyResult verify(String input, {DateTime? now}) {
    if (_used || remainingAttempts == 0) return VerifyResult.locked;
    if ((now ?? DateTime.now()).isAfter(expiresAt)) return VerifyResult.expired;
    _attempts++;
    if (input.trim() == code) {
      _used = true;
      return VerifyResult.ok;
    }
    return remainingAttempts == 0 ? VerifyResult.locked : VerifyResult.wrong;
  }

  /// Copia lo que respondió el servidor para un código real.
  void _applyRemote(VerifyResult result, int remaining) {
    _attempts = maxAttempts - remaining.clamp(0, maxAttempts);
    if (result == VerifyResult.ok) _used = true;
  }
}

/// Respuesta del servidor al verificar un código real.
typedef RemoteCheck = ({VerifyResult result, int remaining});

abstract class TwoFactorService {
  static TwoFactorService instance = FirestoreTwoFactorService();

  /// Espera mínima para pedir otro código.
  static const resendDelay = Duration(seconds: 30);

  final _random = Random.secure();

  String newCode() => List.generate(6, (_) => _random.nextInt(10)).join();

  /// true si los códigos por correo se mandan de verdad.
  Future<bool> realEmailEnabled() async => false;

  /// Pide al servidor que mande un código real al correo de la sesión.
  /// Devuelve cuánto dura. Lanza [AuthException] con un mensaje listo.
  Future<Duration> sendEmailCode() =>
      throw UnsupportedError('Sin envío real de correos.');

  /// Pide al servidor que verifique un código real.
  Future<RemoteCheck> checkEmailCode(String code) =>
      throw UnsupportedError('Sin envío real de correos.');

  /// Envía un código nuevo por el canal de [settings]: real por correo si
  /// está activado, simulado en los demás casos.
  Future<TwoFactorChallenge> start(
    TwoFactorSettings settings, {
    required String email,
    TwoFactorChannel? channel,
  }) async {
    // SMS solo si hay un teléfono cargado.
    final via = switch (channel ?? settings.effectiveChannel) {
      TwoFactorChannel.sms when settings.hasPhone => TwoFactorChannel.sms,
      _ => TwoFactorChannel.correo,
    };
    if (via == TwoFactorChannel.correo && await realEmailEnabled()) {
      final lifetime = await sendEmailCode();
      return TwoFactorChallenge(
        code: null,
        channel: via,
        destination: maskEmail(email),
        sentAt: DateTime.now(),
        lifetime: lifetime,
      );
    }
    return TwoFactorChallenge(
      code: newCode(),
      channel: via,
      destination: via == TwoFactorChannel.sms
          ? maskPhone(settings.telefono)
          : maskEmail(email),
      sentAt: DateTime.now(),
    );
  }

  /// Verifica [input]: en la app si es simulado, en el servidor si es real.
  Future<VerifyResult> verify(
    TwoFactorChallenge challenge,
    String input,
  ) async {
    if (challenge.isSimulated) return challenge.verify(input);
    if (challenge._used || challenge.remainingAttempts == 0) {
      return VerifyResult.locked;
    }
    final check = await checkEmailCode(input.trim());
    challenge._applyRemote(check.result, check.remaining);
    return check.result;
  }

  /// Guarda el resultado de un intento en el historial de accesos.
  Future<void> recordAttempt(
    AppUser user, {
    required bool ok,
    required TwoFactorChannel channel,
  });

  /// Cambia el canal del usuario de la sesión.
  Future<void> saveSettings(AppUser user, TwoFactorSettings settings);
}

class FirestoreTwoFactorService extends TwoFactorService {
  /// Misma región que Firestore y que las funciones (functions/index.js).
  FirebaseFunctions get _functions =>
      FirebaseFunctions.instanceFor(region: 'southamerica-east1');

  @override
  Future<bool> realEmailEnabled() async {
    try {
      final snap = await FirebaseFirestore.instance
          .doc('config/verificacion')
          .get();
      return snap.data()?['correoReal'] == true;
    } catch (_) {
      // Sin el documento o sin conexión: se sigue con el envío simulado.
      return false;
    }
  }

  @override
  Future<Duration> sendEmailCode() async {
    try {
      final result = await _functions
          .httpsCallable('enviarCodigoVerificacion')
          .call<Object?>();
      final data = result.data;
      final minutes = data is Map ? data['vigenciaMinutos'] : null;
      return Duration(minutes: minutes is num ? minutes.toInt() : 10);
    } on FirebaseFunctionsException catch (e) {
      throw AuthException(_functionsMessage(e));
    } catch (e) {
      throw AuthException(AuthService.describeError(e));
    }
  }

  @override
  Future<RemoteCheck> checkEmailCode(String code) async {
    try {
      final result = await _functions
          .httpsCallable('verificarCodigo')
          .call<Object?>({'codigo': code});
      final data = result.data;
      if (data is! Map) throw const FormatException();
      final remaining = data['restantes'];
      return (
        result: VerifyResult.fromId(data['resultado']),
        remaining: remaining is num ? remaining.toInt() : 0,
      );
    } on FirebaseFunctionsException catch (e) {
      throw AuthException(_functionsMessage(e));
    } catch (e) {
      throw AuthException(AuthService.describeError(e));
    }
  }

  /// Solo `resource-exhausted` y `failed-precondition` los manda únicamente
  /// la función (en castellano); los demás códigos también salen de la red
  /// o de la plataforma, con mensajes en inglés.
  static String _functionsMessage(FirebaseFunctionsException e) =>
      switch (e.code) {
        'resource-exhausted' ||
        'failed-precondition' when (e.message ?? '').isNotEmpty => e.message!,
        // Gmail no aceptó el envío: la función lo marca en `details`.
        _ when e.details is Map && (e.details as Map)['motivo'] == 'correo' =>
          'No se pudo enviar el correo. Probá de nuevo en unos minutos.',
        'unauthenticated' => 'Tu sesión venció. Volvé a iniciar sesión.',
        _ =>
          'El servidor de verificación no responde. Revisá tu conexión y '
              'probá de nuevo en unos minutos.',
      };

  @override
  Future<void> recordAttempt(
    AppUser user, {
    required bool ok,
    required TwoFactorChannel channel,
  }) => AuthService.instance.logAccess(
    user,
    'verificacion',
    ok: ok,
    canal: channel.id,
  );

  @override
  Future<void> saveSettings(AppUser user, TwoFactorSettings settings) async {
    final db = FirebaseFirestore.instance;
    try {
      final batch = db.batch()
        ..update(db.doc('usuarios/${user.uid}'), {
          'verificacion': settings.toMap(),
        })
        ..set(
          db.collection('auditoria').doc(),
          auditRecord(
            accion: 'Cambió su verificación en dos pasos',
            detalle: settings.effectiveChannel == TwoFactorChannel.sms
                ? 'SMS a ${maskPhone(settings.telefono)}'
                : 'Correo a ${maskEmail(user.email)}',
            entidad: 'usuarios',
            idEntidad: user.uid,
          ),
        );
      await batch.commit();
    } catch (e) {
      throw AuthException(AuthService.describeError(e));
    }
    AuthService.instance.current = user.copyWith(twoFactor: settings);
  }
}
