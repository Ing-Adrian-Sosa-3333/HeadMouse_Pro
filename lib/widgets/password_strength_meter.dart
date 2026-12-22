import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

/// Requisitos de una contraseña nueva, en el orden en que se muestran.
enum PasswordRule {
  length('8 caracteres o más', 'al menos 8 caracteres'),
  upper('Una mayúscula', 'una mayúscula'),
  lower('Una minúscula', 'una minúscula'),
  digit('Un número', 'un número'),
  symbol('Un símbolo (!, #, @…)', 'un símbolo (!, #, @…)');

  const PasswordRule(this.label, this.missingText);

  /// Texto de la lista que se ve debajo del campo.
  final String label;

  /// Cómo se nombra en el mensaje de error cuando falta.
  final String missingText;

  bool isMetBy(String password) => switch (this) {
    PasswordRule.length => password.length >= 8,
    PasswordRule.upper => RegExp(r'\p{Lu}', unicode: true).hasMatch(password),
    PasswordRule.lower => RegExp(r'\p{Ll}', unicode: true).hasMatch(password),
    PasswordRule.digit => RegExp(r'\d').hasMatch(password),
    PasswordRule.symbol => RegExp(
      r'[^\p{L}\p{N}\s]',
      unicode: true,
    ).hasMatch(password),
  };
}

/// Los requisitos que la contraseña todavía no cumple.
List<PasswordRule> missingPasswordRules(String password) => [
  for (final rule in PasswordRule.values)
    if (!rule.isMetBy(password)) rule,
];

/// Lista de requisitos que se van tildando mientras se escribe la contraseña.
class PasswordStrengthMeter extends StatelessWidget {
  const PasswordStrengthMeter({super.key, required this.password});

  final String password;

  @override
  Widget build(BuildContext context) {
    final ok = AppColors.isDark ? Colors.greenAccent : const Color(0xFF15803D);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Wrap(
        spacing: 14,
        runSpacing: 6,
        children: [
          for (final rule in PasswordRule.values)
            _RuleItem(
              label: rule.label,
              met: rule.isMetBy(password),
              okColor: ok,
            ),
        ],
      ),
    );
  }
}

class _RuleItem extends StatelessWidget {
  const _RuleItem({
    required this.label,
    required this.met,
    required this.okColor,
  });

  final String label;
  final bool met;
  final Color okColor;

  @override
  Widget build(BuildContext context) {
    final color = met ? okColor : AppColors.textMute;
    return Semantics(
      label: '$label: ${met ? 'cumplido' : 'falta'}',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          Icon(
            met ? Icons.check_circle : Icons.radio_button_unchecked,
            size: 14,
            color: color,
          ),
          Text(label, style: AppTextStyles.body(fontSize: 11, color: color)),
        ],
      ),
    );
  }
}
