const porId = (id) => document.getElementById(id);
const fecha = new Intl.DateTimeFormat("es", {dateStyle: "short", timeStyle: "short"});

function nodo(etiqueta, texto) {
  const elemento = document.createElement(etiqueta);
  elemento.textContent = texto;
  return elemento;
}

export function crearMensajes(operar, verPerfil) {
  const tabs = [porId("tab-mensajes"), porId("tab-spam")];
  const filtro = porId("filtro-mensajes"), lista = porId("lista-mensajes");
  const estadoLista = porId("estado-bandeja"), estadoHilo = porId("estado-hilo");
  const nombre = porId("nombre-conversacion"), historial = porId("historial-mensajes");
  const perfil = porId("perfil-mensaje"), aviso = porId("aviso-spam"), anteriores = porId("mensajes-anteriores");
  const formulario = porId("form-mensaje"), texto = formulario.elements.texto;
  const enviar = formulario.querySelector('button[type="submit"]');
  let vista;

  // El operario compartido verifica la sesión antes y después de cada petición.
  // Los errores locales también pertenecen a la lectura o conversación que los inició.
  const ejecutar = (v, estado, vigente, accion) => operar({
    set textContent(error) { if (vista === v && vigente()) estado.textContent = error; },
  }, accion, undefined, v.contexto);

  function marcarTab(bandeja) {
    const activa = bandeja === "spam" ? 1 : 0;
    tabs.forEach((tab, i) => {
      tab.setAttribute("aria-selected", String(i === activa));
      tab.tabIndex = i === activa ? 0 : -1;
    });
    porId("panel-bandeja").setAttribute("aria-labelledby", activa ? "tab-spam" : "tab-mensajes");
  }

  function renderLista(v) {
    const q = filtro.value.trim().toLocaleLowerCase("es");
    const filas = v.conversaciones.filter(({persona, bandeja}) =>
      bandeja === v.bandeja && persona.nombre.toLocaleLowerCase("es").includes(q));
    lista.replaceChildren(...filas.map(({persona, ultimo_texto: ultimo}) => {
      const item = nodo("li", ""), control = nodo("button", "");
      control.type = "button";
      control.setAttribute("aria-current", String(v.hilo?.persona.id === persona.id));
      control.append(nodo("strong", persona.nombre), nodo("span", ultimo));
      control.addEventListener("click", () => abrir(persona, v.contexto));
      item.append(control);
      return item;
    }));
    estadoLista.textContent = filas.length ? "" : q ? "No hay contactos que coincidan." : "No hay conversaciones en esta bandeja.";
  }

  async function cargarLista(v) {
    const solicitud = v.cargaLista = {};
    const vigente = () => v.cargaLista === solicitud;
    await ejecutar(v, estadoLista, vigente, async (consultar) => {
      const datos = await consultar("mensajes");
      if (vista !== v || !vigente()) return;
      v.conversaciones = datos.conversaciones;
      porId("total-spam").textContent = String(datos.total_spam);
      renderLista(v);
    });
  }

  function mostrarEnvio(v, h) {
    texto.disabled = enviar.disabled = v.enviando.has(h.persona.id);
  }

  function resetHilo(h) {
    nombre.textContent = h?.persona.nombre ?? "Conversación";
    historial.replaceChildren();
    formulario.reset();
    enviar.disabled = texto.disabled = false;
    aviso.hidden = anteriores.hidden = perfil.hidden = formulario.hidden = true;
    estadoHilo.textContent = h ? "Cargando conversación…" : "Elige un contacto o busca una persona para escribirle.";
  }

  async function cargarHilo(v, h, anterior) {
    const solicitud = h.carga = {};
    const vigente = () => v.hilo === h && h.carga === solicitud;
    const parametros = new URLSearchParams({id: h.persona.id});
    if (anterior) parametros.set("antes", h.mensajes[0].id);
    estadoHilo.textContent = "Cargando conversación…";
    await ejecutar(v, estadoHilo, vigente, async (consultar) => {
      const datos = await consultar(`mensajes/hilo?${parametros}`);
      if (vista !== v || !vigente()) return;
      h.mensajes = anterior ? [...datos.mensajes, ...h.mensajes] : datos.mensajes;
      v.bandeja = datos.bandeja;
      marcarTab(v.bandeja);
      renderLista(v);
      aviso.hidden = v.bandeja !== "spam";
      anteriores.hidden = !datos.hay_anteriores;
      perfil.hidden = formulario.hidden = false;
      mostrarEnvio(v, h);
      historial.replaceChildren(...h.mensajes.map((mensaje) => {
        const item = nodo("li", ""), instante = new Date(mensaje.enviado_en * 1000);
        item.className = mensaje.propio ? "propio" : "recibido";
        const hora = nodo("time", fecha.format(instante));
        hora.dateTime = instante.toISOString();
        item.append(nodo("p", mensaje.texto), hora);
        return item;
      }));
      estadoHilo.textContent = h.mensajes.length ? "" : "Aún no hay mensajes. Inicia la conversación.";
    });
  }

  function abrir(persona, contexto) {
    const v = vista;
    if (!v || v.contexto !== contexto) return;
    const h = v.hilo = {persona, mensajes: []};
    resetHilo(h);
    texto.value = v.borradores.get(persona.id) ?? "";
    nombre.focus();
    return cargarHilo(v, h);
  }

  function actualizar() {
    const v = vista;
    if (v) return Promise.all([cargarLista(v), v.hilo && cargarHilo(v, v.hilo)]);
  }

  tabs.forEach((tab, i) => {
    const elegir = () => {
      const v = vista, bandeja = i ? "spam" : "principal";
      if (!v || v.bandeja === bandeja) return;
      v.bandeja = bandeja;
      v.hilo = null;
      marcarTab(bandeja);
      resetHilo();
      renderLista(v);
    };
    tab.addEventListener("click", elegir);
    tab.addEventListener("keydown", (evento) => {
      const destino = {ArrowLeft: 1 - i, ArrowRight: 1 - i, Home: 0, End: 1}[evento.key];
      if (!Number.isInteger(destino)) return;
      evento.preventDefault();
      tabs[destino].click();
      tabs[destino].focus();
    });
  });
  filtro.addEventListener("input", () => { if (vista) renderLista(vista); });
  porId("actualizar-mensajes").addEventListener("click", actualizar);
  perfil.addEventListener("click", () => {
    if (vista?.hilo && !perfil.hidden) verPerfil(vista.hilo.persona.id);
  });
  anteriores.addEventListener("click", () => {
    if (vista?.hilo && !anteriores.hidden) cargarHilo(vista, vista.hilo, true);
  });
  formulario.addEventListener("input", () => {
    if (vista?.hilo) vista.borradores.set(vista.hilo.persona.id, texto.value);
  });
  formulario.addEventListener("submit", async (evento) => {
    evento.preventDefault();
    const v = vista, h = v?.hilo;
    if (!h || formulario.hidden) return;
    const id = h.persona.id, contenido = texto.value;
    if (v.enviando.has(id) || !contenido.trim()) return;
    v.enviando.add(id);
    mostrarEnvio(v, h);
    estadoHilo.textContent = "Enviando…";
    await ejecutar(v, estadoHilo, () => v.hilo === h, async (consultar) => {
      await consultar("mensajes/enviar", {destinatario_id: id, texto: contenido});
      if (vista !== v) return;
      v.borradores.delete(id);
      const actual = v.hilo?.persona.id === id ? v.hilo : null;
      if (actual) formulario.reset();
      await Promise.all([cargarLista(v), actual && cargarHilo(v, actual)]);
    });
    v.enviando.delete(id);
    if (vista === v && v.hilo?.persona.id === id) mostrarEnvio(v, v.hilo);
  });

  function mostrarSesion(contexto) {
    vista = contexto && {contexto, bandeja: "principal", conversaciones: [],
      borradores: new Map(), enviando: new Set()};
    filtro.value = "";
    lista.replaceChildren();
    estadoLista.textContent = contexto ? "Cargando mensajes…" : "";
    porId("total-spam").textContent = "0";
    marcarTab("principal");
    resetHilo();
    if (vista) return cargarLista(vista);
  }
  return {abrir, actualizar, mostrarSesion};
}
