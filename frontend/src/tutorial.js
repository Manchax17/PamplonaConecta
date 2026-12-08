const porId = (id) => document.getElementById(id);

const CLAVES_VISTO = {
  autenticacion: "pamplona_tutorial_auth_visto",
  recuperacion: "pamplona_tutorial_rec_visto",
  comunidad: "pamplona_tutorial_comunidad_visto",
};

const esVisible = (el) => Boolean(el && !el.hidden && el.getClientRects().length > 0);

const TOURS = {
  autenticacion: [
    {
      selector: "#tab-registro",
      titulo: "¡Bienvenido a Pamplona Conecta!",
      descripcion: "Para comenzar a conectar con tu comunidad académica, primero crea una cuenta haciendo clic en «Crear cuenta».",
    },
    {
      selector: "#form-registro",
      titulo: "Completa tu registro",
      descripcion: "Ingresa tu nombre, programa académico, correo y una contraseña de al menos 8 caracteres. Al enviar, pasarás al inicio de sesión.",
      preparar: () => {
        if (porId("panel-registro")?.hidden) porId("tab-registro")?.click();
      },
    },
    {
      selector: "#form-ingreso",
      titulo: "Inicia sesión",
      descripcion: "Con tu cuenta creada, ingresa aquí tu correo y contraseña para entrar a Pamplona Conecta.",
      preparar: () => {
        if (porId("panel-ingreso")?.hidden) porId("tab-ingreso")?.click();
      },
    },
    {
      selector: '#panel-ingreso a[href="/recuperar"]',
      titulo: "¿Olvidaste tu contraseña?",
      descripcion: "Si alguna vez pierdes el acceso, usa este enlace para solicitar la recuperación de tu contraseña.",
      preparar: () => {
        if (porId("panel-ingreso")?.hidden) porId("tab-ingreso")?.click();
      },
    },
  ],
  recuperacion: [
    {
      selector: "#form-recuperar",
      titulo: "Recuperar contraseña",
      descripcion: "Ingresa tu correo institucional para solicitar un enlace de recuperación de demostración.",
    },
    {
      selector: "#form-restablecer",
      titulo: "Restablecer contraseña",
      descripcion: "Elige y confirma tu nueva contraseña de al menos 8 caracteres.",
    },
    {
      selector: '#recuperacion a[href="/"]',
      titulo: "Volver al inicio de sesión",
      descripcion: "Cuando termines, regresa aquí para iniciar sesión con tu cuenta.",
    },
  ],
  comunidad: [
    {
      selector: "#mi-perfil",
      titulo: "Tu perfil académico",
      descripcion: "Abre «Mi perfil» para editar tu biografía, ver tus amigos y configurar la privacidad de tu lista.",
    },
    {
      selector: "#form-personas",
      titulo: "Buscar compañeros",
      descripcion: "Busca personas por nombre o programa académico y explora tus recomendaciones de conexión.",
    },
    {
      resolver: () => {
        const lista = porId("solicitudes");
        if (lista && lista.children.length > 0) return lista;
        return document.querySelector('aside[aria-label="Personas y conexiones"] h2:last-of-type');
      },
      titulo: "Solicitudes recibidas",
      descripcion: "Aquí aparecerán las solicitudes de amistad que recibas para aceptarlas o rechazarlas.",
    },
    {
      selector: "#bandeja",
      titulo: "Bandeja de mensajes",
      descripcion: "Revisa tus conversaciones en «Mensajes», filtra por contacto o consulta la pestaña «SPAM».",
    },
    {
      selector: '.bandeja-panel[aria-labelledby="nombre-conversacion"]',
      titulo: "Conversación activa",
      descripcion: "Al elegir un contacto, aquí verás el historial de mensajes y podrás responder en tiempo real.",
    },
    {
      selector: "#salir",
      titulo: "Cerrar sesión",
      descripcion: "Cuando termines tu recorrido, puedes cerrar sesión de forma segura desde este botón.",
    },
  ],
};

function crearControladorTutorial() {
  const capa = porId("coachmark-capa");
  const foco = porId("coachmark-foco");
  const tarjeta = porId("coachmark-tarjeta");
  const flecha = porId("coachmark-flecha");
  const progreso = porId("coachmark-progreso");
  const titulo = porId("coachmark-titulo");
  const descripcion = porId("coachmark-descripcion");
  const btnAnterior = porId("coachmark-anterior");
  const btnSiguiente = porId("coachmark-siguiente");
  const btnOmitir = porId("coachmark-omitir");
  const btnCerrar = porId("coachmark-cerrar");
  const btnIniciar = porId("iniciar-tutorial");

  if (!capa || !foco || !tarjeta) return;

  let estado = {
    tour: null,
    pasos: [],
    indice: 0,
    objetivo: null,
    continuarTrasLogin: false,
  };
  let rafId = 0;
  let resizeObserver = null;

  function vistaActual() {
    if (esVisible(porId("comunidad"))) return "comunidad";
    if (esVisible(porId("recuperacion"))) return "recuperacion";
    if (esVisible(porId("autenticacion"))) return "autenticacion";
    return null;
  }

  function resolverObjetivo(paso) {
    if (typeof paso.resolver === "function") return paso.resolver();
    return document.querySelector(paso.selector);
  }

  function marcarVisto(tour) {
    const clave = CLAVES_VISTO[tour];
    if (clave) {
      try { localStorage.setItem(clave, "1"); } catch {}
    }
  }

  function yaVisto(tour) {
    const clave = CLAVES_VISTO[tour];
    if (!clave) return false;
    try { return localStorage.getItem(clave) === "1"; } catch { return false; }
  }

  function ocultar() {
    if (resizeObserver) resizeObserver.disconnect();
    cancelAnimationFrame(rafId);
    capa.hidden = true;
    estado.tour = null;
    estado.pasos = [];
    estado.indice = 0;
    estado.objetivo = null;
  }

  function finalizar(omitido = false) {
    if (estado.tour) marcarVisto(estado.tour);
    if (omitido) estado.continuarTrasLogin = false;
    ocultar();
  }

  function posicionar() {
    if (capa.hidden || !estado.objetivo || !esVisible(estado.objetivo)) return;

    const margen = 12;
    const pad = 6;
    const rect = estado.objetivo.getBoundingClientRect();

    const focoTop = Math.max(4, rect.top - pad);
    const focoLeft = Math.max(4, rect.left - pad);
    const focoWidth = Math.min(window.innerWidth - focoLeft - 4, rect.width + pad * 2);
    const focoHeight = Math.min(window.innerHeight - focoTop - 4, rect.height + pad * 2);

    foco.style.top = `${focoTop}px`;
    foco.style.left = `${focoLeft}px`;
    foco.style.width = `${Math.max(24, focoWidth)}px`;
    foco.style.height = `${Math.max(24, focoHeight)}px`;

    const cardRect = tarjeta.getBoundingClientRect();
    const espacioAbajo = window.innerHeight - (focoTop + focoHeight);
    const espacioArriba = focoTop;
    const espacioDerecha = window.innerWidth - (focoLeft + focoWidth);
    const espacioIzquierda = focoLeft;

    let top = 0;
    let left = 0;
    let ladoFlecha = "arriba";

    if (espacioAbajo >= cardRect.height + margen) {
      top = focoTop + focoHeight + margen;
      left = focoLeft + focoWidth / 2 - cardRect.width / 2;
      ladoFlecha = "arriba";
    } else if (espacioArriba >= cardRect.height + margen) {
      top = focoTop - cardRect.height - margen;
      left = focoLeft + focoWidth / 2 - cardRect.width / 2;
      ladoFlecha = "abajo";
    } else if (espacioDerecha >= cardRect.width + margen) {
      top = focoTop + focoHeight / 2 - cardRect.height / 2;
      left = focoLeft + focoWidth + margen;
      ladoFlecha = "izquierda";
    } else if (espacioIzquierda >= cardRect.width + margen) {
      top = focoTop + focoHeight / 2 - cardRect.height / 2;
      left = focoLeft - cardRect.width - margen;
      ladoFlecha = "derecha";
    } else {
      top = Math.max(margen, window.innerHeight - cardRect.height - margen);
      left = (window.innerWidth - cardRect.width) / 2;
      ladoFlecha = "";
    }

    left = Math.max(margen, Math.min(left, window.innerWidth - cardRect.width - margen));
    top = Math.max(margen, Math.min(top, window.innerHeight - cardRect.height - margen));

    tarjeta.style.top = `${top}px`;
    tarjeta.style.left = `${left}px`;

    if (ladoFlecha) {
      flecha.hidden = false;
      flecha.dataset.lado = ladoFlecha;
      if (ladoFlecha === "arriba" || ladoFlecha === "abajo") {
        const centro = focoLeft + focoWidth / 2 - left - 6;
        flecha.style.left = `${Math.max(16, Math.min(centro, cardRect.width - 28))}px`;
        flecha.style.top = "";
      } else {
        const centro = focoTop + focoHeight / 2 - top - 6;
        flecha.style.top = `${Math.max(16, Math.min(centro, cardRect.height - 28))}px`;
        flecha.style.left = "";
      }
    } else {
      flecha.hidden = true;
    }
  }

  function programarPosicion() {
    cancelAnimationFrame(rafId);
    rafId = requestAnimationFrame(posicionar);
  }

  function mostrarPaso(indice) {
    if (indice < 0 || indice >= estado.pasos.length) {
      finalizar(false);
      return;
    }

    estado.indice = indice;
    const paso = estado.pasos[indice];
    if (typeof paso.preparar === "function") paso.preparar();

    const objetivo = resolverObjetivo(paso);
    if (!esVisible(objetivo)) {
      if (indice + 1 < estado.pasos.length) mostrarPaso(indice + 1);
      else finalizar(false);
      return;
    }

    estado.objetivo = objetivo;
    if (resizeObserver) {
      resizeObserver.disconnect();
      resizeObserver.observe(objetivo);
    }

    progreso.textContent = `Paso ${indice + 1} de ${estado.pasos.length}`;
    titulo.textContent = paso.titulo;
    descripcion.textContent = paso.descripcion;
    btnAnterior.disabled = indice === 0;
    btnSiguiente.textContent = indice === estado.pasos.length - 1 ? "Finalizar" : "Siguiente";

    capa.hidden = false;
    objetivo.scrollIntoView({behavior: "smooth", block: "center", inline: "nearest"});
    programarPosicion();
    setTimeout(programarPosicion, 260);
  }

  function iniciarTour(nombre, forzar = false) {
    const definicion = TOURS[nombre];
    if (!definicion) return;
    if (!forzar && yaVisto(nombre)) return;

    const pasos = definicion.filter((paso) => typeof paso.preparar === "function" || esVisible(resolverObjetivo(paso)));
    if (!pasos.length) return;

    estado.tour = nombre;
    estado.pasos = pasos;
    if (nombre === "autenticacion") estado.continuarTrasLogin = true;
    mostrarPaso(0);
  }

  if (typeof ResizeObserver === "function") {
    resizeObserver = new ResizeObserver(programarPosicion);
  }

  btnAnterior.addEventListener("click", () => mostrarPaso(estado.indice - 1));
  btnSiguiente.addEventListener("click", () => {
    if (estado.indice + 1 < estado.pasos.length) mostrarPaso(estado.indice + 1);
    else finalizar(false);
  });
  btnOmitir.addEventListener("click", () => finalizar(true));
  btnCerrar.addEventListener("click", () => finalizar(true));
  btnIniciar?.addEventListener("click", () => {
    const vista = vistaActual();
    if (vista) iniciarTour(vista, true);
  });

  window.addEventListener("resize", programarPosicion);
  window.addEventListener("scroll", programarPosicion, true);
  window.addEventListener("keydown", (evento) => {
    if (capa.hidden) return;
    if (evento.key === "Escape") {
      evento.preventDefault();
      finalizar(true);
      return;
    }
    const etiqueta = document.activeElement?.tagName;
    if (etiqueta === "INPUT" || etiqueta === "TEXTAREA") return;
    if (evento.key === "ArrowRight") {
      evento.preventDefault();
      btnSiguiente.click();
    } else if (evento.key === "ArrowLeft" && !btnAnterior.disabled) {
      evento.preventDefault();
      btnAnterior.click();
    }
  });

  // Observa cambios de página (autenticación <-> comunidad <-> recuperación) y pestañas.
  const observadorVistas = new MutationObserver(() => {
    const vista = vistaActual();
    if (!vista) {
      ocultar();
      return;
    }

    if (estado.tour && estado.tour !== vista) {
      const continuar = estado.continuarTrasLogin && vista === "comunidad";
      marcarVisto(estado.tour);
      ocultar();
      if (continuar) {
        iniciarTour("comunidad", true);
        return;
      }
    }

    if (!estado.tour) {
      iniciarTour(vista, false);
      return;
    }

    if (estado.tour === "autenticacion") {
      const registroVisible = !porId("panel-registro")?.hidden;
      const ingresoVisible = !porId("panel-ingreso")?.hidden;
      if (estado.indice === 0 && registroVisible) {
        mostrarPaso(1);
      } else if (estado.indice === 1 && ingresoVisible) {
        mostrarPaso(2);
      } else {
        programarPosicion();
      }
    } else {
      programarPosicion();
    }
  });

  for (const id of ["autenticacion", "panel-ingreso", "panel-registro", "recuperacion", "panel-recuperar", "panel-restablecer", "comunidad"]) {
    const nodo = porId(id);
    if (nodo) observadorVistas.observe(nodo, {attributes: true, attributeFilter: ["hidden"]});
  }

  const vistaInicial = vistaActual();
  if (vistaInicial) iniciarTour(vistaInicial, false);
}

crearControladorTutorial();
