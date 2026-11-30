:- module(api, [requiere_sesion/3]).

:- use_module(library(http/http_dispatch)).
:- use_module(library(http/http_json)).
:- use_module(library(http/http_wrapper), [http_send_header/1]).
:- use_module(autenticacion).
:- use_module(recuperacion, [solicitar_recuperacion/3, restablecer_clave/3]).
:- use_module(grafo_nativo, [leer_contexto_recomendaciones/2]).
:- use_module(persistencia, [con_lectura/2]).
:- use_module(reglas_sociales, [recomendar_evolucion/3]).
:- use_module(social).
:- use_module(moderacion, [registrar_reporte/5, ocultar_persona/3,
                           cantidad_reportes/3, restringido/1]).
:- use_module(mensajes).
:- use_module(inspector, [catalogo_inspector/1, caso_inspector/4]).

:- http_handler(root('api/autenticacion/registro'), responder(registro), [method(post)]).
:- http_handler(root('api/autenticacion/ingreso'), responder(ingreso), [method(post)]).
:- http_handler(root('api/autenticacion/sesion'), responder(sesion), [method(get)]).
:- http_handler(root('api/autenticacion/salir'), responder(salir), [method(post)]).
:- http_handler(root('api/autenticacion/recuperar'), responder(recuperar), [method(post)]).
:- http_handler(root('api/autenticacion/restablecer'), responder(restablecer), [method(post)]).
:- http_handler(root('api/recomendaciones'), responder(recomendaciones), [method(get)]).
:- http_handler(root('api/personas'), responder(personas), [method(get)]).
:- http_handler(root('api/perfil'), responder(perfil), [method(get)]).
:- http_handler(root('api/perfil/editar'), responder(editar_perfil), [method(post)]).
:- http_handler(root('api/solicitudes'), responder(solicitudes), [method(get)]).
:- http_handler(root('api/solicitudes/enviar'), responder(enviar_solicitud), [method(post)]).
:- http_handler(root('api/solicitudes/aceptar'), responder(aceptar_solicitud), [method(post)]).
:- http_handler(root('api/reportes'), responder(reportar), [method(post)]).
:- http_handler(root('api/ocultamientos'), responder(ocultar), [method(post)]).
:- http_handler(root('api/mensajes'), responder(bandeja), [method(get)]).
:- http_handler(root('api/mensajes/hilo'), responder(hilo), [method(get)]).
:- http_handler(root('api/mensajes/enviar'), responder(enviar_mensaje), [method(post)]).
:- http_handler(root('api/diagnostico/arbol'), responder(diagnostico(arbol)), [method(get)]).
:- http_handler(root('api/diagnostico/reglas'), responder(diagnostico(reglas)), [method(get)]).
:- http_handler(root('api/diagnostico/simular'), responder(diagnostico(simular)), [method(post)]).

responder(Accion, Peticion) :-
    format('Cache-Control: no-store~n'),
    catch(( exigir_host_local(Peticion),
            memberchk(base_datos(Base), Peticion),
            once(respuesta(Accion, Base, Peticion))
          -> true
          ;  responder_error(interno)
          ),
          Error, responder_error(Error)).

responder_error(error_api(Estado, Mensaje)) :- !,
    reply_json_dict(_{error:Mensaje}, [status(Estado)]).
responder_error(_) :-
    reply_json_dict(_{error:"No pudimos procesar la petición."}, [status(500)]).

respuesta(registro, Base, Peticion) :-
    datos_json(Peticion, Datos),
    registrar(Base, Datos, Id),
    reply_json_dict(_{usuario_id:Id}, [status(201)]).
respuesta(ingreso, Base, Peticion) :-
    datos_json(Peticion, Datos),
    token_peticion(Peticion, Anterior),
    iniciar_sesion(Base, Datos, Anterior, Usuario, partes(Cookie, Prueba), Duracion),
    aviso_del_titular(Base, Usuario.id, _{usuario:Usuario, prueba_sesion:Prueba}, Cuerpo),
    cookie_sesion(Cookie, Duracion),
    reply_json_dict(Cuerpo).
respuesta(sesion, Base, Peticion) :-
    requiere_sesion(Base, Peticion, Usuario),
    aviso_del_titular(Base, Usuario.id, _{usuario:Usuario}, Cuerpo),
    reply_json_dict(Cuerpo).
respuesta(salir, Base, Peticion) :-
    datos_json(Peticion, _),
    token_peticion(Peticion, Token),
    cerrar_sesion(Base, Token),
    cookie_sesion('', 0),
    reply_json_dict(_{estado:ok}).
respuesta(recuperar, Base, Peticion) :-
    datos_json(Peticion, Datos),
    exigir_buzon(Peticion, Buzon),
    solicitar_recuperacion(Base, Buzon, Datos),
    reply_json_dict(_{mensaje:"Si el correo está registrado, habrá un enlace de recuperación en el buzón de demostración."},
                    [status(202)]).
respuesta(restablecer, Base, Peticion) :-
    datos_json(Peticion, Datos),
    exigir_buzon(Peticion, Buzon),
    restablecer_clave(Base, Buzon, Datos),
    reply_json_dict(_{mensaje:"Contraseña restablecida. Ya puedes iniciar sesión."}).
respuesta(recomendaciones, Base, Peticion) :-
    requiere_sesion(Base, Peticion, Usuario),
    leer_contexto_recomendaciones(Base, Contexto),
    recomendar_evolucion(Contexto, Usuario.id, Lista),
    reply_json_dict(_{usuario:Usuario, recomendaciones:Lista}).
respuesta(personas, Base, Peticion) :-
    requiere_sesion(Base, Peticion, Usuario),
    datos_validos((parametro_url(Peticion, q, Texto), normalize_space(string(Q), Texto),
                   string_length(Q, Largo), between(1, 120, Largo))),
    buscar_personas(Base, Usuario.id, Q, Personas),
    reply_json_dict(_{personas:Personas}).
respuesta(perfil, Base, Peticion) :-
    requiere_sesion(Base, Peticion, Usuario),
    datos_validos((parametro_url(Peticion, id, Texto), number_string(Id, Texto), id_valido(Id))),
    con_lectura(Base, (leer_perfil(Base, Usuario.id, Id, Datos),
                       cantidad_reportes(Base, Id, Total))),
    ( restringido(Total) -> Perfil = Datos.put(restringido, true) ; Perfil = Datos ),
    reply_json_dict(_{perfil:Perfil}).
respuesta(editar_perfil, Base, Peticion) :-
    requiere_sesion(Base, Peticion, Usuario),
    datos_json(Peticion, Datos),
    datos_validos((dict_pairs(Datos, _, [amigos_publicos-Publico, biografia-Bio]),
                   memberchk(Publico, [true, false]), string(Bio),
                   string_length(Bio, Largo), Largo =< 500, \+ sub_string(Bio, _, 1, _, "\u0000"))),
    editar_perfil(Base, Usuario.id, Bio, Publico),
    reply_json_dict(_{estado:ok}).
respuesta(solicitudes, Base, Peticion) :-
    requiere_sesion(Base, Peticion, Usuario),
    listar_solicitudes(Base, Usuario.id, Solicitudes),
    reply_json_dict(_{solicitudes:Solicitudes}).
respuesta(enviar_solicitud, Base, Peticion) :-
    requiere_sesion(Base, Peticion, Usuario),
    id_json(Peticion, destinatario_id, Destino),
    enviar_solicitud(Base, Usuario.id, Destino, Id),
    reply_json_dict(_{solicitud_id:Id}, [status(201)]).
respuesta(aceptar_solicitud, Base, Peticion) :-
    requiere_sesion(Base, Peticion, Usuario),
    id_json(Peticion, solicitud_id, Id),
    aceptar_solicitud(Base, Usuario.id, Id),
    reply_json_dict(_{estado:ok}).

respuesta(reportar, Base, Peticion) :-
    requiere_sesion(Base, Peticion, Usuario),
    datos_json(Peticion, Datos),
    datos_validos(datos_reporte(Datos, Id, Motivo, Comentario)),
    registrar_reporte(Base, Usuario.id, Id, Motivo, Comentario),
    reply_json_dict(_{estado:ok}, [status(201)]).
respuesta(ocultar, Base, Peticion) :-
    requiere_sesion(Base, Peticion, Usuario),
    id_json(Peticion, destinatario_id, Id),
    ocultar_persona(Base, Usuario.id, Id),
    reply_json_dict(_{estado:ok}).

respuesta(bandeja, Base, Peticion) :-
    requiere_sesion(Base, Peticion, Usuario),
    datos_validos(\+ memberchk(search(_), Peticion)),
    listar_conversaciones(Base, Usuario.id, Conversaciones, Total),
    reply_json_dict(_{conversaciones:Conversaciones, total_spam:Total}).
respuesta(hilo, Base, Peticion) :-
    requiere_sesion(Base, Peticion, Usuario),
    datos_validos(parametros_hilo(Peticion, Id, Antes)),
    leer_hilo(Base, Usuario.id, Id, Antes, Hilo),
    reply_json_dict(Hilo).
respuesta(enviar_mensaje, Base, Peticion) :-
    requiere_sesion(Base, Peticion, Usuario),
    datos_validos(\+ memberchk(search(_), Peticion)),
    datos_json(Peticion, Datos),
    datos_validos((dict_pairs(Datos, _, [destinatario_id-Id, texto-Texto]), id_valido(Id),
                   string(Texto), string_length(Texto, Largo), between(1, 1000, Largo),
                   \+ sub_string(Texto, _, 1, _, "\u0000"),
                   normalize_space(string(NoVacio), Texto), NoVacio \== "")),
    guardar_mensaje(Base, Usuario.id, Id, Texto, Mensaje),
    reply_json_dict(_{mensaje_id:Mensaje}, [status(201)]).

respuesta(diagnostico(Accion), Base, Peticion) :-
    (   memberchk(modo_inspector(Modo), Peticion), Modo == true
    ->  true
    ;   throw(error_api(404, "Diagnóstico no disponible."))
    ),
    origen_inspector(Peticion),
    requiere_sesion(Base, Peticion, _),
    diagnostico(Accion, Peticion, Datos),
    reply_json_dict(Datos).

origen_inspector(Peticion) :-
    findall(Origen, member(origin(Origen), Peticion), Origenes),
    memberchk(host(Host), Peticion), memberchk(puerto_local(Puerto), Peticion),
    ( Puerto == 80 -> format(atom(Local), 'http://~a', [Host])
    ; format(atom(Local), 'http://~a:~d', [Host, Puerto])
    ),
    ( ( Origenes == [] ; Origenes == [Local] ) -> true
    ; throw(error_api(403, "Petición no autorizada."))
    ).

diagnostico(reglas, Peticion, Datos) :-
    datos_validos(\+ memberchk(search(_), Peticion)),
    catalogo_inspector(Datos).
diagnostico(arbol, Peticion, Datos) :-
    datos_validos((memberchk(search(Parametros), Peticion),
                   select(espectador_id=A, Parametros, [candidato_id=B]),
                   id_url(A, Yo), id_url(B, Id), caso_inspector(Yo, Id, _{}, Datos))).
diagnostico(simular, Peticion, Datos) :-
    datos_json(Peticion, Entrada),
    datos_validos((\+ memberchk(search(_), Peticion),
                   dict_pairs(Entrada, _, [candidato_id-Id, espectador_id-Yo, hipoteticos-H]),
                   caso_inspector(Yo, Id, H, Datos))).

parametros_hilo(Peticion, Id, Antes) :-
    memberchk(search(Parametros), Peticion),
    select(id=Valor, Parametros, Resto), id_url(Valor, Id),
    ( Resto == [] -> Antes = 0 ; Resto = [antes=Cursor], id_url(Cursor, Antes) ).

id_url(Valor, Id) :-
    atom(Valor), atom_length(Valor, Largo), between(1, 19, Largo),
    atom_codes(Valor, Digitos), maplist(between(48, 57), Digitos),
    atom_number(Valor, Id), id_valido(Id).

datos_reporte(Datos, Id, Motivo, Comentario) :-
    dict_pairs(Datos, _, Pares),
    (   Pares = [destinatario_id-Id, motivo-Motivo] -> Comentario = ""
    ;   Pares = [comentario-Comentario, destinatario_id-Id, motivo-Motivo]
    ),
    id_valido(Id), memberchk(Motivo, ["perfil_falso", "spam", "acoso", "otro"]),
    string(Comentario), string_length(Comentario, Largo), Largo =< 500,
    \+ sub_string(Comentario, _, 1, _, "\u0000").

aviso_del_titular(Base, Id, Datos, Cuerpo) :-
    cantidad_reportes(Base, Id, Total),
    (   restringido(Total)
    ->  Cuerpo = Datos.put(aviso_restriccion, _{total_reportes:Total})
    ;   Cuerpo = Datos
    ).

parametro_url(Peticion, Campo, Texto) :-
    memberchk(search([Campo=Valor]), Peticion),
    atom(Valor), atom_string(Valor, Texto).

id_json(Peticion, Campo, Id) :-
    datos_json(Peticion, Datos),
    datos_validos((dict_pairs(Datos, _, [Campo-Id]), id_valido(Id))).

id_valido(Id) :- integer(Id), between(1, 9223372036854775807, Id).

datos_validos(Validacion) :-
    ( call(Validacion) -> true ; throw(error_api(400, "Petición inválida.")) ).

requiere_sesion(Base, Peticion, Usuario) :-
    (   token_peticion(Peticion, Token), usuario_sesion(Base, Token, Usuario)
    ->  true
    ;   throw(error_api(401, "Inicia sesión para continuar."))
    ).

exigir_host_local(Peticion) :-
    (   memberchk(host(Host), Peticion), memberchk(Host, ['127.0.0.1', localhost])
    ->  true
    ;   throw(error_api(403, "Petición no autorizada."))
    ).

exigir_buzon(Peticion, demo) :-
    (   memberchk(modo_demo(Modo), Peticion), Modo == buzon(demo)
    ->  true
    ;   throw(error_api(503, "La recuperación solo está disponible en modo demostración."))
    ).

datos_json(Peticion, Datos) :-
    (   memberchk(x_pamplona_request('1'), Peticion),
        memberchk(content_type(Tipo), Peticion), is_json_content_type(Tipo)
    ->  true
    ;   throw(error_api(403, "Petición no autorizada."))
    ),
    (   memberchk(content_length(Largo), Peticion), between(1, 8192, Largo),
        catch(http_read_json_dict(Peticion, Datos), _, fail), is_dict(Datos)
    ->  true
    ;   throw(error_api(400, "Petición inválida."))
    ).

token_peticion(Peticion, Token) :-
    (   memberchk(cookie(Cookies), Peticion), memberchk(pamplona_sesion=Cookie, Cookies),
        memberchk(x_pamplona_session(Prueba), Peticion)
    ->  Token = partes(Cookie, Prueba)
    ;   Token = sin_token
    ).

% Evita que el analizador CGI convierta Max-Age en max_age.
cookie_sesion(Token, Duracion) :-
    format(atom(Cookie), 'pamplona_sesion=~a; Path=/; Max-Age=~d; HttpOnly; SameSite=Strict',
           [Token, Duracion]),
    http_send_header(set_cookie(Cookie)).
