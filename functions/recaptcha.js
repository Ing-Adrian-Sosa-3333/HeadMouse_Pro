// Validación de la respuesta de reCAPTCHA, sin Firebase, para poder probarla.

/** Desde dónde se puede resolver la casilla (también sus subdominios). */
const DOMINIOS = [
  'headmousepro.com.py',
  'headmouse-pro.web.app',
  'headmouse-pro.firebaseapp.com',
  'localhost',
  '127.0.0.1',
];

/**
 * El dominio de la página donde se resolvió la casilla. Se controla acá
 * porque, si Google no acepta un dominio en la consola, se puede apagar su
 * control de origen y dejar este.
 */
function hostPermitido(host) {
  if (typeof host !== 'string') return false;
  const h = host.toLowerCase();
  return DOMINIOS.some((d) => h === d || h.endsWith(`.${d}`));
}

/** La respuesta de siteverify es válida y viene de un dominio propio. */
function respuestaValida(respuesta) {
  return (
    !!respuesta &&
    respuesta.success === true &&
    hostPermitido(respuesta.hostname)
  );
}

/** Un token con forma razonable (Google los da de unos 500 a 2.000 caracteres). */
function tokenValido(token) {
  return typeof token === 'string' && token.length > 20 && token.length < 5000;
}

module.exports = { DOMINIOS, hostPermitido, respuestaValida, tokenValido };
