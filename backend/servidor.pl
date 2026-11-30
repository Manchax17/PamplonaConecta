:- module(servidor, [main/0]).

:- use_module(library(http/http_dispatch)).
:- use_module(library(http/http_error)).
:- use_module(library(http/thread_httpd)).
:- use_module(library(http/http_files)).
:- use_module(base_datos, [preparar_esquema/1]).
:- use_module(autenticacion, [sembrar_cuentas_demo/1]).
:- use_module(recuperacion, [preparar_buzon/2]).
:- use_module(api, []).

:- multifile user:file_search_path/2.
:- prolog_load_context(directory, Backend),
   directory_file_path(Backend, '../frontend', Ruta),
   absolute_file_name(Ruta, Frontend, [file_type(directory), access(read)]),
   assertz(user:file_search_path(pamplona_frontend, Frontend)).

:- http_handler(root(.), servir_pagina, [method(get)]).
:- http_handler(root(recuperar), servir_pagina, [method(get)]).
:- http_handler(root(restablecer), servir_pagina, [method(get)]).
:- http_handler(root('estilos.css'), http_reply_file(pamplona_frontend('estilos.css'), []), [method(get)]).
:- http_handler(root('src/cliente_api.js'), http_reply_file(pamplona_frontend('src/cliente_api.js'), []), [method(get)]).
:- http_handler(root('src/social.js'), http_reply_file(pamplona_frontend('src/social.js'), []), [method(get)]).
:- http_handler(root('src/moderacion.js'), http_reply_file(pamplona_frontend('src/moderacion.js'), []), [method(get)]).
:- http_handler(root('src/mensajes.js'), http_reply_file(pamplona_frontend('src/mensajes.js'), []), [method(get)]).
:- http_handler(root(inspector), servir_inspector('inspector.html'), [method(get)]).
:- http_handler(root('inspector.css'), servir_inspector('inspector.css'), [method(get)]).
:- http_handler(root('src/inspector.js'), servir_inspector('src/inspector.js'), [method(get)]).
:- initialization(main, main).

servir_pagina(Peticion) :-
    http_reply_file(pamplona_frontend('index.html'), [], Peticion).

servir_inspector(Archivo, Peticion) :-
    (   memberchk(modo_inspector(true), Peticion)
    ->  format('Cache-Control: no-store~n'),
        http_reply_file(pamplona_frontend(Archivo), [cache(false)], Peticion)
    ;   memberchk(path(Ruta), Peticion),
        throw(http_reply(not_found(Ruta)))
    ).

main :-
    current_prolog_flag(argv, Args),
    (   Args = [PuertoTexto, Archivo|Opciones], opcion_arranque(Opciones, Demo, Inspector),
        catch(atom_number(PuertoTexto, Puerto), _, fail), integer(Puerto), between(1, 65535, Puerto)
    ->  absolute_file_name(Archivo, Base, [access(read)]),
        preparar_esquema(Base),
        (   Demo == true
        ->  preparar_buzon(Base, Buzon), sembrar_cuentas_demo(Base), Modo = buzon(Buzon)
        ;   Modo = normal
        ),
        http_server(despachar(Base, Modo, Inspector, Puerto), [port('127.0.0.1':Puerto)]),
        format('Pamplona Conecta: http://127.0.0.1:~d/~n', [Puerto]),
        thread_get_message(detener)
    ;   format(user_error, 'Uso: swipl -q -s backend/servidor.pl -- PUERTO ARCHIVO_SQLITE [--demo | --inspector]~n', []),
        halt(2)
    ).

opcion_arranque([], false, false).
opcion_arranque(['--demo'], true, false).
opcion_arranque(['--inspector'], false, true).

despachar(Base, Modo, Inspector, Puerto, Peticion) :-
    http_dispatch([base_datos(Base), modo_demo(Modo), modo_inspector(Inspector), puerto_local(Puerto)|Peticion]).
