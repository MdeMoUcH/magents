#!/usr/bin/env node
// Hook PreToolUse de los agentes de magents: bloquea lo que salga de la raíz del proyecto.
// Es una barrera ante errores, no un aislamiento: no ve lo que haga el código PHP o JS al ejecutarse,
// ni lo que hagan los scripts de .magents/scripts/. Ante la duda, bloquea.
// Con el argumento solo-magents (agentes que no programan), además solo deja escribir en .magents/ y en sondas magents-sonda-* o magents_sonda_* (y en lo que haya dentro de una carpeta sonda).
// Con subagente (desarrollador), escribe en todo el proyecto, pero no maneja la versión estable; solo-magents tampoco.
// De lo que se ejecuta dentro de un contenedor solo mira las órdenes que escriben en el proyecto montado.
'use strict';
const fs = require('fs');
const os = require('os');
const path = require('path');

const ARCHIVO_RUTAS = '.magents/rutas-autorizadas.txt';
// Carpetas que ningún agente lee ni cambia. nombres: archivos como los suyos, para saber si un --include los alcanza.
const COPIAS_BD = '.magents/bd-usuario';
const ESTABLE = '.magents/estable';
const PRIVADAS = [
  { ruta: COPIAS_BD, motivo: 'guarda copias de la BD del usuario', uso: 'solo las usan guardar-bd.sh y restaurar-bd.sh', nombres: ['20260101-000000.sql', 'pendiente'] },
  { ruta: `${ESTABLE}/copias`, motivo: 'guarda copias de la BD de la versión estable', uso: 'solo las usa estable.sh', nombres: ['20260101-000000-0001.sql'] },
  { ruta: `${ESTABLE}/tls`, motivo: 'guarda la clave privada de la versión estable', uso: 'solo la usa estable.sh', nombres: ['estable.key', 'estable.crt'] },
  { ruta: `${ESTABLE}/datos`, motivo: 'guarda los datos del usuario en la versión estable', uso: 'solo los usa su web', nombres: ['a.jpg', 'a.pdf', 'a.txt', 'a.json', 'a.csv', 'a.sqlite', 'datos'] },
];
const HOME = os.homedir();
// Nunca se modifican, aunque haya una ruta autorizada.
const CRITICAS = ['/bin', '/boot', '/dev', '/etc', '/lib', '/lib32', '/lib64', '/proc', '/root', '/run', '/sbin', '/sys', '/usr', '/var'];
const EJECUTABLES = ['/bin', '/sbin', '/usr/bin', '/usr/sbin', '/usr/local/bin'];
const SALIDAS_INOFENSIVAS = new Set(['/dev/null', '/dev/stdout', '/dev/stderr', '/dev/tty']);

const PROHIBIDOS = new Set(['sudo', 'su', 'doas', 'pkexec', 'fdisk', 'parted', 'shutdown', 'reboot', 'halt', 'poweroff',
  'systemctl', 'service', 'mount', 'umount', 'pkill', 'killall', 'crontab', 'useradd', 'userdel', 'usermod', 'passwd',
  'iptables', 'nft', 'chroot', 'eval', 'ssh', 'scp', 'sftp', 'ftp']);
const MODIFICAN = new Set(['rm', 'rmdir', 'unlink', 'shred', 'mv', 'cp', 'ln', 'chmod', 'chown', 'chgrp', 'touch', 'mkdir',
  'tee', 'truncate', 'dd', 'rsync', 'install', 'mkfifo']);
const LEEN = new Set(['cat', 'less', 'more', 'head', 'tail', 'ls', 'du', 'stat', 'file', 'wc', 'grep', 'egrep', 'fgrep', 'rg',
  'sed', 'awk', 'sort', 'uniq', 'cut', 'diff', 'cmp', 'sha256sum', 'sha1sum', 'md5sum', 'tar', 'zip', 'unzip', 'gzip', 'gunzip',
  'base64', 'realpath', 'readlink', 'tree', 'xxd', 'od', 'nl', 'tac', 'strings', 'source', '.', 'cd', 'pushd', 'bash', 'sh', 'zsh', 'dash',
  'gawk', 'mawk', 'nawk', 'sqlite3',
  'php', 'python', 'python3', 'node', 'perl', 'ruby']);
const ENVOLTORIOS = new Set(['env', 'command', 'exec', 'nohup', 'nice', 'timeout', 'stdbuf', 'time', 'ionice', 'builtin']);
// Cambian el daemon, el proyecto o el archivo sobre el que actúan docker y docker compose.
const VARIABLES_DOCKER = /^(DOCKER_HOST|DOCKER_CONTEXT|DOCKER_CONFIG|COMPOSE_PROJECT_NAME|COMPOSE_FILE|COMPOSE_PATH_SEPARATOR)=/;
const CLAVES = new Set(['if', 'then', 'elif', 'else', 'fi', 'for', 'while', 'until', 'do', 'done', 'case', 'esac', '!', '{', '}', 'function']);
const CON_PATRON = new Set(['grep', 'egrep', 'fgrep', 'rg', 'sed', 'awk', 'gawk', 'mawk', 'nawk']);
const AWK = /^[gmn]?awk$/;
// Opciones cuyo valor (en el argumento siguiente o tras «=») es un patrón, una expresión o una asignación, no una ruta.
const VALOR_NO_RUTA = {
  grep: /^(-e|--regexp|--exclude|--exclude-dir|--include)$/, egrep: /^(-e|--regexp|--exclude|--exclude-dir|--include)$/,
  fgrep: /^(-e|--regexp|--exclude|--exclude-dir|--include)$/, rg: /^(-e|--regexp|-g|--glob|--iglob|-t|--type|-T|--type-not)$/,
  sed: /^(-e|--expression)$/,
  awk: /^(-v|-F|--assign|--field-separator)$/,
  tar: /^--(exclude|include)$/,
  zip: /^(-x|--exclude|-i|--include)$/,
};
// Clientes que se conectan a una base de datos: solo a la del entorno local.
const CLIENTES_BD = new Set(['mysql', 'mariadb', 'mysqldump', 'mariadb-dump', 'mysqladmin', 'mariadb-admin', 'psql', 'pg_dump', 'pg_dumpall',
  'pg_restore', 'mongosh', 'mongo', 'mongodump', 'redis-cli']);
const LOCALES = new Set(['localhost', '::1', '[::1]', '0.0.0.0']);
// Opciones de docker run, exec y compose run/exec que no llevan valor: las demás lo llevan en el argumento siguiente.
const SIN_VALOR_DOCKER = new Set(['--rm', '-d', '--detach', '-i', '--interactive', '-t', '--tty', '--init', '--privileged', '--read-only', '-P',
  '--publish-all', '--no-healthcheck', '-q', '--quiet', '--oom-kill-disable', '-T', '--no-TTY', '--no-tty', '--no-deps', '--service-ports',
  '--use-aliases', '--build', '--quiet-pull', '--quiet-build', '--remove-orphans', '--help']);
const CON_CODIGO = { php: '-r', node: '-e', python: '-c', python3: '-c', perl: '-e', ruby: '-e' };
const INTERPRETES = new Set(['bash', 'sh', 'zsh', 'dash']);
// Con guiones o, para que el nombre valga como clase PHP o página (CFW), con guiones bajos.
const SONDA = /^(magents-sonda-|magents_sonda_)[A-Za-z0-9._-]+$/;
// Git es solo de lectura: lo que no esté aquí o en GIT_SOLO_CONSULTA se bloquea.
const GIT_LECTURA = new Set(['status', 'diff', 'log', 'show', 'rev-parse', 'grep', 'ls-files', 'ls-tree', 'cat-file', 'blame', 'annotate',
  'describe', 'rev-list', 'merge-base', 'shortlog', 'name-rev', 'for-each-ref', 'show-ref', 'check-ignore', 'check-attr', 'diff-tree',
  'diff-index', 'diff-files', 'whatchanged', 'count-objects', 'var', 'version', 'help', 'archive', 'range-diff', 'show-branch', 'cherry']);
const GIT_LISTAR = /^(-l|--list|--show-current|--contains|--no-contains|--merged|--no-merged|--points-at)$/;
const GIT_SOLO_CONSULTA = {
  branch: (opciones, sueltos) => !opciones.some((o) => /^(-[dDmMcCfut]|--(delete|move|copy|force|set-upstream-to|unset-upstream|edit-description|track|create-reflog))/.test(o))
    && (!sueltos.length || opciones.some((o) => GIT_LISTAR.test(o))),
  tag: (opciones, sueltos) => !opciones.some((o) => /^(-[dfasumFe]|--(delete|force|annotate|sign|message|file|edit))/.test(o))
    && (!sueltos.length || opciones.some((o) => GIT_LISTAR.test(o))),
  remote: (opciones, sueltos) => !sueltos.length || sueltos[0] === 'get-url',
  config: (opciones, sueltos) => opciones.some((o) => /^(--get|--get-all|--get-regexp|--get-urlmatch|--list|-l)$/.test(o)) || /^(get|list)$/.test(sueltos[0] || ''),
  stash: (opciones, sueltos) => /^(list|show)$/.test(sueltos[0] || ''),
  // Sin -w solo calcula el hash; con -w guarda el objeto en .git.
  'hash-object': (opciones) => !opciones.some((o) => /^(--write|-[a-z]*w[a-z]*)$/.test(o)),
  worktree: (opciones, sueltos) => sueltos[0] === 'list',
  reflog: (opciones, sueltos) => !sueltos.length || /^(show|exists)$/.test(sueltos[0]),
  submodule: (opciones, sueltos) => sueltos[0] === 'status',
};

class Bloqueo extends Error {}
// sinAlternativa: lo bloqueado no se arregla reescribiendo el comando.
function bloquea(motivo, sinAlternativa = false) {
  const error = new Bloqueo(motivo);
  error.sinAlternativa = sinAlternativa;
  throw error;
}

function real(ruta) {
  let actual = ruta;
  const resto = [];
  for (;;) {
    try {
      return path.join(fs.realpathSync(actual), ...resto);
    } catch {
      const padre = path.dirname(actual);
      if (padre === actual) return ruta;
      resto.unshift(path.basename(actual));
      actual = padre;
    }
  }
}

// Máquina de una URL con esquema, o null si no lo es.
function anfitrionDe(url) {
  const m = url.match(/^[a-z][a-z0-9+.-]*:\/\/(?:[^@/]*@)?(\[[^\]]*\]|[^/:?#]*)/i);
  return m ? m[1].toLowerCase() : null;
}

function dentroDe(ruta, base) {
  return ruta === base || ruta.startsWith(base === '/' ? '/' : base + '/');
}

// Lo que hace una expresión de sed fuera de su texto: archivos que escribe (w, W, s///w), que lee (r, R) y órdenes (e, s///e).
// dudoso: no se ha podido interpretar entera.
function analizarSed(texto) {
  const r = { escribe: [], lee: [], ordenes: [], ejecutaTexto: false, dudoso: false };
  const n = texto.length;
  let i = 0;
  const blancos = () => { while (i < n && (texto[i] === ' ' || texto[i] === '\t')) i += 1; };
  // Hasta el final de la línea; en a, i y c, una línea acabada en \ sigue en la siguiente.
  const linea = (conContinuacion) => {
    let fin = texto.indexOf('\n', i);
    if (fin < 0) fin = n;
    while (conContinuacion && fin < n && texto[fin - 1] === '\\') {
      const siguiente = texto.indexOf('\n', fin + 1);
      fin = siguiente < 0 ? n : siguiente;
    }
    const valor = texto.slice(i, fin);
    i = fin;
    return valor;
  };
  const hasta = (d) => {
    while (i < n) {
      if (texto[i] === '\\') { i += 2; continue; }
      if (texto[i] === d) { i += 1; return true; }
      i += 1;
    }
    return false;
  };
  const direccion = () => {
    if (texto[i] === '/') { i += 1; return hasta('/'); }
    if (texto[i] === '\\') { const d = texto[i + 1]; i += 2; return d !== undefined && hasta(d); }
    while (i < n && /[0-9$~+]/.test(texto[i])) i += 1;
    return true;
  };
  while (i < n) {
    while (i < n && /[\s;]/.test(texto[i])) i += 1;
    if (i >= n) break;
    if (texto[i] === '#') { linea(false); continue; }
    if (!direccion()) { r.dudoso = true; break; }
    blancos();
    if (texto[i] === ',') {
      i += 1;
      blancos();
      if (!direccion()) { r.dudoso = true; break; }
      blancos();
    }
    while (texto[i] === '!') { i += 1; blancos(); }
    const c = texto[i];
    i += 1;
    if (c === undefined) break;
    if ('{}='.includes(c)) continue;
    if ('dDgGhHnNpPxzF'.includes(c)) continue;
    if ('qQlL'.includes(c)) { blancos(); while (i < n && /[0-9]/.test(texto[i])) i += 1; continue; }
    if (':btTv'.includes(c)) { while (i < n && !/[;\n}]/.test(texto[i])) i += 1; continue; }
    if ('aic'.includes(c)) { linea(true); continue; }
    if ('rRwW'.includes(c)) {
      blancos();
      const archivo = linea(false).replace(/\s+$/, '');
      if (!archivo) { r.dudoso = true; break; }
      ('wW'.includes(c) ? r.escribe : r.lee).push(archivo);
      continue;
    }
    if (c === 'e') {
      blancos();
      const orden = linea(false).trim();
      if (orden) r.ordenes.push(orden);
      else r.ejecutaTexto = true;
      continue;
    }
    if (c === 's' || c === 'y') {
      const d = texto[i];
      i += 1;
      if (d === undefined || d === '\n' || d === '\\' || !hasta(d) || !hasta(d)) { r.dudoso = true; break; }
      if (c === 'y') continue;
      while (i < n && /[gpiImMe0-9]/.test(texto[i])) {
        if (texto[i] === 'e') r.ejecutaTexto = true;
        i += 1;
      }
      if (texto[i] === 'w') {
        i += 1;
        blancos();
        const archivo = linea(false).replace(/\s+$/, '');
        if (!archivo) { r.dudoso = true; break; }
        r.escribe.push(archivo);
      }
      continue;
    }
    r.dudoso = true;
    break;
  }
  return r;
}

// Comodín del shell (*, ? y [...]) a expresión regular, para comparar con un nombre.
function comodinARegex(patron) {
  let er = '';
  for (let i = 0; i < patron.length; i += 1) {
    const c = patron[i];
    if (c === '*') er += '.*';
    else if (c === '?') er += '.';
    else if (c === '[') {
      const fin = patron.indexOf(']', i + 2);
      if (fin < 0) { er += '\\['; continue; }
      er += `[${patron.slice(i + 1, fin).replace(/^!/, '^').replace(/\\/g, '\\\\')}]`;
      i = fin;
    } else er += c.replace(/[.+^${}()|\\\/]/g, '\\$&');
  }
  return new RegExp(`^${er}$`);
}

// Parte un comando en órdenes simples. No es un intérprete completo: lo que no entiende se marca como dinámico.
// NOMBRE=valor solo es asignación si NOMBRE= está escrito sin comillas ni partes calculadas; el valor puede llevarlas.
function esAsignacion(palabra) {
  const m = palabra.texto.match(/^[A-Za-z_][A-Za-z0-9_]*=/);
  return Boolean(m) && m[0].length <= palabra.literal;
}

function analizarSintaxis(texto, variables) {
  const ordenes = [];
  const internos = [];
  // Lo que un comando recibe por la entrada: cuerpos de heredoc y cadenas de <<<.
  const entradas = [];
  let orden = { palabras: [], redirecciones: [] };
  let palabra = null;
  let redireccion = null;
  const heredocs = [];
  let i = 0;

  // literal: hasta dónde el texto de la palabra es literal, sin comillas ni partes calculadas (para reconocer NOMBRE=valor).
  const nueva = () => { if (!palabra) palabra = { texto: '', dinamica: false, entrecomillada: false, literal: Infinity }; };
  const finLiteral = () => { if (palabra.literal === Infinity) palabra.literal = palabra.texto.length; };
  const cerrarPalabra = () => {
    if (!palabra) return;
    if (redireccion) {
      if (redireccion === 'cadena') entradas.push({ texto: palabra.texto, dinamica: palabra.dinamica });
      else orden.redirecciones.push({ tipo: redireccion, destino: palabra });
      redireccion = null;
    } else {
      orden.palabras.push(palabra);
    }
    palabra = null;
  };
  const cerrarOrden = () => {
    cerrarPalabra();
    if (orden.palabras.length || orden.redirecciones.length) ordenes.push(orden);
    orden = { palabras: [], redirecciones: [] };
  };
  const leerAnidado = (abre, cierra, desde) => {
    let nivel = 1;
    let j = desde;
    while (j < texto.length && nivel > 0) {
      if (texto[j] === '\\') j += 1;
      else if (texto[j] === abre) nivel += 1;
      else if (texto[j] === cierra) nivel -= 1;
      j += 1;
    }
    if (nivel !== 0) bloquea('no se puede interpretar el comando: paréntesis sin cerrar');
    return j;
  };
  const leerDolar = () => {
    nueva();
    if (texto[i + 1] === '(' && texto[i + 2] !== '(') {
      const fin = leerAnidado('(', ')', i + 2);
      internos.push(texto.slice(i + 2, fin - 1));
      finLiteral();
      palabra.dinamica = true;
      i = fin;
      return;
    }
    if (texto[i + 1] === '(') {
      i = leerAnidado('(', ')', i + 2);
      finLiteral();
      palabra.texto += '0';
      return;
    }
    const llaves = texto.slice(i).match(/^\$\{([A-Za-z_][A-Za-z0-9_]*)\}/);
    const simple = texto.slice(i).match(/^\$([A-Za-z_][A-Za-z0-9_]*)/);
    const coincide = llaves || simple;
    if (coincide) {
      finLiteral();
      if (Object.prototype.hasOwnProperty.call(variables, coincide[1])) palabra.texto += variables[coincide[1]];
      else palabra.dinamica = true;
      i += coincide[0].length;
      return;
    }
    if (texto[i + 1] === '{') {
      const fin = leerAnidado('{', '}', i + 2);
      finLiteral();
      palabra.dinamica = true;
      i = fin;
      return;
    }
    if (/[?#@*!$0-9-]/.test(texto[i + 1] || '')) {
      finLiteral();
      palabra.dinamica = true;
      i += 2;
      return;
    }
    palabra.texto += '$';
    i += 1;
  };
  const leerAcento = () => {
    nueva();
    const fin = texto.indexOf('`', i + 1);
    if (fin < 0) bloquea('no se puede interpretar el comando: comilla invertida sin cerrar');
    internos.push(texto.slice(i + 1, fin));
    finLiteral();
    palabra.dinamica = true;
    i = fin + 1;
  };

  while (i < texto.length) {
    const c = texto[i];
    if (c === '\n') {
      cerrarOrden();
      i += 1;
      for (const h of heredocs.splice(0)) {
        const cuerpo = [];
        for (;;) {
          if (i >= texto.length) break;
          let fin = texto.indexOf('\n', i);
          if (fin < 0) fin = texto.length;
          const linea = texto.slice(i, fin);
          i = fin + 1;
          if ((h.quitarTabs ? linea.replace(/^\t+/, '') : linea) === h.fin) break;
          cuerpo.push(linea);
        }
        entradas.push({ texto: cuerpo.join('\n'), dinamica: false });
      }
    } else if (c === ' ' || c === '\t') {
      cerrarPalabra();
      i += 1;
    } else if (c === '#' && !palabra) {
      while (i < texto.length && texto[i] !== '\n') i += 1;
    } else if (c === '\\') {
      if (texto[i + 1] === '\n') {
        i += 2;
      } else {
        nueva();
        finLiteral();
        palabra.texto += texto[i + 1] || '';
        palabra.entrecomillada = true;
        i += 2;
      }
    } else if (c === "'") {
      nueva();
      const fin = texto.indexOf("'", i + 1);
      if (fin < 0) bloquea('no se puede interpretar el comando: comilla sin cerrar');
      finLiteral();
      palabra.texto += texto.slice(i + 1, fin);
      palabra.entrecomillada = true;
      i = fin + 1;
    } else if (c === '"') {
      nueva();
      finLiteral();
      palabra.entrecomillada = true;
      i += 1;
      while (i < texto.length && texto[i] !== '"') {
        if (texto[i] === '\\') {
          palabra.texto += texto[i + 1] || '';
          i += 2;
        } else if (texto[i] === '$') {
          leerDolar();
        } else if (texto[i] === '`') {
          leerAcento();
        } else {
          palabra.texto += texto[i];
          i += 1;
        }
      }
      if (i >= texto.length) bloquea('no se puede interpretar el comando: comilla sin cerrar');
      i += 1;
    } else if (c === '$') {
      leerDolar();
    } else if (c === '`') {
      leerAcento();
    } else if (c === '<' && texto[i + 1] === '(' || c === '>' && texto[i + 1] === '(') {
      const fin = leerAnidado('(', ')', i + 2);
      internos.push(texto.slice(i + 2, fin - 1));
      i = fin;
    } else if (c === '<' || c === '>') {
      if (palabra && /^\d+$/.test(palabra.texto) && !palabra.entrecomillada) palabra = null;
      else if (palabra && palabra.texto === '&') palabra = null;
      else cerrarPalabra();
      if (texto.startsWith('<<<', i)) {
        redireccion = 'cadena';
        i += 3;
      } else if (texto.startsWith('<<', i)) {
        i += 2;
        const quitarTabs = texto[i] === '-';
        if (quitarTabs) i += 1;
        const delimitador = texto.slice(i).match(/^\s*(?:'([^']*)'|"([^"]*)"|\\?([^\s;&|<>()]+))/);
        if (!delimitador) bloquea('no se puede interpretar el comando: heredoc sin delimitador');
        heredocs.push({ fin: delimitador[1] ?? delimitador[2] ?? delimitador[3], quitarTabs });
        i += delimitador[0].length;
      } else if (texto[i + 1] === '&' && /[\d-]/.test(texto[i + 2] || '')) {
        i += 3;
        while (/\d/.test(texto[i] || '')) i += 1;
      } else {
        redireccion = c === '>' ? 'escribe' : 'lee';
        i += 1;
        if (texto[i] === '>' || texto[i] === '|') i += 1;
      }
    } else if (c === '&' && texto[i + 1] === '>') {
      cerrarPalabra();
      redireccion = 'escribe';
      i += 2;
      if (texto[i] === '>') i += 1;
    } else if (';|&()'.includes(c)) {
      cerrarOrden();
      i += 1;
    } else {
      nueva();
      if (c === '~' && palabra.texto === '' && !palabra.entrecomillada && /^(~$|~\/|~[\s;|&)])/.test(texto.slice(i) + ' ')) palabra.texto += HOME;
      else palabra.texto += c;
      i += 1;
    }
  }
  cerrarOrden();
  return { ordenes, internos, entradas };
}

class Analizador {
  constructor(raiz, cwd, autorizadas, soloMagents = false, subagente = soloMagents) {
    this.raiz = raiz;
    this.cwd = cwd;
    this.cwdConocido = true;
    this.autorizadas = autorizadas;
    this.soloMagents = soloMagents;
    this.subagente = subagente;
    this.profundidad = 0;
    this.shellDeEntrada = false;
    this.codigoDeEntrada = false;
    this.entradasActuales = [];
    // Al analizar una orden que se ejecuta dentro de un contenedor: { montajes, anfitrion }.
    this.contenedor = null;
  }

  resolver(ruta, cwd = this.cwd) {
    const sinComodines = ruta.replace(/[*?[].*$/, '');
    if (this.contenedor) return path.posix.resolve(cwd, sinComodines || '.');
    const absoluta = path.resolve(cwd, sinComodines || '.');
    // /dev/stdout, /dev/stderr, /dev/stdin y /dev/fd/N son enlaces a /proc/<pid>/fd/…: se juzgan por su nombre.
    if (SALIDAS_INOFENSIVAS.has(absoluta) || absoluta === '/dev/stdin' || /^\/dev\/fd\/\d+$/.test(absoluta)) return absoluta;
    return real(absoluta);
  }

  // El entorno local: esta máquina o la de la URL base de proyecto.md.
  esLocal(anfitrion) {
    if (!anfitrion) return false;
    if (LOCALES.has(anfitrion) || /^127(\.\d+){3}$/.test(anfitrion)) return true;
    // Dentro de un contenedor del entorno, lo local son sus servicios.
    if (this.contenedor) return this.contenedor.servicios.includes(anfitrion);
    if (this.anfitrionProyecto === undefined) {
      let texto = '';
      try {
        texto = fs.readFileSync(path.join(this.raiz, '.magents/proyecto.md'), 'utf8');
      } catch {
        texto = '';
      }
      this.anfitrionProyecto = anfitrionDe((texto.match(/URL base:\s*<?(\S+)/) || [])[1] || '') || '';
    }
    return anfitrion === this.anfitrionProyecto;
  }

  dentro(ruta) {
    return dentroDe(ruta, this.raiz) || this.autorizadas.some((base) => dentroDe(ruta, base));
  }

  lecturaPermitida(ruta) {
    return this.dentro(ruta)
      || /^\/tmp\/claude-[^/]+\/.*\/(tasks|tool-results)(\/|$)/.test(ruta)
      || dentroDe(ruta, path.join(HOME, '.claude/projects')) && /\/(tasks|tool-results)(\/|$)/.test(ruta);
  }

  // Un comodín como .magents/*/*.sql puede alcanzar una carpeta privada aunque su parte fija no lo haga.
  comodinEnPrivadas(texto) {
    if (!/[*?[]/.test(texto)) return;
    const privadas = PRIVADAS.filter((p) => fs.existsSync(path.join(this.raiz, p.ruta)));
    if (!privadas.length) return;
    let rutas;
    if (typeof fs.globSync === 'function') {
      try {
        rutas = fs.globSync(texto, { cwd: this.cwd }).map((m) => real(path.resolve(this.cwd, m)));
      } catch {
        rutas = undefined;
      }
    }
    for (const p of privadas) {
      const carpeta = path.join(this.raiz, p.ruta);
      // Sin globSync, basta con que la parte fija esté por encima de la carpeta.
      const coincide = rutas ? rutas.some((r) => dentroDe(r, carpeta)) : dentroDe(carpeta, this.resolver(texto));
      if (coincide) bloquea(`${texto} alcanza ${p.ruta}/, que ${p.motivo}: escribe un comodín que no la incluya`);
    }
  }

  comprobarPrivadas(ruta) {
    for (const p of PRIVADAS) {
      if (dentroDe(ruta, path.join(this.raiz, p.ruta))) bloquea(`${p.ruta}/ ${p.motivo}: ${p.uso}`);
    }
  }

  comprobarLectura(texto) {
    if (this.contenedor) return;
    this.comodinEnPrivadas(texto);
    const ruta = this.resolver(texto);
    this.comprobarPrivadas(ruta);
    if (ruta === '/dev/urandom' || ruta === '/dev/zero' || ruta === '/dev/stdin' || SALIDAS_INOFENSIVAS.has(ruta)) return;
    if (!this.lecturaPermitida(ruta)) bloquea(`la ruta ${ruta} está fuera de la raíz del proyecto`);
  }

  // Una sonda es un archivo o carpeta magents-sonda-* o magents_sonda_*, o cualquier cosa dentro de una carpeta sonda.
  enSonda(ruta) {
    return this.dentro(ruta) && path.relative(this.raiz, ruta).split(path.sep).some((parte) => SONDA.test(parte));
  }

  // bajo: se escribe en algo de dentro de esa carpeta, no en la carpeta entera (find -delete).
  comprobarEscritura(texto, salidaInofensiva = false, bajo = false) {
    const ruta = this.resolver(texto);
    if (this.contenedor) {
      // Dentro del contenedor solo importa lo que cae en un montaje del equipo con escritura.
      const montaje = this.contenedor.montajes.filter((m) => dentroDe(ruta, m.destino)).sort((a, b) => b.destino.length - a.destino.length)[0];
      if (montaje && montaje.origen && !montaje.ro) {
        this.contenedor.anfitrion.comprobarEscritura(path.join(montaje.origen, path.posix.relative(montaje.destino, ruta)), false, bajo);
      }
      return;
    }
    if (salidaInofensiva && (SALIDAS_INOFENSIVAS.has(ruta) || /^\/dev\/fd\/\d+$/.test(ruta))) return;
    if (ruta === '/' || CRITICAS.some((base) => dentroDe(ruta, base)) || ruta === HOME || dentroDe(HOME, ruta)) {
      bloquea(`no se puede modificar ${ruta}: es una ruta del sistema`);
    }
    if (!this.dentro(ruta)) bloquea(`la ruta ${ruta} está fuera de la raíz del proyecto`);
    if (ruta === this.raiz && !bajo) bloquea('no se puede modificar la raíz del proyecto entera');
    for (const protegida of ['.git', '.claude']) {
      if (dentroDe(ruta, path.join(this.raiz, protegida))) bloquea(`no se puede modificar ${protegida}/`);
    }
    if (ruta === path.join(this.raiz, ARCHIVO_RUTAS)) bloquea(`${ARCHIVO_RUTAS} solo lo edita el usuario`);
    this.comprobarPrivadas(ruta);
    this.comodinEnPrivadas(texto);
    if (this.soloMagents && !dentroDe(ruta, path.join(this.raiz, '.magents')) && !this.enSonda(ruta)
      && !this.autorizadas.some((base) => dentroDe(ruta, base))) {
      bloquea(`este agente solo escribe en .magents/ (los temporales, en la carpeta tmp/ de la tarea) y en sondas llamadas magents-sonda-<algo> o magents_sonda_<algo>; ${ruta} no lo es`);
    }
  }

  // Devuelve true si la palabra no se puede comprobar y hay que dejarla pasar: una ruta calculada dentro de un contenedor.
  comprobarDinamica(palabra, verbo) {
    if (this.contenedor) return palabra.dinamica;
    if (palabra.dinamica) {
      bloquea(`${verbo} con una ruta calculada (variable o $(...)) no se puede verificar; escribe la ruta exacta en una orden simple`);
    }
    if (!this.cwdConocido && !path.isAbsolute(palabra.texto)) {
      bloquea(`${verbo} con ruta relativa tras un cd que no se puede verificar; usa la ruta absoluta`);
    }
    return false;
  }

  analizar(texto) {
    this.profundidad += 1;
    if (this.profundidad > 8) bloquea('comando demasiado anidado para verificarlo');
    if (/reiniciar-bd\.sh\b[^\n;&|]*--sin-copia/.test(texto)) bloquea('reiniciar-bd.sh --sin-copia borra la BD sin guardar los datos del usuario: solo lo ejecuta él');
    if (this.soloMagents) {
      // copia-base.sh: los agentes que no programan solo pueden usar «lista»; lo demás escribe en el proyecto y es del orquestador de /encargo.
      for (const m of texto.matchAll(/copia-base\.sh\b([^\n;&|)]*)/g)) {
        const orden = m[1].trim().split(/\s+/)[0] || '';
        if (/^(guardar|cambios|deshacer|borrar)$/.test(orden) || /^["'$`\\]/.test(orden)) {
          bloquea('copia-base.sh: solo puedes usar «lista»; guardar, cambios, deshacer y borrar los ejecuta el orquestador de /encargo');
        }
      }
    }
    if (this.subagente) {
      for (const m of texto.matchAll(/estable\.sh\b([^\n;&|)]*)/g)) {
        const orden = m[1].trim().split(/\s+/)[0] || '';
        if (/^(publicar|volver|iniciar|parar)$/.test(orden) || /^["'$`\\]./.test(orden)) {
          bloquea('estable.sh: solo puedes usar «estado»; publicar, volver, iniciar y parar son del orquestador y del usuario');
        }
      }
    }
    const { ordenes, internos, entradas } = analizarSintaxis(texto, {
      PWD: this.cwd,
      CLAUDE_PROJECT_DIR: this.raiz,
      HOME,
    });
    const previo = [this.shellDeEntrada, this.codigoDeEntrada, this.entradasActuales];
    this.shellDeEntrada = false;
    this.codigoDeEntrada = false;
    this.entradasActuales = entradas;
    for (const orden of ordenes) this.orden(orden);
    const [shell, codigo] = [this.shellDeEntrada, this.codigoDeEntrada];
    [this.shellDeEntrada, this.codigoDeEntrada, this.entradasActuales] = previo;
    // Un intérprete sin script ejecuta lo que le llegue por la entrada: solo se puede verificar si está escrito aquí.
    if (shell) {
      if (!entradas.length && !this.contenedor) bloquea('un intérprete de órdenes que las lee de la entrada (como ... | sh) no se puede verificar; escribe las órdenes directamente');
      for (const e of entradas) {
        if (e.dinamica && !this.contenedor) bloquea('un intérprete de órdenes con una entrada calculada no se puede verificar');
        if (!e.dinamica) this.analizar(e.texto);
      }
    }
    if (codigo) for (const e of entradas) this.codigoEnLinea(e.texto);
    for (const interno of internos) this.analizar(interno);
    this.profundidad -= 1;
  }

  orden(orden) {
    let palabras = orden.palabras.slice();
    while (palabras.length && (esAsignacion(palabras[0]) || (!palabras[0].entrecomillada && CLAVES.has(palabras[0].texto)))) {
      if (!this.contenedor && VARIABLES_DOCKER.test(palabras[0].texto)) bloquea(`${palabras[0].texto.split('=')[0]} cambia el destino de docker y no está permitido`);
      palabras.shift();
    }
    if (palabras.length && ENVOLTORIOS.has(palabras[0].texto)) {
      const envoltorio = palabras.shift().texto;
      if (!this.contenedor && palabras.some((p) => VARIABLES_DOCKER.test(p.texto))) bloquea('esa variable cambia el destino de docker y no está permitido');
      while (palabras.length && (/^-/.test(palabras[0].texto) || esAsignacion(palabras[0])
        || (envoltorio === 'timeout' && /^\d/.test(palabras[0].texto)))) palabras.shift();
      this.orden({ palabras, redirecciones: orden.redirecciones });
      return;
    }
    const enDocker = palabras.length > 0 && path.basename(palabras[0].texto) === 'docker';
    for (const r of orden.redirecciones) {
      if (r.tipo === 'escribe') {
        if (!this.comprobarDinamica(r.destino, 'Una redirección')) this.comprobarEscritura(r.destino.texto, true);
      } else if (!r.destino.dinamica) {
        this.comprobarLectura(r.destino.texto);
      }
    }
    if (!palabras.length) return;
    if (palabras[0].dinamica) {
      if (this.contenedor) return;
      bloquea('el comando a ejecutar sale de una variable y no se puede verificar');
    }

    let nombre = palabras[0].texto;
    const argumentos = palabras.slice(1);
    if (nombre.includes('/')) {
      if (!this.contenedor) {
        const ruta = this.resolver(nombre);
        if (!this.dentro(ruta) && !EJECUTABLES.some((base) => dentroDe(ruta, base))) {
          bloquea(`no se puede ejecutar ${ruta}: está fuera de la raíz del proyecto`);
        }
        this.revisarScript(ruta);
      }
      nombre = path.basename(nombre);
    }
    // Lo que sigue son normas del equipo: dentro de un contenedor no aplican.
    if (!this.contenedor) {
      if (PROHIBIDOS.has(nombre) || /^mkfs/.test(nombre)) bloquea(`${nombre} no está permitido`, true);
      if (enDocker) return this.docker(argumentos);
      if (nombre === 'git') return this.git(argumentos);
      if (nombre === 'ip') {
        if (argumentos.some((a) => /^(add|del|delete|set|flush|replace|change)$/.test(a.texto))) bloquea('ip solo se puede usar para consultar');
        return undefined;
      }
      if (nombre === 'kill') return this.kill(argumentos);
      if (CLIENTES_BD.has(nombre)) return this.clienteBd(nombre, argumentos);
      if (AWK.test(nombre)) this.awk(argumentos);
    } else if (CLIENTES_BD.has(nombre) && this.contenedor.servicios.length) {
      return this.clienteBd(nombre, argumentos);
    }
    if (nombre === 'curl' || nombre === 'wget') return this.descarga(nombre, argumentos);
    this.recorridoPorCopias(nombre, argumentos);
    if (nombre === 'sed') this.sed(argumentos);
    if (nombre === 'find') return this.find(argumentos);
    if (nombre === 'xargs') return this.xargs(argumentos);
    if (nombre === 'dd') {
      for (const a of argumentos) {
        const m = a.texto.match(/^(if|of)=(.*)$/);
        if (!m) continue;
        if (this.comprobarDinamica(a, 'dd')) continue;
        if (m[1] === 'of') this.comprobarEscritura(m[2], true);
        else this.comprobarLectura(m[2]);
      }
      return undefined;
    }
    if (MODIFICAN.has(nombre)) return this.modifica(nombre, argumentos);
    if (nombre === 'sed' && argumentos.some((a) => /^(-[a-zA-Z]*i|--in-place)/.test(a.texto))) return this.modifica('sed -i', this.archivosDeSed(argumentos));
    if (LEEN.has(nombre)) return this.lee(nombre, argumentos);
    return undefined;
  }

  revisarScript(ruta) {
    if (this.contenedor) return;
    if (!dentroDe(ruta, this.raiz) || dentroDe(ruta, path.join(this.raiz, '.magents/scripts'))) return;
    let contenido;
    try {
      if (fs.statSync(ruta).size > 500000) return;
      contenido = fs.readFileSync(ruta, 'utf8');
    } catch {
      return;
    }
    if (/^#!.*\b(ba|z|da)?sh\b/.test(contenido) || /\.sh$/.test(ruta)) {
      const copia = new Analizador(this.raiz, this.cwd, this.autorizadas, this.soloMagents, this.subagente);
      copia.profundidad = this.profundidad;
      copia.analizar(contenido);
    }
  }

  posicionales(argumentos) {
    const lista = [];
    let soloRutas = false;
    for (const a of argumentos) {
      if (soloRutas) {
        lista.push(a);
      } else if (a.texto === '--') {
        soloRutas = true;
      } else if (a.texto.startsWith('-') && !a.dinamica) {
        const igual = a.texto.match(/^--?[^=]+=(.+)$/);
        if (igual) lista.push({ ...a, texto: igual[1] });
      } else {
        lista.push(a);
      }
    }
    return lista;
  }

  // Archivos que edita sed -i: ni las opciones, ni la expresión, ni el archivo de -f, que solo se lee.
  archivosDeSed(argumentos) {
    const archivos = [];
    let conExpresion = false;
    let soloArchivos = false;
    for (let i = 0; i < argumentos.length; i += 1) {
      const a = argumentos[i];
      if (soloArchivos || a.dinamica || !a.texto.startsWith('-') || a.texto === '-') {
        archivos.push(a);
      } else if (a.texto === '--') {
        soloArchivos = true;
      } else if (/^(-e|--expression)$/.test(a.texto)) {
        conExpresion = true;
        i += 1;
      } else if (/^(-f|--file)$/.test(a.texto)) {
        conExpresion = true;
        const guion = argumentos[(i += 1)];
        if (guion && !guion.dinamica) this.comprobarLectura(guion.texto);
      } else if (/^--(expression|file)=/.test(a.texto) || /^-[a-zA-Z]*[ef]$/.test(a.texto)) {
        conExpresion = true;
        if (/^-[a-zA-Z]*[ef]$/.test(a.texto)) i += 1;
      } else if (/^(-l|--line-length)$/.test(a.texto)) {
        i += 1;
      }
    }
    // Sin -e ni -f, el primer argumento que no es una opción es la expresión.
    return conExpresion ? archivos : archivos.slice(1);
  }

  modifica(verbo, argumentos) {
    // cp, rsync, install y ln solo escriben en el destino: el resto de rutas se leen.
    if (/^(cp|rsync|install|ln)$/.test(verbo)) {
      let destino = null;
      const resto = [];
      for (let i = 0; i < argumentos.length; i += 1) {
        const a = argumentos[i];
        const pegado = a.texto.match(/^--target-directory=(.+)$/);
        if (pegado) destino = { ...a, texto: pegado[1] };
        else if (a.texto === '-t' && argumentos[i + 1]) destino = argumentos[(i += 1)];
        // En rsync, el valor de --exclude, --include y --filter es un patrón, no una ruta.
        else if (verbo === 'rsync' && /^(--exclude|--include|--filter|-f)$/.test(a.texto)) i += 1;
        else if (verbo === 'rsync' && /^--(exclude|include|filter)=/.test(a.texto)) continue;
        else resto.push(a);
      }
      const lista = this.posicionales(resto);
      if (!destino) destino = lista.pop();
      for (const a of lista) {
        if (verbo === 'rsync' && /^[^/]*:/.test(a.texto)) bloquea('rsync a otra máquina no está permitido');
        if (!a.dinamica) this.comprobarLectura(a.texto);
      }
      if (destino && !this.comprobarDinamica(destino, verbo)) {
        if (verbo === 'rsync' && /^[^/]*:/.test(destino.texto)) bloquea('rsync a otra máquina no está permitido');
        this.comprobarEscritura(destino.texto, verbo === 'cp');
      }
      return;
    }
    // En touch, el valor de -d y -t es una fecha, y el de -r, un archivo que solo se lee.
    if (verbo === 'touch') {
      const sinValores = [];
      for (let i = 0; i < argumentos.length; i += 1) {
        const a = argumentos[i];
        const pegado = a.texto.match(/^--reference=(.+)$/);
        if (pegado) this.comprobarLectura(pegado[1]);
        else if (/^(-d|--date|-t)$/.test(a.texto)) i += 1;
        else if (/^--(date|time)=/.test(a.texto)) continue;
        else if (/^(-r|--reference)$/.test(a.texto)) {
          const referencia = argumentos[(i += 1)];
          if (referencia && !referencia.dinamica) this.comprobarLectura(referencia.texto);
        } else sinValores.push(a);
      }
      argumentos = sinValores;
    }
    // En mkdir y mkfifo, el valor de -m es un modo.
    if (verbo === 'mkdir' || verbo === 'mkfifo') {
      const sinModo = [];
      for (let i = 0; i < argumentos.length; i += 1) {
        if (/^(-m|--mode)$/.test(argumentos[i].texto)) i += 1;
        else if (!/^--mode=/.test(argumentos[i].texto)) sinModo.push(argumentos[i]);
      }
      argumentos = sinModo;
    }
    const lista = this.posicionales(argumentos);
    const destinoInofensivo = verbo === 'tee' || verbo === 'cp';
    // El primer argumento de chmod, chown y chgrp es el modo o el dueño.
    const rutas = /^(chmod|chown|chgrp)$/.test(verbo) ? lista.slice(1) : lista;
    for (const a of rutas) {
      if (this.comprobarDinamica(a, verbo)) continue;
      if (verbo === 'rsync' && /^[^/]*:/.test(a.texto)) bloquea('rsync a otra máquina no está permitido');
      this.comprobarEscritura(a.texto, destinoInofensivo);
    }
  }

  lee(verbo, argumentos) {
    if (INTERPRETES.has(verbo)) {
      const indice = argumentos.findIndex((a) => /^-[a-z]*c$/.test(a.texto));
      if (indice >= 0) {
        if (argumentos[indice + 1]?.dinamica) bloquea(`${verbo} -c con contenido calculado no se puede verificar`);
        if (argumentos[indice + 1]) this.analizar(argumentos[indice + 1].texto);
        return;
      }
      // Sin script (o con -s), las órdenes le llegan por la entrada. El valor de -o no es un script.
      const sinValores = argumentos.filter((a, n) => !/^[-+][oO]$/.test(argumentos[n - 1]?.texto || ''));
      const soloInforma = argumentos.some((a) => /^--(version|help)$/.test(a.texto));
      if (!soloInforma && (!this.posicionales(sinValores).length || argumentos.some((a) => /^-[a-z]*s$/.test(a.texto)))) this.shellDeEntrada = true;
    }
    const opcionCodigo = CON_CODIGO[verbo];
    if (opcionCodigo) {
      const indice = argumentos.findIndex((a) => a.texto === opcionCodigo);
      if (indice >= 0) {
        this.codigoEnLinea(argumentos[indice + 1]?.texto || '');
        return;
      }
      // Sin script, o con "-", el código le llega por la entrada.
      const sueltos = this.posicionales(argumentos);
      if (!sueltos.length || sueltos.some((a) => a.texto === '-')) this.codigoDeEntrada = true;
    }
    const noRuta = VALOR_NO_RUTA[AWK.test(verbo) ? 'awk' : verbo];
    const sinValores = noRuta ? argumentos.filter((a, n) => {
      if (n > 0 && noRuta.test(argumentos[n - 1].texto) && !argumentos[n - 1].dinamica) return false;
      const igual = a.texto.match(/^(--?[^=]+)=/);
      return !(igual && noRuta.test(igual[1]));
    }) : argumentos;
    let lista = this.posicionales(sinValores);
    if (CON_PATRON.has(verbo) && !argumentos.some((a) => /^(-e|-f|--regexp|--file|--expression)/.test(a.texto))) lista = lista.slice(1);
    for (const a of lista) {
      if (a.dinamica) {
        if (verbo === 'cd' || verbo === 'pushd') this.cwdConocido = false;
        continue;
      }
      this.comprobarLectura(a.texto);
      if (verbo === 'cd' || verbo === 'pushd') this.cwd = this.resolver(a.texto);
      if (INTERPRETES.has(verbo) || verbo === 'source' || verbo === '.') this.revisarScript(this.resolver(a.texto));
    }
  }

  // No puede seguir lo que el código haga al ejecutarse; solo mira las rutas absolutas que aparezcan en él.
  // Leer la lista de rutas con órdenes del shell está permitido (comprobarEscritura impide cambiarla); dentro de código
  // de un intérprete no se puede saber si se escribe, así que basta con mencionarla.
  codigoEnLinea(codigo) {
    if (codigo.includes('rutas-autorizadas')) bloquea(`${ARCHIVO_RUTAS} solo lo edita el usuario; para leerlo usa Read, cat o grep`);
    if (this.contenedor) return;
    for (const m of codigo.matchAll(/['"](\/[^'"\s]*)['"]/g)) {
      // "/" suelto (separador) o algo cuya primera carpeta no existe, como "/admin/login" de una URL, no es una ruta del equipo.
      const primera = m[1].split('/')[1];
      if (!primera || !fs.existsSync(`/${primera}`)) continue;
      const ruta = this.resolver(m[1]);
      if (!this.lecturaPermitida(ruta) && !SALIDAS_INOFENSIVAS.has(ruta)) bloquea(`el código menciona ${ruta}, fuera de la raíz del proyecto`);
    }
  }

  // Un PID negativo o 0 es un grupo entero, y -1, todos los procesos del usuario.
  kill(argumentos) {
    const textos = argumentos.map((a) => a.texto);
    let i = 0;
    if (/^-[sn]$/.test(textos[0] || '')) i = 2;
    else if (/^-[A-Za-z0-9]+$/.test(textos[0] || '')) i = 1;
    if (textos[i] === '--') i += 1;
    for (const a of argumentos.slice(i)) {
      if (!a.dinamica && /^(-\d+|0)$/.test(a.texto)) bloquea('kill sobre un grupo o sobre todos los procesos no está permitido; indica el PID exacto', true);
    }
  }

  clienteBd(nombre, argumentos) {
    for (let i = 0; i < argumentos.length; i += 1) {
      const t = argumentos[i].texto;
      const pegado = t.match(/^--host=(.*)$/) || t.match(/^-h(.+)$/);
      let palabra = argumentos[i];
      let anfitrion;
      if (pegado) anfitrion = pegado[1];
      else if (/^(-h|--host)$/.test(t) && argumentos[i + 1]) {
        palabra = argumentos[i + 1];
        anfitrion = palabra.texto;
      } else if (anfitrionDe(t) !== null) anfitrion = anfitrionDe(t);
      else continue;
      if (palabra.dinamica || !this.esLocal(anfitrion.toLowerCase())) {
        bloquea(`${nombre} hacia ${palabra.dinamica ? 'un servidor calculado' : anfitrion} no está permitido: la base de datos de pruebas es la del entorno local`, true);
      }
    }
  }

  // sed puede escribir (w, W, s///w), leer (r, R) y ejecutar (e, s///e) desde su expresión.
  sed(argumentos) {
    const expresiones = [];
    let explicita = false;
    for (let i = 0; i < argumentos.length; i += 1) {
      const t = argumentos[i].texto;
      if (t === '--') break;
      let expresion = null;
      let guion = null;
      if (/^(-e|--expression)$/.test(t)) expresion = argumentos[(i += 1)];
      else if (t.startsWith('--expression=')) expresion = { texto: t.slice(13) };
      else if (/^(-f|--file)$/.test(t)) guion = argumentos[(i += 1)];
      else if (t.startsWith('--file=')) guion = { texto: t.slice(7) };
      else if (/^-[a-zA-Z]*e$/.test(t)) expresion = argumentos[(i += 1)];
      else if (/^-[a-zA-Z]*f$/.test(t)) guion = argumentos[(i += 1)];
      if (expresion || guion) explicita = true;
      if (expresion) expresiones.push(expresion.texto);
      if (guion && !guion.dinamica && !this.contenedor) {
        const ruta = this.resolver(guion.texto);
        try {
          if (this.dentro(ruta) && fs.statSync(ruta).size <= 500000) expresiones.push(fs.readFileSync(ruta, 'utf8'));
        } catch {
          // Si no existe, sed fallará sin hacer nada.
        }
      }
    }
    if (!explicita) {
      const primera = this.posicionales(argumentos.filter((a, n) => !/^(-l|--line-length)$/.test(argumentos[n - 1]?.texto || '')))[0];
      if (primera) expresiones.push(primera.texto);
    }
    for (const texto of expresiones) {
      const r = analizarSed(texto);
      if (r.ejecutaTexto) bloquea('sed con e (o con la opción e de s) ejecuta como orden el texto que procesa y no se puede verificar');
      for (const orden of r.ordenes) this.analizar(orden);
      for (const archivo of r.escribe) this.comprobarEscritura(archivo, true);
      for (const archivo of r.lee) this.comprobarLectura(archivo);
      if (r.dudoso && /(^|[\s;{}!\/])[wWrRe]([\s;]|$)/.test(texto)) {
        bloquea('no se puede interpretar la expresión de sed y podría escribir, leer o ejecutar (w, r, e); simplifícala o usa otra orden');
      }
    }
  }

  // Una búsqueda o copia recursiva desde una carpeta que contiene una privada la recorre también.
  recorridoPorCopias(nombre, argumentos) {
    if (this.contenedor) return;
    for (const privada of PRIVADAS) {
      if (fs.existsSync(path.join(this.raiz, privada.ruta))) this.recorridoPorPrivada(nombre, argumentos, privada);
    }
  }

  recorridoPorPrivada(nombre, argumentos, privada) {
    const copias = path.join(this.raiz, privada.ruta);
    // Vale excluir la carpeta o una de las que la contienen.
    const excluibles = privada.ruta.split('/');
    // Las de la estable se excluyen todas a la vez.
    const excluir = excluibles[1];
    const textos = argumentos.map((a) => a.texto);
    const corta = (letras) => textos.some((t) => new RegExp(`^-[a-zA-Z]*[${letras}]`).test(t) && !t.startsWith('--'));
    // Excluir: el valor de la opción, en el argumento siguiente o tras «=», tiene que alcanzar la carpeta o una de las que la contienen.
    const excluye = (opcion) => textos.some((t, n) => {
      const igual = t.match(/^(--?[^=]+)=(.*)$/);
      const valor = igual && opcion.test(igual[1]) ? igual[2] : (opcion.test(t) ? textos[n + 1] : null);
      if (valor == null) return false;
      const limpio = valor.replace(/^!/, '').replace(/\/+$/, '');
      // «.magents/estable/tls» no excluye «.magents/estable/datos», aunque nombre a .magents.
      if (limpio.includes('/')) {
        const partes = limpio.replace(/^\.?\//, '').split('/').filter((x) => !/^\*+$/.test(x));
        const casa = (x, k) => excluibles[k] !== undefined && comodinARegex(x).test(excluibles[k]);
        const desde = partes.length ? excluibles.findIndex((_, k) => casa(partes[0], k)) : -1;
        return desde >= 0 && partes.every((x, k) => casa(x, desde + k));
      }
      return excluibles.some((b) => comodinARegex(limpio).test(b));
    });
    let recursivo = false;
    let excluida = false;
    let raices = this.posicionales(argumentos).filter((a) => !a.dinamica).map((a) => a.texto);
    if (/^[ef]?grep$/.test(nombre)) {
      recursivo = corta('rR') || textos.some((t, n) => /^--(dereference-)?recursive$|^--directories=recurse$/.test(t) || (t === '-d' && textos[n + 1] === 'recurse'));
      // Con --include solo se leen los archivos que casan: basta con que ninguno sea como los de la carpeta.
      const incluidos = textos.flatMap((t, n) => (t.startsWith('--include=') ? [t.slice(10)] : (t === '--include' ? [textos[n + 1] || ''] : [])));
      excluida = excluye(/^--exclude-dir$/)
        || (incluidos.length > 0 && !incluidos.some((g) => privada.nombres.some((x) => comodinARegex(g).test(x))));
      if (!argumentos.some((a) => /^(-e|-f|--regexp|--file)/.test(a.texto))) raices = raices.slice(1);
      if (!raices.length) raices = ['.'];
    } else if (nombre === 'rg') {
      // rg no entra en carpetas ocultas ni ignoradas por git (.magents/ lo está), salvo que se le pida.
      recursivo = textos.some((t) => t === '--hidden' || t === '-.' || /^-[a-zA-Z]*u[a-zA-Z]*u/.test(t))
        || raices.some((r) => dentroDe(this.resolver(r), path.join(this.raiz, '.magents')));
      excluida = excluye(/^(-g|--glob|--iglob)$/);
      if (!argumentos.some((a) => /^(-e|-f|--regexp|--file)/.test(a.texto))) raices = raices.slice(1);
      if (!raices.length) raices = ['.'];
    } else if (nombre === 'find') {
      recursivo = textos.some((t) => /^-(exec|execdir|ok|okdir)$/.test(t));
      excluida = textos.some((t) => /^(-prune|-not|!)$/.test(t)) && excluye(/^-(path|ipath|wholename|iwholename|name|iname)$/);
      const partida = [];
      for (const t of textos) { if (/^[-(!]/.test(t)) break; partida.push(t); }
      raices = partida.length ? partida : ['.'];
    } else if (nombre === 'tar') {
      recursivo = /^[a-zA-Z]*c[a-zA-Z]*$/.test(textos[0] || '') || textos.some((t) => /^-[a-zA-Z]*c[a-zA-Z]*$/.test(t) || t === '--create');
      excluida = excluye(/^--exclude$/);
    } else if (nombre === 'zip') {
      recursivo = corta('rR') || textos.includes('--recurse-paths');
      excluida = excluye(/^(-x|--exclude)$/);
    } else if (nombre === 'cp') {
      recursivo = corta('rRa') || textos.some((t) => /^--(recursive|archive)$/.test(t));
    } else if (nombre === 'rsync') {
      recursivo = corta('ra') || textos.some((t) => /^--(recursive|archive)$/.test(t));
      excluida = excluye(/^--exclude$/);
    }
    if (!recursivo || excluida) return;
    for (const r of raices) {
      const ruta = this.resolver(r);
      if (ruta !== copias && dentroDe(copias, ruta)) {
        bloquea(`${nombre} recorrería ${privada.ruta}/, que ${privada.motivo}: exclúyela (grep --exclude-dir=${excluir}, find con -path '*/${excluir}' -prune, tar o rsync --exclude=${excluir}) o recorre una carpeta más concreta`);
      }
    }
  }

  // awk puede ejecutar órdenes (system, tuberías) y escribir archivos desde su programa.
  awk(argumentos) {
    const literal = /\bsystem\s*\(\s*"((?:[^"\\]|\\.)*)"\s*\)|\|\s*"((?:[^"\\]|\\.)*)"|"((?:[^"\\]|\\.)*)"\s*\|\s*getline/g;
    for (const a of argumentos) {
      const llamadas = (a.texto.match(/\bsystem\s*\(/g) || []).length;
      const ordenes = [...a.texto.matchAll(literal)];
      if (llamadas || ordenes.length) {
        if (a.dinamica || llamadas > ordenes.filter((m) => m[1] !== undefined).length) {
          bloquea('awk con system() sobre una orden calculada no se puede verificar; ejecuta la orden fuera de awk');
        }
        for (const m of ordenes) this.analizar((m[1] ?? m[2] ?? m[3]).replace(/\\(.)/g, '$1'));
      }
      this.codigoEnLinea(a.texto);
    }
  }

  git(argumentos) {
    let i = 0;
    for (; i < argumentos.length; i += 1) {
      const t = argumentos[i].texto;
      const pegado = t.match(/^--(?:git-dir|work-tree)=(.*)$/);
      if (/^(-C|--git-dir|--work-tree)$/.test(t) && argumentos[i + 1]) {
        if (argumentos[i + 1].dinamica) bloquea('git -C con una ruta calculada no se puede verificar');
        this.comprobarLectura(argumentos[i + 1].texto);
        i += 1;
      } else if (pegado) {
        if (argumentos[i].dinamica) bloquea('git con una ruta calculada no se puede verificar');
        this.comprobarLectura(pegado[1]);
      } else if (/^(-c|--config-env|--namespace)$/.test(t)) {
        i += 1;
      } else if (argumentos[i].dinamica || !t.startsWith('-')) {
        break;
      }
    }
    if (i >= argumentos.length) return;
    const sub = argumentos[i].texto;
    const resto = argumentos.slice(i + 1);
    const opciones = resto.filter((a) => a.texto.startsWith('-')).map((a) => a.texto);
    const sueltos = resto.filter((a) => !a.texto.startsWith('-')).map((a) => a.texto);
    const consulta = Object.prototype.hasOwnProperty.call(GIT_SOLO_CONSULTA, sub) ? GIT_SOLO_CONSULTA[sub] : null;
    if (argumentos[i].dinamica || !(GIT_LECTURA.has(sub) || (consulta && consulta(opciones, sueltos)))) {
      bloquea(`git ${argumentos[i].dinamica ? 'con un subcomando calculado' : sub} no está permitido: git es solo para consultar y los commits los hace el usuario. Si hace falta, indícalo en tu informe sin ejecutarlo`, true);
    }
    if (opciones.some((o) => /^--remote(=|$)/.test(o))) bloquea('git con --remote no está permitido', true);
    // Las únicas escrituras de un git de consulta: --output y, en archive, -o.
    for (let n = 0; n < resto.length; n += 1) {
      const salida = resto[n].texto.match(/^--output=(.*)$/);
      const destino = salida ? { ...resto[n], texto: salida[1] }
        : (resto[n].texto === '--output' || (sub === 'archive' && resto[n].texto === '-o') ? resto[n + 1] : null);
      if (destino) {
        this.comprobarDinamica(destino, `git ${sub}`);
        this.comprobarEscritura(destino.texto, true);
      }
    }
    if (sub === 'diff' && opciones.includes('--no-index')) {
      for (const a of resto) if (!a.texto.startsWith('-') && !a.dinamica) this.comprobarLectura(a.texto);
    }
  }

  descarga(verbo, argumentos) {
    const conRuta = verbo === 'curl'
      ? /^(-o|--output|-T|--upload-file|-c|--cookie-jar|-b|--cookie|-D|--dump-header|--output-dir)$/
      : /^(-O|--output-document|-P|--directory-prefix)$/;
    let sube = false;
    for (let i = 0; i < argumentos.length; i += 1) {
      const a = argumentos[i];
      const cuerpo = verbo === 'wget' && a.texto.match(/^--(?:post|body)-file=(.+)$/);
      if (cuerpo) {
        this.comprobarDinamica(a, verbo);
        this.comprobarLectura(cuerpo[1]);
        sube = true;
      }
      if (/^(-T|--upload-file)$/.test(a.texto)) sube = true;
      if (conRuta.test(a.texto) && argumentos[i + 1]) {
        const siguiente = argumentos[i + 1];
        // Con un "=" literal, curl toma -b como cookie y no como archivo: no hay ruta que verificar.
        if (/^(-b|--cookie)$/.test(a.texto) && siguiente.texto.includes('=')) continue;
        // "-" es la salida o la entrada estándar, no un archivo.
        if (siguiente.texto === '-' && !siguiente.dinamica) continue;
        if (this.comprobarDinamica(siguiente, verbo)) continue;
        if (/^(-T|--upload-file)$/.test(a.texto)) this.comprobarLectura(siguiente.texto);
        else if (/^(-b|--cookie)$/.test(a.texto) && !siguiente.texto.includes('=')) this.comprobarLectura(siguiente.texto);
        else if (!/^(-b|--cookie)$/.test(a.texto)) this.comprobarEscritura(siguiente.texto, true);
      }
      const adjunto = a.texto.match(/(?:^|=)@([^;]+)/);
      if (adjunto) sube = true;
      if (adjunto && !a.dinamica) this.comprobarLectura(adjunto[1]);
    }
    // Un archivo solo se envía al entorno local, y con la URL a la vista.
    if (sube && !this.contenedor) {
      const urls = argumentos.filter((a) => anfitrionDe(a.texto) !== null);
      const fuera = urls.find((a) => !this.esLocal(anfitrionDe(a.texto)));
      if (fuera) bloquea(`${verbo} envía un archivo a ${anfitrionDe(fuera.texto) || 'un destino calculado'}, que no es el entorno local`, true);
      if (!urls.length) bloquea(`${verbo} envía un archivo y su destino no se puede verificar; escribe la URL completa, con http://`);
    }
  }

  find(argumentos) {
    let i = 0;
    const partida = [];
    while (i < argumentos.length && !/^[-(!]/.test(argumentos[i].texto)) {
      if (!argumentos[i].dinamica) {
        this.comprobarLectura(argumentos[i].texto);
        partida.push(argumentos[i].texto);
      }
      i += 1;
    }
    let modifica = false;
    // Sin ninguna condición, -delete borra la carpeta de partida entera.
    const conCondicion = argumentos.slice(i).some((a) => !/^-(delete|depth|print|print0)$/.test(a.texto));
    for (; i < argumentos.length; i += 1) {
      const a = argumentos[i].texto;
      if (/^-(fprint|fprintf|fprint0|fls)$/.test(a)) bloquea(`find ${a} no se puede verificar`);
      if (a === '-delete') modifica = true;
      if (/^-(exec|execdir|ok|okdir)$/.test(a)) {
        const resto = [];
        for (i += 1; i < argumentos.length && argumentos[i].texto !== ';' && argumentos[i].texto !== '+'; i += 1) {
          if (argumentos[i].texto !== '{}') resto.push(argumentos[i]);
        }
        if (resto.length && MODIFICAN.has(path.basename(resto[0].texto))) modifica = true;
        this.orden({ palabras: resto, redirecciones: [] });
      }
    }
    // Lo que borra o cambia está bajo las rutas de partida.
    if (modifica) for (const ruta of partida.length ? partida : ['.']) this.comprobarEscritura(ruta, false, conCondicion);
    if (argumentos.some((a) => a.dinamica) && argumentos.some((a) => /^-(delete|exec|execdir)$/.test(a.texto))) {
      bloquea('find con una ruta calculada no se puede verificar; escribe la ruta exacta');
    }
  }

  xargs(argumentos) {
    let i = 0;
    // Con -I o -i, xargs pone lo que le llega donde aparezca esta marca.
    let marca = '';
    for (; i < argumentos.length && argumentos[i].texto.startsWith('-') && !argumentos[i].dinamica; i += 1) {
      const t = argumentos[i].texto;
      if (/^-(i|-replace)$/.test(t)) marca = '{}';
      else if (/^-[Ii]./.test(t)) marca = t.slice(2);
      else if (/^--replace=./.test(t)) marca = t.slice(10);
      if (/^-[adEILnPs]$/.test(t)) {
        if (t === '-a' && argumentos[i + 1] && !argumentos[i + 1].dinamica) this.comprobarLectura(argumentos[i + 1].texto);
        if (t === '-I' && argumentos[i + 1]) marca = argumentos[i + 1].texto;
        i += 1;
      }
    }
    const verbo = argumentos[i];
    if (!verbo) return;
    if (MODIFICAN.has(path.basename(verbo.texto)) || PROHIBIDOS.has(path.basename(verbo.texto))) {
      bloquea(`xargs ${verbo.texto} no se puede verificar; escribe cada ruta exacta`);
    }
    // Lo que xargs ejecuta se revisa como una orden más, sin las rutas que le lleguen por la entrada.
    const palabras = argumentos.slice(i).map((a) => (marca && a.texto.includes(marca) ? { ...a, dinamica: true } : a));
    this.orden({ palabras, redirecciones: [] });
  }

  docker(argumentos) {
    const textos = argumentos.map((a) => a.texto);
    if (textos[0] === 'compose') return this.dockerCompose(argumentos.slice(1));
    const sub = textos[0] || '';
    const accion = textos[1] || '';
    if (sub.startsWith('-') && !/^(-v|--version|-h|--help)$/.test(sub)) {
      bloquea(`docker ${sub}: las opciones globales pueden cambiar de daemon o de configuración y no están permitidas`);
    }
    if (/^(swarm|stack|service|node|plugin|secret|config|login|logout|push|trust|manifest|commit|load|import)$/.test(sub)
      || (sub === 'context' && !/^(ls|show|inspect)$/.test(accion))
      || (sub === 'network' && /^(create|connect|disconnect)$/.test(accion))
      || (sub === 'volume' && accion === 'create')
      || (sub === 'image' && /^(push|load|import)$/.test(accion))) {
      bloquea(`docker ${sub}${accion && !accion.startsWith('-') ? ` ${accion}` : ''} no está permitido a los agentes`);
    }
    if (sub === 'tag' || (sub === 'image' && accion === 'tag')) {
      const nombres = argumentos.slice(sub === 'tag' ? 1 : 2).filter((a) => !a.texto.startsWith('-'));
      if (nombres.length) this.imagenPropia(nombres[nombres.length - 1]);
    }
    if (sub === 'save' || sub === 'export' || (/^(image|container)$/.test(sub) && /^(save|export)$/.test(accion))) {
      for (let i = 0; i < argumentos.length; i += 1) {
        const pegado = argumentos[i].texto.match(/^--output=(.+)$/);
        const destino = pegado ? { ...argumentos[i], texto: pegado[1] } : (/^(-o|--output)$/.test(argumentos[i].texto) ? argumentos[i + 1] : null);
        if (destino) { this.comprobarDinamica(destino, `docker ${sub}`); this.comprobarEscritura(destino.texto, true); }
      }
    }
    // Un contenedor desechable propio que quedó parado (sin --rm) sí se puede eliminar, por su nombre completo.
    if (sub === 'rm' || (sub === 'container' && /^(rm|remove)$/.test(accion))) {
      this.eliminarDesechables(argumentos.slice(sub === 'container' ? 2 : 1));
      return undefined;
    }
    if (sub === 'rmi'
      || (/^(system|image|volume|container|network|builder|buildx)$/.test(sub) && /^(prune|rm|remove)$/.test(accion))) {
      bloquea(`docker ${sub} ${accion} no está permitido a los agentes: usa docker compose sobre este entorno`);
    }
    const enContenedor = sub === 'container' ? accion : sub;
    const resto = argumentos.slice(sub === 'container' ? 2 : 1);
    if (/^(stop|kill|restart|pause|unpause|update|rename|start|exec|attach|wait)$/.test(enContenedor)) {
      this.contenedoresPropios(enContenedor, resto);
      if (enContenedor === 'exec') this.comandoEnContenedor('exec', resto);
      return undefined;
    }
    if (enContenedor === 'run' || enContenedor === 'create') {
      this.nombrePropio(resto);
      this.pullNunca(resto);
      this.dockerRun(resto);
      this.comandoEnContenedor('run', resto);
      return undefined;
    }
    if (sub === 'build' || ((sub === 'buildx' || sub === 'image') && accion === 'build')) {
      for (let i = 1; i < argumentos.length; i += 1) {
        const etiqueta = argumentos[i].texto.match(/^--tag=(.+)$/);
        if (etiqueta) this.imagenPropia({ ...argumentos[i], texto: etiqueta[1] });
        else if (/^(-t|--tag)$/.test(textos[i]) && argumentos[i + 1]) this.imagenPropia(argumentos[i + 1]);
        if (/^(-f|--file)$/.test(textos[i]) && argumentos[i + 1] && !argumentos[i + 1].dinamica) this.comprobarLectura(textos[i + 1]);
        if (!textos[i].startsWith('-') && i === argumentos.length - 1 && !argumentos[i].dinamica) this.comprobarLectura(textos[i]);
      }
    }
    if (sub === 'cp') {
      for (const a of argumentos.slice(1)) {
        if (!a.texto.startsWith('-') && !/^[^/]+:/.test(a.texto)) {
          this.comprobarDinamica(a, 'docker cp');
          this.comprobarEscritura(a.texto);
        }
      }
      this.copiaAContenedor(argumentos[argumentos.length - 1]);
    }
    return undefined;
  }

  // Montajes del equipo en los contenedores del entorno, según compose.yml: { origen, destino, ro }.
  // Un tmpfs tapa lo que haya debajo y no tiene origen.
  montajesCompose() {
    if (this.montajes) return this.montajes;
    this.montajes = [];
    const carpeta = path.join(this.raiz, '.magents/entorno');
    let compose = '';
    try {
      compose = fs.readFileSync(path.join(carpeta, 'compose.yml'), 'utf8');
    } catch {
      return this.montajes;
    }
    for (const m of compose.matchAll(/^[ \t]*-[ \t]*["']?(\.{1,2}(?:\/[^:"'\s]*)?|\/[^:"'\s]*):(\/[^:"'\s]+)(?::([a-z,]+))?["']?[ \t]*(?:#.*)?$/gm)) {
      this.montajes.push({ origen: real(path.resolve(carpeta, m[1])), destino: path.posix.normalize(m[2]), ro: /(^|,)ro(,|$)/.test(m[3] || '') });
    }
    for (const m of compose.matchAll(/^[ \t]*-[ \t]*["']?(\/[^:"'\s]+)["']?[ \t]*(?:#.*)?$/gm)) {
      this.montajes.push({ origen: null, destino: path.posix.normalize(m[1]), ro: false });
    }
    return this.montajes;
  }

  // Montaje de un -v o --mount de docker run, o null si no es una ruta del equipo.
  montajeDe(texto) {
    let origen;
    let destino;
    let ro;
    if (/(^|,)(source|src)=/.test(texto)) {
      origen = (texto.match(/(?:^|,)(?:source|src)=([^,]+)/) || [])[1];
      destino = (texto.match(/(?:^|,)(?:target|dst|destination)=([^,]+)/) || [])[1];
      ro = /(^|,)(readonly|ro)(,|=true|$)/.test(texto);
    } else {
      const partes = texto.split(':');
      [origen, destino] = partes;
      ro = /(^|,)ro(,|$)/.test(partes[2] || '');
    }
    if (!origen || !destino || !/^[/.~]/.test(origen) || !destino.startsWith('/')) return null;
    return { origen: real(path.resolve(this.cwd, origen)), destino: path.posix.normalize(destino), ro };
  }

  analizadorDeContenedor(montajes, cwd) {
    const dentro = new Analizador(this.raiz, cwd, this.autorizadas, this.soloMagents, this.subagente);
    // servicios: nombres que resuelven dentro del entorno; vacío si no se conocen.
    dentro.contenedor = { montajes, anfitrion: this, servicios: this.contenedores().servicios };
    dentro.profundidad = this.profundidad;
    return dentro;
  }

  // La orden que docker run, docker exec o docker compose run/exec ejecutan dentro del contenedor.
  // Solo se miran sus escrituras en lo montado desde el equipo; si no se entiende, no bloquea.
  comandoEnContenedor(tipo, argumentos) {
    if (this.contenedor) return;
    const opciones = [];
    let i = 0;
    for (; i < argumentos.length && argumentos[i].texto.startsWith('-'); i += 1) {
      const a = argumentos[i];
      const pegado = a.texto.match(/^(--[^=]+)=(.*)$/);
      if (pegado) {
        opciones.push({ nombre: pegado[1], valor: { ...a, texto: pegado[2] } });
      } else if (!SIN_VALOR_DOCKER.has(a.texto) && !/^-[dituTPq]{2,}$/.test(a.texto)) {
        opciones.push({ nombre: a.texto, valor: argumentos[i + 1] });
        i += 1;
      }
    }
    // argumentos[i] es la imagen, el servicio o el contenedor.
    const comando = argumentos.slice(i + 1);
    if (!comando.length) return;
    const montajes = tipo === 'run' ? [] : this.montajesCompose().slice();
    if (tipo !== 'exec') {
      for (const o of opciones) {
        if (!/^(-v|--volume|--mount)$/.test(o.nombre) || !o.valor || o.valor.dinamica) continue;
        const montaje = this.montajeDe(o.valor.texto);
        if (montaje) montajes.push(montaje);
      }
    }
    if (!montajes.some((m) => m.origen && !m.ro) && tipo === 'run') return;
    const trabajo = opciones.find((o) => /^(-w|--workdir)$/.test(o.nombre));
    const raizMontada = montajes.find((m) => m.origen === this.raiz);
    let cwd = '/';
    if (trabajo && trabajo.valor && !trabajo.valor.dinamica && trabajo.valor.texto.startsWith('/')) cwd = trabajo.valor.texto;
    else if (tipo !== 'run' && raizMontada) cwd = raizMontada.destino;
    const dentro = this.analizadorDeContenedor(montajes, cwd);
    dentro.orden({ palabras: comando, redirecciones: [] });
    // Un sh sin script dentro del contenedor recibe el heredoc de esta orden.
    if (dentro.shellDeEntrada) {
      for (const e of this.entradasActuales) if (!e.dinamica) dentro.analizar(e.texto);
    }
  }

  // docker cp hacia <contenedor>:/ruta también escribe en el proyecto si esa ruta está montada.
  copiaAContenedor(a) {
    const m = a && !a.dinamica ? a.texto.match(/^[^/:]+:(\/.*)$/) : null;
    if (m) this.analizadorDeContenedor(this.montajesCompose(), '/').comprobarEscritura(m[1], false, true);
  }

  // Contenedores de este proyecto: los del compose de magents (<name>-<servicio>-<n> o <name>-<servicio>-run-<id>)
  // y los desechables de los agentes (<name>_tmp-<algo>). El "_" no puede aparecer en el nombre de otro proyecto de magents,
  // así que magents-cfw_tmp-x nunca es de magents-cfw-test.
  contenedores() {
    if (this.propios) return this.propios;
    let nombre = '';
    const servicios = [];
    try {
      const compose = fs.readFileSync(path.join(this.raiz, '.magents/entorno/compose.yml'), 'utf8');
      nombre = (compose.match(/^name:\s*["']?([a-z0-9][a-z0-9-]*)["']?\s*$/m) || [])[1] || '';
      const bloque = (compose.match(/^services:\s*\n((?:[ \t]+.*\n|\s*\n)*)/m) || [])[1] || '';
      for (const m of bloque.matchAll(/^ {2}([a-zA-Z0-9][a-zA-Z0-9_.-]*):\s*$/gm)) servicios.push(m[1]);
    } catch (e) {
      nombre = '';
    }
    if (!nombre) nombre = `magents-${path.basename(this.raiz).toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '')}`;
    const escapar = (t) => t.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    const deCompose = servicios.length
      ? new RegExp(`^${escapar(nombre)}-(${servicios.map(escapar).join('|')})-(\\d+|run-[a-f0-9]+)$`)
      : null;
    const desechable = new RegExp(`^${escapar(nombre)}_tmp-[a-z0-9][a-z0-9.-]*$`);
    this.propios = { nombre, servicios, conCompose: servicios.length > 0, desechable, es: (t) => desechable.test(t) || Boolean(deCompose && deCompose.test(t)) };
    return this.propios;
  }

  // Una etiqueta de imagen solo puede ser de este proyecto: así no se pisa la imagen de otro.
  imagenPropia(a) {
    const { nombre, servicios } = this.contenedores();
    const escapar = (t) => t.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    const de = servicios.length ? `|-(${servicios.map(escapar).join('|')})` : '';
    const valida = new RegExp(`^${escapar(nombre)}(_tmp-[a-z0-9][a-z0-9.-]*${de})(:[A-Za-z0-9_][A-Za-z0-9_.-]*)?$`);
    if (a.dinamica || !valida.test(a.texto)) {
      bloquea(`la imagen ${a.texto || 'calculada'} no es de este proyecto: usa ${nombre}-<servicio>:<etiqueta> o ${nombre}_tmp-<algo>, para no pisar imágenes de otros proyectos`);
    }
  }

  // Solo se actúa sobre contenedores de este proyecto, nombrados por su nombre completo (no por id).
  contenedoresPropios(accion, argumentos) {
    const propios = this.contenedores();
    const conValor = /^(-t|--time|-s|--signal|-e|--env|--env-file|-u|--user|-w|--workdir|--detach-keys|--condition|--cpus|--memory|-m|--restart|--cpu-shares|-c)$/;
    const objetivos = [];
    for (let i = 0; i < argumentos.length; i += 1) {
      const a = argumentos[i];
      if (conValor.test(a.texto)) { i += 1; continue; }
      if (a.texto.startsWith('-')) continue;
      objetivos.push(a);
      // exec y rename: tras el contenedor vienen el comando o el nombre nuevo.
      if (accion === 'exec' || accion === 'rename' || accion === 'attach') break;
    }
    if (accion === 'rename' && argumentos.length) objetivos.push(argumentos[argumentos.length - 1]);
    if (!objetivos.length) bloquea(`docker ${accion} sin contenedor no se puede verificar`);
    for (const a of objetivos) {
      if (a.dinamica || !propios.es(a.texto)) {
        bloquea(`docker ${accion} solo se permite sobre contenedores de este proyecto, por su nombre completo: los tuyos se llaman ${propios.nombre}_tmp-<algo> y los del entorno ${propios.nombre}-<servicio>-<n>; ${a.texto || 'una variable'} no lo es. Si es tuyo y está colgado, indícalo en tu informe para que lo pare el usuario`);
      }
    }
  }

  // docker rm solo sobre los desechables propios (<nombre>_tmp-<algo>); los del entorno se gestionan con docker compose.
  eliminarDesechables(argumentos) {
    const propios = this.contenedores();
    const objetivos = [];
    for (const a of argumentos) {
      if (!a.dinamica && /^(-f|--force|-v|--volumes|-fv|-vf)$/.test(a.texto)) continue;
      if (a.texto.startsWith('-') && !a.dinamica) bloquea(`docker rm ${a.texto} no está permitido; usa solo -f o -v`);
      objetivos.push(a);
    }
    if (!objetivos.length) bloquea('docker rm sin contenedor no se puede verificar');
    for (const a of objetivos) {
      if (a.dinamica || !propios.desechable.test(a.texto)) {
        bloquea(`docker rm solo se permite sobre tus contenedores desechables, por su nombre completo (${propios.nombre}_tmp-<algo>); ${a.texto || 'una variable'} no lo es. Los del entorno se gestionan con los scripts de .magents/scripts/`);
      }
    }
  }

  // Los contenedores que crea un agente llevan un nombre de este proyecto, para poder pararlos si se cuelgan.
  nombrePropio(argumentos) {
    const propios = this.contenedores();
    for (let i = 0; i < argumentos.length; i += 1) {
      const a = argumentos[i];
      const pegado = a.texto.match(/^--name=(.*)$/);
      const valor = pegado ? { ...a, texto: pegado[1] } : (a.texto === '--name' ? argumentos[i + 1] : null);
      if (valor) {
        if (!valor.dinamica && propios.desechable.test(valor.texto)) return;
        break;
      }
      if (!a.texto.startsWith('-') && !argumentos[i - 1]?.texto.startsWith('-')) break;
    }
    bloquea(`docker run necesita --name ${propios.nombre}_tmp-<algo> (minúsculas, números, puntos o guiones; por ejemplo ${propios.nombre}_tmp-lint), para poder pararlo si se cuelga`);
  }

  // Sin --pull never, docker run descarga la imagen si falta, sin que se vea en el comando.
  pullNunca(argumentos) {
    for (let i = 0; i < argumentos.length; i += 1) {
      const a = argumentos[i];
      if (!a.dinamica && (a.texto === '--pull=never' || (a.texto === '--pull' && argumentos[i + 1]?.texto === 'never' && !argumentos[i + 1].dinamica))) return;
      if (!a.texto.startsWith('-') && !argumentos[i - 1]?.texto.startsWith('-')) break;
    }
    bloquea('docker run necesita --pull never: usa una imagen que ya exista, como la del entorno, o descárgala antes con docker pull y decláralo');
  }

  dockerCompose(argumentos) {
    let i = 0;
    let estable = dentroDe(this.cwd, path.join(this.raiz, ESTABLE));
    for (; i < argumentos.length; i += 1) {
      const a = argumentos[i];
      if (/^(-f|--file|--project-directory|--env-file)$/.test(a.texto)) {
        i += 1;
        if (argumentos[i] && !argumentos[i].dinamica) {
          this.comprobarLectura(argumentos[i].texto);
          if (dentroDe(this.resolver(argumentos[i].texto), path.join(this.raiz, ESTABLE))) estable = true;
        }
      } else if (/^(-p|--project-name)$/.test(a.texto) || /^--project-name=/.test(a.texto)) {
        const valor = a.texto.includes('=') ? { ...a, texto: a.texto.split('=').slice(1).join('=') } : argumentos[i + 1];
        if (!a.texto.includes('=')) i += 1;
        const { nombre, conCompose } = this.contenedores();
        if (!valor || valor.dinamica || !conCompose || valor.texto !== nombre) {
          bloquea(`docker compose -p solo se permite con el proyecto de este entorno (${conCompose ? nombre : 'sin compose de magents'}); otro nombre actuaría sobre los contenedores de otro proyecto`);
        }
      } else if (/^(--profile|--ansi|--parallel|--progress)$/.test(a.texto)) {
        i += 1;
      } else if (!a.texto.startsWith('-')) {
        break;
      }
    }
    const sub = argumentos[i]?.texto;
    const resto = argumentos.slice(i + 1);
    if (estable && !/^(ps|logs|port|config|images|version)$/.test(sub || '')) {
      bloquea(`docker compose ${sub || ''} sobre la versión estable: solo se maneja con .magents/scripts/estable.sh`);
    }
    if ((sub === 'down' || sub === 'rm') && resto.some((a) => /^(-v|--volumes|-[a-z]*v[a-z]*)$/.test(a.texto))) {
      bloquea('borrar los volúmenes de este entorno solo se hace con .magents/scripts/reiniciar-bd.sh');
    }
    if (sub === 'run') this.dockerRun(resto);
    if (sub === 'run' || sub === 'exec') this.comandoEnContenedor('compose', resto);
    if (sub === 'cp') {
      for (const a of resto) {
        if (!a.texto.startsWith('-') && !/^[^/]+:/.test(a.texto)) {
          this.comprobarDinamica(a, 'docker compose cp');
          this.comprobarEscritura(a.texto);
        }
      }
      this.copiaAContenedor(resto[resto.length - 1]);
    }
  }

  dockerRun(argumentos) {
    for (let i = 0; i < argumentos.length; i += 1) {
      const a = argumentos[i];
      if (a.texto === '--privileged') bloquea('docker run --privileged no está permitido');
      let valor = null;
      const pegado = a.texto.match(/^(?:--volume|--mount)=(.*)$/);
      if (pegado) {
        valor = { ...a, texto: pegado[1] };
      } else if (/^(-v|--volume|--mount)$/.test(a.texto) && argumentos[i + 1]) {
        valor = argumentos[i + 1];
        i += 1;
      } else if (!a.texto.startsWith('-') && !argumentos[i - 1]?.texto.startsWith('-')) {
        break; // A partir de la imagen, los argumentos son del contenedor.
      }
      if (!valor) continue;
      if (valor.dinamica) bloquea('docker run con un montaje calculado no se puede verificar; usa $PWD o la ruta exacta');
      const fuente = valor.texto.includes('source=') || valor.texto.includes('src=')
        ? (valor.texto.match(/(?:source|src)=([^,]+)/) || [])[1]
        : valor.texto.split(':')[0];
      if (fuente && /[/.~]/.test(fuente[0])) {
        const ruta = this.resolver(fuente);
        if (!this.dentro(ruta)) bloquea(`docker run monta ${ruta}, fuera de la raíz del proyecto`);
      }
    }
  }
}

function leerAutorizadas(raiz) {
  let contenido = '';
  try {
    contenido = fs.readFileSync(path.join(raiz, ARCHIVO_RUTAS), 'utf8');
  } catch {
    return [];
  }
  return contenido.split('\n').map((l) => l.trim()).filter((l) => l && !l.startsWith('#') && path.isAbsolute(l)).map(real);
}

function revisarHerramienta(entrada, raiz, soloMagents, subagente) {
  const cwd = real(entrada.cwd || raiz);
  const analizador = new Analizador(raiz, cwd, leerAutorizadas(raiz), soloMagents, subagente);
  const datos = entrada.tool_input || {};
  const herramienta = entrada.tool_name || '';
  if (herramienta === 'Bash') {
    analizador.analizar(String(datos.command || ''));
  } else if (herramienta === 'Edit' || herramienta === 'Write' || herramienta === 'NotebookEdit') {
    analizador.comprobarEscritura(String(datos.file_path || datos.notebook_path || ''));
  } else if (herramienta === 'Glob') {
    // El patrón se resuelve desde path, o desde el directorio actual: lo anterior al primer comodín dice dónde busca.
    const base = path.resolve(cwd, String(datos.path || '.'));
    const patron = String(datos.pattern || '');
    const fijo = patron.replace(/[*?[{].*$/, '');
    analizador.comprobarLectura(base);
    analizador.comprobarLectura(path.resolve(real(base), fijo || '.'));
    if (patron.slice(fijo.length).includes('..')) bloquea('un patrón con .. después de un comodín no se puede verificar');
  } else {
    for (const [clave, valor] of Object.entries(datos)) {
      // saveTo (capturas del MCP de Firefox) escribe un archivo: se comprueba como escritura.
      if (clave === 'saveTo' && typeof valor === 'string' && valor !== '') {
        analizador.comprobarEscritura(valor);
        continue;
      }
      if (typeof valor === 'string' && /path|file/i.test(clave) && valor !== '') {
        if (/^(http|https):/.test(valor)) continue;
        analizador.comprobarLectura(valor.replace(/^file:\/\//, ''));
      }
      if (clave === 'url' && typeof valor === 'string' && valor.startsWith('file://')) analizador.comprobarLectura(valor.slice(7));
    }
  }
}

function principal() {
  const crudo = fs.readFileSync(0, 'utf8');
  const entrada = JSON.parse(crudo);
  const raizTexto = process.env.CLAUDE_PROJECT_DIR;
  if (!raizTexto) throw new Error('falta CLAUDE_PROJECT_DIR');
  const modo = process.argv[2] || '';
  if (modo && modo !== 'solo-magents' && modo !== 'subagente') throw new Error(`modo desconocido: ${modo}`);
  try {
    revisarHerramienta(entrada, real(raizTexto), modo === 'solo-magents', modo !== '');
  } catch (error) {
    if (!(error instanceof Bloqueo)) throw error;
    const salida = error.sinAlternativa
      ? 'No lo intentes por otra vía: si de verdad hace falta, indícalo en tu informe sin ejecutarlo.'
      : 'No lo intentes por otra vía. Si de verdad hace falta, termina con VEREDICTO: BLOQUEADO indicando la ruta y el motivo, o si es un comando dentro del proyecto, reescríbelo con rutas exactas.';
    console.log(JSON.stringify({
      hookSpecificOutput: {
        hookEventName: 'PreToolUse',
        permissionDecision: 'deny',
        permissionDecisionReason: `magents: ${error.message}. ${salida}`,
      },
    }));
  }
}

try {
  principal();
} catch (error) {
  // Ante un fallo del propio hook, se bloquea.
  console.error(`magents: no se ha podido verificar la orden: ${error.message}`);
  process.exit(2);
}
