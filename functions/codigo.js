// Lógica del código de verificación, sin Firebase, para poder probarla.
//
// El código nunca se guarda tal cual: se guarda un hash con sal, así ni
// siquiera quien lea la base puede verlo.

const crypto = require('node:crypto');

const VIGENCIA_MS = 10 * 60 * 1000;
const MAX_INTENTOS = 5;
const ESPERA_REENVIO_MS = 30 * 1000;
const MAX_ENVIOS_POR_HORA = 5;
const HORA_MS = 60 * 60 * 1000;

/** Seis dígitos al azar, con un generador criptográfico. */
function nuevoCodigo() {
  return crypto.randomInt(0, 1_000_000).toString().padStart(6, '0');
}

function hashCodigo(sal, codigo) {
  return crypto.createHash('sha256').update(`${sal}:${codigo}`).digest('hex');
}

/** Lo que se guarda en `verificaciones/{uid}` al mandar un código. */
function nuevoDesafio(codigo, ahora) {
  const sal = crypto.randomBytes(16).toString('hex');
  return {
    sal,
    hash: hashCodigo(sal, codigo),
    venceEn: ahora + VIGENCIA_MS,
    intentos: 0,
    usado: false,
  };
}

/** Envíos de la última hora (milisegundos de cada uno). */
function enviosRecientes(envios, ahora) {
  return (Array.isArray(envios) ? envios : []).filter(
    (t) => typeof t === 'number' && ahora - t < HORA_MS,
  );
}

/** Por qué no se puede mandar otro código todavía, o `null` si se puede. */
function bloqueoDeEnvio(envios, ahora) {
  const recientes = enviosRecientes(envios, ahora);
  const ultimo = recientes.length ? Math.max(...recientes) : 0;
  if (ahora - ultimo < ESPERA_REENVIO_MS) {
    return 'Esperá unos segundos antes de pedir otro código.';
  }
  if (recientes.length >= MAX_ENVIOS_POR_HORA) {
    return 'Pediste demasiados códigos. Probá de nuevo en una hora.';
  }
  return null;
}

/**
 * Compara el código que escribió el usuario con el guardado.
 *
 * Devuelve `{ resultado, restantes, cambios }`: `resultado` es 'ok',
 * 'wrong', 'expired' o 'locked' (los mismos nombres que usa la app) y
 * `cambios` lo que hay que actualizar en el documento (o `null`).
 */
function verificar(desafio, ingresado, ahora) {
  if (!desafio || typeof desafio.hash !== 'string') {
    return { resultado: 'expired', restantes: 0, cambios: null };
  }
  const usados = Number(desafio.intentos) || 0;
  if (desafio.usado || usados >= MAX_INTENTOS) {
    return { resultado: 'locked', restantes: 0, cambios: null };
  }
  if (ahora > desafio.venceEn) {
    return {
      resultado: 'expired',
      restantes: MAX_INTENTOS - usados,
      cambios: null,
    };
  }
  const intentos = usados + 1;
  const esperado = Buffer.from(desafio.hash, 'hex');
  const recibido = Buffer.from(
    hashCodigo(desafio.sal, String(ingresado ?? '').trim()),
    'hex',
  );
  const ok =
    esperado.length === recibido.length &&
    crypto.timingSafeEqual(esperado, recibido);
  const restantes = MAX_INTENTOS - intentos;
  return {
    resultado: ok ? 'ok' : restantes === 0 ? 'locked' : 'wrong',
    restantes,
    cambios: { intentos, usado: ok },
  };
}

/** "maria@correo.com" → "ma•••@correo.com", igual que en la app. */
function enmascarar(correo) {
  const arroba = correo.indexOf('@');
  if (arroba <= 0) return correo;
  return `${correo.slice(0, Math.min(2, arroba))}•••${correo.slice(arroba)}`;
}

module.exports = {
  VIGENCIA_MS,
  MAX_INTENTOS,
  ESPERA_REENVIO_MS,
  MAX_ENVIOS_POR_HORA,
  nuevoCodigo,
  nuevoDesafio,
  enviosRecientes,
  bloqueoDeEnvio,
  verificar,
  enmascarar,
};
