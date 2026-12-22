// Arma las páginas web de Términos y Condiciones y de Política de privacidad
// con el MISMO texto que muestra la app (lib/screens/terms_screen.dart y
// lib/screens/privacy_policy_screen.dart). Así, si se cambia el texto en la
// app, la web se actualiza en el siguiente deploy.
//
// Lo usa armar_hosting.js. Para verlas sueltas:
//   node landing/legales.js <carpeta de salida>

const fs = require('node:fs');
const path = require('node:path');

const PAGINAS = [
  {
    archivo: 'terminos.html',
    dart: 'lib/screens/terms_screen.dart',
    clase: '_TermsSection',
    titulo: 'Términos y Condiciones',
    otra: ['privacidad.html', 'Política de privacidad'],
  },
  {
    archivo: 'privacidad.html',
    dart: 'lib/screens/privacy_policy_screen.dart',
    clase: '_PolicySection',
    titulo: 'Política de privacidad',
    otra: ['terminos.html', 'Términos y Condiciones'],
  },
];

// Uno o más textos de Dart seguidos ('a' 'b' se unen como 'ab').
const LITERALES = String.raw`((?:'(?:[^'\\]|\\.)*'\s*)+)`;

function unirLiterales(fuente) {
  return [...fuente.matchAll(/'((?:[^'\\]|\\.)*)'/g)]
    .map((m) => m[1].replace(/\\(.)/g, '$1'))
    .join('');
}

function leerTextos(dart, clase) {
  const re = new RegExp(`${clase}\\(\\s*${LITERALES},\\s*${LITERALES},?\\s*\\)`, 'g');
  const secciones = [...dart.matchAll(re)].map((m) => ({
    titulo: unirLiterales(m[1]),
    cuerpo: unirLiterales(m[2]),
  }));
  const lema = dart.match(/Text\(\s*'((?:[^'\\]|\\.)*)',\s*style: AppTextStyles\.display\(fontSize: 19\)/);
  const version = dart.match(/'(Versión [^']+)'/);
  return {
    secciones,
    lema: lema ? unirLiterales(`'${lema[1]}'`) : '',
    version: version ? version[1] : '',
  };
}

const esc = (t) =>
  String(t).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]);

function pagina(p, { secciones, lema, version }) {
  return `<!doctype html>
<html lang="es">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>${esc(p.titulo)} · HeadMouse Pro</title>
<meta name="description" content="${esc(p.titulo)} de HeadMouse Pro.">
<link rel="icon" href="/app/favicon.png">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link href="https://fonts.googleapis.com/css2?family=Space+Grotesk:wght@500;600;700&family=Inter:wght@400;500;600;700&display=swap" rel="stylesheet">
<style>
:root{--bg:#0A0E1C;--panel:#121A2E;--panel2:#16213A;--cyan:#22D3EE;--violet:#7C6FF0;--text:#EAF0FB;--mute:#8391AC;--line:rgba(255,255,255,.09);
  --disp:'Space Grotesk',"Liberation Sans",Arial,sans-serif;--body:'Inter',"Liberation Sans",Arial,sans-serif}
*{box-sizing:border-box;margin:0;padding:0}
body{min-height:100vh;display:flex;flex-direction:column;align-items:center;color:var(--text);font-family:var(--body);
  background:radial-gradient(1100px 480px at 50% -10%,rgba(124,111,240,.18),transparent 60%),var(--bg)}
a{color:inherit}
.nav{margin:18px 16px 0;width:min(1000px,calc(100% - 32px));display:flex;justify-content:space-between;align-items:center;gap:12px;padding:6px 4px}
.logo{height:46px;width:auto;display:block}
.bo{border:1px solid rgba(234,240,251,.35);border-radius:999px;padding:8px 16px;font-size:13px;font-weight:600;text-decoration:none;white-space:nowrap}
.card{margin:30px 16px 40px;width:min(760px,calc(100% - 32px));background:var(--panel);border:1px solid var(--line);border-radius:22px;padding:34px 38px 30px;box-shadow:0 20px 50px rgba(0,0,0,.35)}
h1{font-family:var(--disp);font-size:26px;font-weight:700}
.sub{color:var(--mute);font-size:15px;margin-top:6px}
.ver{color:var(--mute);font-size:12px;margin-top:4px}
section{background:var(--panel2);border:1px solid var(--line);border-radius:14px;padding:16px 18px;margin-top:12px}
section:first-of-type{margin-top:22px}
h2{font-family:var(--disp);font-size:15px;font-weight:600;color:var(--cyan)}
section p{font-size:14px;line-height:1.65;margin-top:6px}
.otra{margin-top:20px;font-size:13px;color:var(--mute)}
.footer{margin-top:auto;width:100%;border-top:1px solid var(--line);padding:16px;display:flex;justify-content:center;gap:24px;font-size:12px;color:var(--mute);flex-wrap:wrap}
@media (max-width:600px){.card{padding:26px 20px}.logo{height:38px}}
</style>
</head>
<body>
<header class="nav">
  <a href="/"><img src="/logo.png" alt="HeadMouse Pro" class="logo"></a>
  <a class="bo" href="/">Volver al inicio</a>
</header>
<main class="card">
  <h1>${esc(p.titulo)}</h1>
${lema ? `  <p class="sub">${esc(lema)}</p>\n` : ''}${version ? `  <p class="ver">${esc(version)}</p>\n` : ''}${secciones
    .map((s) => `  <section><h2>${esc(s.titulo)}</h2><p>${esc(s.cuerpo)}</p></section>`)
    .join('\n')}
  <p class="otra">Ver también: <a href="/${p.otra[0]}"><u>${esc(p.otra[1])}</u></a>.</p>
</main>
<footer class="footer"><a href="/">Inicio</a><a href="/comprar.html">Comprar</a><a href="/terminos.html">Términos y Condiciones</a><a href="/privacidad.html">Política de privacidad</a><a href="https://wa.me/595991260736" target="_blank" rel="noopener">Soporte</a></footer>
</body>
</html>
`;
}

/** Escribe terminos.html y privacidad.html en `destino`. */
function armarLegales(raiz, destino) {
  for (const p of PAGINAS) {
    const dart = fs.readFileSync(path.join(raiz, p.dart), 'utf8');
    const textos = leerTextos(dart, p.clase);
    // Si cambió la forma del archivo de Dart, mejor cortar que publicar a medias.
    if (textos.secciones.length < 5) {
      throw new Error(`No pude leer las secciones de ${p.dart} (encontré ${textos.secciones.length}).`);
    }
    fs.writeFileSync(path.join(destino, p.archivo), pagina(p, textos));
  }
}

module.exports = { armarLegales, leerTextos };

if (require.main === module) {
  const destino = path.resolve(process.argv[2] || '.');
  armarLegales(path.resolve(__dirname, '..'), destino);
  console.log('Listo:', PAGINAS.map((p) => path.join(destino, p.archivo)).join(', '));
}
