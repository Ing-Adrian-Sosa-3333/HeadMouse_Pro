import 'dart:io';
import 'dart:typed_data';

import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

/// Guarda el archivo en la carpeta temporal y lo abre con la app del teléfono
/// que corresponda (visor de PDF, galería). Devuelve un mensaje si no se pudo.
Future<String?> openFileBytes(
  String name,
  Uint8List bytes,
  String? mimeType,
) async {
  try {
    final dir = await getTemporaryDirectory();
    final safeName = name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final file = File('${dir.path}/$safeName');
    await file.writeAsBytes(bytes, flush: true);
    final result = await OpenFilex.open(file.path, type: mimeType);
    return switch (result.type) {
      ResultType.done => null,
      ResultType.noAppToOpen =>
        'No hay ninguna app en el teléfono para abrir este archivo.',
      _ => 'No se pudo abrir el archivo (${result.message}).',
    };
  } catch (_) {
    return 'No se pudo abrir el archivo.';
  }
}
