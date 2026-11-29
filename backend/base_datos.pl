:- module(base_datos, [leer_grafo/3]).

:- use_module(library(http/json)).
:- use_module(library(process)).

% Una sola consulta lee el grafo desde una instantánea de SQLite.
leer_grafo(Archivo, Usuarios, Amistades) :-
    Consulta = "SELECT 'usuario' AS tipo, id, nombre, programa,
                       NULL AS usuario_a, NULL AS usuario_b
                FROM usuarios
                UNION ALL
                SELECT 'amistad', NULL, NULL, NULL, usuario_a, usuario_b
                FROM amistades;",
    process_create(path(sqlite3),
                   ['-batch', '-bail', '-readonly', '-json', '-init', '/dev/null', Archivo, Consulta],
                   [stdout(pipe(Salida)), process(Proceso)]),
    setup_call_cleanup(
        true,
        setup_call_cleanup(true, read_string(Salida, _, JSON), close(Salida)),
        process_wait(Proceso, Estado)
    ),
    (   Estado == exit(0)
    ->  true
    ;   throw(error(sqlite3(Estado), _))
    ),
    (   JSON == ""
    ->  Filas = []
    ;   atom_json_dict(JSON, Filas, [])
    ),
    separar_filas(Filas, Usuarios, Amistades).

separar_filas([], [], []).
separar_filas([Fila|Filas], [usuario(Id, Nombre, Programa)|Usuarios], Amistades) :-
    _{tipo:"usuario", id:Id, nombre:Nombre, programa:Programa} :< Fila,
    separar_filas(Filas, Usuarios, Amistades).
separar_filas([Fila|Filas], Usuarios, [enlace(A, B)|Amistades]) :-
    _{tipo:"amistad", usuario_a:A, usuario_b:B} :< Fila,
    separar_filas(Filas, Usuarios, Amistades).
