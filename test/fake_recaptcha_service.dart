import 'package:headmouse_pro/services/auth_service.dart';
import 'package:headmouse_pro/services/recaptcha_service.dart';

/// RecaptchaService sin Firebase. Por defecto, casilla simulada.
class FakeRecaptchaService extends RecaptchaService {
  bool real = false;

  /// Lo que responde el "servidor" al validar.
  bool accept = true;

  /// Si no es null, validar falla con este mensaje.
  String? error;

  final calls = <String>[];

  @override
  Future<bool> isReal() async => real;

  @override
  Future<bool> verify(String token) async {
    calls.add('verificar $token');
    if (error != null) throw AuthException(error!);
    return accept;
  }
}
