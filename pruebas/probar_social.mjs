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
async function pagina({fallar = false, prueba = "prueba-1"} = {}) {
  const nodos = new Nodo(), ventana = new Nodo(), cambios = [], peticiones = [];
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
  id("form-ingreso")[Symbol.iterator] = function* () {};
  id("editor-perfil").content = {firstElementChild: new Nodo()};
  globalThis.fetch = async (url, {headers, body}) => {
    const ruta = url.slice(5), cabecera = headers["X-Pamplona-Session"];
    peticiones.push([ruta, cabecera]);
    origen.antesDeEnviar(ruta);
    const autorizado = cabecera === `prueba-${origen.cookie}`;
    let estado = 200, datos = {};
    if (ruta === "autenticacion/ingreso") datos = {usuario: persona(origen.cookie), prueba_sesion: `prueba-${origen.cookie}`};
    else if (ruta === "autenticacion/salir") origen.cookie = 0;
    else if (!autorizado) { estado = 401; datos = {error: "Inicia sesión para continuar."}; }
    else if (ruta === "autenticacion/sesion") datos = {usuario: persona(origen.cookie)};
    else if (ruta === "recomendaciones" && fallar) { estado = 500; datos = {error: "Error de recomendaciones."}; }
    else if (ruta === "recomendaciones") datos = {recomendaciones: []};
    else if (ruta === "solicitudes") datos = {solicitudes: []};
    else if (ruta.startsWith("personas?")) datos = {personas: []};
    else if (ruta.startsWith("perfil?")) datos = {perfil: {...persona(origen.cookie), conexion: "propia", amigos: [], amigos_publicos: true}};
    else if (ruta === "perfil/editar") cambios.push([origen.cookie, JSON.parse(body)]);
    await origen.antesDeResponder(ruta);
    return {ok: estado === 200, status: estado, json: async () => datos};
  };
  await import(`${process.env.CLIENTE_SOCIAL ?? new URL("../frontend/src/cliente_api.js", import.meta.url)}?${++paginas}`);
  return {id, perfil, contenido, cambios, peticiones, origen,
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
