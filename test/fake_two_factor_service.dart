import 'package:headmouse_pro/services/auth_service.dart';
import 'package:headmouse_pro/services/two_factor_service.dart';

/// TwoFactorService sin Firebase: el código siempre es 123456.
///
/// Con [realEmail] en true imita a las Cloud Functions: el código no se
/// muestra en la app y lo verifica el "servidor".
class FakeTwoFactorService extends TwoFactorService {
  /// Acciones recibidas, para verificarlas en los tests.
  final calls = <String>[];

  bool realEmail = false;

  /// Si no es null, el envío real falla con este mensaje.
  String? sendError;

  int _serverAttempts = 0;

  @override
  String newCode() => '123456';

  @override
  Future<bool> realEmailEnabled() async => realEmail;

  @override
  Future<Duration> sendEmailCode() async {
    calls.add('enviar correo');
    if (sendError != null) throw AuthException(sendError!);
    _serverAttempts = 0;
    return const Duration(minutes: 10);
  }

  @override
  Future<RemoteCheck> checkEmailCode(String code) async {
    _serverAttempts++;
    final remaining = 5 - _serverAttempts;
    if (code == '123456') {
      return (result: VerifyResult.ok, remaining: remaining);
    }
    return (
      result: remaining == 0 ? VerifyResult.locked : VerifyResult.wrong,
      remaining: remaining,
    );
  }

  @override
  Future<void> recordAttempt(
    AppUser user, {
    required bool ok,
    required TwoFactorChannel channel,
  }) async =>
      calls.add('intento ${user.uid} ${ok ? 'ok' : 'mal'} ${channel.id}');

  @override
  Future<void> saveSettings(AppUser user, TwoFactorSettings settings) async =>
      calls.add('guardar ${settings.channel.id} ${settings.telefono}');
}
