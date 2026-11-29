:- module(api, [requiere_sesion/3]).

:- use_module(library(http/http_dispatch)).
:- use_module(library(http/http_json)).
:- use_module(library(http/http_wrapper), [http_send_header/1]).
:- use_module(autenticacion).
:- use_module(recuperacion, [solicitar_recuperacion/3, restablecer_clave/3]).
:- use_module(base_datos, [leer_grafo/3]).
:- use_module(motor_logico, [recomendar/4]).
:- use_module(social).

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
    cookie_sesion(Cookie, Duracion),
    reply_json_dict(_{usuario:Usuario, prueba_sesion:Prueba}).
respuesta(sesion, Base, Peticion) :-
    requiere_sesion(Base, Peticion, Usuario),
    reply_json_dict(_{usuario:Usuario}).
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
    leer_grafo(Base, Usuarios, Amistades),
    recomendar(Usuario.id, Usuarios, Amistades, Lista),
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
    leer_perfil(Base, Usuario.id, Id, Perfil),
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

exigir_buzon(Peticion, Buzon) :-
    (   memberchk(modo_demo(Modo), Peticion), Modo = buzon(Buzon)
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
