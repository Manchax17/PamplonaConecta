:- module(base_datos, [leer_grafo/3, leer_contexto_recomendaciones/3,
                       sqlite_consulta/5, aplicar_sql/3, preparar_esquema/1]).

:- use_module(library(crypto), [hex_bytes/2]).
:- use_module(library(http/json)).
:- use_module(library(pcre), [re_match/2]).
:- use_module(library(process)).
:- use_module(library(readutil), [read_file_to_string/3]).
:- use_module(library(utf8), [utf8_codes//1]).

leer_grafo(Archivo, Usuarios, Amistades) :-
    consulta_grafo(Grafo),
    string_concat(Grafo, ";", Consulta),
    sqlite_consulta(Archivo, lectura, Consulta, [], Filas),
    separar_filas(Filas, Usuarios, Amistades, [], []).

% Una sentencia lee grafo y moderación de la misma instantánea de SQLite.
leer_contexto_recomendaciones(Archivo, Yo, contexto(Usuarios, Amistades, Reportes, Ocultos)) :-
    number_string(Yo, Actor),
    consulta_grafo(Grafo),
    string_concat(Grafo, "
        UNION ALL
        SELECT 'reporte', NULL, NULL, NULL, NULL, NULL, actor_id, destinatario_id
        FROM reportes
        UNION ALL
        SELECT 'oculto', NULL, NULL, NULL, NULL, NULL, actor_id, destinatario_id
        FROM ocultamientos WHERE actor_id = @yo;", Consulta),
    sqlite_consulta(Archivo, lectura, Consulta, [yo-Actor], Filas),
    separar_filas(Filas, Usuarios, Amistades, Reportes, Ocultos).

consulta_grafo("SELECT 'usuario' AS tipo, u.id, u.nombre, u.programa,
                       COALESCE(p.biografia, '') AS biografia,
                       COALESCE(p.amigos_publicos, 1) AS amigos_publicos,
                       NULL AS usuario_a, NULL AS usuario_b
                FROM usuarios u LEFT JOIN perfiles p ON p.usuario_id = u.id
                UNION ALL
                SELECT 'amistad', NULL, NULL, NULL, NULL, NULL, usuario_a, usuario_b
                FROM amistades").

preparar_esquema(Archivo) :-
    sqlite_consulta(Archivo, lectura, "PRAGMA user_version;", [], [Fila]),
    Version = Fila.user_version,
    (   Version == 5 -> true
    ;   memberchk(Version, [0, 1, 2, 3, 4]) -> aplicar_sql(Archivo, 'esquema.sql', [])
    ;   throw(error(domain_error(version_esquema, Version), _))
    ).

aplicar_sql(Archivo, Nombre, Parametros) :-
    source_file(aplicar_sql(_, _, _), Fuente),
    file_directory_name(Fuente, Directorio),
    directory_file_path(Directorio, Nombre, Ruta),
    read_file_to_string(Ruta, SQL, [encoding(utf8)]),
    sqlite_consulta(Archivo, escritura, SQL, Parametros, []).

% SQL y nombres de parámetros provienen del código; los valores se ligan como texto UTF-8.
sqlite_consulta(Archivo, Modo, SQL, Parametros, Filas) :-
    opciones_modo(Modo, Opciones, Diagnostico),
    phrase(ligar_parametros(Parametros), Enlaces),
    % Los valores ligados no deben quedar visibles en los argumentos del proceso.
    append(Enlaces, ["PRAGMA foreign_keys=ON;", SQL], Lineas),
    atomics_to_string(Lineas, "\n", Lote),
    append(['-batch', '-bail', '-json', '-init', '/dev/null', '-cmd', '.timeout 2500'|Opciones],
           [Archivo], Argumentos),
    process_create(path(sqlite3), Argumentos,
        [stdin(pipe(Entrada, [encoding(utf8)])), stdout(pipe(Salida, [encoding(utf8)])),
         process(Proceso)|Diagnostico]),
    setup_call_cleanup(
        true,
        setup_call_cleanup(true,
            ( setup_call_cleanup(true, format(Entrada, '~s~n', [Lote]), close(Entrada)),
              read_string(Salida, _, JSON) ),
            close(Salida)),
        process_wait(Proceso, Estado)
    ),
    (   Estado == exit(0)
    ->  true
    ;   throw(error(sqlite3(Estado), _))
    ),
    (   JSON == ""
    ->  Filas = []
    ;   atom_json_dict(JSON, Filas, [])
    ).

opciones_modo(lectura, ['-readonly'], []).
opciones_modo(escritura, [], []).
opciones_modo(privada, [], [stderr(null)]).

ligar_parametros([]) --> [].
ligar_parametros([Par|Pares]) --> ['.parameter init'], ligar_pares([Par|Pares]).

ligar_pares([]) --> [].
ligar_pares([Nombre-Valor|Resto]) -->
    { re_match("\\A[a-z_][a-z_0-9]*\\z", Nombre),
      string_codes(Valor, Codigos),
      phrase(utf8_codes(Codigos), Bytes),
      hex_bytes(Hex, Bytes),
      format(atom(Comando), '.parameter set @~a "CAST(X\'~a\' AS TEXT)"', [Nombre, Hex])
    },
    [Comando],
    ligar_pares(Resto).

separar_filas([], [], [], [], []).
separar_filas([Fila|Filas], [Usuario|Usuarios], Amistades, Reportes, Ocultos) :-
    _{tipo:"usuario", id:Id, nombre:Nombre, programa:Programa,
      biografia:Bio, amigos_publicos:Publicos} :< Fila,
    Usuario = usuario(Id, Nombre, Programa, Bio, Publicos),
    separar_filas(Filas, Usuarios, Amistades, Reportes, Ocultos).
separar_filas([Fila|Filas], Usuarios, [enlace(A, B)|Amistades], Reportes, Ocultos) :-
    _{tipo:"amistad", usuario_a:A, usuario_b:B} :< Fila,
    separar_filas(Filas, Usuarios, Amistades, Reportes, Ocultos).
separar_filas([Fila|Filas], Usuarios, Amistades, [reporte(A, B)|Reportes], Ocultos) :-
    _{tipo:"reporte", usuario_a:A, usuario_b:B} :< Fila,
    separar_filas(Filas, Usuarios, Amistades, Reportes, Ocultos).
separar_filas([Fila|Filas], Usuarios, Amistades, Reportes, [oculto(A, B)|Ocultos]) :-
    _{tipo:"oculto", usuario_a:A, usuario_b:B} :< Fila,
    separar_filas(Filas, Usuarios, Amistades, Reportes, Ocultos).
