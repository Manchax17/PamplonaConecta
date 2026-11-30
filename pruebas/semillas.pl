:- begin_tests(semillas).

:- use_module('../backend/catalogo_ficticio').
:- use_module('../backend/persistencia', [leer_archivo/2]).
:- use_module(library(filesex)).
:- use_module(library(http/json), [json_write_dict/2]).
:- use_module(library(process)).
:- use_module(library(crypto), [crypto_password_hash/2]).
:- use_module(library(readutil)).

abrir(Dir) :- tmp_file(semillas_pruebas, Dir), make_directory(Dir), chmod(Dir, 0o700).
limpiar(Dir) :- delete_directory_and_contents(Dir).

cli(Args, Estado, Salida, Error) :-
    source_file(cli(_, _, _, _), Fuente), file_directory_name(Fuente, Pruebas),
    directory_file_path(Pruebas, '../scripts/poblar_red.pl', Script),
    setup_call_cleanup(
        process_create(path(swipl), ['-q', '-s', Script, --|Args],
                       [stdout(pipe(Out)), stderr(pipe(Err)), process(Pid)]),
        (read_string(Out, _, Salida), read_string(Err, _, Error), process_wait(Pid, Estado)),
        (close(Out), close(Err))).

crear(Dir, Nombre, Base, Hechos) :-
    directory_file_path(Dir, Nombre, Base),
    cli(['--salida', Base], Estado, Salida, Error),
    format(string(Esperada), 'Base de demostración creada: ~a~n', [Base]),
    assertion(resultado(Estado, Salida, Error) == resultado(exit(0), Esperada, "")),
    leer_archivo(Base, Hechos).

hashes(Hechos, Hashes) :-
    findall(Id-Correo-Hash, member(cuenta(Id, Correo, Hash), Hechos), Cuentas),
    findall(Id-Correo, member(Id-Correo-_, Cuentas), Correos),
    findall(Id-Correo, correo_demo(Id, Correo), Esperados),
    assertion(Correos == Esperados),
    findall(Hash, member(_-_-Hash, Cuentas), Valores), sort(Valores, Hashes),
    assertion(length(Hashes, 100)),
    forall(member(Hash, Hashes),
           (atom_string(Atomo, Hash), assertion(crypto_password_hash("PamplonaDemo2026!", Atomo)))).

correo_demo(Id, Correo) :-
    nth1(Id, [maria, ana, luis, carlos, natalia], Nombre),
    format(string(Correo), '~a@unipamplona.edu.co', [Nombre]).
correo_demo(Id, Correo) :-
    between(6, 100, Id), format(string(Correo), 'demo~|~`0t~d~3+@example.invalid', [Id]).

no_es_cuenta(Hecho) :- functor(Hecho, Nombre, _), Nombre \== cuenta.

 test(catalogo_repetible_con_hashes_distintos, [setup(abrir(Dir)), cleanup(limpiar(Dir))]) :-
    crear(Dir, 'red.db', Base, Hechos), crear(Dir, 'otra.db', _, Otros),
    hashes(Hechos, Hashes), hashes(Otros, OtrosHashes), assertion(\+ (member(H, Hashes), memberchk(H, OtrosHashes))),
    include(no_es_cuenta, Hechos, Datos), include(no_es_cuenta, Otros, OtrosDatos),
    assertion(Datos == OtrosDatos),
    assertion(aggregate_all(count, member(usuario(_, _, _), Datos), 100)),
    assertion(aggregate_all(count, member(amistad(_, _), Datos), 400)),
    assertion(aggregate_all(count, member(perfil(_, _, 0), Datos), 10)),
    assertion(memberchk(perfil(5, "Perfil ficticio con lista de amigos privada.", 0), Datos)),
    findall(A-B, member(reporte(A, B, _, _), Datos), Reportes),
    assertion(Reportes == [11-7,12-7,13-7,14-7,15-7,16-8,17-8,18-8,19-8,20-8]),
    findall(I-A-B, member(mensaje(I, A, B, _, _), Datos), Mensajes),
    assertion(Mensajes == [1-2-1,2-1-2,3-7-1,4-1-8]),
    assertion(length(Datos, 524)),
    read_file_to_codes(Base, Antes, [type(binary)]),
    directory_file_path(Dir, 'colgante.db', Enlace), directory_file_path(Dir, 'ausente.db', Ausente),
    link_file(Ausente, Enlace, symbolic), directory_files(Dir, Archivos),
    forall(member(Ruta, [Base, Enlace, Dir]),
           (cli(['--salida', Ruta], Estado, Salida, Error),
            format(string(Esperado), 'Error: la salida ya existe; no se sobrescribió nada: ~a~n', [Ruta]),
            assertion(resultado(Estado, Salida, Error) == resultado(exit(1), "", Esperado)),
            assertion(read_file_to_codes(Base, Antes, [type(binary)])),
            assertion(read_link(Enlace, Ausente, _)), assertion(\+ exists_file(Ausente)),
            assertion(directory_files(Dir, Archivos)))).

 test(uso_claro_sin_crear, [setup(abrir(Dir)), cleanup(limpiar(Dir))]) :-
    directory_file_path(Dir, 'red.db', Base), directory_files(Dir, Archivos),
    forall(member(Args, [[], ['--salida'], ['--sal', Base], ['--salida', Base, extra]]),
           (cli(Args, Estado, Salida, Error),
            assertion(resultado(Estado, Salida, Error) == resultado(exit(2), "",
                "Uso: swipl -q -s scripts/poblar_red.pl -- --salida ARCHIVO_DB\n")),
            assertion(directory_files(Dir, Archivos)))).

 test(loader_rechaza_version_forma_o_referencias, [setup(abrir(Dir)), cleanup(limpiar(Dir))]) :-
    U = _{id:1, nombre:"Persona", programa:"Prueba", correo:"p1@example.invalid"},
    Valido = _{version:1, usuarios:[U], amistades:[], perfiles_privados:[], reportes:[], mensajes:[], ocultamientos:[]},
    directory_file_path(Dir, 'catalogo.json', Catalogo),
    forall(member(Mal, [_{version:2}, _{extra:[]}, _{usuarios:[U,U]}, _{amistades:[[1,2]]},
                        _{perfiles_privados:[2]}, _{reportes:[_{actor_id:1,destinatario_id:2,motivo:"otro",comentario:""}]},
                        _{mensajes:[_{remitente_id:2,destinatario_id:1,texto:"Hola",enviado_en:1}]},
                        _{ocultamientos:[_{actor_id:1,destinatario_id:1}]}]),
        (setup_call_cleanup(open(Catalogo, write, Stream, [encoding(utf8)]),
                            json_write_dict(Stream, Valido.put(Mal)), close(Stream)),
         read_file_to_codes(Catalogo, Antes, [type(binary)]),
         catch((catalogo_de_archivo(Catalogo, _, _), Resultado = aceptado), Error, Resultado = Error),
         assertion(Resultado == catalogo_ficticio_invalido),
         assertion(read_file_to_codes(Catalogo, Antes, [type(binary)])))).

:- end_tests(semillas).
