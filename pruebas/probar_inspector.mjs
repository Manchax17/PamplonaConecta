import assert from "node:assert/strict";
import {setImmediate as avanzar} from "node:timers/promises";
import test from "node:test";

class Nodo {
  hijos = [];
  eventos = {};
  atributos = {};
  append(...hijos) { this.hijos.push(...hijos); }
  replaceChildren(...hijos) { this.hijos = hijos; }
  addEventListener(tipo, accion) { this.eventos[tipo] = accion; }
  emitir(tipo, extra = {}) { return this.eventos[tipo]?.({preventDefault() {}, ...extra}); }
  setAttribute(k, v) { this.atributos[k] = String(v); }
  focus() { this.enfocado = true; }
}

const rama = (tipo, estado, hijos = []) => ({tipo, estado, hijos, meta: "dif(1, 4)", sustitucion: null});
const clausula = {...rama("clausula", "exito"), modulo: "motor_logico", predicado: "puente",
  aridad: 4, clausula: 1, linea: 14, cabeza: "puente(G, A, B, C)", sustitucion: "puente(grafo_visible, 1, 4, 2)"};
const caso = {espectador_id: 1, candidato_id: 4, veredicto: {recomendable: true,
  tarjeta: {grado: 2, puntaje: 24, afinidad: "alta"}}, traza: {truncada: false, rutas: [[1, 2, 4]],
  arbol: rama("consulta", "exito", [clausula, rama("sldnf", "exito", [rama("primitiva", "fallo")])])}};
const catalogo = {usuarios: [{id: 1, nombre: "María"}, {id: 2, nombre: "Ana"}, {id: 4, nombre: "Carlos"}],
  reglas: [{modulo: "motor_logico", predicado: "puente", aridad: 4, descripcion: "<b>Puente</b>"}], version_catalogo: 1};
const clave = "pamplona_prueba_sesion";
let paginas = 0;
async function pagina(prueba, responder = () => caso) {
  const nodos = new Map(), peticiones = [], ventana = new Nodo();
  const id = (nombre) => { if (!nodos.has(nombre)) nodos.set(nombre, new Nodo()); return nodos.get(nombre); };
  const casillas = [Object.assign(new Nodo(), {dataset: {campo: "enlaces_extra", valor: "pareja"}})];
  Object.assign(globalThis, {localStorage: {getItem(k) { assert.equal(k, clave); return prueba; }},
    addEventListener: ventana.addEventListener.bind(ventana), document: {
      getElementById: id, createElement: () => new Nodo(), createElementNS: () => new Nodo(),
      querySelectorAll: () => casillas,
    }, fetch: async (ruta, opciones) => {
      peticiones.push({ruta, ...opciones});
      const datos = ruta.endsWith("/reglas") ? catalogo : await responder(ruta);
      return {ok: !datos.error, status: datos.codigo ?? 200, json: async () => datos};
    }});
  id("controles").hidden = id("resultado").hidden = id("catalogo").hidden = id("inicio-sesion").hidden = true;
  await import(`../frontend/src/inspector.js?${++paginas}`);
  await avanzar();
  return {id, peticiones, casillas, rotar() { prueba = null; ventana.emitir("storage", {key: clave}); }};
}

const textos = (nodo) => [nodo.textContent, ...nodo.hijos.flatMap(textos)].filter(Boolean).join(" ");

test("sin prueba no consulta ni abre el laboratorio", async () => {
  const {id, peticiones} = await pagina(null);
  assert.deepEqual(peticiones, []);
  assert.equal(id("inicio-sesion").hidden, false);
  assert.equal(id("controles").hidden, true);
});

test("muestra catálogo y nodos reales; simula con ambas cabeceras y restablece vía GET", async () => {
  const {id, peticiones, casillas} = await pagina("prueba");
  assert.match(textos(id("reglas")), /<b>Puente<\/b>/);
  assert.match(id("veredicto").textContent, /24 puntos/);
  assert.match(textos(id("rutas")), /María .*Ana .*Carlos/);
  const opcion = id("arbol").hijos.find((nodo) => nodo.atributos.role === "button" && /Cláusula/.test(textos(nodo)));
  opcion.emitir("keydown", {key: "Enter"});
  assert.match(id("sustitucion").textContent, /puente\(grafo_visible, 1, 4, 2\)/);
  casillas[0].checked = true;
  await id("controles").emitir("submit");
  const envio = peticiones.at(-1);
  assert.equal(envio.ruta, "/api/diagnostico/simular");
  assert.equal(envio.credentials, "same-origin");
  assert.deepEqual(envio.headers, {"Content-Type": "application/json", "X-Pamplona-Request": "1", "X-Pamplona-Session": "prueba"});
  assert.deepEqual(JSON.parse(envio.body), {espectador_id: 1, candidato_id: 4,
    hipoteticos: {privados: [], restringidos: [], enlaces_extra: [[1, 4]], enlaces_eliminados: []}});
  await id("restablecer").emitir("click");
  assert.equal(casillas[0].checked, false);
  assert.equal(peticiones.at(-1).ruta, "/api/diagnostico/arbol?espectador_id=1&candidato_id=4");
});

test("rechaza el mismo participante y explica la hipótesis inválida sin dejar una traza antigua", async () => {
  const {id, peticiones, casillas} = await pagina("prueba", (ruta) => ruta.endsWith("/simular")
    ? {codigo: 400, error: "Petición inválida."} : caso);
  id("candidato").value = "1";
  await id("controles").emitir("submit");
  assert.equal(id("estado").textContent, "Selecciona dos personas ficticias distintas.");
  assert.equal(id("resultado").hidden, true);
  assert.equal(peticiones.length, 2);
  id("candidato").value = "2";
  casillas[0].checked = true;
  await id("controles").emitir("submit");
  assert.match(id("estado").textContent, /^HTTP 400: Petición inválida\. Comprueba que la amistad añadida no exista/);
  assert.equal(id("resultado").hidden, true);
});

test("ignora una respuesta anterior y revoca la vista al perder la prueba", async () => {
  let entregar;
  const nuevoCaso = {...caso, candidato_id: 2, veredicto: {recomendable: false, razon: "amistad_directa"}};
  const p = await pagina("prueba", (ruta) => ruta.endsWith("=4") ? new Promise((r) => { entregar = r; }) : nuevoCaso);
  p.id("candidato").value = "2";
  await p.id("controles").emitir("submit");
  entregar(caso);
  await avanzar();
  assert.equal(p.id("veredicto").textContent, "No recomendable: amistad directa.");
  assert.equal(p.peticiones[1].signal.aborted, true);
  p.rotar();
  assert.equal(p.id("resultado").hidden, true);
  assert.equal(p.id("catalogo").hidden, true);
  assert.equal(p.id("inicio-sesion").hidden, false);
});
