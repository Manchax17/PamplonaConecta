import assert from "node:assert/strict";
import {setImmediate as avanzar} from "node:timers/promises";
import test from "node:test";
import {crearMensajes} from "../frontend/src/mensajes.js";

class Nodo {
  hijos = [];
  eventos = {};
  atributos = {};
  textContent = "";
  value = "";
  addEventListener(tipo, accion) { this.eventos[tipo] = accion; }
  emitir(tipo, datos = {}) { return this.eventos[tipo]?.({preventDefault() {}, ...datos}); }
  append(...hijos) { this.hijos.push(...hijos); }
  replaceChildren(...hijos) { this.hijos = hijos; }
  querySelector(tag) { return this[tag] ??= new Nodo(); }
  setAttribute(nombre, valor) { this.atributos[nombre] = valor; }
  focus() { this.enfocado = true; }
  click() { this.emitir("click"); }
  reset() { this.elements.texto.value = ""; }
}

const ana = {id: 2, nombre: "Ana Torres"};
const carlos = {id: 4, nombre: "Carlos Gómez"};
const natalia = {id: 5, nombre: "Natalia Castro"};
const textoAjeno = "<b>texto literal</b>";

function pagina() {
  const raiz = new Nodo(), id = (nombre) => raiz.querySelector(nombre);
  const formulario = id("form-mensaje");
  formulario.elements = {texto: new Nodo()};
  const contactos = [{persona: ana, bandeja: "principal", ultimo_texto: "Hola"},
    {persona: carlos, bandeja: "spam", ultimo_texto: textoAjeno}];
  const peticiones = [], perfiles = [], mensajes = [];
  const contexto = {};
  let sesion = contexto;
  let demorar = async () => {};
  const operar = async (estado, accion, _, solicitado) => {
    if (!solicitado || solicitado !== sesion) return;
    try {
      await accion(async (ruta, datos) => {
        peticiones.push([ruta, datos, solicitado]);
        if (datos) mensajes.push({id: 2, texto: datos.texto, propio: true, enviado_en: 100});
        await demorar(ruta);
        if (solicitado !== sesion) throw new Error("Sesión obsoleta");
        if (ruta === "mensajes") return {conversaciones: contactos, total_spam: contactos.filter(c => c.bandeja === "spam").length};
        if (datos) return {mensaje_id: 2};
        const persona = [ana, carlos, natalia].find(p => ruta.endsWith(`=${p.id}`));
        const bandeja = contactos.find(c => c.persona === persona)?.bandeja ?? "principal";
        return {persona, bandeja, hay_anteriores: false, mensajes: persona === carlos ?
          [{id: 1, texto: textoAjeno, propio: false, enviado_en: 99}, ...mensajes] : []};
      });
    } catch (error) {
      if (solicitado === sesion) estado.textContent = error.message;
    }
  };
  globalThis.document = {getElementById: id, createElement: () => new Nodo()};
  const bandeja = crearMensajes(operar, (destino) => perfiles.push(destino));
  return {id, formulario, bandeja, contexto, contactos, peticiones, perfiles,
    cambiarSesion(nuevo) { sesion = nuevo; bandeja.mostrarSesion(nuevo); },
    esperar(filtro) {
      let resolver;
      const espera = new Promise(r => { resolver = r; });
      demorar = (ruta) => filtro(ruta) && espera;
      return resolver;
    }};
}

const texto = (nodo) => [nodo.textContent, ...nodo.hijos.map(texto)].join(" ");
const abrirPrimero = (p) => p.id("lista-mensajes").hijos[0].hijos[0].emitir("click");

test("tabs, filtro, aviso, perfil del contacto, enviar y reubicar sin perder el historial", async () => {
  const p = pagina();
  await p.bandeja.mostrarSesion(p.contexto);
  assert.equal(p.id("tab-mensajes").atributos["aria-selected"], "true");
  assert.equal(p.id("total-spam").textContent, "1");
  assert.match(texto(p.id("lista-mensajes")), /Ana Torres/);
  p.id("tab-mensajes").emitir("keydown", {key: "ArrowRight"});
  assert.equal(p.id("tab-spam").enfocado, true);
  assert.equal(p.id("tab-spam").atributos["aria-selected"], "true");
  assert.doesNotMatch(texto(p.id("lista-mensajes")), /Ana Torres/);
  p.id("filtro-mensajes").value = "ana";
  p.id("filtro-mensajes").emitir("input");
  assert.equal(p.id("lista-mensajes").hijos.length, 0);
  p.id("filtro-mensajes").value = "GÓMEZ";
  p.id("filtro-mensajes").emitir("input");
  abrirPrimero(p);
  await avanzar();
  assert.equal(p.id("aviso-spam").hidden, false);
  assert.match(texto(p.id("historial-mensajes")), /<b>texto literal<\/b>/);
  p.id("perfil-mensaje").emitir("click");
  assert.deepEqual(p.perfiles, [4]);

  p.formulario.elements.texto.value = "Borrador";
  p.formulario.emitir("input");
  p.formulario.emitir("submit");
  await avanzar();
  assert.equal(p.formulario.elements.texto.value, "");
  assert.match(texto(p.id("historial-mensajes")), /Borrador/);
  assert.deepEqual(p.peticiones.filter(([, datos]) => datos).map(([, datos]) => datos),
    [{destinatario_id: 4, texto: "Borrador"}]);
  p.contactos[1].bandeja = "principal";
  p.id("actualizar-mensajes").emitir("click");
  await avanzar();
  assert.equal(p.id("total-spam").textContent, "0");
  assert.equal(p.id("tab-mensajes").atributos["aria-selected"], "true");
  assert.equal(p.id("aviso-spam").hidden, true);
  p.id("tab-spam").emitir("click");
  p.id("tab-mensajes").emitir("click");
  abrirPrimero(p);
  await avanzar();
  assert.match(texto(p.id("historial-mensajes")), /texto literal.*Borrador/);
});

test("primer mensaje desde un perfil y descartar lecturas de otro contacto o sesión", async () => {
  const p = pagina();
  await p.bandeja.mostrarSesion(p.contexto);
  const resolver = p.esperar((ruta) => ruta === "mensajes/hilo?id=4");
  p.bandeja.abrir(carlos, p.contexto);
  await p.bandeja.abrir(natalia, p.contexto);
  resolver();
  await avanzar();
  assert.equal(p.id("nombre-conversacion").textContent, natalia.nombre);
  assert.doesNotMatch(texto(p.id("historial-mensajes")), /texto literal/);
  assert.equal(p.formulario.hidden, false);
  const fin = p.esperar((ruta) => ruta === "mensajes/enviar");
  p.formulario.elements.texto.value = "Privado";
  p.formulario.emitir("input");
  p.formulario.emitir("submit");
  p.cambiarSesion(null);
  p.formulario.emitir("submit");
  fin();
  await avanzar();
  assert.equal(p.formulario.hidden, true);
  assert.equal(p.formulario.elements.texto.value, "");
  assert.equal(p.id("historial-mensajes").hijos.length, 0);
  assert.deepEqual(p.peticiones.filter(([, datos]) => datos), [
    ["mensajes/enviar", {destinatario_id: 5, texto: "Privado"}, p.contexto]]);
});
