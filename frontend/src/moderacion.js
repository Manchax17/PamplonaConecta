const porId = (id) => document.getElementById(id);

export function crearModeracion(operar, actualizar) {
  const dialogo = porId("dialogo-reporte");
  const contenido = dialogo.querySelector("div");
  const aviso = porId("dialogo-aviso");
  const detalle = porId("detalle-aviso");
  const verAviso = porId("ver-aviso");
  let activo;

  function cerrarReporte() {
    activo = null;
    dialogo.close();
    contenido.replaceChildren();
  }
  dialogo.addEventListener("cancel", (evento) => {
    evento.preventDefault();
    cerrarReporte();
  });
  verAviso.addEventListener("click", () => aviso.showModal());

  function mostrarSesion(restriccion) {
    cerrarReporte();
    aviso.close();
    verAviso.hidden = !restriccion;
    detalle.textContent = restriccion ? `Tu cuenta ha recibido ${restriccion.total_reportes} reportes de distintos miembros.` : "";
    if (restriccion) aviso.showModal();
  }

  function abrir(persona, contexto, estadoPerfil) {
    const form = porId("formato-reporte").content.firstElementChild.cloneNode(true);
    const estado = document.createElement("p");
    estado.setAttribute("role", "status");
    const encabezado = document.createElement("p");
    encabezado.textContent = persona.nombre;
    const enviar = form.querySelector('button[type="submit"]');
    const {motivo, comentario} = form.elements;
    form.querySelector("[data-cancelar]").addEventListener("click", cerrarReporte);
    form.addEventListener("change", () => {
      comentario.disabled = motivo.value === "ocultar";
      enviar.textContent = comentario.disabled ? "Ocultar de mis recomendaciones" : "Enviar reporte";
    });
    form.addEventListener("submit", (evento) => {
      evento.preventDefault();
      if (activo !== form || !dialogo.open) return;
      operar(estado, async (consultar) => {
        estado.textContent = "";
        const destino = {destinatario_id: persona.id};
        const ocultar = motivo.value === "ocultar";
        await (ocultar ? consultar("ocultamientos", destino) :
          consultar("reportes", {...destino, motivo: motivo.value, comentario: comentario.value}));
        if (activo === form) {
          cerrarReporte();
          estadoPerfil.textContent = ocultar ? "Persona ocultada de tus recomendaciones." : "Reporte enviado.";
        }
        await actualizar();
      }, enviar, contexto);
    });
    activo = form;
    contenido.replaceChildren(encabezado, estado, form);
    dialogo.showModal();
  }
  return {abrir, mostrarSesion};
}
