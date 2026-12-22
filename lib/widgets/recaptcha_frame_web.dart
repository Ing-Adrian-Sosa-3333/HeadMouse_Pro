import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

import '../services/recaptcha_service.dart';

/// Web: recaptcha.html (mismo origen que la app) en un marco. Avisa con
/// postMessage.
class RecaptchaFrame extends StatefulWidget {
  const RecaptchaFrame({super.key, required this.dark, required this.onEvent});

  final bool dark;
  final ValueChanged<RecaptchaEvent> onEvent;

  @override
  State<RecaptchaFrame> createState() => _RecaptchaFrameState();
}

class _RecaptchaFrameState extends State<RecaptchaFrame> {
  static int _next = 0;

  late final String _viewType = 'headmouse-recaptcha-${_next++}';
  late final JSFunction _listener = _onMessage.toJS;

  @override
  void initState() {
    super.initState();
    final src = '$recaptchaPagePath?tema=${widget.dark ? 'oscuro' : 'claro'}';
    ui_web.platformViewRegistry.registerViewFactory(
      _viewType,
      (int viewId) => web.HTMLIFrameElement()
        ..src = src
        ..title = 'Verificación reCAPTCHA'
        ..style.border = 'none'
        ..style.width = '100%'
        ..style.height = '100%',
    );
    web.window.addEventListener('message', _listener);
  }

  void _onMessage(web.MessageEvent event) {
    // Solo la página propia (mismo origen) puede avisar.
    if (event.origin != web.window.location.origin) return;
    final data = event.data.dartify();
    if (data is! Map || data['fuente'] != 'headmouse-recaptcha') return;
    final parsed = RecaptchaEvent.parse(data);
    if (parsed != null) widget.onEvent(parsed);
  }

  @override
  void dispose() {
    web.window.removeEventListener('message', _listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => HtmlElementView(viewType: _viewType);
}
