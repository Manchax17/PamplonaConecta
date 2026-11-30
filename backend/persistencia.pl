:- module(persistencia,
          [ iniciar_db/1, cerrar_db/0, con_lectura/2, con_transaccion/2,
            hecho/2, agregar/2, quitar/2, siguiente_id/3,
            leer_archivo/2, crear_db/2
          ]).

:- use_module(library(error)).
:- use_module(library(filesex), [chmod/2, link_file/3]).
:- use_module(library(process), [process_create/3, process_wait/2, process_kill/2]).

:- meta_predicate con_lectura(+, 0), con_transaccion(+, 0), con_temporal(+, 2).
:- dynamic adjunta/2, fila/1, contador/2, cambio/0.
:- thread_local ambito/2.

% iniciar_db/1 adjunta un archivo ya creado. Solo una ruta activa por proceso.
% El archivo hermano del candado no se borra: todos deben usar el mismo inodo.
iniciar_db(Archivo) :-
    ruta_absoluta(Archivo, Ruta),
    fuera_de_ambito(attach, Ruta),
    with_mutex(persistencia_estado, iniciar(Ruta)).

iniciar(Ruta) :-
    (   adjunta(Ruta, _) -> true
    ;   adjunta(_, _) -> permission_error(attach, base_prolog, Ruta)
    ;   setup_call_catcher_cleanup(abrir_candado(Ruta, Lock),
            ( leer_snapshot(Ruta, Hechos, Marcas),
              transaction(( maplist(guardar_fila, Hechos),
                            maplist(guardar_contador, Marcas),
                            assertz(adjunta(Ruta, Lock)) )) ),
            Salida, (Salida == exit -> true ; cerrar_temporal(Lock)))
    ).

cerrar_db :-
    fuera_de_ambito(close, activa),
    with_mutex(persistencia_estado, sig_atomic(cerrar)).

cerrar :-
    (   retract(adjunta(_, Lock))
    ->  retractall(fila(_)), retractall(contador(_, _)), cerrar_temporal(Lock)
    ;   true
    ).

% Los Goal son de confianza, se ejecutan una vez y no deben esperar operaciones
% de esta misma DB en otros hilos. Lecturas anidadas conservan el ámbito actual.
con_lectura(Archivo, Goal) :-
    ruta_absoluta(Archivo, Ruta),
    (   ambito(Ruta, _)
    ->  once(Goal)
    ;   with_mutex(persistencia_estado,
            ( exigir_adjunta(Ruta), en_ambito(Ruta, lectura, once(Goal)) ))
    ).

% Solo la transacción exterior puede publicar. Una excepción o un fallo antes
% de publicar revierte tanto las filas como los contadores dinámicos.
con_transaccion(Archivo, Goal) :-
    ruta_absoluta(Archivo, Ruta),
    fuera_de_ambito(transaction, Ruta),
    with_mutex(persistencia_estado,
        ( exigir_adjunta(Ruta),
          % No entregar señales asíncronas entre el rename y el commit SWI.
          sig_atomic(transaction(( en_ambito(Ruta, escritura, once(Goal)),
                                   publicar_cambio(Ruta) ))) )).

en_ambito(Ruta, Modo, Goal) :-
    setup_call_cleanup(assertz(ambito(Ruta, Modo), Ref), Goal, erase(Ref)).

exigir_adjunta(Ruta) :-
    (   adjunta(Ruta, _) -> true ; existence_error(base_prolog_activa, Ruta) ).

fuera_de_ambito(Operacion, Ruta) :-
    (   ambito(_, _) -> permission_error(Operacion, base_prolog, Ruta)
    ;   fuera_de_transaccion_swi(Operacion, Ruta)
    ).

% Detecta también ámbitos vacíos y snapshots: el sistema de archivos no
% participa en el rollback de SWI ni el candado sigue su visibilidad dinámica.
fuera_de_transaccion_swi(Operacion, Ruta) :-
    (   transaction_updates(_) -> permission_error(Operacion, base_prolog, Ruta) ; true ).

% Fuera de un Goal delimitado, la enumeración captura una sola vista y luego
% deja libre el mutex, incluso si el llamante conserva puntos de elección.
hecho(Archivo, Term) :-
    ruta_absoluta(Archivo, Ruta),
    (   ambito(Ruta, _)
    ->  fila(Term)
    ;   with_mutex(persistencia_estado,
            ( exigir_adjunta(Ruta), findall(Term, fila(Term), Coincidencias) )),
        member(Term, Coincidencias)
    ).

agregar(Archivo, Term) :-
    ruta_escritura(Archivo),
    exigir_hecho(Term),
    guardar_fila(Term),
    (   id_del_hecho(Term, Serie, Id), contador(Serie, Antes), Id > Antes
    ->  fijar_contador(Serie, Id)
    ;   true
    ),
    marcar_cambio.

quitar(Archivo, Patron) :-
    ruta_escritura(Archivo),
    (   \+ \+ fila(Patron) -> retractall(fila(Patron)), marcar_cambio ; true ).

siguiente_id(Archivo, Serie, Id) :-
    ruta_escritura(Archivo),
    must_be(atom, Serie),
    (   contador(Serie, Antes) -> true ; domain_error(serie_de_ids, Serie) ),
    Id is Antes + 1,
    fijar_contador(Serie, Id),
    marcar_cambio.

ruta_escritura(Archivo) :-
    ruta_absoluta(Archivo, Ruta),
    (   ambito(Ruta, escritura) -> true ; permission_error(modify, base_prolog, Ruta) ).

guardar_fila(Hecho) :- assertz(fila(Hecho)).
guardar_contador(Serie-Id) :- assertz(contador(Serie, Id)).
fijar_contador(Serie, Id) :- retractall(contador(Serie, _)), guardar_contador(Serie-Id).
marcar_cambio :- (cambio -> true ; assertz(cambio)).

publicar_cambio(Ruta) :-
    (   retract(cambio)
    ->  findall(Term, fila(Term), Hechos),
        marcas_cero(Cero), maplist(marca_viva, Cero, Marcas),
        con_temporal(Ruta, escribir_y_publicar(reemplazar, Ruta, Hechos, Marcas))
    ;   true
    ).

% No adjunta ni modifica la base. Una lectura independiente puede observar la
% versión anterior o la nueva: una vez abierto, el descriptor conserva el inodo.
leer_archivo(Archivo, Hechos) :-
    ruta_absoluta(Archivo, Ruta),
    leer_snapshot(Ruta, Hechos, _).

crear_db(Archivo, Hechos) :-
    ruta_absoluta(Archivo, Ruta),
    fuera_de_transaccion_swi(create, Ruta),
    verificar_directorio(Ruta),
    exigir_nuevo(Ruta),
    must_be(list, Hechos),
    maplist(exigir_hecho, Hechos),
    marcas_iniciales(Hechos, Marcas),
    sig_atomic(con_temporal(Ruta, escribir_y_publicar(crear, Ruta, Hechos, Marcas))).

leer_snapshot(Ruta, Hechos, Marcas) :-
    archivo_privado(Ruta),
    setup_call_cleanup(
        open(Ruta, read, Stream, [encoding(utf8), encoding_errors(error)]),
        leer_datos(Stream, Ruta, Hechos, Marcas), close(Stream)).

leer_datos(Stream, Ruta, Hechos, Marcas) :-
    (   read_term(Stream, Datos,
                  [ module(persistencia), syntax_errors(quiet), cycles(false),
                    double_quotes(string), character_escapes(true), quasi_quotations(Citas)
                  ]),
        Citas == [],  % Nunca llamar los expansores de citas del entorno Prolog.
        ground(Datos),
        Datos = snapshot_prolog(1, Marcas, Hechos),
        solo_espacios(Stream),
        is_list(Hechos), maplist(hecho_valido, Hechos),
        marcas_iniciales(Hechos, Minimas), maplist(marca_valida, Minimas, Marcas)
    ->  true
    ;   domain_error(snapshot_prolog, Ruta)
    ).

% read_term/3 devuelve end_of_file también si está escrito literalmente en el
% archivo. Comprobar los caracteres restantes evita aceptar términos extra.
solo_espacios(Stream) :-
    get_code(Stream, Codigo),
    ( Codigo =:= -1 -> true ; code_type(Codigo, space), solo_espacios(Stream) ).

marca_valida(Serie-Minimo, Serie-Id) :- integer(Id), Id >= Minimo.
marca_viva(Serie-_, Serie-Id) :- contador(Serie, Id).
marcas_cero([usuarios-0, solicitudes-0, mensajes-0]).

marcas_iniciales(Hechos, Marcas) :-
    marcas_cero(Cero), foldl(subir_marca, Hechos, Cero, Marcas).

subir_marca(Hecho, Marcas0, Marcas) :-
    (   id_del_hecho(Hecho, Serie, Id)
    ->  maplist(marca_maxima(Serie, Id), Marcas0, Marcas)
    ;   Marcas = Marcas0
    ).

marca_maxima(Serie, Id, Tipo-Antes, Tipo-Despues) :-
    ( Tipo == Serie -> Despues is max(Id, Antes) ; Despues = Antes ).

id_del_hecho(usuario(Id, _, _), usuarios, Id).
id_del_hecho(solicitud(Id, _, _), solicitudes, Id).
id_del_hecho(mensaje(Id, _, _, _, _), mensajes, Id).

exigir_hecho(Hecho) :-
    (   ground(Hecho), hecho_valido(Hecho)
    ->  true
    ;   domain_error(hecho_prolog, invalido)  % No propagar credenciales en errores.
    ).

hecho_valido(usuario(I, N, P)) :- integer(I), string(N), string(P).
hecho_valido(cuenta(I, C, H)) :- integer(I), string(C), string(H).
hecho_valido(sesion(H, I, E)) :- string(H), integer(I), integer(E).
hecho_valido(recuperacion(I, H, E)) :- integer(I), string(H), integer(E).
hecho_valido(perfil(I, B, P)) :- integer(I), string(B), (P == 0 ; P == 1).
hecho_valido(amistad(A, B)) :- integer(A), integer(B).
hecho_valido(solicitud(I, A, B)) :- integer(I), integer(A), integer(B).
hecho_valido(reporte(A, B, M, C)) :- integer(A), integer(B), string(M), string(C).
hecho_valido(oculto(A, B)) :- integer(A), integer(B).
hecho_valido(mensaje(I, A, B, T, E)) :-
    integer(I), integer(A), integer(B), string(T), integer(E).
hecho_valido(buzon_demo(C, T, E)) :- string(C), string(T), integer(E).

% Linux local, GNU coreutils (sync en PATH de confianza) y directorio sin
% sustituciones externas. El candado identifica la ruta: no usar alias duros.
ruta_absoluta(Archivo, Ruta) :-
    must_be(text, Archivo),
    absolute_file_name(Archivo, Ruta),
    (   atom_concat(_, '.persistencia.lock', Ruta)
    ->  permission_error(access, base_prolog, Ruta)
    ;   true
    ).

verificar_directorio(Ruta) :-
    file_directory_name(Ruta, Dir),
    sin_enlaces(Dir).

sin_enlaces(Dir) :-
    (   read_link(Dir, _, _) -> permission_error(access, archivo_privado, Dir) ; true ),
    file_directory_name(Dir, Superior),
    ( Dir == Superior -> true ; sin_enlaces(Superior) ).

existe_ruta(Ruta) :-
    ( read_link(Ruta, _, _) -> true ; exists_file(Ruta) -> true ; exists_directory(Ruta) ).

archivo_privado(Ruta) :-
    verificar_directorio(Ruta),
    (   \+ read_link(Ruta, _, _),
        % files_ex no exporta una consulta stat: usar su modo de archivo POSIX.
        files_ex:file_mode_(Ruta, Modo), Modo /\ 0o177777 =:= 0o100600
    ->  true
    ;   permission_error(access, archivo_privado, Ruta)
    ).

exigir_nuevo(Ruta) :-
    ( existe_ruta(Ruta) -> permission_error(create, base_prolog, Ruta) ; true ).

abrir_candado(Ruta, Lock) :-
    archivo_privado(Ruta),
    atom_concat(Ruta, '.persistencia.lock', Candado),
    (   existe_ruta(Candado)
    ->  true
    ;   % Si es inválida, ni siquiera publicar un candado nuevo.
        leer_snapshot(Ruta, _, _),
        con_temporal(Candado, publicar_candado(Candado))
    ),
    archivo_privado(Candado),
    open(Candado, update, Lock, [type(binary), lock(write), wait(false)]).

publicar_candado(Candado, Temporal, Stream) :-
    close(Stream),
    sig_atomic(publicar_sincronizado(candado, Temporal, Candado)).

% tmp_file_stream usa O_EXCL y crea un archivo privado (0600 en POSIX, antes
% de umask). tmp_dir es local al hilo y solo cambia durante la creación.
con_temporal(Ruta, Goal) :-
    file_directory_name(Ruta, Dir),
    setup_call_cleanup(abrir_temporal(Dir, Temporal, Stream),
                       ( file_directory_name(Temporal, Dir), chmod(Temporal, 0o600),
                         call(Goal, Temporal, Stream) ),
                       ( cerrar_temporal(Stream), catch(ignore(delete_file(Temporal)), _, true) )).

abrir_temporal(Dir, Temporal, Stream) :-
    current_prolog_flag(tmp_dir, Antes),
    setup_call_cleanup(set_prolog_flag(tmp_dir, Dir),
                       tmp_file_stream(Temporal, Stream, [encoding(utf8)]),
                       set_prolog_flag(tmp_dir, Antes)).

cerrar_temporal(Stream) :- catch(ignore(close(Stream)), _, true).

escribir_y_publicar(Operacion, Ruta, Hechos, Marcas, Temporal, Stream) :-
    write_term(Stream, snapshot_prolog(1, Marcas, Hechos),
               [quoted(true), ignore_ops(true), fullstop(true), nl(true), character_escapes(true)]),
    close(Stream),  % Detectar errores de escritura antes del único cambio visible.
    publicar_sincronizado(Operacion, Temporal, Ruta).

publicar_sincronizado(Operacion, Temporal, Ruta) :-
    file_directory_name(Ruta, Dir),
    sincronizar(Temporal),
    publicar(Operacion, Temporal, Ruta),
    catch(sincronizar(Dir), _, terminar_por_durabilidad).

sincronizar(Ruta) :-
    % GNU sync con un operando usa fsync(2), también para el directorio.
    process_create(path(sync), ['--', Ruta], [stdout(null), stderr(null), process(Pid)]),
    process_wait(Pid, Estado),
    (   Estado == exit(0) -> true
    ;   throw(error(process_error(sync, Estado), context(sincronizar/1, Ruta)))
    ).

terminar_por_durabilidad :-
    % Ya se publicó. No desenrollar la transacción ni soltar el mutex con
    % memoria y disco divergentes: SIGKILL detiene también a los otros hilos.
    current_prolog_flag(pid, Pid),
    catch(ignore(process_kill(Pid, kill)), _, true),
    halt(74).

publicar(candado, Temporal, Candado) :-
    catch(link_file(Temporal, Candado, hard), Error,
          ( existe_ruta(Candado) -> true ; throw(Error) )).
publicar(crear, Temporal, Ruta) :-
    % link(2) publica solo si no existe el destino, incluso ante otros procesos.
    catch(link_file(Temporal, Ruta, hard), Error, (exigir_nuevo(Ruta), throw(Error))).
publicar(reemplazar, Temporal, Ruta) :-
    archivo_privado(Ruta),
    rename_file(Temporal, Ruta).
