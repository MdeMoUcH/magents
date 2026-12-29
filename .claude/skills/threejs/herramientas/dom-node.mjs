// DOM mínimo para que una escena se monte y se desmonte en Node. No dibuja nada.
// globalThis.magents: escuchas() cuenta los listeners y observadores vivos; fotograma(ms) avanza la animación.
const vivos = new Set();
const sinWebgl = process.env.SIN_WEBGL === '1';

class Nodo extends EventTarget {
	#puestos = new Map();
	addEventListener(tipo, f, op) {
		super.addEventListener(tipo, f, op);
		const captura = typeof op === 'object' ? !!op?.capture : !!op;
		const clave = this.#clave(tipo, f, captura);
		if (this.#puestos.has(clave)) return;
		const ficha = { quien: this.nodeName, tipo };
		this.#puestos.set(clave, ficha);
		vivos.add(ficha);
		if (typeof op === 'object') {
			op?.signal?.addEventListener('abort', () => this.#quitar(clave));
			if (op?.once) super.addEventListener(tipo, () => this.#quitar(clave), { once: true });
		}
	}
	removeEventListener(tipo, f, op) {
		super.removeEventListener(tipo, f, op);
		this.#quitar(this.#clave(tipo, f, typeof op === 'object' ? !!op?.capture : !!op));
	}
	#ids = new WeakMap();
	#n = 0;
	#clave(tipo, f, captura) {
		if (f && !this.#ids.has(f)) this.#ids.set(f, ++this.#n);
		return `${tipo} ${f ? this.#ids.get(f) : 0} ${captura}`;
	}
	#quitar(clave) {
		vivos.delete(this.#puestos.get(clave));
		this.#puestos.delete(clave);
	}
}

// Contexto 2D: acepta cualquier llamada; solo las medidas devuelven datos.
const lienzo2d = canvas => new Proxy({ canvas }, {
	get: (o, p) => p in o ? o[p] : (...a) => {
		if (p === 'measureText') return { width: String(a[0]).length * 8 };
		if (p === 'getImageData' || p === 'createImageData') return { width: a.at(-2), height: a.at(-1), data: new Uint8ClampedArray(a.at(-2) * a.at(-1) * 4) };
		if (/^create.*(Gradient|Pattern)$/.test(p)) return { addColorStop() {} };
	},
});

class Elemento extends Nodo {
	constructor(nombre) {
		super();
		this.nodeName = this.tagName = nombre.toUpperCase();
		this.children = [];
		this.parentNode = null;
		this.style = { setProperty() {}, removeProperty() {} };
		this.dataset = {};
		this.attributes = {};
		this.textContent = '';
		this.clientWidth = this.offsetWidth = 800;
		this.clientHeight = this.offsetHeight = 600;
		const clases = new Set();
		this.classList = { add: (...c) => c.forEach(x => clases.add(x)), remove: (...c) => c.forEach(x => clases.delete(x)), contains: c => clases.has(c), toggle: (c, si = !clases.has(c)) => (si ? clases.add(c) : clases.delete(c), si) };
		if (nombre === 'canvas') Object.assign(this, { width: 300, height: 150 });
	}
	get ownerDocument() { return document; }
	get isConnected() { for (let n = this; n; n = n.parentNode) if (n === document.body) return true; return false; }
	get firstChild() { return this.children[0] ?? null; }
	get childNodes() { return this.children; }
	append(...n) { for (const x of n) if (x instanceof Elemento) { x.remove(); x.parentNode = this; this.children.push(x); } else this.textContent += x; }
	appendChild(n) { this.append(n); return n; }
	prepend(...n) { for (const x of n.reverse()) { x.remove(); x.parentNode = this; this.children.unshift(x); } }
	removeChild(n) { n.remove(); return n; }
	remove() { if (this.parentNode) { this.parentNode.children = this.parentNode.children.filter(x => x !== this); this.parentNode = null; } }
	replaceChildren(...n) { for (const x of [...this.children]) x.remove(); this.textContent = ''; this.append(...n); }
	setAttribute(k, v) { this.attributes[k] = String(v); }
	getAttribute(k) { return this.attributes[k] ?? null; }
	removeAttribute(k) { delete this.attributes[k]; }
	hasAttribute(k) { return k in this.attributes; }
	getBoundingClientRect() { return { x: 0, y: 0, left: 0, top: 0, right: this.clientWidth, bottom: this.clientHeight, width: this.clientWidth, height: this.clientHeight }; }
	*#todos() { for (const h of this.children) { yield h; yield* h.#todos(); } }
	// Solo por etiqueta, #id o .clase.
	querySelectorAll(s) { return [...this.#todos()].filter(e => s[0] === '#' ? e.id === s.slice(1) : s[0] === '.' ? e.classList.contains(s.slice(1)) || String(e.className ?? '').split(' ').includes(s.slice(1)) : e.tagName === s.toUpperCase()); }
	querySelector(s) { return this.querySelectorAll(s)[0] ?? null; }
	getRootNode() { return document; }
	focus() {}
	blur() {}
	setPointerCapture() {}
	releasePointerCapture() {}
	getContext(tipo) {
		if (tipo === '2d') return lienzo2d(this);
		return sinWebgl ? null : { getParameter: () => 'magents', getExtension: () => null, isContextLost: () => false };
	}
	toDataURL() { return 'data:,'; }
}

const documento = new Nodo();
Object.assign(documento, {
	nodeName: '#document', hidden: false, visibilityState: 'visible', pointerLockElement: null, fullscreenElement: null,
	body: new Elemento('body'), documentElement: new Elemento('html'), head: new Elemento('head'),
	createElement: n => new Elemento(n), createElementNS: (_, n) => new Elemento(n),
	getElementById: id => documento.body.querySelector('#' + id),
	querySelector: s => documento.body.querySelector(s), querySelectorAll: s => documento.body.querySelectorAll(s),
});

const ventana = new Nodo();
ventana.nodeName = 'window';
for (const m of ['addEventListener', 'removeEventListener', 'dispatchEvent']) globalThis[m] = ventana[m].bind(ventana);

const observador = nombre => class {
	constructor(f) { this.f = f; this.ficha = { quien: nombre, tipo: 'observador' }; }
	observe() { vivos.add(this.ficha); }
	unobserve() {}
	disconnect() { vivos.delete(this.ficha); }
	takeRecords() { return []; }
};

let ahora = 0;
let siguiente = 0;
const pendientes = new Map();
const poner = (nombre, value) => Object.defineProperty(globalThis, nombre, { value, configurable: true, writable: true });
poner('window', globalThis);
poner('self', globalThis);
poner('document', documento);
poner('navigator', { userAgent: 'node', language: 'es', maxTouchPoints: 0, getGamepads: () => [] });
poner('location', new URL('http://127.0.0.1/'));
poner('devicePixelRatio', 1);
poner('innerWidth', 800);
poner('innerHeight', 600);
poner('HTMLElement', Elemento);
poner('HTMLCanvasElement', Elemento);
poner('ResizeObserver', observador('ResizeObserver'));
poner('IntersectionObserver', observador('IntersectionObserver'));
poner('MutationObserver', observador('MutationObserver'));
poner('matchMedia', q => Object.assign(new Nodo(), { nodeName: 'matchMedia', media: q, matches: false }));
if (!sinWebgl) poner('WebGL2RenderingContext', class {});
poner('requestAnimationFrame', f => { pendientes.set(++siguiente, f); return siguiente; });
poner('cancelAnimationFrame', n => { pendientes.delete(n); });
poner('magents', {
	bucles: new Set(),
	escuchas: () => [...vivos],
	// Avanza el tiempo y ejecuta un fotograma de requestAnimationFrame y de setAnimationLoop.
	fotograma(ms = 16) {
		ahora += ms;
		const turno = [...pendientes.values()];
		pendientes.clear();
		for (const f of [...turno, ...this.bucles]) f(ahora);
	},
	animando: () => pendientes.size + globalThis.magents.bucles.size,
});
