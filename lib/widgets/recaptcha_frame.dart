// La casilla real de Google (web/recaptcha.html) dentro de la app: en la web
// en un marco y en Android en una vista web.
export 'recaptcha_frame_io.dart'
    if (dart.library.js_interop) 'recaptcha_frame_web.dart';
