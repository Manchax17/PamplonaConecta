import assert from "node:assert/strict";
import {setImmediate as avanzar} from "node:timers/promises";
import test from "node:test";

class Nodo {
  hijos = [];
  eventos = {};
  addEventListener(tipo, accion) { this.eventos[tipo] = accion; }
  emitir(tipo, datos = {}) { return this.eventos[tipo]?.({preventDefault() {}, ...datos}); }
  append(...hijos) { this.hijos.push(...hijos); }
  replaceChildren(...hijos) { this.hijos = hijos; }
  querySelector(tag) { return this[tag] ??= new Nodo(); }
  setAttribute() {}
  getAttribute() { return "panel-ingreso"; }
  focus() {}
  reset() {}
  close() { this.open = false; }
  showModal() { this.open = true; }
  get isConnected() { return true; }
  cloneNode() { return Object.assign(new Nodo(), {elements: {biografia: {}, amigos_publicos: {}}}); }
}

let paginas = 0;
async function pagina({fallar = false, prueba = "prueba-1", visitante = false, restringido = false, fichas} = {}) {
  const nodos = new Nodo(), ventana = new Nodo(), cambios = [], peticiones = [], moderacion = [];
  const aviso = restringido ? {aviso_restriccion: {total_reportes: 5}} : {};
  const clave = "pamplona_prueba_sesion";
  const id = (nombre) => nodos.querySelector(nombre);
  const perfil = id("dialogo-perfil"), contenido = perfil.querySelector("div");
  const persona = (cuenta) => ({id: cuenta, nombre: `Cuenta ${cuenta}`});
  const origen = {cookie: 1, antesDeEnviar() {}, antesDeResponder() {}};
  const storage = {getItem: () => prueba, setItem: (_, valor) => { prueba = valor; }, removeItem: () => { prueba = null; }};
  Object.assign(globalThis, {location: {pathname: "/"}, localStorage: storage, FormData: Map,
    addEventListener: ventana.addEventListener.bind(ventana), document: {
      querySelector: (selector) => id(selector.slice(1)), querySelectorAll: () => [id("tab-ingreso")],
      getElementById: id, createElement: () => new Nodo(),
    }});
  id("form-personas").elements = {q: {value: "  Cuenta  "}};
  id("form-mensaje").elements = {texto: {value: ""}};
  id("form-ingreso")[Symbol.iterator] = function* () {};
  id("editor-perfil").content = {firstElementChild: new Nodo()};
  id("formato-reporte").content = {firstElementChild: {cloneNode() {
    return Object.assign(new Nodo(), {elements: {motivo: {value: "spam"}, comentario: {value: "Borrador privado"}}});
  }}};
  globalThis.fetch = async (url, {headers, body}) => {
    const ruta = url.slice(5), cabecera = headers["X-Pamplona-Session"];
    peticiones.push([ruta, cabecera]);
    origen.antesDeEnviar(ruta);
    const autorizado = cabecera === `prueba-${origen.cookie}`;
    let estado = 200, datos = {};
    if (ruta === "autenticacion/ingreso") datos = {usuario: persona(origen.cookie), prueba_sesion: `prueba-${origen.cookie}`, ...aviso};
    else if (ruta === "autenticacion/salir") origen.cookie = 0;
    else if (!autorizado) { estado = 401; datos = {error: "Inicia sesión para continuar."}; }
    else if (ruta === "autenticacion/sesion") datos = {usuario: persona(origen.cookie), ...aviso};
    else if (ruta === "recomendaciones" && fallar) { estado = 500; datos = {error: "Error de recomendaciones."}; }
    else if (ruta === "recomendaciones") datos = {recomendaciones: fichas ?? (visitante && !moderacion.length ? [persona(4)] : [])};
    else if (ruta === "solicitudes") datos = {solicitudes: []};
    else if (ruta === "mensajes") datos = {conversaciones: [], total_spam: 0};
    else if (ruta.startsWith("personas?")) datos = {personas: visitante ? [persona(4)] : []};
    else if (ruta.startsWith("mensajes/hilo?")) datos = {persona: persona(4), bandeja: "principal", mensajes: []};
    else if (ruta.startsWith("perfil?")) {
      const cuenta = Number(ruta.split("=")[1]);
      const ajeno = cuenta !== origen.cookie;
      const amigosComunes = fichas?.find((ficha) => ficha.id === cuenta)?.amigos_en_comun ?? [];
      datos = {perfil: {...persona(cuenta), conexion: ajeno ? "ninguna" : "propia", amigos: [],
        amigos_en_comun: amigosComunes, total_amigos_en_comun: amigosComunes.length,
        amigos_publicos: true, restringido: ajeno && restringido}};
    } else if (ruta === "perfil/editar") cambios.push([origen.cookie, JSON.parse(body)]);
    else if (ruta === "reportes" || ruta === "ocultamientos") moderacion.push([ruta, JSON.parse(body)]);
    await origen.antesDeResponder(ruta);
    return {ok: estado === 200, status: estado, json: async () => datos};
  };
  await import(`${process.env.CLIENTE_SOCIAL ?? new URL("../frontend/src/cliente_api.js", import.meta.url)}?${++paginas}`);
  return {id, perfil, contenido, cambios, peticiones, origen, moderacion,
    rotar() { origen.cookie = 2; storage.setItem(clave, "prueba-2"); },
    notificar() { ventana.emitir("storage", {key: clave, storageArea: storage}); }};
}

async function editor({id, contenido}) {
  id("mi-perfil").emitir("click");
  await avanzar();
  return contenido.hijos.find((nodo) => nodo.elements);
}

for (const momento of ["antes de notificar", "durante fetch", "al notificar"]) {
  test(`el editor se descarta si la sesión cambia ${momento}`, async () => {
    const p = await pagina(), formulario = await editor(p);
    formulario.elements.biografia.value = "Borrador de la cuenta 1";
    if (momento === "durante fetch") p.origen.antesDeEnviar = (ruta) => { if (ruta === "perfil/editar") p.rotar(); };
    else p.rotar();
    if (momento === "al notificar") p.notificar();
    formulario.emitir("submit");
    await avanzar();
    assert.deepEqual(p.cambios, []);
    assert.deepEqual(p.peticiones.filter(([ruta]) => ruta === "perfil/editar").map(([, prueba]) => prueba),
      momento === "durante fetch" ? ["prueba-1"] : []);
    assert.equal(p.perfil.open, false);
    assert.deepEqual(p.contenido.hijos, []);
  });
}

test("una lectura pendiente no restaura el editor de la sesión anterior", async () => {
  const p = await pagina();
  let resolver;
  p.origen.antesDeResponder = (ruta) => ruta.startsWith("perfil?") && new Promise((r) => { resolver = r; });
  p.id("mi-perfil").emitir("click");
  p.rotar();
  resolver();
  await avanzar();
  assert.equal(p.perfil.open, false);
  assert.deepEqual(p.contenido.hijos, []);
});

test("el fallo de recomendaciones indica una acción en su propia sección", async () => {
  const p = await pagina({fallar: true});
  assert.equal(p.id("estado").textContent, "Error de recomendaciones. Recarga la página para volver a cargar las recomendaciones.");
  assert.equal(p.id("estado-solicitudes").textContent, "No tienes solicitudes pendientes.");
});

test("flujos existentes: abrir, buscar, guardar, salir e ingresar", async () => {
  const p = await pagina();
  const formulario = await editor(p);
  assert.equal(p.id("usuario").textContent, "Cuenta 1");
  p.id("form-personas").emitir("submit");
  formulario.elements.biografia.value = "Mi perfil";
  formulario.emitir("submit");
  await avanzar();
  assert.equal(p.id("estado-busqueda").textContent, "No encontramos personas.");
  assert.equal(p.contenido.hijos[0].textContent, "Perfil guardado.");
  assert.deepEqual(p.cambios, [[1, {biografia: "Mi perfil", amigos_publicos: true}]]);
  await p.id("salir").emitir("click", {currentTarget: p.id("salir")});
  assert.equal(p.id("estado-cuenta").textContent, "Sesión cerrada.");
  p.origen.cookie = 2;
  await p.id("form-ingreso").emitir("submit", {currentTarget: p.id("form-ingreso")});
  assert.equal(p.id("usuario").textContent, "Cuenta 2");
});

async function abrirPerfilAjeno(p) {
  const tarjeta = p.id("recomendaciones").hijos[0];
  tarjeta.hijos.at(-1).hijos[0].emitir("click");
  await avanzar();
}

test("las recomendaciones de red extendida explican sin ofrecer puentes inexistentes", async () => {
  const p = await pagina({fichas: [
    {id: 4, nombre: "Cuenta 4", grado: 2, razon_social: "1 amigo en común y comparten Economía",
      total_amigos_en_comun: 1, amigos_en_comun: [{id: 2, nombre: "Cuenta 2"}]},
    {id: 6, nombre: "Cuenta 6", grado: 3, razon_social: "Conexión de tercer grado",
      total_amigos_en_comun: 0, amigos_en_comun: []},
  ]});
  const [cercana, extendida] = p.id("recomendaciones").hijos;
  assert.ok(extendida.hijos.some((n) => n.textContent === "Red extendida · Conexión de tercer grado"));
  assert.ok(cercana.hijos.some((n) => n.textContent === "1 amigo en común y comparten Economía"));
  assert.deepEqual(extendida.hijos.at(-1).hijos.map((n) => n.textContent), ["Ver perfil"]);
  const [perfil, expandir] = cercana.hijos.at(-1).hijos;
  assert.equal(perfil.textContent, "Ver perfil");
  assert.equal(expandir.textContent, "1 amigo en común");
  expandir.emitir("click");
  await avanzar();
  assert.deepEqual(p.id("dialogo-amigos").querySelector("div").hijos.at(-1).hijos.map((n) => n.textContent), ["Cuenta 2"]);

  extendida.hijos.at(-1).hijos[0].emitir("click");
  await avanzar();
  assert.equal(p.perfil.open, true);
  assert.ok(p.contenido.hijos.some((n) => n.textContent === "Conectar"));
  p.contenido.hijos.find((n) => n.textContent === "Reportar usuario").emitir("click");
  assert.equal(p.id("dialogo-reporte").open, true);
  assert.deepEqual(p.peticiones.filter(([ruta]) => ruta.startsWith("perfil?")), [
    ["perfil?id=4", "prueba-1"], ["perfil?id=6", "prueba-1"],
  ]);
});

test("desde la búsqueda se abre el primer hilo y un borrador obsoleto no se envía", async () => {
  const p = await pagina({visitante: true});
  p.id("form-personas").emitir("submit");
  await avanzar();
  p.id("personas").hijos[0].hijos.at(-1).hijos[0].emitir("click");
  await avanzar();
  p.contenido.hijos.find((n) => n.textContent === "Enviar mensaje").emitir("click");
  await avanzar();
  assert.equal(p.perfil.open, false);
  assert.equal(p.id("nombre-conversacion").textContent, "Cuenta 4");
  const form = p.id("form-mensaje");
  assert.equal(form.hidden, false);
  form.elements.texto.value = "Borrador de la cuenta 1";
  p.rotar();
  await form.emitir("submit");
  assert.deepEqual(p.peticiones.filter(([ruta]) => ruta.startsWith("mensajes/")), [
    ["mensajes/hilo?id=4", "prueba-1"],
  ]);
  assert.equal(form.hidden, true);
});

async function formularioReporte(p) {
  await abrirPerfilAjeno(p);
  p.contenido.hijos.find((n) => n.textContent === "Reportar usuario").emitir("click");
  return p.id("dialogo-reporte").querySelector("div").hijos.find((n) => n.elements);
}

for (const [motivo, esperado] of [
  ["spam", ["reportes", {destinatario_id: 4, motivo: "spam", comentario: "Borrador privado"}]],
  ["ocultar", ["ocultamientos", {destinatario_id: 4}]],
  ["sesion nueva", null],
]) {
  test(`el formulario de moderación separa la acción: ${motivo}`, async () => {
    const p = await pagina({visitante: true});
    const form = await formularioReporte(p);
    assert.equal(p.id("dialogo-reporte").open, true);
    if (!esperado) p.rotar();
    else form.elements.motivo.value = motivo;
    form.emitir("change");
    form.emitir("submit");
    await avanzar();
    assert.deepEqual(p.moderacion, esperado ? [esperado] : []);
    assert.deepEqual(p.peticiones.filter(([ruta]) => ["reportes", "ocultamientos"].includes(ruta)),
      esperado ? [[esperado[0], "prueba-1"]] : []);
    assert.equal(p.id("dialogo-reporte").open, false);
    assert.equal(p.id("recomendaciones").hijos.length, 0);
  });
}

test("aviso privado al restaurar la sesión e ingresar, y aviso neutro en otro perfil", async () => {
  const p = await pagina({visitante: true, restringido: true});
  assert.equal(p.id("dialogo-aviso").open, true);
  assert.match(p.id("detalle-aviso").textContent, /5 reportes/);
  p.id("dialogo-aviso").close();
  await abrirPerfilAjeno(p);
  assert.ok(p.contenido.hijos.some((n) => n.textContent === "Esta cuenta tiene restricciones activas."));
  await p.id("salir").emitir("click", {currentTarget: p.id("salir")});
  assert.equal(p.id("detalle-aviso").textContent, "");
  p.origen.cookie = 2;
  await p.id("form-ingreso").emitir("submit", {currentTarget: p.id("form-ingreso")});
  assert.equal(p.id("dialogo-aviso").open, true);
  assert.match(p.id("detalle-aviso").textContent, /5 reportes/);
});
