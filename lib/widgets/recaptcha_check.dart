import 'dart:async';

import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../services/recaptcha_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import 'recaptcha_frame.dart';

/// Casilla "No soy un robot". Sin marcarla no se puede entrar ni registrarse.
///
/// Con `config/verificacion.recaptchaReal` en true es REAL: al tocarla se
/// abre la casilla de Google y la respuesta se valida en el servidor (ver
/// recaptcha_service.dart). Si no, se SIMULA: verifica un momento y queda
/// marcada.
class RecaptchaCheck extends StatefulWidget {
  const RecaptchaCheck({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool> onChanged;

  /// Solo para las pruebas: reemplaza la casilla de Google.
  @visibleForTesting
  static Widget Function(bool dark, ValueChanged<RecaptchaEvent> onEvent)?
  frameOverride;

  @override
  State<RecaptchaCheck> createState() => _RecaptchaCheckState();
}

class _RecaptchaCheckState extends State<RecaptchaCheck> {
  static const _checkTime = Duration(milliseconds: 800);

  Timer? _timer;
  bool _busy = false;

  /// null mientras no se sabe si es real o simulada.
  bool? _real;

  @override
  void initState() {
    super.initState();
    RecaptchaService.instance.isReal().then((real) {
      if (mounted) setState(() => _real = real);
    });
  }

  Future<void> _check() async {
    if (widget.value || _busy) return;
    setState(() => _busy = true);
    final real = _real ?? await RecaptchaService.instance.isReal();
    if (!mounted) return;

    if (!real) {
      _timer = Timer(_checkTime, () {
        if (!mounted) return;
        setState(() => _busy = false);
        widget.onChanged(true);
      });
      return;
    }

    // Con el diálogo abierto la casilla no gira: el diálogo ya bloquea.
    setState(() => _busy = false);
    final error = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _RealRecaptchaDialog(),
    );
    if (!mounted) return;
    if (error == null) return; // canceló
    if (error.isEmpty) {
      widget.onChanged(true);
    } else {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final checked = widget.value;
    return Semantics(
      checked: checked,
      button: true,
      label: 'No soy un robot',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: _check,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
            decoration: BoxDecoration(
              border: Border.all(
                color: checked
                    ? AppColors.cyan.withValues(alpha: 0.6)
                    : AppColors.line,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              spacing: 12,
              children: [
                Flexible(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 10,
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: checked ? AppColors.cyan : AppColors.line,
                          ),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: _busy
                            ? SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.cyan,
                                ),
                              )
                            : checked
                            ? Icon(Icons.check, color: AppColors.cyan)
                            : null,
                      ),
                      Flexible(
                        child: Text(
                          _busy ? 'Verificando…' : 'No soy un robot',
                          style: AppTextStyles.body(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [AppColors.cyan, AppColors.violet],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.refresh,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'reCAPTCHA',
                      style: AppTextStyles.mono(
                        fontSize: 10,
                        color: AppColors.text,
                      ),
                    ),
                    if (_real != true)
                      Text(
                        'simulado',
                        style: AppTextStyles.mono(fontSize: 8.5),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// La casilla de Google en un diálogo. Vuelve con `''` si se validó, con el
/// mensaje si falló, o `null` si se canceló.
class _RealRecaptchaDialog extends StatefulWidget {
  const _RealRecaptchaDialog();

  @override
  State<_RealRecaptchaDialog> createState() => _RealRecaptchaDialogState();
}

class _RealRecaptchaDialogState extends State<_RealRecaptchaDialog> {
  bool _verifying = false;
  String? _error;

  Future<void> _onEvent(RecaptchaEvent event) async {
    if (!mounted || _verifying) return;
    switch (event.type) {
      case 'token' when event.token != null:
        setState(() {
          _verifying = true;
          _error = null;
        });
        String result;
        try {
          final ok = await RecaptchaService.instance.verify(event.token!);
          result = ok
              ? ''
              : 'Google no confirmó la verificación. Probá de nuevo.';
        } on AuthException catch (e) {
          result = e.message;
        }
        if (mounted) Navigator.pop(context, result);
      case 'vencido':
        setState(
          () => _error = 'La verificación venció. Marcá la casilla de nuevo.',
        );
      case 'error':
        setState(
          () => _error =
              'No se pudo cargar la verificación de Google. Revisá tu '
              'conexión.',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark;
    final frame =
        RecaptchaCheck.frameOverride?.call(dark, _onEvent) ??
        RecaptchaFrame(dark: dark, onEvent: _onEvent);
    // La casilla de Google mide 304 px de ancho y el cuadro de imágenes que
    // a veces pide, 300 × 480: con estos márgenes entran enteros en un
    // celular de 360 px (en uno más angosto la casilla se achica sola).
    return AlertDialog(
      backgroundColor: AppColors.bgPanel,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Text('Verificación', style: AppTextStyles.display(fontSize: 18)),
      contentPadding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      content: SizedBox(
        width: 360,
        height: 540,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Text(
              'Marcá «No soy un robot». Si Google lo pide, elegí las '
              'imágenes.',
              style: AppTextStyles.body(
                fontSize: 12,
                color: AppColors.textMute,
              ),
            ),
            Expanded(
              child: _verifying
                  ? Center(
                      child: CircularProgressIndicator(color: AppColors.cyan),
                    )
                  : frame,
            ),
            if (_error != null)
              Text(
                _error!,
                style: AppTextStyles.body(fontSize: 12, color: AppColors.coral),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _verifying ? null : () => Navigator.pop(context),
          child: Text(
            'Cancelar',
            style: AppTextStyles.body(fontSize: 13, color: AppColors.cyan),
          ),
        ),
      ],
    );
  }
}
