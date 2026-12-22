import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../services/recaptcha_service.dart';
import '../theme/app_text_styles.dart';

/// Android e iOS: recaptcha.html publicada, en una vista web. Avisa por el
/// canal "Recaptcha".
class RecaptchaFrame extends StatefulWidget {
  const RecaptchaFrame({super.key, required this.dark, required this.onEvent});

  final bool dark;
  final ValueChanged<RecaptchaEvent> onEvent;

  @override
  State<RecaptchaFrame> createState() => _RecaptchaFrameState();
}

class _RecaptchaFrameState extends State<RecaptchaFrame> {
  WebViewController? _controller;

  static bool get _supported =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  @override
  void initState() {
    super.initState();
    if (!_supported) return;
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.transparent)
      ..addJavaScriptChannel(
        'Recaptcha',
        onMessageReceived: (message) {
          final event = RecaptchaEvent.parse(message.message);
          if (event != null) widget.onEvent(event);
        },
      )
      ..loadRequest(
        Uri.parse('$recaptchaPageUrl?tema=${widget.dark ? 'oscuro' : 'claro'}'),
      );
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) {
      return Center(
        child: Text(
          'La verificación no está disponible en este equipo.',
          textAlign: TextAlign.center,
          style: AppTextStyles.body(fontSize: 13),
        ),
      );
    }
    return WebViewWidget(controller: controller);
  }
}
