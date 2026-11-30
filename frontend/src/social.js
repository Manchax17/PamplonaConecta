import {crearMensajes} from "./mensajes.js";
import {crearModeracion} from "./moderacion.js";

const porId = (id) => document.getElementById(id);

function elemento(etiqueta, texto = "") {
  const nodo = document.createElement(etiqueta);
  nodo.textContent = texto;
  return nodo;
}

function boton(texto, accion) {
  const control = elemento("button", texto);
  control.type = "button";
  control.addEventListener("click", () => accion(control));
  return control;
}

function aviso(texto = "") {
  const nodo = elemento("p", texto);
  nodo.setAttribute("role", "status");
  return nodo;
}

function nombres(personas, sinPersonas) {
  if (!personas.length) return elemento("p", sinPersonas);
  const lista = elemento("ul");
  lista.append(...personas.map(({nombre}) => elemento("li", nombre)));
  return lista;
}

const totalAmigos = (total) => total === 1 ? "1 amigo en común" : `${total} amigos en común`;

export function crearComunidad(sesionCaducada, revisarSesion) {
  const buscador = porId("form-personas");
  const dialogoPerfil = porId("dialogo-perfil");
  const dialogoAmigos = porId("dialogo-amigos");
  const secciones = [
    [porId("personas"), porId("estado-busqueda")],
    [porId("recomendaciones"), porId("estado")],
    [porId("solicitudes"), porId("estado-solicitudes")],
  ];
  const cargas = new WeakMap();
  let sesion;

  async function operar(estado, accion, control, contexto = sesion) {
    if (!contexto || contexto !== sesion || control?.disabled) return;
    const {controlador: {signal}, api} = contexto;
    if (control) control.disabled = true;
    try {
      await accion(async (ruta, datos) => {
        if (!signal.aborted) revisarSesion();
        signal.throwIfAborted();
        const respuesta = await api(ruta, datos, signal).finally(() => {
          if (!signal.aborted) revisarSesion();
        });
        signal.throwIfAborted();
        return respuesta;
      });
    } catch (error) {
      if (!signal.aborted) {
        if (error.codigo === 401) sesionCaducada(error);
        else estado.textContent = estado === secciones[1][1]
          ? `${error.message} Recarga la página para volver a cargar las recomendaciones.`
          : error.message;
      }
    } finally {
      if (control && !signal.aborted) control.disabled = false;
    }
  }

  function cargarLista(indice, ruta, etiqueta, render, vacio, control) {
    const [lista, estado] = secciones[indice];
    return operar(estado, async (consultar) => {
      const carga = {};
      cargas.set(lista, carga);
      lista.replaceChildren();
      estado.textContent = "Cargando…";
      const datos = await consultar(ruta);
      if (cargas.get(lista) !== carga) return;
      const filas = datos[etiqueta];
      lista.replaceChildren(...filas.map(render));
      estado.textContent = filas.length ? "" : vacio;
    }, control);
  }

  function abrir(dialogo, id, presentar) {
    const contenido = dialogo.querySelector("div");
    const estado = aviso("Cargando…");
    contenido.replaceChildren(estado);
    dialogo.showModal();
    operar(estado, async (consultar) => {
      const {perfil} = await consultar(`perfil?id=${id}`);
      if (!dialogo.open || !estado.isConnected) return;
      estado.textContent = "";
      presentar(contenido, perfil, estado);
    });
  }

  function verAmigos(persona) {
    abrir(dialogoAmigos, persona.id, (contenido, perfil) => {
      contenido.append(elemento("p", `${totalAmigos(perfil.total_amigos_en_comun)} con ${perfil.nombre}`),
        nombres(perfil.amigos_en_comun, "No hay amigos en común visibles."));
    });
  }

  function editar(contenido, perfil, estado) {
    const contexto = sesion;
    const formulario = porId("editor-perfil").content.firstElementChild.cloneNode(true);
    const {biografia, amigos_publicos: visibilidad} = formulario.elements;
    biografia.value = perfil.biografia;
    visibilidad.checked = perfil.amigos_publicos;
    formulario.addEventListener("submit", (evento) => {
      evento.preventDefault();
      operar(estado, async (consultar) => {
        estado.textContent = "";
        await consultar("perfil/editar", {biografia: biografia.value, amigos_publicos: visibilidad.checked});
        estado.textContent = "Perfil guardado.";
        await recomendaciones();
      }, evento.submitter, contexto);
    });
    contenido.append(formulario);
  }

  function verPerfil(id) {
    const contexto = sesion;
    abrir(dialogoPerfil, id, (contenido, perfil, estado) => {
      contenido.append(elemento("h3", perfil.nombre), elemento("p", perfil.programa));
      if (perfil.restringido) contenido.append(aviso("Esta cuenta tiene restricciones activas."));
      if (perfil.conexion === "propia") {
        editar(contenido, perfil, estado);
      } else {
        const bio = elemento("p", perfil.biografia || "Sin biografía.");
        bio.className = "biografia";
        contenido.append(bio);
      }
      contenido.append(elemento("h4", "Amigos"), nombres(perfil.amigos,
        perfil.amigos_publicos || perfil.conexion === "propia" ? "Aún sin amigos visibles." : "Lista de amigos privada."));
      if (perfil.conexion !== "propia") {
        contenido.append(elemento("h4", totalAmigos(perfil.total_amigos_en_comun)),
          nombres(perfil.amigos_en_comun, "No hay amigos en común visibles."),
          boton("Reportar usuario", () => {
            revisarSesion();
            if (contexto === sesion && dialogoPerfil.open && estado.isConnected) moderacion.abrir(perfil, contexto, estado);
          }),
          boton("Enviar mensaje", () => {
            revisarSesion();
            if (contexto !== sesion || !dialogoPerfil.open || !estado.isConnected) return;
            dialogoPerfil.close();
            mensajes.abrir(perfil, contexto);
          }));
      }
      const estados = {amistad: "Ya son amigos.", enviada: "Solicitud enviada.", recibida: "Tienes una solicitud de esta persona."};
      if (perfil.conexion === "ninguna") {
        contenido.append(boton("Conectar", (control) => operar(estado, async (consultar) => {
          estado.textContent = "";
          await consultar("solicitudes/enviar", {destinatario_id: perfil.id});
          estado.textContent = "Solicitud enviada.";
          control.remove();
        }, control)));
      } else if (estados[perfil.conexion]) {
        contenido.append(elemento("p", estados[perfil.conexion]));
      }
    });
  }

  function tarjeta(persona) {
    const item = elemento("li");
    const acciones = elemento("div");
    acciones.className = "acciones-sociales";
    acciones.append(boton("Ver perfil", () => verPerfil(persona.id)));
    if (persona.total_amigos_en_comun) {
      acciones.append(boton(totalAmigos(persona.total_amigos_en_comun), () => verAmigos(persona)));
    }
    item.append(elemento("h2", persona.nombre), elemento("p", persona.programa));
    if (persona.razon_social) {
      const texto = persona.grado === 3 ? `Red extendida · ${persona.razon_social}` : persona.razon_social;
      const razon = elemento("p", texto);
      razon.className = "razon-social";
      item.append(razon);
    }
    item.append(acciones);
    return item;
  }

  function solicitud({id, remitente}) {
    const item = elemento("li");
    const acciones = elemento("div");
    acciones.className = "acciones-sociales";
    acciones.append(boton("Ver perfil", () => verPerfil(remitente.id)),
      boton("Aceptar", (control) => operar(secciones[2][1], async (consultar) => {
        await consultar("solicitudes/aceptar", {solicitud_id: id});
        await Promise.all([solicitudes(), recomendaciones(), mensajes.actualizar()]);
      }, control)));
    item.append(elemento("p", remitente.nombre), acciones);
    return item;
  }

  const recomendaciones = () => cargarLista(1, "recomendaciones", "recomendaciones", tarjeta, "No hay recomendaciones por ahora.");
  const mensajes = crearMensajes(operar, verPerfil);
  const moderacion = crearModeracion(operar, () => Promise.all([recomendaciones(), mensajes.actualizar()]));
  const solicitudes = () => cargarLista(2, "solicitudes", "solicitudes", solicitud, "No tienes solicitudes pendientes.");
  buscador.addEventListener("submit", (evento) => {
    evento.preventDefault();
    const q = buscador.elements.q.value.trim();
    cargarLista(0, `personas?${new URLSearchParams({q})}`, "personas", tarjeta, "No encontramos personas.", evento.submitter);
  });
  const miPerfil = porId("mi-perfil");
  let yo;
  miPerfil.addEventListener("click", () => verPerfil(yo));

  function mostrarSesion(persona, api, restriccion) {
    sesion?.controlador.abort();
    sesion = persona ? {controlador: new AbortController(), api} : null;
    yo = persona?.id;
    buscador.reset();
    buscador.querySelector("button").disabled = false;
    for (const [lista, estado] of secciones) {
      lista.replaceChildren();
      estado.textContent = "";
    }
    for (const dialogo of [dialogoPerfil, dialogoAmigos]) {
      dialogo.close();
      dialogo.querySelector("div").replaceChildren();
    }
    moderacion.mostrarSesion(restriccion);
    const bandeja = mensajes.mostrarSesion(sesion);
    if (persona) return Promise.all([recomendaciones(), solicitudes(), bandeja]);
  }
  return {mostrarSesion};
}
