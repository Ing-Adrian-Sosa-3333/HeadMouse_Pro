// Arma la carpeta que publica Firebase Hosting (build/hosting):
//
//   /                 la página de presentación (landing/index.html)
//   /comprar.html     la compra (landing/comprar.html)
//   /terminos.html    Términos y Condiciones  } con el texto de la app
//   /privacidad.html  Política de privacidad  } (ver legales.js)
//   /app/             la app web de Flutter, compilada con --base-href /app/
//
// Lo corre solo `firebase deploy --only hosting` (predeploy en firebase.json).
// A mano: `node landing/armar_hosting.js` (agregá --sin-compilar para usar
// el build/web que ya existe).

const { execSync } = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');
const { armarLegales } = require('./legales');

const raiz = path.resolve(__dirname, '..');
const web = path.join(raiz, 'build', 'web');
const destino = path.join(raiz, 'build', 'hosting');

if (!process.argv.includes('--sin-compilar')) {
  execSync('flutter build web --release --base-href /app/', {
    cwd: raiz,
    stdio: 'inherit',
  });
}

// Sin --base-href /app/ la app queda en blanco (busca sus archivos en /).
const indice = fs.readFileSync(path.join(web, 'index.html'), 'utf8');
if (!indice.includes('<base href="/app/">')) {
  console.error(
    'build/web no está compilado para /app/. Corré: ' +
      'flutter build web --release --base-href /app/',
  );
  process.exit(1);
}

fs.rmSync(destino, { recursive: true, force: true });
fs.mkdirSync(destino, { recursive: true });

// La portada, la página de compra y las imágenes de esta carpeta.
for (const archivo of fs.readdirSync(__dirname)) {
  if (/\.(html|png)$/.test(archivo)) {
    fs.copyFileSync(path.join(__dirname, archivo), path.join(destino, archivo));
  }
}

// Términos y privacidad, con el mismo texto que la app.
armarLegales(raiz, destino);

// La app.
fs.cpSync(web, path.join(destino, 'app'), { recursive: true });

// Antes la app estaba en la raíz: este service worker (el de Flutter, que se
// desinstala solo) limpia el que haya quedado en algún navegador.
fs.copyFileSync(
  path.join(web, 'flutter_service_worker.js'),
  path.join(destino, 'flutter_service_worker.js'),
);

console.log('Listo: build/hosting (portada en /, app en /app/, compra, términos y privacidad).');
