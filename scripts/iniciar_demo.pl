:- use_module('../backend/servidor.pl', []).
:- use_module(library(http/thread_httpd)).
:- use_module(library(process)).
:- initialization(main, main).

main :-
    current_prolog_flag(argv, Args),
    (   Args = ['--abrir', URL]
    ->  abrir_navegador(URL)
    ;   Args = [PuertoTexto, Archivo],
        atom_number(PuertoTexto, Preferido),
        setup_call_cleanup(
            servidor:abrir_base(Archivo, false, Base),
            iniciar(Base, Preferido),
            servidor:cerrar_db)
    ).

iniciar(Base, Preferido) :-
    catch(http_server(servidor:despachar(Base, normal, false, Puerto),
                      [port('127.0.0.1':Preferido)]),
          error(socket_error(eaddrinuse, _), _),
          ( format('Puerto ~d ocupado; buscando un puerto disponible.\n', [Preferido]),
            http_server(servidor:despachar(Base, normal, false, Puerto),
                        [port('127.0.0.1':Puerto)]) )),
    ( var(Puerto) -> Puerto = Preferido ; true ),
    format(atom(URL), 'http://127.0.0.1:~d/', [Puerto]),
    format('Demo independiente; cada inicio crea una base nueva.\nURL: ~w\nUsuario: maria@unipamplona.edu.co\nContraseña: PamplonaDemo2026!\nBase: ~w\nPara terminar: Ctrl+C\n', [URL, Base]),
    flush_output,
    source_file(main, Script),
    ( catch(process_create(path(swipl), ['-q', '-s', Script, '--', '--abrir', URL],
                           [detached(true), stdin(null)]), _, fail)
    -> true
    ;  format(user_error, 'No se pudo abrir el navegador; abre manualmente ~w\n', [URL])
    ),
    thread_get_message(detener).

abrir_navegador(URL) :-
    ( abrir_con('xdg-open', URL) -> true
    ; abrir_con(wslview, URL) -> true
    ; format(user_error, 'No se pudo abrir el navegador; abre manualmente ~w\n', [URL])
    ).

abrir_con(Programa, URL) :-
    catch((process_create(path(Programa), [URL], [process(PID)]),
           process_wait(PID, exit(0))), _, fail).
