import {crearComunidad} from "./social.js";

const usuario = document.querySelector("#usuario");
const estadoCuenta = document.querySelector("#estado-cuenta");
const autenticacion = document.querySelector("#autenticacion");
const comunidad = document.querySelector("#comunidad");
const cuenta = document.querySelector("#cuenta-activa");
const ingreso = document.querySelector("#form-ingreso");
const registro = document.querySelector("#form-registro");
const pestanas = [...document.querySelectorAll('#autenticacion [role="tab"]')];
const clavePruebaSesion = "pamplona_prueba_sesion";
const leerPruebaSesion = () => localStorage.getItem(clavePruebaSesion);

async function api(ruta, datos, signal, prueba = leerPruebaSesion()) {
  const opciones = datos === undefined ? {headers: {}} : {
    method: "POST",
    headers: {"Content-Type": "application/json", "X-Pamplona-Request": "1"},
    body: JSON.stringify(datos),
  };
  if (prueba) opciones.headers["X-Pamplona-Session"] = prueba;
  const fallo = "No pudimos procesar la petición. Inténtalo de nuevo.";
  const respuesta = await fetch(`/api/${ruta}`, {...opciones, mode: "same-origin", signal})
    .catch(() => { throw new Error(fallo); });
  const cuerpo = await respuesta.json().catch(() => null);
  if (!respuesta.ok || cuerpo === null) {
    throw Object.assign(new Error(cuerpo?.error || fallo), {codigo: respuesta.status});
  }
  return cuerpo;
}

function seleccionar(indice, enfocar = false) {
  pestanas.forEach((tab, i) => {
    const activa = indice === i;
    tab.setAttribute("aria-selected", String(activa));
    tab.tabIndex = activa ? 0 : -1;
    document.getElementById(tab.getAttribute("aria-controls")).hidden = !activa;
  });
  if (enfocar) pestanas[indice].focus();
}

pestanas.forEach((tab, i) => {
  tab.addEventListener("click", () => seleccionar(i));
  tab.addEventListener("keydown", (evento) => {
    const indices = {ArrowLeft: 1 - i, ArrowRight: 1 - i, Home: 0, End: 1};
    if (Object.hasOwn(indices, evento.key)) {
      evento.preventDefault();
      seleccionar(indices[evento.key], true);
    }
  });
});

const social = crearComunidad((error) => cerrarVista(error.message), revisarSesion);
let pruebaActiva = null;

function cerrarVista(mensaje) {
  mostrarSesion(null);
  seleccionar(0, true);
  estadoCuenta.textContent = mensaje;
}

const descartarSesion = () => cerrarVista("La sesión cambió en otra pestaña. Recarga la página para continuar.");
function revisarSesion() {
  if (pruebaActiva !== null && pruebaActiva !== leerPruebaSesion()) descartarSesion();
}
addEventListener("storage", (evento) => {
  if (evento.storageArea === localStorage && (evento.key === clavePruebaSesion || evento.key === null)) revisarSesion();
});

function mostrarSesion(persona, prueba, restriccion) {
  if (persona && prueba !== leerPruebaSesion()) return descartarSesion();
  pruebaActiva = persona ? prueba : null;
  usuario.textContent = persona?.nombre ?? "";
  autenticacion.hidden = Boolean(persona);
  cuenta.hidden = comunidad.hidden = !persona;
  // La cabecera usa la prueba de esta vista, incluso si cambia el almacenamiento.
  return social.mostrarSesion(persona, (ruta, datos, signal) => api(ruta, datos, signal, prueba), restriccion);
}

let ocupado = true;
async function operar(evento, accion) {
  evento.preventDefault();
  if (ocupado) return;
  ocupado = true;
  const control = evento.submitter ?? evento.currentTarget;
  control.disabled = true;
  estadoCuenta.textContent = "";
  try {
    await accion();
  } catch (error) {
    estadoCuenta.textContent = error.message;
  } finally {
    control.disabled = false;
    ocupado = false;
  }
}

ingreso.addEventListener("submit", (evento) => operar(evento, async () => {
  const datos = await api("autenticacion/ingreso", Object.fromEntries(new FormData(ingreso)));
  localStorage.setItem(clavePruebaSesion, datos.prueba_sesion);
  ingreso.reset();
  await mostrarSesion(datos.usuario, datos.prueba_sesion, datos.aviso_restriccion);
}));
registro.addEventListener("submit", (evento) => operar(evento, async () => {
  const datos = Object.fromEntries(new FormData(registro));
  await api("autenticacion/registro", datos);
  registro.reset();
  seleccionar(0, true);
  ingreso.elements.correo.value = datos.correo;
  estadoCuenta.textContent = "Cuenta creada. Ya puedes iniciar sesión.";
}));
document.querySelector("#salir").addEventListener("click", (evento) => operar(evento, async () => {
  await api("autenticacion/salir", {});
  localStorage.removeItem(clavePruebaSesion);
  mostrarSesion(null);
  seleccionar(0, true);
  estadoCuenta.textContent = "Sesión cerrada.";
}));

function mostrarRecuperacion(modo) {
  const panel = document.querySelector(`#panel-${modo}`);
  const formulario = document.querySelector(`#form-${modo}`);
  const token = new URLSearchParams(location.hash.slice(1)).get("token");
  if (location.hash) history.replaceState(null, "", location.pathname);
  document.querySelector("#recuperacion").hidden = panel.hidden = false;
  panel.querySelector("h1").focus();
  estadoCuenta.textContent = "";
  ocupado = false;
  if (modo === "restablecer" && !token) {
    formulario.hidden = true;
    estadoCuenta.textContent = "El enlace de recuperación no es válido o ha vencido.";
    return;
  }
  formulario.addEventListener("submit", (evento) => operar(evento, async () => {
    const {correo, clave, confirmacion} = Object.fromEntries(new FormData(formulario));
    if (modo === "restablecer" && clave !== confirmacion) {
      throw new Error("Las contraseñas no coinciden.");
    }
    const datos = await api(`autenticacion/${modo}`, modo === "recuperar" ? {correo} : {token, clave});
    formulario.reset();
    if (modo === "restablecer") formulario.hidden = true;
    estadoCuenta.textContent = datos.mensaje;
  }));
}

if (location.pathname === "/recuperar" || location.pathname === "/restablecer") {
  mostrarRecuperacion(location.pathname.slice(1));
} else {
  try {
    const prueba = leerPruebaSesion();
    const datos = await api("autenticacion/sesion", undefined, undefined, prueba);
    estadoCuenta.textContent = "";
    await mostrarSesion(datos.usuario, prueba, datos.aviso_restriccion);
  } catch (error) {
    mostrarSesion(null);
    estadoCuenta.textContent = error.codigo === 401 ? "" : error.message;
  } finally {
    ocupado = false;
  }
}
