// three.js de verdad, salvo WebGLRenderer, que aquí no dibuja: solo cuenta lo que se le pide.
// info.render no descuenta lo que queda fuera de cámara: es el máximo, y el dato bueno se mide en el navegador.
export * from 'magents:three-real';

const triangulos = o => {
	const g = o.geometry;
	const total = g?.index?.count ?? g?.attributes?.position?.count ?? 0;
	const { start = 0, count = Infinity } = g?.drawRange ?? {};
	return Math.max(0, Math.min(total - start, count)) / 3 * (o.isInstancedMesh ? o.count : 1);
};

export class WebGLRenderer {
	constructor(opciones = {}) {
		this.domElement = opciones.canvas ?? document.createElement('canvas');
		this.info = { render: { frame: 0, calls: 0, triangles: 0, points: 0, lines: 0 }, memory: { geometries: 0, textures: 0 }, programs: [], autoReset: true, reset() {} };
		this.shadowMap = { enabled: false, type: 1, autoUpdate: true, needsUpdate: false };
		this.capabilities = { isWebGL2: true, maxTextureSize: 16384, getMaxAnisotropy: () => 16 };
		this.xr = Object.assign(new EventTarget(), { enabled: false, isPresenting: false, getSession: () => null, setSession: async () => {}, setReferenceSpaceType() {}, getController: () => ({ addEventListener() {}, removeEventListener() {} }), dispose() {} });
		this.dibujados = [];
		this.eliminado = false;
		this.#vistos = new Map();
	}
	#vistos;
	#bucle = null;
	#destino = null;
	#ancho = 300;
	#alto = 150;
	#densidad = 1;
	// Como el de verdad: cuenta una geometría o textura al dibujarla y la descuenta con su dispose().
	#contar(cosa, tipo) {
		if (!cosa || this.#vistos.has(cosa)) return;
		const quitar = () => {
			cosa.removeEventListener('dispose', quitar);
			this.#vistos.delete(cosa);
			this.info.memory[tipo]--;
		};
		this.#vistos.set(cosa, quitar);
		cosa.addEventListener('dispose', quitar);
		this.info.memory[tipo]++;
	}
	render(escena, camara) {
		if (this.eliminado) throw new Error('render() después de dispose()');
		escena.updateMatrixWorld();
		if (camara && !camara.parent) camara.updateMatrixWorld();
		const r = this.info.render;
		Object.assign(r, { frame: r.frame + 1, calls: 0, triangles: 0, points: 0, lines: 0 });
		this.dibujados = [];
		escena.traverseVisible(o => {
			if (!(o.isMesh || o.isPoints || o.isLine || o.isSprite)) return;
			if (camara && !o.layers.test(camara.layers)) return;
			const materiales = [o.material].flat().filter(Boolean);
			this.dibujados.push(o);
			r.calls += Array.isArray(o.material) ? Math.max(1, o.geometry.groups.length) : 1;
			if (o.isMesh) r.triangles += triangulos(o);
			this.#contar(o.geometry, 'geometries');
			for (const m of materiales) for (const v of Object.values(m)) if (v?.isTexture) this.#contar(v, 'textures');
		});
	}
	setAnimationLoop(f) {
		magents.bucles.delete(this.#bucle);
		this.#bucle = f;
		if (f) magents.bucles.add(f);
	}
	setSize(ancho, alto) { this.#ancho = ancho; this.#alto = alto; this.domElement.width = ancho * this.#densidad; this.domElement.height = alto * this.#densidad; }
	getSize(v) { return v.set(this.#ancho, this.#alto); }
	getDrawingBufferSize(v) { return v.set(this.#ancho * this.#densidad, this.#alto * this.#densidad); }
	setPixelRatio(n) { this.#densidad = n; }
	getPixelRatio() { return this.#densidad; }
	getContext() { return this.domElement.getContext('webgl2'); }
	setRenderTarget(d) { this.#destino = d; }
	getRenderTarget() { return this.#destino; }
	async compileAsync() {}
	compile() {}
	setClearColor() {}
	setClearAlpha() {}
	setViewport() {}
	setScissor() {}
	setScissorTest() {}
	clear() {}
	clearDepth() {}
	initTexture() {}
	resetState() {}
	forceContextLoss() {}
	dispose() { this.setAnimationLoop(null); this.eliminado = true; }
}
