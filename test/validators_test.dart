import 'package:flutter_test/flutter_test.dart';
import 'package:headmouse_pro/l10n/app_strings.dart';
import 'package:headmouse_pro/utils/validators.dart';
import 'package:headmouse_pro/widgets/password_strength_meter.dart';

void main() {
  group('Validators.email', () {
    test('acepta correos válidos', () {
      expect(Validators.email('ana@correo.com'), isNull);
      expect(Validators.email('  ana.perez@uni.edu.py '), isNull);
    });

    test('rechaza vacío y formatos inválidos', () {
      expect(Validators.email(''), AppStrings.fieldRequired);
      expect(Validators.email('ana'), AppStrings.invalidEmail);
      expect(Validators.email('ana@correo'), AppStrings.invalidEmail);
      expect(Validators.email('ana @correo.com'), AppStrings.invalidEmail);
    });
  });

  group('Validators.userOrEmail', () {
    test('un usuario sin @ solo debe no estar vacío', () {
      expect(Validators.userOrEmail('admin_root'), isNull);
      expect(Validators.userOrEmail(' '), AppStrings.userRequired);
    });

    test('con @ se valida como correo', () {
      expect(Validators.userOrEmail('a@b'), AppStrings.invalidEmail);
      expect(Validators.userOrEmail('a@b.com'), isNull);
    });
  });

  group('Validators.personName', () {
    test('acepta nombres con tildes, espacios y guiones', () {
      expect(Validators.personName('María José'), isNull);
      expect(Validators.personName('Ñandú'), isNull);
      expect(Validators.personName("D'Angelo"), isNull);
      expect(Validators.personName('Pérez-Gómez'), isNull);
    });

    test('rechaza números y símbolos', () {
      expect(Validators.personName('Ana2'), AppStrings.invalidName);
      expect(Validators.personName('@na'), AppStrings.invalidName);
      expect(Validators.personName(''), AppStrings.fieldRequired);
    });
  });

  group('Validators.document', () {
    test('acepta cédula de 6 a 8 dígitos, con o sin puntos', () {
      expect(Validators.document('123456'), isNull);
      expect(Validators.document('4.123.456'), isNull);
      expect(Validators.document('12345678'), isNull);
    });

    test('acepta pasaporte con al menos una letra y un número', () {
      expect(Validators.document('AB123456'), isNull);
      expect(Validators.document('ab123456'), isNull);
    });

    test('rechaza largos y formatos inválidos', () {
      expect(Validators.document('12345'), AppStrings.invalidDocument);
      expect(Validators.document('123456789'), AppStrings.invalidDocument);
      expect(Validators.document('ABCDEF'), isNotNull);
      expect(Validators.document(''), AppStrings.fieldRequired);
    });
  });

  group('Validators.newPassword', () {
    test('acepta solo si cumple los cinco requisitos', () {
      expect(Validators.newPassword(''), AppStrings.passwordRequired);
      expect(Validators.newPassword('Abcdefg1!'), isNull);
      expect(Validators.newPassword('Ñandutí#2026'), isNull);
    });

    test('"12345678" (el caso de la profe) no pasa', () {
      expect(
        Validators.newPassword('12345678'),
        'La contraseña necesita una mayúscula, una minúscula y '
        'un símbolo (!, #, @…).',
      );
    });

    test('el mensaje dice exactamente qué falta', () {
      expect(
        Validators.newPassword('Ab1!'),
        'La contraseña necesita al menos 8 caracteres.',
      );
      expect(
        Validators.newPassword('Abcdefgh1'),
        'La contraseña necesita un símbolo (!, #, @…).',
      );
      expect(
        Validators.newPassword('abcdefgh'),
        'La contraseña necesita una mayúscula, un número y '
        'un símbolo (!, #, @…).',
      );
    });
  });

  group('Validators.notOwnEmail', () {
    test('rechaza el correo de la propia cuenta, sin importar mayúsculas', () {
      expect(
        Validators.notOwnEmail(' Cuidador@Correo.com ', 'cuidador@correo.com'),
        AppStrings.ownEmail,
      );
      expect(
        Validators.notOwnEmail('paciente@correo.com', 'cuidador@correo.com'),
        isNull,
      );
      expect(Validators.notOwnEmail('paciente@correo.com', null), isNull);
    });
  });

  group('Validators.confirmPassword', () {
    test('compara con la contraseña original', () {
      final validate = Validators.confirmPassword(() => 'Secreta123');
      expect(validate('Secreta123'), isNull);
      expect(validate('otra'), AppStrings.passwordMismatch);
      expect(validate(''), AppStrings.passwordRequired);
    });
  });

  group('missingPasswordRules', () {
    test('lista lo que falta en orden', () {
      expect(missingPasswordRules(''), PasswordRule.values);
      expect(missingPasswordRules('12345678'), [
        PasswordRule.upper,
        PasswordRule.lower,
        PasswordRule.symbol,
      ]);
      expect(missingPasswordRules('Abcdefg1!'), isEmpty);
    });

    test('los espacios no cuentan como símbolo', () {
      expect(missingPasswordRules('Abcdef 12'), [PasswordRule.symbol]);
    });
  });
}
