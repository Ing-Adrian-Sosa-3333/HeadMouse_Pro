// Cloud Functions de HeadMouse Pro (requieren el plan Blaze): el código de
// verificación por correo y el reCAPTCHA real (al final del archivo).
//
// Verificación en dos pasos por correo:
//
// enviarCodigoVerificacion: genera un código de 6 dígitos, guarda solo su
//   hash en `verificaciones/{uid}` (las reglas no dejan que la app lo lea) y
//   lo manda al correo de la cuenta que inició sesión.
// verificarCodigo: compara el código que escribió el usuario. Vence a los
//   10 minutos y se bloquea después de 5 intentos.
//
// La app las usa solo si existe `config/verificacion` con `correoReal: true`;
// si no, sigue con el envío simulado.
//
// El correo sale de una cuenta de Gmail, cargada como secreto:
//   firebase functions:secrets:set SMTP_USER   (la dirección de Gmail)
//   firebase functions:secrets:set SMTP_PASS   (su contraseña de aplicación)

const { onCall, HttpsError } = require('firebase-functions/v2/https');
const { defineSecret } = require('firebase-functions/params');
const logger = require('firebase-functions/logger');
const { initializeApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const nodemailer = require('nodemailer');

const codigo = require('./codigo');
const recaptcha = require('./recaptcha');

initializeApp();
const db = getFirestore();

const SMTP_USER = defineSecret('SMTP_USER');
const SMTP_PASS = defineSecret('SMTP_PASS');
const RECAPTCHA_SECRET = defineSecret('RECAPTCHA_SECRET');

// Misma región que Firestore. Pocas instancias: alcanza y limita el gasto.
const opciones = { region: 'southamerica-east1', maxInstances: 5 };

function usuario(request) {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError('unauthenticated', 'Iniciá sesión para continuar.');
  }
  return { uid, correo: request.auth.token?.email };
}

exports.enviarCodigoVerificacion = onCall(
  { ...opciones, secrets: [SMTP_USER, SMTP_PASS] },
  async (request) => {
    const { uid, correo } = usuario(request);
    if (!correo) {
      throw new HttpsError(
        'failed-precondition',
        'La cuenta no tiene un correo cargado.',
      );
    }

    const ref = db.doc(`verificaciones/${uid}`);
    const ahora = Date.now();
    const clave = codigo.nuevoCodigo();
    await db.runTransaction(async (tx) => {
      const previo = (await tx.get(ref)).data() ?? {};
      const bloqueo = codigo.bloqueoDeEnvio(previo.envios, ahora);
      if (bloqueo) throw new HttpsError('resource-exhausted', bloqueo);
      tx.set(ref, {
        ...codigo.nuevoDesafio(clave, ahora),
        envios: [...codigo.enviosRecientes(previo.envios, ahora), ahora],
      });
    });

    const minutos = codigo.VIGENCIA_MS / 60000;
    try {
      const transporte = nodemailer.createTransport({
        host: 'smtp.gmail.com',
        port: 465,
        secure: true,
        auth: { user: SMTP_USER.value(), pass: SMTP_PASS.value() },
      });
      await transporte.sendMail({
        from: `"HeadMouse Pro" <${SMTP_USER.value()}>`,
        to: correo,
        subject: 'Tu código de verificación de HeadMouse Pro',
        text:
          `Tu código de HeadMouse Pro es ${clave}.\n\n` +
          `Vence en ${minutos} minutos. No lo compartas con nadie.\n` +
          'Si no intentaste entrar, cambiá tu contraseña.',
        html:
          '<div style="font-family:Arial,sans-serif;max-width:420px">' +
          '<p>Tu código de verificación de <b>HeadMouse Pro</b> es:</p>' +
          '<p style="font-size:30px;letter-spacing:8px;font-weight:bold">' +
          `${clave}</p>` +
          `<p>Vence en ${minutos} minutos. No lo compartas con nadie.</p>` +
          '<p style="color:#666;font-size:12px">Si no intentaste entrar, ' +
          'cambiá tu contraseña.</p></div>',
      });
    } catch (e) {
      // Nunca se registra el código, solo el motivo del fallo.
      logger.error('No se pudo enviar el correo de verificación', {
        uid,
        error: e?.message,
      });
      // `motivo` le avisa a la app que falló el correo y no la conexión.
      throw new HttpsError(
        'unavailable',
        'No se pudo enviar el correo. Probá de nuevo en unos minutos.',
        { motivo: 'correo' },
      );
    }

    return { destino: codigo.enmascarar(correo), vigenciaMinutos: minutos };
  },
);

exports.verificarCodigo = onCall(opciones, async (request) => {
  const { uid } = usuario(request);
  const ingresado = request.data?.codigo;
  const ref = db.doc(`verificaciones/${uid}`);
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const r = codigo.verificar(snap.data(), ingresado, Date.now());
    if (r.cambios) tx.update(ref, r.cambios);
    return { resultado: r.resultado, restantes: r.restantes };
  });
});

// reCAPTCHA ("No soy un robot") del login y del registro. La app la usa solo
// si `config/verificacion.recaptchaReal` es true. No pide sesión iniciada:
// se resuelve antes de entrar. Clave secreta:
//   firebase functions:secrets:set RECAPTCHA_SECRET
exports.verificarRecaptcha = onCall(
  { ...opciones, secrets: [RECAPTCHA_SECRET] },
  async (request) => {
    const token = request.data?.token;
    if (!recaptcha.tokenValido(token)) return { ok: false };

    let respuesta;
    try {
      const r = await fetch('https://www.google.com/recaptcha/api/siteverify', {
        method: 'POST',
        headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
        body: new URLSearchParams({
          secret: RECAPTCHA_SECRET.value(),
          response: token,
        }),
      });
      respuesta = await r.json();
    } catch (e) {
      logger.error('No se pudo consultar a reCAPTCHA', { error: e?.message });
      throw new HttpsError(
        'unavailable',
        'No se pudo comprobar la verificación. Probá de nuevo.',
      );
    }

    const ok = recaptcha.respuestaValida(respuesta);
    if (!ok) {
      logger.warn('reCAPTCHA rechazado', {
        codigos: respuesta?.['error-codes'],
        dominio: respuesta?.hostname,
      });
    }
    return { ok };
  },
);
