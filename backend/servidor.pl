:- module(servidor, [main/0]).

:- use_module(library(http/http_dispatch)).
:- use_module(library(http/http_error)).
:- use_module(library(http/thread_httpd)).
:- use_module(library(http/http_files)).
:- use_module(base_datos, [aplicar_sql/3]).
:- use_module(autenticacion, [sembrar_cuentas_demo/1]).
:- use_module(api, []).

:- multifile user:file_search_path/2.
:- prolog_load_context(directory, Backend),
   directory_file_path(Backend, '../frontend', Ruta),
   absolute_file_name(Ruta, Frontend, [file_type(directory), access(read)]),
   assertz(user:file_search_path(pamplona_frontend, Frontend)).

:- http_handler(root(.), http_reply_file(pamplona_frontend('index.html'), []), [method(get)]).
:- http_handler(root('estilos.css'), http_reply_file(pamplona_frontend('estilos.css'), []), [method(get)]).
:- http_handler(root('src/cliente_api.js'), http_reply_file(pamplona_frontend('src/cliente_api.js'), []), [method(get)]).
:- initialization(main, main).

main :-
    current_prolog_flag(argv, Args),
    (   Args = [PuertoTexto, Archivo|Opciones], memberchk(Opciones, [[], ['--demo']]),
        catch(atom_number(PuertoTexto, Puerto), _, fail), integer(Puerto), between(1, 65535, Puerto)
    ->  absolute_file_name(Archivo, Base, [access(read)]),
        aplicar_sql(Base, 'esquema.sql', []),
        ( Opciones == ['--demo'] -> sembrar_cuentas_demo(Base) ; true ),
        http_server(despachar(Base), [port('127.0.0.1':Puerto)]),
        format('Pamplona Conecta: http://127.0.0.1:~d/~n', [Puerto]),
        thread_get_message(detener)
    ;   format(user_error, 'Uso: swipl -q -s backend/servidor.pl -- PUERTO ARCHIVO_SQLITE [--demo]~n', []),
        halt(2)
    ).

despachar(Base, Peticion) :-
    http_dispatch([base_datos(Base)|Peticion]).
