// reCAPTCHA ("No soy un robot") en el login y el registro.
//
// Es REAL cuando `config/verificacion.recaptchaReal` es true: la casilla de
// Google aparece en web/recaptcha.html y la Cloud Function
// `verificarRecaptcha` (functions/index.js) valida cada respuesta con la
// clave secreta. Si ese interruptor no está, la casilla se simula como antes.

import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import 'auth_service.dart';

/// La página con la casilla real, publicada junto con la app web.
const recaptchaPagePath = 'recaptcha.html';
const recaptchaPageUrl = 'https://headmousepro.com.py/app/recaptcha.html';

/// Lo que avisa recaptcha.html: `token` (resuelto), `vencido` o `error`.
class RecaptchaEvent {
  const RecaptchaEvent(this.type, [this.token]);

  final String type;
  final String? token;

  /// Acepta el objeto que llega por postMessage (web) o su JSON (Android).
  static RecaptchaEvent? parse(Object? data) {
    Object? value = data;
    if (value is String) {
      try {
        value = jsonDecode(value);
      } catch (_) {
        return null;
      }
    }
    if (value is! Map) return null;
    final type = value['tipo'];
    if (type is! String) return null;
    final token = value['token'];
    return RecaptchaEvent(type, token is String ? token : null);
  }
}

abstract class RecaptchaService {
  static RecaptchaService instance = FirebaseRecaptchaService();

  /// true si se usa la casilla real de Google.
  Future<bool> isReal();

  /// Valida en el servidor la respuesta de Google. Lanza [AuthException]
  /// con un mensaje listo si no se pudo consultar.
  Future<bool> verify(String token);
}

class FirebaseRecaptchaService extends RecaptchaService {
  @override
  Future<bool> isReal() async {
    try {
      final snap = await FirebaseFirestore.instance
          .doc('config/verificacion')
          .get();
      return snap.data()?['recaptchaReal'] == true;
    } catch (_) {
      // Sin el documento, sin conexión o sin Firebase: casilla simulada.
      return false;
    }
  }

  @override
  Future<bool> verify(String token) async {
    try {
      final result = await FirebaseFunctions.instanceFor(
        region: 'southamerica-east1',
      ).httpsCallable('verificarRecaptcha').call<Object?>({'token': token});
      final data = result.data;
      return data is Map && data['ok'] == true;
    } catch (_) {
      throw const AuthException(
        'No se pudo comprobar la verificación. Revisá tu conexión y probá '
        'de nuevo.',
      );
    }
  }
}
