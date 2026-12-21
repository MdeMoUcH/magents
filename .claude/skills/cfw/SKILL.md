---
name: cfw
description: Reglas para trabajar en webs hechas con el framework CFW o que se migran a él, en cualquier fase de /tarea. Solo se instala en proyectos relacionados con CFW.
user-invocable: false
---

# Webs con CFW

CFW es un framework MVC en PHP. `cfw/general/` es el núcleo y `cfw/specific/` lo propio de cada web. Desde 2.0.0, cada clase y página sustituible del núcleo tiene una base `…CFW` con todo el código, y la web redefine solo lo que cambia heredando de ella. Esta skill se suma a la de tu fase; no la sustituye.

## Antes de empezar

1. Mira la versión en `cfw/general/VERSION` y en «CFW» de `.magents/proyecto.md`. Sin ese archivo, la web es «1.x». Cada web lleva su copia de CFW: lo que sepas de otra versión no vale si el código dice otra cosa.
2. En 2.0.0 o posterior, lee `DESARROLLO.md` de la raíz, que explica cómo se construye sobre CFW: esta skill solo dice qué mirar de él en cada fase. En 1.x, lee `README.md` y, de `cfw/general/class/`, las clases que toque la tarea.
3. Si el código y la documentación no coinciden, manda el código, y la diferencia va al informe.

## Si el proyecto es el propio CFW

Lo es si «CFW» de `.magents/proyecto.md` lo dice, o si `cfw/specific/` solo tiene los `index.php` de protección y no hay un remoto de git llamado `cfw`. Entonces el núcleo es el trabajo y cambian tres cosas:

- No valen «El núcleo no se toca», «Heredar, no copiar» ni «Mejoras para CFW» de «Reglas», ni la comprobación de que el núcleo no ha cambiado de «Revisión de código».
- Todo cambio se mira como lo recibirá un sitio al actualizar con `git merge`:
  - Si le obliga a tocar algo o cambia un comportamiento, va en `MIGRACION.md`, en el apartado «Sin publicar», encima del de la última versión; si no existe, se crea. El número lo pone el usuario al etiquetar, porque depende de si algo rompe («Numeración» de `MIGRACION.md`).
  - Una clave nueva de configuración va en «Claves nuevas de `config/config.ini`» de ese apartado, con su valor por defecto en `AppConf` o un aviso.
  - Un nombre nuevo de clase o de página del núcleo va en la lista de nombres reservados.
  - Si cambia cómo se construye sobre CFW, va en `DESARROLLO.md`.
  - Nada propio de un sitio entra en `cfw/specific/`.
- Un cambio que rompa a los sitios existentes es una duda para el usuario, porque decide el número de versión.

Lo demás de esta skill vale igual.

## Reglas

- **El núcleo no se toca.** En una web, ninguna tarea cambia lo que «Dónde va cada cosa» de `DESARROLLO.md` atribuye a CFW, salvo que la tarea sea actualizar CFW. En 2.0.0: `cfw/general/`, `cfw/includes.php`, `cfw/index.php`, `index.php`, `db.sql`, `css/cfw/`, `js/cfw/`, `img/cfw/` y la zona de CFW del `.htaccess` raíz (entre `# CFW: inicio` y `# CFW: fin`). En 1.x: `cfw/general/`, `cfw/includes.php`, `cfw/index.php` e `index.php`. Lo que haga falta va en `cfw/specific/` o en lo que adapta el sitio: `config/config.ini`, la zona del sitio del `.htaccess` (debajo de `# Reglas del sitio`) y los estáticos de `css/`, `js/` e `img/` fuera de sus carpetas `cfw/`.
- **Heredar, no copiar.** Para cambiar una clase, un ORM o una página de `general`, la web la declara en `cfw/specific/` heredando de su base (`class Page extends PageCFW`, `class users extends usersCFW`) y redefine solo lo que cambia (ver «Dónde va cada cosa» de `DESARROLLO.md`). Antes, mira si basta con una página nueva, unas claves en `specific/lang/` o una plantilla. Una copia entera solo cuando `DESARROLLO.md` lo indica, como en `PaginaAdmin` y `PaginaUsuario`. Cada copia que quede en la web, nueva o anterior, figura en «CFW» de `proyecto.md` con el motivo, porque no recibe las correcciones de CFW. Si encuentras una que no está, va al informe.
- **Mejoras para CFW.** Lo que serviría a cualquier web, o un fallo del núcleo, no se arregla en la web: va a «Fuera de alcance» o a «Preexistentes» de tu informe con la marca «Para CFW», y el `documentador` lo pasa a `.magents/deuda.md` con tipo «cfw». Si el fallo impide la tarea, es una duda para el usuario.
- **Protecciones.** No des por hecha ninguna protección del framework: compruébala en el código de esta web. Que una URL empiece por `/admin/` no protege nada. Una clase de la web que redefine un método sin `parent::` puede perder la protección que la base daba (ver «Cuándo llamar a `parent::`» de `DESARROLLO.md`).

## Qué mirar en cada fase

- **Preparación** (`/preparar`): mira en `AppConf` (en 2.0.0, `AppConfCFW`) dónde lee esta web la configuración.
  - **2.0.0 o posterior** (`config/` y `data/` en la raíz): `config/` se monta entera en solo lectura (`:ro`). Encima, también en solo lectura, va la configuración del entorno (`db.*`, `urlbase`, `desarrollo`…) sobre `config/config-servidor.ini`, la de cada servidor, que no se versiona; no sobre `config/config.ini`, que es del sitio. Así el usuario del contenedor no puede escribir en `config/` y `AppConf` no deja en cada petición la línea `CFW:` de permisos. `config/config-servidor.ini` no existe en el proyecto y Docker lo crearía como root: `.magents/scripts/antes-de-iniciar.sh` lo crea vacío antes de arrancar.
  - **1.x** (solo `cfw/config.ini`): la configuración del entorno va sobre ese archivo.
  - **Base de datos, en 2.0.0 o posterior**: `db.sql` solo es el esquema de CFW, y las tablas y cambios del sitio están en `cfw/specific/sql/` (`001-<descripción>.sql`…, «Datos» de `DESARROLLO.md`). Una BD nueva carga `db.sql` y después todos esos archivos, en orden de número. Con el volcado del usuario, no se aplican: el volcado ya los tiene, y cuáles faltan es una duda para él, porque CFW no lleva la cuenta.
  - **Subcarpeta**: si en producción la web va en una subcarpeta (`/blog/`), propón servirla en el entorno en la misma ruta: el proyecto montado en `/var/www/html/blog`, con `urlbase` con esa ruta y, debajo de `# Reglas del sitio`, el `ErrorDocument` propio que pide «Instalación en una subcarpeta» de `INSTALACION.md`. Servida en la raíz, las URL con `/` absoluta que fallarían allí no fallan en el entorno: si el usuario lo prefiere así, anótalo en `proyecto.md`.
  - En los dos casos: `pathbase` no hace falta. Las carpetas donde escribe la web (`data/` y las de subidas) deben poder escribirse con el usuario del contenedor. Lo que las pruebas tengan que limpiar ahí, como `data/intentos`, lo pone el usuario en `.magents/rutas-autorizadas.txt`, que solo edita él.
- **Triaje**:
  - En qué carpeta va cada cambio, y si una página, plantilla, texto o método del `Orm` ya lo resuelve.
  - Si un archivo de `specific` implicado hereda de su base o es una copia entera, que no recibirá el cambio del núcleo.
  - Qué idiomas tiene la web, para los textos nuevos.
  - Si la URL nueva necesita regla en el `.htaccess`: anclada (`^contacto/?$`), sin `/` inicial en el destino (`index.php?uno=contacto`) y en la zona del sitio, debajo de `# Reglas del sitio`. No puede cambiar `/admin/...`, `/login`, `/404/` ni `index.php`, porque las reglas de CFW terminan antes con `[END]`: para eso se redefine la página en `cfw/specific/pages/`. Una restricción de acceso va con `Require`, no con `RewriteRule` (ver el `.htaccess` en «Archivos que revisar a mano» de `MIGRACION.md`).
  - Un cambio de esquema es un archivo nuevo en `cfw/specific/sql/`, con el número siguiente; nunca un cambio en `db.sql`.
  - El CSS y el JS propios van en `css/sitio.css` y `js/sitio.js`, o en otro archivo fuera de `*/cfw/` cargado con `add_include`.
  - Que ninguna clase o página nueva use un nombre reservado (lista en `MIGRACION.md`).
  - Si la página nueva necesita sesión, que el plan la marque con `PaginaUsuario` o `PaginaAdmin` (ver «Páginas» de `DESARROLLO.md`).
  - Una clave de configuración nueva: dónde va y con qué prefijo («Configuración» de `DESARROLLO.md`).
- **Desarrollo**: sigue «Trampas frecuentes» de `DESARROLLO.md`, y en especial:
  - La clase de cada página declarada en su propio archivo de `pages/`, con el nombre del archivo.
  - `parent::__construct()` y los demás `parent::` que indica «Cuándo llamar a `parent::`».
  - Los textos en los `.ini` de todos los idiomas.
  - Los datos escapados según el contexto en que se pintan, como indica «Plantillas»: `escapar()` en texto y en atributos entre comillas; las URL, además, validadas por su esquema; nada en atributos de evento ni en `style`; `json_js()` sin comillas dentro de un `<script>`.
  - Los campos de `Form` buscados desde JS o CSS por `name` y no por id («Ids de `Form`»).
  - La sintaxis de `.ini` que admite la configuración («Configuración»).
  - El `require_once` de lo nuevo, o su carga en `cfw/specific/includes.php`, que solo declara y carga: sin salida y sin usar la sesión, la configuración ni la BD al cargarse («Dónde va cada cosa»).
  - Ninguna URL con `/` absoluta en plantillas, `css/sitio.css` ni `js/sitio.js`: `{urlbase}`, `url()` relativa al CSS, la URL en un atributo `data-*` para el JS y las cookies con `rutaCookie()` («URL en una subcarpeta»).
  - `js/sitio.js` no usa jQuery, que solo se carga en `/login`, y espera a `DOMContentLoaded`.
  - Un `fetch` propio a una página con sesión envía `X-Requested-With: XMLHttpRequest` y trata el 401, como `tabla.js` («Páginas»).
  - En `cfw/specific/sql/`, nada de contraseñas reales: se versiona.
- **Revisión de código**: además de lo habitual:
  - Que nada del núcleo haya cambiado: `git diff --stat <commit base> -- cfw/general cfw/includes.php cfw/index.php index.php db.sql css/cfw js/cfw img/cfw`, y en `git diff <commit base> -- .htaccess`, nada entre `# CFW: inicio` y `# CFW: fin`. En un encargo, lo mismo en los bloques de esas rutas de `informes/cambios.diff`.
  - Las URL con `/` absoluta en lo nuevo (por ejemplo, `href="/`, `src="/`, `url(/`, `Location: /`): fallan en una subcarpeta, y en un entorno servido en la raíz no se ven.
  - Que lo nuevo en `specific` herede de su base en vez de copiarla.
  - Que no use nombres reservados.
  - Cada trampa de `DESARROLLO.md` sobre el diff.
- **Revisión de seguridad**: en cada página nueva o cambiada:
  - Quién puede llegar a cada método público. También son accesibles por URL los de sus clases intermedias, como un método público nuevo del `AdminHelper` de la web en todas las páginas que heredan de él.
  - Si el constructor llama a `parent::__construct()` y a `exigirUsuario()` o `exigirAdmin()`, y si la página implementa `PaginaUsuario` o `PaginaAdmin` cuando lo necesita (`index.php` comprueba la revalidación de las que lo implementan).
  - Si una redefinición sin `parent::` pierde una protección, como el límite de intentos de `login::init` y `cuenta::init`.
  - Si lo que cambia datos exige POST.
  - Si una regla nueva de la zona del sitio del `.htaccess` intenta restringir el acceso con `RewriteRule`: no cubre `/admin/...`, `/login`, `/404/` ni `index.php`, por el `[END]` de las de CFW.
  - Qué columnas puede escribir un `insert` o `update` con datos de la petición.
  - Cada valor asignado a una plantilla sin escapar según su contexto («Plantillas» de `DESARROLLO.md`): `escapar()` no basta en una URL (`javascript:`), en un atributo sin comillas, en un atributo de evento ni dentro de un `<script>`. `Orm::filtro()` codifica al guardar, pero no protege lo que se pinta sin pasar por la BD ni lo que se guardó por otra vía.
- **Pruebas**:
  - Con sesión de administrador, de usuario normal y sin sesión en lo que tenga permisos.
  - Un POST sin `csrf` en cada formulario nuevo.
  - Una página de prueba va en `cfw/specific/pages/magents_sonda_<algo>.php`, con `class magents_sonda_<algo>`, y se abre en `/admin/magents_sonda_<algo>` o en `index.php?uno=magents_sonda_<algo>`, sin tocar el `.htaccess`. La crea y la borra `probador`.
  - En una tabla nueva o cambiada que use `tabla.js` (`sortable`, `editable`): ordenar, editar en la celda si la tiene, y la vista móvil, porque una tabla ancha puede quedar ilegible (`tabla_desplazable`, «Páginas» de `DESARROLLO.md`).
  - Para iniciar sesión sin navegador, sigue lo que indique `proyecto.md`: la contraseña viaja cifrada. Un login con una contraseña en md5 la convierte a `password_hash` en la BD de pruebas.

## Actualizar CFW o migrar una web a CFW

Si la tarea es llevar una web a la versión actual de CFW, sea desde un CFW anterior o desde PHP sin framework, lee `.claude/skills/cfw/migracion.md`.
