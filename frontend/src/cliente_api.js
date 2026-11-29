const usuario = document.querySelector("#usuario");
const lista = document.querySelector("#recomendaciones");
const estado = document.querySelector("#estado");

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

try {
  const respuesta = await fetch("/api/recomendaciones");
  if (!respuesta.ok) throw new Error(`HTTP ${respuesta.status}`);
  const datos = await respuesta.json();
  usuario.textContent = datos.usuario.nombre;
  lista.replaceChildren(...datos.recomendaciones.map(tarjeta));
  estado.textContent = datos.recomendaciones.length ? "" : "No hay recomendaciones por ahora.";
} catch {
  estado.textContent = "No pudimos cargar las recomendaciones. Vuelve a cargar la página para reintentar.";
}
