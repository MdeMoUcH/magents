// Ejecuta en Node los módulos 3D de la web, sin navegador ni tarjeta gráfica. Desde la raíz del proyecto:
//   node --import ./.claude/skills/threejs/herramientas/cargador.mjs <prueba.mjs>
// SIN_WEBGL=1 simula un equipo sin WebGL. RAIZ_WEB=<carpeta> usa otra copia del código (por ejemplo, la de antes).
import { registerHooks } from 'node:module';
import { existsSync, readdirSync } from 'node:fs';
import { resolve, sep } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const raiz = resolve(process.env.RAIZ_WEB || '.');
const carpeta = resolve(raiz, 'js/vendor/three');
const versiones = existsSync(carpeta) ? readdirSync(carpeta).filter(v => existsSync(resolve(carpeta, v, 'build/three.module.js'))) : [];
if (versiones.length !== 1) {
	console.error(`cargador.mjs: se espera una sola copia de three.js en ${carpeta}; hay ${versiones.length}.`);
	process.exit(1);
}
const three = resolve(carpeta, versiones[0]);
const url = ruta => pathToFileURL(ruta).href;

registerHooks({
	resolve(pedido, contexto, siguiente) {
		if (pedido === 'three') return { url: new URL('./three-node.mjs', import.meta.url).href, format: 'module', shortCircuit: true };
		if (pedido === 'magents:three-real') return { url: url(resolve(three, 'build/three.module.js')), format: 'module', shortCircuit: true };
		if (pedido.startsWith('three/addons/')) return { url: url(resolve(three, 'examples/jsm', pedido.slice(13))), format: 'module', shortCircuit: true };
		const r = siguiente(pedido, contexto);
		// Los .js de la web son módulos, aunque no haya un package.json que lo diga.
		if (r.url.startsWith('file:') && r.url.endsWith('.js') && fileURLToPath(r.url).startsWith(raiz + sep)) return { ...r, format: 'module' };
		return r;
	},
});

await import('./dom-node.mjs');
