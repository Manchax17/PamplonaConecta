const usuario = document.querySelector("#usuario");
const lista = document.querySelector("#recomendaciones");
const estado = document.querySelector("#estado");
const estadoCuenta = document.querySelector("#estado-cuenta");
const autenticacion = document.querySelector("#autenticacion");
const comunidad = document.querySelector("#comunidad");
const cuenta = document.querySelector("#cuenta-activa");
const ingreso = document.querySelector("#form-ingreso");
const registro = document.querySelector("#form-registro");
const pestanas = [...document.querySelectorAll('[role="tab"]')];
const clavePruebaSesion = "pamplona_prueba_sesion";

function elemento(etiqueta, texto) {
  const nodo = document.createElement(etiqueta);
  nodo.textContent = texto;
  return nodo;
}

function tarjeta(persona) {
  const item = document.createElement("li");
  const detalle = document.createElement("details");
  const total = persona.total_amigos_en_comun;
  detalle.append(elemento("summary", total === 1 ? "1 amigo en común" : `${total} amigos en común`));
  const amigos = document.createElement("ul");
  for (const amigo of persona.amigos_en_comun) {
    amigos.append(elemento("li", amigo.nombre));
  }
  detalle.append(amigos);
  item.append(elemento("h2", persona.nombre), elemento("p", persona.programa), detalle);
  return item;
}

async function api(ruta, datos) {
  const opciones = datos === undefined ? {headers: {}} : {
    method: "POST",
    headers: {"Content-Type": "application/json", "X-Pamplona-Request": "1"},
    body: JSON.stringify(datos),
  };
  const prueba = localStorage.getItem(clavePruebaSesion);
  if (prueba) opciones.headers["X-Pamplona-Session"] = prueba;
  const fallo = "No pudimos procesar la petición. Inténtalo de nuevo.";
  const respuesta = await fetch(`/api/${ruta}`, {...opciones, mode: "same-origin"})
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

function mostrarSesion(persona) {
  usuario.textContent = persona?.nombre ?? "";
  autenticacion.hidden = Boolean(persona);
  cuenta.hidden = comunidad.hidden = !persona;
  lista.replaceChildren();
  estado.textContent = "";
}

async function cargarComunidad(persona) {
  mostrarSesion(persona);
  estado.textContent = "Cargando recomendaciones…";
  try {
    const datos = await api("recomendaciones");
    lista.replaceChildren(...datos.recomendaciones.map(tarjeta));
    estado.textContent = datos.recomendaciones.length ? "" : "No hay recomendaciones por ahora.";
  } catch (error) {
    if (error.codigo === 401) {
      mostrarSesion(null);
      seleccionar(0, true);
      estadoCuenta.textContent = error.message;
    } else {
      estado.textContent = "No pudimos cargar las recomendaciones. Recarga la página para reintentar.";
    }
  }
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
  await cargarComunidad(datos.usuario);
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
    const datos = await api("autenticacion/sesion");
    estadoCuenta.textContent = "";
    await cargarComunidad(datos.usuario);
  } catch (error) {
    mostrarSesion(null);
    estadoCuenta.textContent = error.codigo === 401 ? "" : error.message;
  } finally {
    ocupado = false;
  }
}
