:- begin_tests(persistencia).

:- use_module('../backend/persistencia').
:- use_module(library(filesex), [chmod/2, delete_directory_and_contents/1, link_file/3]).
:- use_module(library(process), [process_create/3, process_wait/2]).
:- use_module(library(quasi_quotations), [quasi_quotation_syntax/1]).
:- use_module(library(readutil), [read_file_to_string/3]).

% Instala un expansor de prueba para comprobar que el lector no lo llama.
:- quasi_quotation_syntax(persistencia:marcar_cita).
persistencia:marcar_cita(_, [Marca], _, "inocente") :-
    plunit_persistencia:escribir(Marca, write, "ejecutado").

ruta_temporal(Dir, Db) :-
    tmp_file(persistencia_pruebas, Dir),
    make_directory(Dir),
    chmod(Dir, 0o700),
    directory_file_path(Dir, 'datos.db', Db).

limpiar(Dir) :-
    setup_call_cleanup(true, cerrar_db, delete_directory_and_contents(Dir)).

reabrir(Db) :- cerrar_db, iniciar_db(Db).

hechos(Db, Esperados) :-
    leer_archivo(Db, Disco),
    reabrir(Db),
    con_lectura(Db, findall(F, hecho(Db, F), Memoria)),
    msort(Esperados, Ordenados),
    msort(Disco, Ordenados),
    msort(Memoria, Ordenados).

resultado(Goal, Resultado) :-
    catch(( call(Goal) -> Resultado = exito ; Resultado = fallo ),
          Error, Resultado = excepcion(Error)).

escribir(Archivo, Modo, Texto) :-
    setup_call_cleanup(open(Archivo, Modo, S, [encoding(utf8), create([])]),
                       (chmod(Archivo, 0o600), format(S, '~s', [Texto])), close(S)).

modo(Archivo, Bits) :-
    files_ex:file_mode_(Archivo, Completo),
    Bits is Completo /\ 0o7777.

catalogo([usuario(6,"Ána. \"\\", "Sistemas"), cuenta(6,"a@ejemplo.invalid","hash"),
          sesion("hash",6,123), recuperacion(6,"otro hash",456),
          perfil(6,"bio\nnueva",1), amistad(6,9), solicitud(10,6,9),
          reporte(6,9,"motivo","comentario"), oculto(9,6),
          mensaje(14,6,9,"mensaje",789), buzon_demo("a@ejemplo.invalid","demo",321)]).

test(creacion_lectura_reapertura_y_no_sobrescritura,
     [setup(ruta_temporal(Dir, Db)), cleanup(limpiar(Dir))]) :-
    catalogo(Semilla), crear_db(Db, Semilla),
    modo(Db, 0o600),
    resultado(crear_db(Db, []), R),
    assertion(R = excepcion(error(permission_error(create, base_prolog, Db), _))),
    hechos(Db, Semilla),
    cerrar_db,
    leer_archivo(Db, _).

test(ficheros_inseguros_enlaces_y_una_base_activa,
     [setup(ruta_temporal(Dir, Db)), cleanup(limpiar(Dir))]) :-
    crear_db(Db, []), chmod(Db, 0o644),
    resultado(leer_archivo(Db, _), R1),
    resultado(iniciar_db(Db), R2),
    assertion(R1 = excepcion(error(permission_error(access, archivo_privado, Db), _))),
    assertion(R2 = excepcion(error(permission_error(access, archivo_privado, Db), _))),
    modo(Db, 0o644), chmod(Db, 0o600),
    directory_file_path(Dir, 'enlace.db', Enlace),
    link_file(Db, Enlace, symbolic),
    resultado(leer_archivo(Enlace, _), R3),
    resultado(iniciar_db(Enlace), R4),
    resultado(crear_db(Enlace, []), R5),
    assertion(R3 = excepcion(error(permission_error(access, archivo_privado, Enlace), _))),
    assertion(R4 = excepcion(error(permission_error(access, archivo_privado, Enlace), _))),
    assertion(R5 = excepcion(error(permission_error(create, base_prolog, Enlace), _))),
    directory_file_path(Dir, 'otra.db', Otra), crear_db(Otra, []),
    iniciar_db(Db), iniciar_db(Db),
    resultado(iniciar_db(Otra), R6),
    assertion(R6 = excepcion(error(permission_error(attach, base_prolog, Otra), _))),
    hechos(Db, []),
    assertion(leer_archivo(Otra, [])), assertion(read_link(Enlace, _, Db)).

test(directiva_datos_no_ejecutables,
     [setup(ruta_temporal(Dir, Db)), cleanup(limpiar(Dir))]) :-
    directory_file_path(Dir, 'marca', Marca),
    format(string(Dato), ':- open(~q, write, S), close(S).~n', [Marca]),
    escribir(Db, write, Dato),
    resultado(iniciar_db(Db), R1), resultado(leer_archivo(Db, _), R2),
    assertion(R1 = excepcion(error(domain_error(snapshot_prolog, Db), _))),
    assertion(R2 = excepcion(error(domain_error(snapshot_prolog, Db), _))),
    assertion(\+ exists_file(Marca)), read_file_to_string(Db, Dato, []).

test(termino_extra_o_sintaxis_incompleta,
     [setup(ruta_temporal(Dir, Db)), cleanup(limpiar(Dir)),
      forall(member(Texto, ["end_of_file. perfil(8,\"\",1).", "usuario(9,"]))]) :-
    crear_db(Db, []), escribir(Db, append, Texto),
    resultado(leer_archivo(Db, _), R),
    assertion(R = excepcion(error(domain_error(snapshot_prolog, Db), _))).

test(hecho_malformado_en_disco,
     [setup(ruta_temporal(Dir, Db)), cleanup(limpiar(Dir)),
      forall(member(Token, ["Variable", "atomo", "call(1)"]))]) :-
    reemplazar_marcador(Db, Token, Dato),
    resultado(iniciar_db(Db), R),
    assertion(R = excepcion(error(domain_error(snapshot_prolog, Db), _))),
    read_file_to_string(Db, Dato, []).

test(cita_no_ejecutable,
     [setup(ruta_temporal(Dir, Db)), cleanup(limpiar(Dir))]) :-
    directory_file_path(Dir, marca, Marca),
    format(string(Token), '{|marcar_cita(~q)||x|}', [Marca]),
    reemplazar_marcador(Db, Token, Dato),
    resultado(leer_archivo(Db, _), R),
    assertion(R = excepcion(error(domain_error(snapshot_prolog, Db), _))),
    assertion(\+ exists_file(Marca)), read_file_to_string(Db, Dato, []).

reemplazar_marcador(Db, Token, Dato) :-
    crear_db(Db, [perfil(2,"MARCADOR",1)]),
    read_file_to_string(Db, Texto, []),
    once(sub_string(Texto, Antes, _, Despues, "\"MARCADOR\"")),
    sub_string(Texto, 0, Antes, _, Inicio), sub_string(Texto, _, Despues, 0, Fin),
    atomics_to_string([Inicio, Token, Fin], Dato), escribir(Db, write, Dato).

test(rechaza_hechos_invalidos_sin_publicar,
     [setup(ruta_temporal(Dir, Db)), cleanup(limpiar(Dir)),
      forall(member(T, [usuario(_,"A","P"), usuario(8,a,"P"), perfil(1,"",2),
                        sesion("hash",1,1.2), unknown(1), (:- true)]))]) :-
    resultado(crear_db(Db, [T]), R1),
    assertion(R1 = excepcion(error(domain_error(hecho_prolog, _), _))),
    assertion(\+ exists_file(Db)),
    crear_db(Db, []), iniciar_db(Db),
    resultado(con_transaccion(Db, (siguiente_id(Db, usuarios, 1), agregar(Db, T))), R2),
    assertion(R2 = excepcion(error(domain_error(hecho_prolog, _), _))),
    hechos(Db, []), con_transaccion(Db, siguiente_id(Db, usuarios, 1)).

test(rollback_por_fallo_y_excepcion,
     [setup(ruta_temporal(Dir, Db)), cleanup(limpiar(Dir)),
      forall(member(Efecto-Esperado, [fail-fallo, throw(cancelado)-excepcion(cancelado)]))]) :-
    Semilla = [usuario(4,"A","P"), perfil(4,"",0)],
    crear_db(Db, Semilla), iniciar_db(Db),
    resultado(con_transaccion(Db,
        ( siguiente_id(Db, usuarios, 5), agregar(Db, usuario(5,"B","P")),
          quitar(Db, perfil(4,_,_)), call(Efecto) )), R),
    assertion(R == Esperado),
    con_lectura(Db, findall(T, hecho(Db, T), Vivos)),
    msort(Vivos, Ordenados), msort(Semilla, Ordenados),
    hechos(Db, Semilla),
    con_transaccion(Db, siguiente_id(Db, usuarios, 5)),
    reabrir(Db), con_transaccion(Db, siguiente_id(Db, usuarios, 6)).

test(ids_y_eliminacion_total_tras_reinicio,
     [setup(ruta_temporal(Dir, Db)), cleanup(limpiar(Dir))]) :-
    catalogo(Semilla), crear_db(Db, Semilla), iniciar_db(Db),
    con_transaccion(Db,
        ( siguiente_id(Db, usuarios, 7), siguiente_id(Db, solicitudes, 11),
          siguiente_id(Db, mensajes, 15), agregar(Db, usuario(30,"Ana","P")),
          agregar(Db, usuario(31,"Bea","P")), quitar(Db, usuario(_,_,_)),
          quitar(Db, solicitud(_,_,_)), quitar(Db, mensaje(_,_,_,_,_)) )),
    reabrir(Db),
    assertion(\+ hecho(Db, usuario(_,_,_))),
    assertion(\+ hecho(Db, solicitud(_,_,_))),
    assertion(\+ hecho(Db, mensaje(_,_,_,_,_))),
    con_transaccion(Db,
        ( siguiente_id(Db, usuarios, 32), siguiente_id(Db, solicitudes, 12),
          siguiente_id(Db, mensajes, 16) )),
    leer_archivo(Db, Datos),
    findall(C, hecho(Db, C), Vivos), msort(Datos, Ordenados), msort(Vivos, Ordenados).

test(fallo_publicacion_revierte_memoria_y_contador,
     [setup(ruta_temporal(Dir, Db)), cleanup(limpiar(Dir))]) :-
    Semilla = [perfil(1,"",0)],
    crear_db(Db, Semilla), iniciar_db(Db),
    % Un directorio en el destino impide el reemplazo tras ejecutar el Goal.
    directory_file_path(Dir, 'original.db', Original), rename_file(Db, Original),
    setup_call_cleanup(make_directory(Db),
        resultado(con_transaccion(Db,
            (siguiente_id(Db, usuarios, 1), quitar(Db, _), agregar(Db, perfil(2,"",1)))), R),
        (delete_directory(Db), rename_file(Original, Db))),
    assertion(R = excepcion(error(permission_error(access, archivo_privado, Db), _))),
    con_lectura(Db, findall(T, hecho(Db, T), Semilla)),
    hechos(Db, Semilla), con_transaccion(Db, siguiente_id(Db, usuarios, 1)).

test(escrituras_solo_en_transaccion,
     [setup(ruta_temporal(Dir, Db)), cleanup(limpiar(Dir))]) :-
    crear_db(Db, []), iniciar_db(Db),
    resultado(agregar(Db, perfil(4,"",1)), R1),
    resultado(con_lectura(Db, quitar(Db, _)), R2),
    resultado(con_lectura(Db, con_transaccion(Db, siguiente_id(Db, usuarios, _))), R3),
    assertion(R1 = excepcion(error(permission_error(modify, base_prolog, Db), _))),
    assertion(R2 = excepcion(error(permission_error(modify, base_prolog, Db), _))),
    assertion(R3 = excepcion(error(permission_error(transaction, base_prolog, Db), _))),
    hechos(Db, []), con_transaccion(Db, siguiente_id(Db, usuarios, 1)).

test(ambito_swi_no_crea_ni_altera_el_candado,
     [setup(ruta_temporal(Dir, Db)), cleanup(limpiar(Dir)),
      forall(member(Ambito, [transaction,snapshot]))]) :-
    directory_file_path(Dir, 'otra.db', Otra),
    resultado(call(Ambito, crear_db(Otra, [])), Creacion),
    assertion(Creacion = excepcion(error(permission_error(create, base_prolog, Otra), _))),
    assertion(\+ exists_file(Otra)),
    crear_db(Db, []), atom_concat(Db, '.persistencia.lock', Candado),
    resultado(call(Ambito, iniciar_db(Db)), Apertura),
    assertion(Apertura = excepcion(error(permission_error(attach, base_prolog, Db), _))),
    assertion(\+ exists_file(Candado)),
    iniciar_db(Db), resultado(call(Ambito, cerrar_db), Cierre),
    assertion(Cierre = excepcion(error(permission_error(close, base_prolog, activa), _))),
    otro_proceso(Db, Estado, Salida, Errores),
    assertion(Estado-Salida-Errores == exit(73)-""-""),
    assertion(con_lectura(Db, \+ hecho(Db, _))).

test(ambito_swi_no_ejecuta_ni_publica_la_escritura,
     [setup(ruta_temporal(Dir, Db)), cleanup(limpiar(Dir)),
      forall(member(Ambito, [transaction,snapshot]))]) :-
    crear_db(Db, []), iniciar_db(Db), read_file_to_string(Db, Antes, []),
    Marca = marca(no),
    resultado(call(Ambito, con_transaccion(Db,
        ( nb_setarg(1, Marca, si), siguiente_id(Db, usuarios, 1),
          agregar(Db, usuario(1,"A","P")) ))), Cambio),
    assertion(Cambio = excepcion(error(permission_error(transaction, base_prolog, Db), _))),
    assertion(Marca == marca(no)),
    read_file_to_string(Db, Antes, []), hechos(Db, []),
    con_transaccion(Db, siguiente_id(Db, usuarios, 1)).

asignar(Db) :-
    con_transaccion(Db, (siguiente_id(Db, usuarios, Id), agregar(Db, usuario(Id,"A","P")))).

juntar(Hilo) :- thread_join(Hilo, Estado), assertion(Estado == true).

test(asignaciones_concurrentes,
     [setup(ruta_temporal(Dir, Db)), cleanup(limpiar(Dir))]) :-
    crear_db(Db, []), iniciar_db(Db),
    numlist(1, 12, Ids),
    findall(H, (member(_, Ids), thread_create(asignar(Db), H, [])), Hilos),
    maplist(juntar, Hilos),
    findall(usuario(I,"A","P"), member(I, Ids), Esperados), hechos(Db, Esperados),
    con_transaccion(Db, siguiente_id(Db, usuarios, 13)).

cambio_pausado(Db, Cola) :-
    con_transaccion(Db,
        ( quitar(Db, _), agregar(Db, usuario(2,"B","P")),
          thread_send_message(Cola, parcial), thread_get_message(Cola, continuar, [timeout(5)]),
          agregar(Db, perfil(2,"",1)) )).

lector(Db, Cola) :-
    thread_send_message(Cola, iniciado),
    con_lectura(Db, findall(T, hecho(Db, T), Vista)),
    thread_send_message(Cola, vista(Vista)).

test(aislamiento_lector_y_snapshot_intacto,
     [setup(ruta_temporal(Dir, Db)), cleanup(limpiar(Dir))]) :-
    Antes = [usuario(1,"A","P"), perfil(1,"",0)],
    Despues = [usuario(2,"B","P"), perfil(2,"",1)],
    crear_db(Db, Antes), iniciar_db(Db),
    setup_call_cleanup(message_queue_create(Cola),
        setup_call_cleanup(thread_create(cambio_pausado(Db, Cola), Escritor, []),
            ( thread_get_message(Cola, parcial, [timeout(3)]),
              setup_call_cleanup(thread_create(lector(Db, Cola), Lector, []),
                  ( thread_get_message(Cola, iniciado, [timeout(3)]),
                    leer_archivo(Db, Vista), msort(Vista, AV), msort(Antes, AV),
                    assertion(\+ thread_get_message(Cola, vista(_), [timeout(0)])) ),
                  (thread_send_message(Cola, continuar), juntar(Lector))),
              thread_get_message(Cola, vista(Final), [timeout(3)]),
              msort(Final, DV), msort(Despues, DV) ),
            juntar(Escritor)),
        message_queue_destroy(Cola)),
    hechos(Db, Despues).

otro_proceso(Db, Estado, Salida, Errores) :-
    module_property(persistencia, file(Modulo)),
    format(atom(Objetivo),
        'catch((iniciar_db(~q),cerrar_db),error(permission_error(lock,source_sink,_),_),halt(73))',
        [Db]),
    ejecutar_hijo(Modulo, Objetivo, [], Estado, Salida, Errores).

ejecutar_hijo(Modulo, Objetivo, Entorno, Estado, Salida, Errores) :-
    process_create(path(swipl), ['-q','-f',none,'-s',Modulo,'-g',Objetivo,'-t',halt],
                   [environment(Entorno), stdout(pipe(Out)), stderr(pipe(Err)), process(P)]),
    setup_call_cleanup(true, read_string(Out, _, Salida), close(Out)),
    setup_call_cleanup(true, read_string(Err, _, Errores), close(Err)),
    process_wait(P, Estado).

test(candado_entre_procesos,
     [setup(ruta_temporal(Dir, Db)), cleanup(limpiar(Dir))]) :-
    crear_db(Db, []), iniciar_db(Db),
    otro_proceso(Db, Bloqueado, S1, E1),
    assertion(Bloqueado-S1-E1 == exit(73)-""-""),
    cerrar_db,
    otro_proceso(Db, Libre, S2, E2),
    assertion(Libre-S2-E2 == exit(0)-""-""),
    hechos(Db, []).

% Ejecutable falso solo en el PATH del hijo; observa instantáneas, no simula fsync.
sync_de_prueba(Dir, Modulo) :-
    directory_file_path(Dir, sync, Sync),
    format(string(Programa), "#!/usr/bin/env swipl\n\c
        :- use_module(~q).\n\c
        :- initialization(main, main).\n\c
        main :- current_prolog_flag(os_argv, Args), append(_, ['--', Ruta], Args),\n\c
            getenv('SYNC_DB', Db), file_directory_name(Db, Dir),\n\c
            ( exists_file(Db) -> leer_archivo(Db, Visible) ; Visible = ausente ),\n\c
            ( Ruta == Dir -> Fase = directorio, Evento = directorio(Visible)\n\c
            ; file_directory_name(Ruta, Dir), Ruta \\== Db, leer_archivo(Ruta, Datos),\n\c
              Fase = archivo, Evento = archivo(Datos, Visible) ),\n\c
            directory_file_path(Dir, eventos, Log),\n\c
            setup_call_cleanup(open(Log, append, S), format(S, '~~q.~~n', [Evento]), close(S)),\n\c
            ( getenv('SYNC_FALLO', Fase) -> halt(39) ; true ).\n", [Modulo]),
    escribir(Sync, write, Programa), chmod(Sync, 0o700).

caso_sync(crear, Db, Datos, ausente, crear_db(Db, Datos), \+ exists_file(Db)).
caso_sync(reemplazar, Db, [Dato], [], Escribir, Comprobar) :-
    crear_db(Db, []), iniciar_db(Db), cerrar_db,
    Escribir = (iniciar_db(Db), con_transaccion(Db,
        (siguiente_id(Db, usuarios, 1), agregar(Db, Dato)))),
    Comprobar = (\+ hecho(Db, _), catch(con_transaccion(Db,
        (siguiente_id(Db, usuarios, 1), throw(id_intacto))), id_intacto, true)).

esperado_sync(ok, Datos, _, exit(0)-"publicado\n", [directorio(Datos)], Datos).
esperado_sync(archivo, _, Antes, exit(39)-"", [], Antes).
esperado_sync(directorio, Datos, _, killed(9)-"", [directorio(Datos)], Datos).

leer_evento(S, Evento) :- read_term(S, Evento, []).

test(sync_ordena_publicacion_y_no_confirma_fallos,
     [setup(ruta_temporal(Dir, _)), cleanup(limpiar(Dir)),
      forall((member(Operacion, [crear,reemplazar]), member(Fallo, [ok,archivo,directorio])))]) :-
    directory_file_path(Dir, 'datos sync;1.db', Db),
    Datos = [usuario(1,"A","P")],
    caso_sync(Operacion, Db, Datos, Antes, Escribir, Comprobar),
    ( Operacion-Fallo == reemplazar-archivo -> read_file_to_string(Db, Original, []) ; true ),
    module_property(persistencia, file(Modulo)), sync_de_prueba(Dir, Modulo),
    getenv('PATH', Path), atomic_list_concat([Dir, Path], ':', PathHijo),
    format(atom(Objetivo), '~q', [catch((Escribir,writeln(publicado)),
        error(process_error(sync,exit(39)),_), (Comprobar,halt(39)))]),
    ejecutar_hijo(Modulo, Objetivo, ['PATH'=PathHijo,'SYNC_DB'=Db,'SYNC_FALLO'=Fallo],
                  Estado, Salida, Errores),
    esperado_sync(Fallo, Datos, Antes, Esperado, Cola, Final),
    assertion(Estado-Salida-Errores == Esperado-""),
    directory_file_path(Dir, eventos, Log),
    setup_call_cleanup(open(Log, read, S),
        (maplist(leer_evento(S), [archivo(Datos,Antes)|Cola]), leer_evento(S, end_of_file)), close(S)),
    ( Final == ausente -> assertion(\+ exists_file(Db)) ; leer_archivo(Db, Final) ),
    ( Operacion-Fallo == reemplazar-archivo -> read_file_to_string(Db, Original, []) ; true ).

:- end_tests(persistencia).
