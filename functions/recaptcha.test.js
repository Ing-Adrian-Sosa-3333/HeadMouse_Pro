// node --test   (no necesita Firebase)

const test = require('node:test');
const assert = require('node:assert/strict');

const r = require('./recaptcha');

test('acepta los dominios propios y sus subdominios', () => {
  assert.ok(r.hostPermitido('headmousepro.com.py'));
  assert.ok(r.hostPermitido('www.headmousepro.com.py'));
  assert.ok(r.hostPermitido('headmouse-pro.web.app'));
  assert.ok(r.hostPermitido('localhost'));
});

test('rechaza otros dominios', () => {
  assert.ok(!r.hostPermitido('otro-sitio.com'));
  assert.ok(!r.hostPermitido('headmousepro.com.py.trampa.com'));
  assert.ok(!r.hostPermitido('falsoheadmousepro.com.py'));
  assert.ok(!r.hostPermitido(undefined));
});

test('la respuesta tiene que ser exitosa y de un dominio propio', () => {
  assert.ok(r.respuestaValida({ success: true, hostname: 'headmousepro.com.py' }));
  assert.ok(!r.respuestaValida({ success: false, hostname: 'headmousepro.com.py' }));
  assert.ok(!r.respuestaValida({ success: true, hostname: 'otro-sitio.com' }));
  assert.ok(!r.respuestaValida(null));
});

test('descarta tokens sin forma de token', () => {
  assert.ok(r.tokenValido('x'.repeat(600)));
  assert.ok(!r.tokenValido(''));
  assert.ok(!r.tokenValido(123));
  assert.ok(!r.tokenValido('x'.repeat(6000)));
});
