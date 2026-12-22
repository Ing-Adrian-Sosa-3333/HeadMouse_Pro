// node --test   (no necesita Firebase)

const test = require('node:test');
const assert = require('node:assert/strict');

const c = require('./codigo');

const AHORA = 1_800_000_000_000;

function desafio(clave = '123456') {
  return c.nuevoDesafio(clave, AHORA);
}

test('el código tiene 6 dígitos y no se guarda tal cual', () => {
  const clave = c.nuevoCodigo();
  assert.match(clave, /^\d{6}$/);
  const d = desafio(clave);
  assert.ok(!JSON.stringify(d).includes(clave));
});

test('el código correcto entra una sola vez', () => {
  const d = desafio();
  const r = c.verificar(d, '123456', AHORA);
  assert.equal(r.resultado, 'ok');
  Object.assign(d, r.cambios);
  assert.equal(c.verificar(d, '123456', AHORA).resultado, 'locked');
});

test('acepta espacios alrededor', () => {
  assert.equal(c.verificar(desafio(), ' 123456 ', AHORA).resultado, 'ok');
});

test('vence a los 10 minutos', () => {
  const tarde = AHORA + c.VIGENCIA_MS + 1;
  assert.equal(c.verificar(desafio(), '123456', tarde).resultado, 'expired');
});

test('después de 5 intentos fallidos se bloquea', () => {
  const d = desafio();
  for (let i = 4; i >= 1; i--) {
    const r = c.verificar(d, '000000', AHORA);
    assert.deepEqual([r.resultado, r.restantes], ['wrong', i]);
    Object.assign(d, r.cambios);
  }
  const ultimo = c.verificar(d, '000000', AHORA);
  assert.deepEqual([ultimo.resultado, ultimo.restantes], ['locked', 0]);
  Object.assign(d, ultimo.cambios);
  assert.equal(c.verificar(d, '123456', AHORA).resultado, 'locked');
});

test('sin código pedido, vencido', () => {
  assert.equal(c.verificar(undefined, '123456', AHORA).resultado, 'expired');
});

test('reenviar: espera 30 segundos y hasta 5 por hora', () => {
  assert.equal(c.bloqueoDeEnvio(undefined, AHORA), null);
  assert.match(c.bloqueoDeEnvio([AHORA - 10_000], AHORA), /unos segundos/);
  assert.equal(c.bloqueoDeEnvio([AHORA - 31_000], AHORA), null);
  const cinco = [1, 2, 3, 4, 5].map((m) => AHORA - m * 60_000);
  assert.match(c.bloqueoDeEnvio(cinco, AHORA), /una hora/);
  const viejos = cinco.map((t) => t - 60 * 60_000);
  assert.equal(c.bloqueoDeEnvio(viejos, AHORA), null);
});

test('enmascara el correo igual que la app', () => {
  assert.equal(c.enmascarar('maria.gonzalez@correo.com'), 'ma•••@correo.com');
});
