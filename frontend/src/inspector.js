export {};

const id = (nombre) => document.getElementById(nombre);
const clavePrueba = "pamplona_prueba_sesion";
function leerPrueba() {
  try { return localStorage.getItem(clavePrueba); } catch { return null; }
}
const prueba = leerPrueba();
const casillas = [...document.querySelectorAll("[data-campo]")];
const usuarios = new Map();
const estado = (texto) => { id("estado").textContent = texto; };
let peticion, cerrada = false, nodos = [], seleccionado = 0, pagina = 0;

function limpiarTraza() {
  nodos = [];
  id("resultado").hidden = true;
  id("arbol").replaceChildren();
  id("rutas").replaceChildren();
  for (const campo of ["veredicto", "resolucion", "alcance", "nodo", "meta", "clausula", "sustitucion"]) id(campo).textContent = "";
}

function cerrarSesion() {
  cerrada = true;
  peticion?.abort();
  limpiarTraza();
  id("reglas").replaceChildren();
  usuarios.clear();
  id("espectador").replaceChildren();
  id("candidato").replaceChildren();
  id("controles").hidden = id("catalogo").hidden = true;
  id("inicio-sesion").hidden = false;
  estado("El inspector requiere una sesión válida en este origen.");
}

function sesionVigente() {
  if (!cerrada && (!prueba || leerPrueba() !== prueba)) cerrarSesion();
  return !cerrada;
}
addEventListener("storage", ({key}) => { if (key === clavePrueba || key === null) sesionVigente(); });
addEventListener("pageshow", sesionVigente);

async function pedir(ruta, datos, mostrar) {
  if (!sesionVigente()) return;
  peticion?.abort();
  const {signal} = peticion = new AbortController();
  const headers = {"X-Pamplona-Session": prueba};
  const opciones = {headers, credentials: "same-origin", mode: "same-origin", signal};
  if (datos) {
    Object.assign(headers, {"Content-Type": "application/json", "X-Pamplona-Request": "1"});
    Object.assign(opciones, {method: "POST", body: JSON.stringify(datos)});
  }
  estado("Consultando el catálogo ficticio…");
  try {
    const respuesta = await fetch(`/api/diagnostico/${ruta}`, opciones);
    const cuerpo = await respuesta.json().catch(() => null);
    if (signal.aborted || !sesionVigente()) return;
    if (respuesta.status === 401) return cerrarSesion();
    if (!respuesta.ok) {
      const ayuda = respuesta.status === 400
        ? " Comprueba que la amistad añadida no exista y que las amistades a quitar sí existan."
        : "";
      estado(`HTTP ${respuesta.status}: ${cuerpo?.error ?? "No se pudo completar el diagnóstico."}${ayuda}`);
    } else {
      estado("");
      mostrar(cuerpo);
    }
  } catch {
    if (!signal.aborted && sesionVigente()) estado("No se pudo cargar el diagnóstico. Vuelve a intentarlo.");
  }
}

function agregar(padre, etiqueta, texto) {
  const el = document.createElement(etiqueta);
  el.textContent = texto;
  padre.append(el);
  return el;
}
const clases = new Map([
  ["Amistad y caminos", "amigo puente sugerencia enlace_confirmado ruta_deductiva camino_simple grado_social"],
  ["Visibilidad y privacidad", "enlace_visible amistades_visibles amigos_en_comun perfil_privado puede_ver_lista_amigos"],
  ["Moderación y exclusión", "restringido reporteros_distintos oculta_para_espectador reportada_por_espectador motivo_exclusion"],
  ["Afinidad y orden", "mismo_programa afinidad_alta afinidad_media afinidad_exploratoria puntaje_relevancia evaluar_candidato recomendar_evolucion"],
]);
function mostrarCatalogo({usuarios: lista, reglas, version_catalogo}) {
  for (const u of lista) {
    const nombre = `${u.nombre} (${u.id})`;
    usuarios.set(u.id, nombre);
    for (const campo of ["espectador", "candidato"]) agregar(id(campo), "option", nombre).value = String(u.id);
  }
  id("espectador").value = "1";
  id("candidato").value = "4";
  id("total-reglas").textContent = `Catálogo v${version_catalogo}: ${reglas.length} reglas`;
  const grupos = new Map();
  for (const r of reglas) {
    const tema = [...clases].find(([, nombres]) => nombres.split(" ").includes(r.predicado))?.[0] ?? "Otras deducciones";
    if (!grupos.has(tema)) {
      const grupo = agregar(id("reglas"), "div", "");
      agregar(grupo, "h3", tema);
      grupos.set(tema, agregar(grupo, "ul", ""));
    }
    const fila = agregar(grupos.get(tema), "li", "");
    agregar(fila, "code", `${r.modulo}:${r.predicado}/${r.aridad}`);
    agregar(fila, "span", ` — ${r.descripcion}`);
  }
  id("controles").hidden = id("catalogo").hidden = false;
  recalcular();
}

function invalidar() {
  peticion?.abort();
  limpiarTraza();
}
function recalcular() {
  if (!sesionVigente()) return;
  invalidar();
  const espectador_id = Number(id("espectador").value), candidato_id = Number(id("candidato").value);
  if (!usuarios.has(espectador_id) || !usuarios.has(candidato_id) || espectador_id === candidato_id) {
    return estado("Selecciona dos personas ficticias distintas.");
  }
  const hipoteticos = {privados: [], restringidos: [], enlaces_extra: [], enlaces_eliminados: []};
  for (const {checked, dataset: {campo, valor}} of casillas) {
    if (!checked) continue;
    const dato = valor === "pareja" ? [espectador_id, candidato_id] : valor === "candidato" ? candidato_id
      : valor.includes(",") ? valor.split(",").map(Number) : Number(valor);
    hipoteticos[campo].push(dato);
  }
  if (hipoteticos.enlaces_extra.length && hipoteticos.enlaces_eliminados.some(
    (arista) => arista.includes(espectador_id) && arista.includes(candidato_id))) {
    return estado("No se puede agregar y quitar la misma amistad.");
  }
  const ids = {espectador_id, candidato_id};
  return casillas.some((casilla) => casilla.checked)
    ? pedir("simular", {...ids, hipoteticos}, mostrarCaso)
    : pedir(`arbol?${new URLSearchParams(ids)}`, null, mostrarCaso);
}

const tipos = {consulta: "Consulta", clausula: "Cláusula", primitiva: "Primitiva", unificacion: "Unificación", sldnf: "Negación SLDNF"};
const estados = {exito: "Éxito", fallo: "Fallo", truncado: "Truncado"};
const etiqueta = ({tipo, estado}) => `${tipos[tipo] ?? tipo} · ${estados[estado] ?? estado}`;
const razones = {cuenta_restringida: "umbral de reportes alcanzado", amistad_directa: "amistad directa",
  sin_ruta_visible: "sin ruta visible de segundo o tercer grado", ocultado_por_ti: "ocultamiento del espectador",
  reportado_por_ti: "reporte del espectador"};
function mostrarCaso({veredicto, traza}) {
  const {tarjeta, razon} = veredicto;
  id("veredicto").textContent = veredicto.recomendable
    ? `Recomendable: grado ${tarjeta.grado}, ${tarjeta.puntaje} puntos, afinidad ${tarjeta.afinidad}.`
    : `No recomendable: ${razones[razon] ?? razon}.`;
  id("resolucion").textContent = traza.truncada
    ? "Traza truncada por el servidor: solo se muestran las rutas ya probadas; la ausencia de una prueba no es fallo."
    : (traza.rutas.length ? `${traza.rutas.length} rutas demostradas.` : "No se demostró ninguna ruta.");
  for (const ruta of traza.rutas) agregar(id("rutas"), "li", ruta.map((persona) => usuarios.get(persona)).join(" → "));
  function indexar(nodo, padre) {
    const rama = {nodo, padre, hijos: []};
    const indice = nodos.push(rama) - 1;
    rama.hijos = nodo.hijos.map((hijo) => indexar(hijo, indice));
    return indice;
  }
  indexar(traza.arbol, null);
  id("resultado").hidden = false;
  for (const [boton, predicado] of Object.entries({
    raiz: (_, i) => i === 0, exito: ({nodo, hijos}, i) => i > 0 && nodo.estado === "exito" && !hijos.length,
    fallo: ({nodo}) => nodo.estado === "fallo", sldnf: ({nodo}) => nodo.tipo === "sldnf",
  })) {
    const destino = nodos.findIndex(predicado);
    id(boton).disabled = destino < 0;
    id(boton).onclick = () => seleccionar(destino, true);
  }
  seleccionar(0);
}

function svg(padre, etiqueta, atributos, texto) {
  const el = document.createElementNS("http://www.w3.org/2000/svg", etiqueta);
  for (const [clave, valor] of Object.entries(atributos)) el.setAttribute(clave, valor);
  if (texto !== undefined) el.textContent = texto;
  padre.append(el);
  return el;
}
function seleccionar(indice, enfocar = false) {
  seleccionado = indice;
  pagina = 0;
  dibujar(enfocar);
}
function dibujar(enfocar) {
  const arbol = id("arbol"), {hijos, nodo} = nodos[seleccionado], porPagina = 8;
  const camino = [];
  for (let i = seleccionado; i !== null; i = nodos[i].padre) camino.unshift(i);
  const inicio = pagina * porPagina, fin = Math.min(inicio + porPagina, hijos.length);
  const visibles = [...camino, ...hijos.slice(inicio, fin)];
  id("alcance").textContent = `${visibles.length} de ${nodos.length} nodos recibidos visibles en esta rama. `
    + (hijos.length ? `Alternativas inmediatas ${inicio + 1}–${fin} de ${hijos.length}.` : "Sin alternativas inmediatas registradas.");
  id("previa").disabled = inicio === 0;
  id("siguiente").disabled = fin === hijos.length;
  id("nodo").textContent = etiqueta(nodo);
  id("meta").textContent = nodo.meta;
  id("clausula").textContent = nodo.tipo === "clausula"
    ? `${nodo.modulo}:${nodo.predicado}/${nodo.aridad} · cláusula ${nodo.clausula}, línea ${nodo.linea}\nCabeza: ${nodo.cabeza}` : "";
  id("sustitucion").textContent = nodo.sustitucion ?? "No hay sustitución registrada para este nodo.";
  arbol.replaceChildren();
  arbol.setAttribute("viewBox", `0 0 680 ${visibles.length * 58 + 12}`);
  let foco;
  visibles.forEach((i, fila) => {
    const {nodo: n} = nodos[i];
    const alternativa = fila >= camino.length;
    const x = alternativa ? 52 : 28, y = 8 + fila * 58;
    if (alternativa) svg(arbol, "path", {d: `M 40 ${8 + (camino.length - 1) * 58 + 45} V ${y + 22} H ${x}`});
    else if (fila) svg(arbol, "path", {d: `M 40 ${y - 13} V ${y}`});
    const titulo = `${etiqueta(n)} · ${n.predicado ? `${n.predicado}/${n.aridad}` : n.meta}`;
    const g = svg(arbol, "g", {tabindex: 0, role: "button", "aria-label": titulo,
      "aria-pressed": i === seleccionado, "data-estado": n.estado, "data-tipo": n.tipo});
    svg(g, "title", {}, titulo);
    svg(g, "rect", {x, y, width: 650 - x, height: 45, rx: 6});
    svg(g, "text", {x: x + 10, y: y + 28}, titulo.length > 63 ? `${titulo.slice(0, 62)}…` : titulo);
    g.addEventListener("click", () => seleccionar(i, true));
    g.addEventListener("keydown", (evento) => {
      if (evento.key === "Enter" || evento.key === " ") {
        evento.preventDefault();
        seleccionar(i, true);
      }
    });
    if (i === seleccionado) foco = g;
  });
  if (enfocar) foco.focus();
}

id("previa").onclick = () => { pagina--; dibujar(); };
id("siguiente").onclick = () => { pagina++; dibujar(); };
id("controles").addEventListener("change", () => {
  if (!sesionVigente()) return;
  invalidar();
  estado("Controles modificados. Pulsa Recalcular para obtener la nueva traza.");
});
id("controles").addEventListener("submit", (evento) => { evento.preventDefault(); return recalcular(); });
id("restablecer").addEventListener("click", () => {
  for (const casilla of casillas) casilla.checked = false;
  return recalcular();
});
pedir("reglas", null, mostrarCatalogo);
