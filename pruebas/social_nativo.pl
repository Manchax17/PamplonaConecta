:- begin_tests(social_nativo).

:- use_module('../backend/persistencia', [crear_db/2, iniciar_db/1, cerrar_db/0, leer_archivo/2]).
:- use_module('../backend/social').
:- use_module('../backend/moderacion').
:- use_module('../backend/mensajes').
:- use_module('../backend/grafo_nativo', [leer_grafo/3, leer_contexto_recomendaciones/2, contexto_de_hechos/2]).
:- use_module('../backend/reglas_sociales', [evaluar_candidato/4]).
:- use_module(library(filesex), [chmod/2, delete_directory_and_contents/1]).

semilla(Hechos) :-
    Usuarios = [usuario(4,"Darío","Sistemas"), usuario(2,"Berta","Datos"),
                usuario(6,"Felipe","Datos"), usuario(3,"Celia","Sistemas"),
                usuario(1,"Ángela","Sistemas"), usuario(5,"Elena","Datos")],
    findall(cuenta(Id, Correo, "hash ficticio"),
            (member(usuario(Id, _, _), Usuarios), format(string(Correo), '~d@example.invalid', [Id])),
            Cuentas),
    append([Usuarios, Cuentas, [amistad(1,3), amistad(3,4)]], Hechos).

abrir(Dir, Base, Extras) :-
    tmp_file(social_nativo, Dir), make_directory(Dir), chmod(Dir, 0o700),
    directory_file_path(Dir, 'datos.db', Base),
    semilla(Hechos), append(Hechos, Extras, Datos),
    catch((crear_db(Base, Datos), iniciar_db(Base)), E, (limpiar(Dir), throw(E))).

limpiar(Dir) :- setup_call_cleanup(true, cerrar_db, delete_directory_and_contents(Dir)).
reiniciar(Base) :- cerrar_db, iniciar_db(Base).

denegado(Goal, Estado, Texto) :-
    catch((call(Goal) -> Resultado = exito ; Resultado = fallo), E, Resultado = E),
    assertion(Resultado == error_api(Estado, Texto)).

conexion(Base, Yo, Id, Estado) :-
    leer_perfil(Base, Yo, Id, Perfil), assertion(Perfil.conexion == Estado).

solicitudes(Base, Yo, Esperadas) :-
    listar_solicitudes(Base, Yo, Lista), assertion(Lista =@= Esperadas).

test(solicitudes_identidad_unicidad_y_contador,
     [setup(abrir(Dir, Base, [])), cleanup(limpiar(Dir))]) :-
    Conflicto = "Ya hay una conexión o solicitud pendiente.",
    Ausente = "No encontramos esa solicitud pendiente.",
    denegado(enviar_solicitud(Base, 1, 1, _), 400, "No puedes conectarte contigo."),
    denegado(enviar_solicitud(Base, 1, 99, _), 404, "No encontramos a esa persona."),
    denegado(enviar_solicitud(Base, 99, 1, _), 404, "No encontramos a esa persona."),
    denegado(enviar_solicitud(Base, 3, 1, _), 409, Conflicto),
    solicitudes(Base, 1, []), solicitudes(Base, 4, []), conexion(Base, 1, 4, ninguna),
    enviar_solicitud(Base, 4, 1, Primero), assertion(Primero == 1),
    Entrada = [_{id:1, remitente:_{id:4, nombre:"Darío"}}],
    solicitudes(Base, 1, Entrada), solicitudes(Base, 4, []), solicitudes(Base, 2, []),
    conexion(Base, 4, 1, "enviada"), conexion(Base, 1, 4, "recibida"),
    denegado(enviar_solicitud(Base, 4, 1, _), 409, Conflicto),
    denegado(enviar_solicitud(Base, 1, 4, _), 409, Conflicto),
    denegado(aceptar_solicitud(Base, 4, 1), 404, Ausente),
    denegado(aceptar_solicitud(Base, 2, 1), 404, Ausente),
    denegado(aceptar_solicitud(Base, 1, 9), 404, Ausente),
    solicitudes(Base, 1, Entrada), conexion(Base, 1, 4, "recibida"),
    reiniciar(Base), solicitudes(Base, 1, Entrada),
    aceptar_solicitud(Base, 1, 1),
    denegado(aceptar_solicitud(Base, 1, 1), 404, Ausente),
    denegado(enviar_solicitud(Base, 1, 4, _), 409, Conflicto),
    reiniciar(Base), solicitudes(Base, 1, []),
    conexion(Base, 1, 4, amistad), conexion(Base, 4, 1, amistad),
    leer_perfil(Base, 1, 1, Propio),
    assertion(Propio.amigos =@= [_{id:3,nombre:"Celia"}, _{id:4,nombre:"Darío"}]),
    enviar_solicitud(Base, 5, 1, Segundo), assertion(Segundo == 2),
    enviar_solicitud(Base, 2, 1, Tercero), assertion(Tercero == 3),
    solicitudes(Base, 1, [_{id:2,remitente:_{id:5,nombre:"Elena"}},
                          _{id:3,remitente:_{id:2,nombre:"Berta"}}]).

test(perfil_y_busqueda_con_privacidad, [setup(abrir(Dir, Base, [])), cleanup(limpiar(Dir))]) :-
    buscar_personas(Base, 1, "sIsTeMaS", Personas),
    assertion(Personas =@= [_{id:3,nombre:"Celia",programa:"Sistemas"},
                            _{id:4,nombre:"Darío",programa:"Sistemas"}]),
    buscar_personas(Base, 1, "DARÍO", [Dario]), assertion(Dario.id == 4),
    buscar_personas(Base, 1, "@example.invalid", SinResultados), assertion(SinResultados == []),
    denegado(leer_perfil(Base, 1, 99, _), 404, "No encontramos a esa persona."),
    leer_perfil(Base, 1, 4, Publico),
    assertion(Publico =@= _{id:4,nombre:"Darío",programa:"Sistemas",biografia:"",amigos_publicos:true,
                           amigos:[_{id:3,nombre:"Celia"}],conexion:ninguna,
                           amigos_en_comun:[_{id:3,nombre:"Celia"}],total_amigos_en_comun:1}),
    editar_perfil(Base, 3, "Música\ny lógica", true), editar_perfil(Base, 3, "Otra bio", false),
    reiniciar(Base), leer_perfil(Base, 1, 3, Ajeno),
    assertion(Ajeno.biografia == "Otra bio"), assertion(Ajeno.amigos_publicos == false),
    assertion(Ajeno.amigos == []), assertion(Ajeno.conexion == amistad),
    leer_perfil(Base, 3, 3, Propio), assertion(Propio.conexion == propia),
    assertion(Propio.amigos =@= [_{id:1,nombre:"Ángela"}, _{id:4,nombre:"Darío"}]),
    leer_perfil(Base, 1, 4, TrasOcultarArista),
    assertion(TrasOcultarArista.amigos == []), assertion(TrasOcultarArista.amigos_en_comun == []),
    assertion(TrasOcultarArista.total_amigos_en_comun == 0),
    buscar_personas(Base, 1, "Otra bio", SinBio), assertion(SinBio == []).

visibles(Base, Yo, Esperados) :-
    Candidatos = [_{id:4}, _{id:5}, _{id:6}],
    filtrar_recomendaciones(Base, Yo, Candidatos, Lista),
    maplist(id_de, Lista, Ids), assertion(Ids == Esperados).

id_de(Fila, Id) :- Id = Fila.id.

reportar(Base, Actor) :- registrar_reporte(Base, Actor, 4, "spam", "Comentario no público").

test(moderacion_local_umbral_y_rechazos, [setup(abrir(Dir, Base, [])), cleanup(limpiar(Dir))]) :-
    denegado(registrar_reporte(Base, 1, 1, "otro", ""), 400, "No puedes reportarte."),
    denegado(registrar_reporte(Base, 1, 99, "otro", ""), 404, "No encontramos a esa persona."),
    denegado(ocultar_persona(Base, 1, 1), 400, "No puedes ocultarte."),
    denegado(ocultar_persona(Base, 1, 99), 404, "No encontramos a esa persona."),
    denegado(ocultar_persona(Base, 99, 4), 404, "No encontramos a esa persona."),
    cantidad_reportes(Base, 1, Cero), assertion(Cero == 0), visibles(Base, 1, [4,5,6]),
    ocultar_persona(Base, 1, 5), ocultar_persona(Base, 1, 5),
    cantidad_reportes(Base, 5, Ocultos), assertion(Ocultos == 0),
    visibles(Base, 1, [4,6]), visibles(Base, 2, [4,5,6]),
    maplist(reportar(Base), [1,2,3,5]),
    denegado(registrar_reporte(Base, 1, 4, "otro", ""), 409, "Ya reportaste a esta persona."),
    cantidad_reportes(Base, 4, Cuatro), assertion(Cuatro == 4), assertion(\+ restringido(Cuatro)),
    visibles(Base, 1, [6]), visibles(Base, 6, [4,5,6]),
    reportar(Base, 6), reiniciar(Base),
    cantidad_reportes(Base, 4, Cinco), assertion(Cinco == 5), assertion(restringido(Cinco)),
    visibles(Base, 1, [6]), visibles(Base, 6, [5,6]),
    denegado(registrar_reporte(Base, 6, 4, "otro", ""), 409, "Ya reportaste a esta persona.").

buzon(Base, Yo, Esperados, Spam) :-
    listar_conversaciones(Base, Yo, Lista, Total),
    assertion(Lista =@= Esperados), assertion(Total == Spam).

resumen(Id, Nombre, Texto, Bandeja, _{persona:_{id:Id,nombre:Nombre},ultimo_texto:Texto,bandeja:Bandeja}).

test(mensajes_identidad_orden_y_reinicio, [setup(abrir(Dir, Base, [])), cleanup(limpiar(Dir))]) :-
    denegado(guardar_mensaje(Base, 1, 1, "yo", _), 400, "No puedes enviarte mensajes."),
    denegado(leer_hilo(Base, 1, 1, 0, _), 400, "No puedes enviarte mensajes."),
    denegado(guardar_mensaje(Base, 1, 99, "nadie", _), 404, "No encontramos a esa persona."),
    denegado(guardar_mensaje(Base, 99, 1, "nadie", _), 404, "No encontramos a esa persona."),
    denegado(leer_hilo(Base, 1, 99, 0, _), 404, "No encontramos a esa persona."),
    buzon(Base, 1, [], 0),
    leer_hilo(Base, 1, 4, 0, Vacio),
    assertion(Vacio =@= _{persona:_{id:4,nombre:"Darío"},bandeja:principal,mensajes:[],hay_anteriores:false}),
    Texto = "¿Hola?\n<script>literal</script> — ñ '",
    guardar_mensaje(Base, 1, 4, Texto, Id1), assertion(Id1 == 1),
    guardar_mensaje(Base, 3, 4, "De Celia", Id2), assertion(Id2 == 2),
    guardar_mensaje(Base, 4, 1, "Te leo", Id3), assertion(Id3 == 3),
    leer_hilo(Base, 1, 4, 0, Hilo), Hilo.mensajes = [M1,M3],
    E1 = M1.enviado_en, E3 = M3.enviado_en,
    assertion(integer(E1)), assertion(integer(E3)), assertion(E1 > 0), assertion(E3 > 0),
    assertion(M1 =@= _{id:1,texto:Texto,propio:true,enviado_en:E1}),
    assertion(M3 =@= _{id:3,texto:"Te leo",propio:false,enviado_en:E3}),
    leer_hilo(Base, 4, 1, 0, Inverso),
    assertion(Inverso =@= _{persona:_{id:1,nombre:"Ángela"},bandeja:principal,hay_anteriores:false,
                            mensajes:[M1.put(propio,false), M3.put(propio,true)]}),
    leer_hilo(Base, 3, 1, 0, Aislado), assertion(Aislado.mensajes == []), buzon(Base, 2, [], 0),
    resumen(1, "Ángela", "Te leo", principal, A), resumen(3, "Celia", "De Celia", principal, C),
    buzon(Base, 4, [A,C], 0),
    reiniciar(Base), leer_hilo(Base, 1, 4, 0, Restaurado), assertion(Restaurado =@= Hilo),
    guardar_mensaje(Base, 1, 4, "Después", Id4), assertion(Id4 == 4).

mensaje_semilla(Id, mensaje(Id, 4, 1, Texto, Instante)) :-
    number_string(Id, Texto), Instante is 1000-Id.

historial(Extras) :- numlist(1, 51, Asc), reverse(Asc, Desc), maplist(mensaje_semilla, Desc, Extras).

test(cursor_y_spam_en_ambas_vistas,
     [setup((historial(Extras), abrir(Dir, Base, Extras))), cleanup(limpiar(Dir))]) :-
    maplist(reportar(Base), [1,2,3,5]),
    leer_hilo(Base, 1, 4, 0, Antes), assertion(Antes.bandeja == principal),
    reportar(Base, 6),
    leer_hilo(Base, 1, 4, 0, Pagina),
    assertion(Pagina.bandeja == spam), assertion(Pagina.hay_anteriores == true),
    maplist(id_de, Pagina.mensajes, Ids), numlist(2, 51, Esperados), assertion(Ids == Esperados),
    leer_hilo(Base, 1, 4, 2, Viejos),
    assertion(Viejos.mensajes =@= [_{id:1,texto:"1",propio:false,enviado_en:999}]),
    assertion(Viejos.bandeja == spam), assertion(Viejos.hay_anteriores == false),
    leer_hilo(Base, 1, 4, 1, Vacio),
    assertion(Vacio.mensajes == []), assertion(Vacio.bandeja == spam), assertion(Vacio.hay_anteriores == false),
    resumen(4, "Darío", "51", spam, Spam), buzon(Base, 1, [Spam], 1),
    resumen(1, "Ángela", "51", principal, Principal), buzon(Base, 4, [Principal], 0),
    leer_hilo(Base, 4, 1, 2, Saliente), assertion(Saliente.bandeja == principal),
    assertion(Saliente.mensajes =@= [_{id:1,texto:"1",propio:true,enviado_en:999}]),
    guardar_mensaje(Base, 2, 4, "Solo saliente", Id), assertion(Id == 52),
    leer_hilo(Base, 2, 4, 0, Otro), assertion(Otro.bandeja == principal),
    enviar_solicitud(Base, 1, 4, Solicitud), buzon(Base, 1, [Spam], 1),
    aceptar_solicitud(Base, 4, Solicitud),
    resumen(4, "Darío", "51", principal, Amigo), buzon(Base, 1, [Amigo], 0),
    leer_hilo(Base, 1, 4, 0, TrasAceptar), assertion(TrasAceptar =@= Antes).

test(contexto_proyectado_sin_adjuntar,
     [setup(abrir(Dir, Base, [])), cleanup(limpiar(Dir))]) :-
    ocultar_persona(Base, 1, 4), reportar(Base, 2), editar_perfil(Base, 4, "Bio", true),
    leer_grafo(Base, Usuarios, Amistades),
    leer_contexto_recomendaciones(Base, Vivo),
    assertion(Vivo == contexto(Usuarios, Amistades, [reporte(2,4)], [oculto(1,4)])),
    assertion(Amistades == [enlace(1,3), enlace(3,4)]),
    assertion(memberchk(usuario(4,"Darío","Sistemas","Bio",1), Usuarios)),
    cerrar_db, leer_archivo(Base, Hechos), contexto_de_hechos(Hechos, Archivo),
    assertion(Archivo == Vivo),
    evaluar_candidato(Archivo, 1, 4, Oculto),
    assertion(Oculto == veredicto{recomendable:false,razon:ocultado_por_ti}),
    evaluar_candidato(Archivo, 4, 1, Visible), assertion(Visible.recomendable == true).

:- end_tests(social_nativo).
