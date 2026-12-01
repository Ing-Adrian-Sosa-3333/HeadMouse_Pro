import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Abre el archivo en una pestaña nueva del navegador; si el navegador bloquea
/// la pestaña, lo descarga. Devuelve un mensaje si no se pudo.
Future<String?> openFileBytes(
  String name,
  Uint8List bytes,
  String? mimeType,
) async {
  try {
    final blob = web.Blob(
      [bytes.toJS].toJS,
      web.BlobPropertyBag(type: mimeType ?? 'application/octet-stream'),
    );
    final url = web.URL.createObjectURL(blob);
    if (web.window.open(url, '_blank') == null) {
      (web.HTMLAnchorElement()
            ..href = url
            ..download = name)
          .click();
    }
    // La pestaña ya tiene el archivo cargado: se libera la memoria después.
    Timer(const Duration(minutes: 1), () => web.URL.revokeObjectURL(url));
    return null;
  } catch (_) {
    return 'No se pudo abrir el archivo.';
  }
}
