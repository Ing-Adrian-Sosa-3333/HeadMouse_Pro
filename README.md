# HeadMouse Pro

Aplicación móvil del sistema **HeadMouse Pro**, un mouse controlado con
movimientos de la cabeza para personas con movilidad reducida en los miembros
superiores.

El dispositivo (ESP32-C3 + MPU6050 + dos pulsadores) funciona como mouse
Bluetooth para la computadora. Esta aplicación se conecta a él por Bluetooth LE
para configurarlo y calibrarlo, y gestiona en Firebase la información clínica
y administrativa de pacientes, cuidadores y equipos.

## Funcionalidades

**Paciente**
- Conexión con el HeadMouse, ajuste de umbral, velocidad, retardo y acción de
  cada pulsador.
- Calibración guiada del sensor e historial de configuraciones y calibraciones.
- Ficha personal, cuidadores asignados e historial de ingresos.
- Plan Premium y comprobantes de pago.

**Cuidador**
- Pacientes vinculados con permisos individuales (ver, editar, configurar,
  calibrar).
- Ficha clínica, estado funcional, diagnósticos con documentación de respaldo
  (PDF, JPG, PNG) e historial de evaluaciones.
- Alta de pacientes nuevos.

**Administrador**
- Altas, bajas y roles de cuentas; vínculos cuidador-paciente.
- Registro de dispositivos por MAC y configuración de fábrica remota.
- Tarifas, planes y confirmación de pagos.
- Auditoría de cambios, historial de accesos y reportes de pacientes,
  dispositivos y calibraciones.

**Seguridad**
- Verificación en dos pasos, cierre de sesión en otros dispositivos y cierre
  automático al dar de baja una cuenta.
- Reglas de Firestore con control de acceso por rol y por vínculo.
- Toda modificación se registra en `auditoria` en la misma operación; los
  datos no se borran, se anulan o desactivan.

## Arquitectura

| Capa | Tecnología |
| --- | --- |
| Interfaz | Flutter 3 (Material 3), tema claro y oscuro |
| Bluetooth | `flutter_blue_plus` |
| Autenticación | Firebase Authentication (correo y contraseña) |
| Datos | Cloud Firestore (`southamerica-east1`) |
| Seguridad | `firestore.rules`, `firestore.indexes.json` |
| Funciones | Cloud Functions (`functions/`): código por correo y reCAPTCHA |

La app se construyó para el plan gratuito de Firebase (Spark) y funciona
completa en él. Con el plan Blaze se suma el código de verificación por
correo real:

- Los adjuntos de los diagnósticos se guardan en Firestore divididos en partes
  de hasta 700 KB (máximo 5 MB por archivo).
- El código de verificación por correo lo generan y lo verifican las Cloud
  Functions `enviarCodigoVerificacion` y `verificarCodigo`; la app nunca lo
  conoce. Se usa solo si existe `config/verificacion` con `correoReal: true`;
  si no, y siempre por SMS, el envío se simula dentro de la app.
- Se paga por transferencia o en efectivo: el pago queda pendiente hasta que
  el administrador lo confirma (no hay pasarela; el QR se sacó y solo
  aparece en comprobantes viejos). Planes, vencimientos, comprobantes y
  auditoría son reales.
- El cierre de sesiones remotas lo resuelve cada aplicación escuchando su
  documento en `usuarios`.

### Estructura

```
lib/
  ble/          Protocolo y conexión Bluetooth LE con el dispositivo
  l10n/         Textos de la interfaz
  navigation/   Barras de navegación por rol y control de sesión
  screens/      Pantallas
  services/     Acceso a Firebase (un servicio por dominio)
  theme/        Colores, tipografías y estilos
  utils/        Validaciones, fechas y utilidades
  widgets/      Componentes reutilizables
test/           Pruebas unitarias y de widgets, con servicios en memoria
```

Cada servicio expone una instancia reemplazable (`Service.instance`), lo que
permite probar las pantallas sin Firebase.

### Protocolo BLE

Servicio `a1fa9db1-821e-4b8b-bc99-ac78ef017e1e`:

| Característica | Contenido | Propiedades |
| --- | --- | --- |
| Batería | 1 byte, porcentaje | READ, NOTIFY |
| Sensor | AX, AY en crudo (`int16` LE) | READ, NOTIFY |
| Sensor calibrado | AX, AY (`int32` LE) | READ, NOTIFY |
| Centro de calibración | centroAX, centroAY (`int32` LE) | READ, NOTIFY |
| Estado del sensor | 0 error, 1 listo, 2 calibrando | READ, NOTIFY |
| MAC | Texto `AA:BB:CC:DD:EE:FF` | READ |
| Configuración | umbral, velocidad, retardo, botón 1, botón 2 | READ, WRITE, NOTIFY |
| Calibrar | escribir `1` | WRITE |
| Modo configuración | `1` entra, `0` sale | READ, WRITE, NOTIFY |

Los UUID de cada característica están en `lib/ble/headmouse_protocol.dart`.

## Puesta en marcha

Requisitos: Flutter 3.44 o superior, Android 7.0 o superior con Bluetooth LE.

```bash
flutter pub get
flutter run
```

Para usar otro proyecto de Firebase:

```bash
flutterfire configure
firebase deploy --only firestore:rules,firestore:indexes
```

Las cuentas de administrador se asignan desde la consola de Firebase
(`usuarios/{uid}.rol = "admin"`); pacientes y cuidadores se registran desde la
aplicación.

## Código de verificación por correo

Necesita el plan Blaze y una cuenta de Gmail que envíe los correos, con la
verificación en dos pasos activada y una
[contraseña de aplicación](https://myaccount.google.com/apppasswords).

```bash
cd functions && npm install && cd ..
firebase functions:secrets:set SMTP_USER   # la dirección de Gmail
firebase functions:secrets:set SMTP_PASS   # la contraseña de aplicación
firebase deploy --only functions:enviarCodigoVerificacion,functions:verificarCodigo,firestore:rules
```

Después, en la consola de Firestore, crear el documento
`config/verificacion` con el campo `correoReal` (booleano) en `true`. Para
volver al envío simulado alcanza con ponerlo en `false`.

## reCAPTCHA real

La casilla "No soy un robot" del login y del registro es la de Google
(`web/recaptcha.html`, en un marco en la web y en una vista web en Android) y
la valida la función `verificarRecaptcha` con la clave secreta. Necesita
claves **reCAPTCHA v2 (casilla)** creadas en
[google.com/recaptcha/admin](https://www.google.com/recaptcha/admin) para
`headmousepro.com.py`, `headmouse-pro.web.app` y `localhost`.

1. La clave del sitio (pública) ya está en `web/recaptcha.html`
   (`CLAVE_DEL_SITIO`).
2. Cargar la secreta (nunca en el código) y publicar:

```bash
cd functions && npm install && cd ..
firebase functions:secrets:set RECAPTCHA_SECRET
firebase deploy --only functions:verificarRecaptcha,firestore:rules,hosting
```

3. En `config/verificacion`, agregar `recaptchaReal` (booleano) en `true`.
   En `false` (o sin el campo) la casilla se simula.

## Pruebas

```bash
flutter analyze
flutter test
cd functions && npm test
```

## Compilación

```bash
flutter build apk --release
```

La versión de release se firma con la clave de depuración. Para publicar en
Play Store hay que configurar una clave propia en `android/app/build.gradle.kts`.

## Publicación web

La web se publica en Firebase Hosting y tiene dos partes:

| Dirección | Contenido | Fuente |
| --- | --- | --- |
| `/` | Página de presentación (planes, cómo funciona, contacto) | `landing/index.html` |
| `/comprar.html` | Compra individual, institucional y pedido de cotización (el pedido se envía por WhatsApp o correo) | `landing/comprar.html` |
| `/terminos.html`, `/privacidad.html` | Términos y Condiciones y Política de privacidad, con el mismo texto que la app | `lib/screens/terms_screen.dart`, `privacy_policy_screen.dart` (las arma `landing/legales.js`) |
| `/app/` | La app web de Flutter | `lib/` |

Precios, datos bancarios (de ejemplo, como en la app), dirección de la
tienda y WhatsApp de la página de compra están en `CONFIG`, al principio
de `landing/comprar.html`.

```bash
firebase deploy --only hosting
```

Antes de subir, Firebase corre `node landing/armar_hosting.js` (predeploy en
`firebase.json`): compila la app con `--base-href /app/` y arma
`build/hosting` con la portada en la raíz y la app en `/app`. Para probarlo
en la PC: `node landing/armar_hosting.js` y después
`firebase emulators:start --only hosting` (`http://127.0.0.1:5000`). Para
trabajar solo en la app alcanza con `flutter run -d chrome`.

Queda disponible en `https://headmousepro.com.py` y en
`https://headmouse-pro.web.app`. El dominio está registrado en NIC.py, sus
DNS están en Cloudflare y se conecta en la consola de Firebase (Hosting →
Agregar dominio personalizado). En la web la conexión Bluetooth con el
HeadMouse funciona en Chrome y Edge; en Safari y Firefox se usa la app del
teléfono.

En una computadora (desde 900 px de ancho) la web cambia de diseño: la barra
de abajo pasa a ser un menú lateral, el contenido usa hasta 960 px y las
tarjetas principales se acomodan en dos columnas
(`lib/navigation/app_frame.dart`). En el teléfono se ve igual que la app.
