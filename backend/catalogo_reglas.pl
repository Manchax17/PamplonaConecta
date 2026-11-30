:- module(catalogo_reglas, [catalogo_reglas/1]).

catalogo_reglas(Lista) :-
    findall(_{modulo:M, predicado:P, aridad:A, descripcion:D}, regla(M, P/A, D), Lista).

% Deducciones del contrato en docs/reglas-prolog.md, no cláusulas individuales.
regla(motor_logico, amigo/3, "Reconoce una amistad en ambas direcciones.").
regla(motor_logico, puente/4, "Identifica un intermediario compartido.").
regla(motor_logico, sugerencia/4, "Encuentra candidatos de segundo grado sin amistad directa.").
regla(motor_logico, enlace_visible/3, "Autoriza la vista de una arista.").
regla(motor_logico, amistades_visibles/4, "Proyecta las aristas visibles para el espectador.").
regla(motor_logico, amigos_en_comun/5, "Enumera amigos en común visibles, sin duplicados.").
regla(moderacion, restringido/1, "Aplica el umbral comunitario de reportes.").
regla(reglas_sociales, enlace_confirmado/2, "Verifica que la arista une usuarios conocidos y distintos.").
regla(reglas_sociales, perfil_privado/2, "Detecta una lista de amigos reservada.").
regla(reglas_sociales, puede_ver_lista_amigos/3, "Autoriza ver la lista completa de amigos.").
regla(reglas_sociales, ruta_deductiva/4, "Prueba caminos visibles de dos o tres saltos.").
regla(reglas_sociales, camino_simple/5, "Recorre una longitud exacta sin revisitar personas.").
regla(reglas_sociales, grado_social/4, "Obtiene el menor grado social de un candidato.").
regla(reglas_sociales, reporteros_distintos/3, "Agrupa reportes de actores distintos por destinatario.").
regla(reglas_sociales, oculta_para_espectador/3, "Detecta un ocultamiento propio del espectador.").
regla(reglas_sociales, reportada_por_espectador/3, "Detecta un reporte propio del espectador.").
regla(reglas_sociales, motivo_exclusion/5, "Resuelve impedimentos simultáneos por precedencia.").
regla(reglas_sociales, mismo_programa/3, "Comprueba que ambos programas son idénticos.").
regla(reglas_sociales, afinidad_alta/2, "Combina dos o más puentes con el mismo programa.").
regla(reglas_sociales, afinidad_media/2, "Detecta cercanía social o académica sin afinidad alta.").
regla(reglas_sociales, afinidad_exploratoria/3, "Detecta una conexión de tercer grado sin otros indicios.").
regla(reglas_sociales, puntaje_relevancia/4, "Pondera puentes, programa y grado mínimo.").
regla(reglas_sociales, evaluar_candidato/4, "Devuelve tarjeta o motivo de exclusión.").
regla(reglas_sociales, recomendar_evolucion/3, "Ordena candidatos elegibles y únicos.").
