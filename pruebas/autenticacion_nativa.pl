:- begin_tests(autenticacion_nativa).

:- use_module('../backend/autenticacion').
:- use_module('../backend/recuperacion').
:- use_module('../backend/persistencia').
:- use_module(library(filesex), [chmod/2, delete_directory_and_contents/1]).

abrir(Semilla, Dir, Db) :-
    tmp_file(autenticacion_nativa, Dir), make_directory(Dir), chmod(Dir, 0o700),
    directory_file_path(Dir, 'demo.db', Db), crear_db(Db, Semilla), iniciar_db(Db).

limpiar(Dir) :-
    setup_call_cleanup(true, cerrar_db, delete_directory_and_contents(Dir)).

reabrir(Db) :- cerrar_db, iniciar_db(Db).

datos(_{nombre:"  Inés   O'Neill ", programa:" Sistemas ",
        correo:"  INES@example.invalid ", clave:"UnaClave2026!"}).

correo(_{correo:"ines@example.invalid"}).

resultado(Goal, R) :- catch((call(Goal) -> R = exito ; R = fallo), E, R = error(E)).

error_sin_cambio(Db, Goal, Codigo, Mensaje) :-
    leer_archivo(Db, Antes), resultado(Goal, R),
    assertion(R == error(error_api(Codigo, Mensaje))),
    leer_archivo(Db, Despues), assertion(Antes == Despues).

sin_acceso(Db, Datos) :-
    error_sin_cambio(Db, iniciar_sesion(Db, Datos, sin_token, _, _, _),
                     401, "Correo o contraseña incorrectos.").

enlace_invalido(Db, Datos) :-
    error_sin_cambio(Db, restablecer_clave(Db, demo, Datos),
                     400, "El enlace de recuperación no es válido o ha vencido.").

sin_demo(Db, Goal) :-
    error_sin_cambio(Db, Goal, 503, "La recuperación solo está disponible en modo demostración.").

test(registro_validacion_duplicado_y_contador,
     [setup(abrir([], Dir, Db)), cleanup(limpiar(Dir))]) :-
    datos(Datos), correo(Correo),
    forall(member(Malos, [Datos.put(clave, "1234567"), Datos.put(nombre, " "),
                         Datos.put(programa, 8), Datos.put(correo, "sin-arroba")]),
           error_sin_cambio(Db, registrar(Db, Malos, _), 400, "Revisa los datos de la cuenta.")),
    registrar(Db, Datos, Id), assertion(Id == 1),
    error_sin_cambio(Db, registrar(Db, Datos.put(Correo), _), 409, "El correo ya está registrado."),
    reabrir(Db),
    registrar(Db, Datos.put(correo, "otra@example.invalid"), Siguiente), assertion(Siguiente == 2),
    ingresar(Db, Datos, sin_token, Usuario, _), verificar_usuario(Usuario, 1, "Inés O'Neill"),
    assertion(hecho(Db, usuario(1, "Inés O'Neill", "Sistemas"))),
    assertion(\+ hecho(Db, cuenta(1, _, Datos.clave))).

ingresar(Db, Datos, Anterior, Usuario, partes(Cookie, Prueba)) :-
    iniciar_sesion(Db, Datos, Anterior, Usuario, partes(Cookie, Prueba), Duracion),
    assertion(Duracion == 28800), assertion(parte_token(Cookie)), assertion(parte_token(Prueba)),
    assertion(Cookie \== Prueba).

verificar_usuario(Usuario, Id, Nombre) :-
    dict_pairs(Usuario, _, Campos), assertion(Campos == [id-Id, nombre-Nombre]).

test(sesion_dos_partes_rotacion_replay_y_salida,
     [setup(abrir([], Dir, Db)), cleanup(limpiar(Dir))]) :-
    datos(Datos), registrar(Db, Datos, 1),
    get_time(Inicio), ingresar(Db, Datos, sin_token, U, T1), get_time(Fin),
    verificar_usuario(U, 1, "Inés O'Neill"), T1 = partes(C1, P1),
    sin_acceso(Db, Datos.put(clave, "incorrecta")),
    sin_acceso(Db, Datos.put(correo, "ausente@example.invalid")),
    sin_acceso(Db, Datos.put(clave, "a\u0000b")),
    atom_concat(C1, P1, Par), hash_credencial(Par, Hash),
    once(hecho(Db, sesion(Hash, 1, Expira))),
    assertion(Expira >= floor(Inicio) + 28800), assertion(Expira =< floor(Fin) + 28800),
    assertion(\+ usuario_sesion(Db, partes(C1, ""), _)),
    assertion(\+ usuario_sesion(Db, partes("", P1), _)),
    assertion(\+ usuario_sesion(Db, partes(P1, C1), _)),
    reabrir(Db), usuario_sesion(Db, T1, Original), verificar_usuario(Original, 1, "Inés O'Neill"),
    ingresar(Db, Datos, T1, _, T2), T2 = partes(C2, P2),
    assertion(\+ usuario_sesion(Db, T1, _)),
    assertion(\+ usuario_sesion(Db, partes(C1, P2), _)),
    assertion(\+ usuario_sesion(Db, partes(C2, P1), _)),
    cerrar_sesion(Db, partes(C2, P1)), assertion(usuario_sesion(Db, T2, _)),
    cerrar_sesion(Db, sin_token), assertion(usuario_sesion(Db, T2, _)),
    cerrar_sesion(Db, T2), cerrar_sesion(Db, T2), reabrir(Db),
    assertion(\+ usuario_sesion(Db, T2, _)).

test(sesion_vencida_no_autentica_y_se_limpia_al_ingresar,
     [setup(abrir([], Dir, Db)), cleanup(limpiar(Dir))]) :-
    datos(Datos), registrar(Db, Datos, 1), ingresar(Db, Datos, sin_token, _, T),
    once(hecho(Db, sesion(Hash, 1, Antiguo))),
    con_transaccion(Db, (quitar(Db, sesion(Hash, 1, Antiguo)), agregar(Db, sesion(Hash, 1, 1)))),
    assertion(\+ usuario_sesion(Db, T, _)), sin_acceso(Db, Datos.put(clave, "incorrecta")),
    ingresar(Db, Datos, sin_token, _, Nueva),
    assertion(usuario_sesion(Db, Nueva, _)), assertion(\+ hecho(Db, sesion(Hash, _, _))).

test(recuperacion_privada_reemplazo_un_solo_uso_y_revocacion,
     [setup(abrir([], Dir, Db)), cleanup(limpiar(Dir))]) :-
    datos(Datos), correo(Correo), registrar(Db, Datos, 1),
    registrar(Db, Datos.put(correo, "otra@example.invalid"), 2),
    ingresar(Db, Datos, sin_token, _, S1), ingresar(Db, Datos, sin_token, _, S2),
    ingresar(Db, Datos.put(correo, "otra@example.invalid"), sin_token, _, Otra),
    sin_demo(Db, solicitar_recuperacion(Db, normal, Correo)),
    leer_archivo(Db, Inicial), solicitar_recuperacion(Db, demo, _{correo:"ausente@example.invalid"}),
    assertion(leer_archivo(Db, Inicial)),
    error_sin_cambio(Db, solicitar_recuperacion(Db, demo, _{correo:"sin-arroba"}),
                     400, "Revisa el correo electrónico."),
    preparar_buzon(Db, Modo), assertion(Modo == demo),
    get_time(Inicio), solicitar_recuperacion(Db, Modo, Datos), get_time(Fin),
    leer_buzon_demo(Db, demo, Datos.correo, Viejo, Expira),
    assertion(string(Viejo)), assertion(parte_token(Viejo)),
    assertion(Expira >= floor(Inicio) + 900), assertion(Expira =< floor(Fin) + 900),
    assertion(\+ leer_buzon_demo(Db, normal, Correo.correo, _, _)),
    assertion(\+ leer_buzon_demo(Db, demo, "otra@example.invalid", _, _)),
    assertion(\+ leer_buzon_demo(Db, demo, _, _, _)),
    solicitar_recuperacion(Db, demo, Datos),
    leer_buzon_demo(Db, demo, Correo.correo, Token, _), assertion(Viejo \== Token),
    Nueva = _{token:Token, clave:"OtraClave2026!"},
    sin_demo(Db, restablecer_clave(Db, normal, Nueva)),
    enlace_invalido(Db, Nueva.put(token, Viejo)),
    enlace_invalido(Db, Nueva.put(token, "inválido")),
    error_sin_cambio(Db, restablecer_clave(Db, demo, Nueva.put(clave, "corta")),
                     400, "Revisa la nueva contraseña."),
    assertion(usuario_sesion(Db, S1, _)), assertion(usuario_sesion(Db, S2, _)),
    restablecer_clave(Db, demo, Nueva), reabrir(Db),
    assertion(\+ leer_buzon_demo(Db, demo, Correo.correo, _, _)),
    assertion(\+ hecho(Db, buzon_demo(Correo.correo, _, _))),
    assertion(\+ hecho(Db, recuperacion(1, _, _))),
    assertion(\+ usuario_sesion(Db, S1, _)), assertion(\+ usuario_sesion(Db, S2, _)),
    assertion(usuario_sesion(Db, Otra, _)), enlace_invalido(Db, Nueva),
    sin_acceso(Db, Datos), ingresar(Db, Datos.put(clave, Nueva.clave), sin_token, U, _),
    verificar_usuario(U, 1, "Inés O'Neill").

test(buzon_no_entrega_correo_vencido_o_no_vinculado,
     [setup(abrir([], Dir, Db)), cleanup(limpiar(Dir))]) :-
    datos(Datos), correo(Correo), registrar(Db, Datos, 1), ingresar(Db, Datos, sin_token, _, S),
    registrar(Db, Datos.put(correo, "otra@example.invalid"), 2),
    solicitar_recuperacion(Db, demo, Correo), cerrar_db,
    leer_buzon_demo(Db, demo, Correo.correo, Token, E), iniciar_db(Db),
    hash_credencial(Token, Hash),
    con_transaccion(Db, (quitar(Db, buzon_demo(Correo.correo, Token, E)),
                         agregar(Db, buzon_demo("otra@example.invalid", Token, E)),
                         agregar(Db, buzon_demo(Correo.correo, Token, 1)))),
    assertion(\+ leer_buzon_demo(Db, demo, "otra@example.invalid", _, _)),
    assertion(\+ leer_buzon_demo(Db, demo, Correo.correo, _, _)),
    con_transaccion(Db, (quitar(Db, recuperacion(1, Hash, E)), agregar(Db, recuperacion(1, Hash, 1)),
                         quitar(Db, buzon_demo(Correo.correo, Token, 1)),
                         agregar(Db, buzon_demo(Correo.correo, Token, E)))),
    assertion(\+ leer_buzon_demo(Db, demo, Correo.correo, _, _)),
    enlace_invalido(Db, _{token:Token, clave:"OtraClave2026!"}),
    assertion(usuario_sesion(Db, S, _)), sin_acceso(Db, Datos.put(clave, "OtraClave2026!")),
    ingresar(Db, Datos, sin_token, _, _).

% Las operaciones salen de una barrera común; el resultado no presupone su orden.
competir(Goals, Resultados) :-
    setup_call_cleanup(message_queue_create(Cola),
        ( maplist(lanzar(Cola), Goals, Hilos), maplist(liberar(Cola), Hilos),
          maplist(recibir(Cola), Hilos, Resultados) ), message_queue_destroy(Cola)).

lanzar(Cola, Plantilla-Goal, Hilo) :- thread_create(en_hilo(Cola, Plantilla, Goal), Hilo, []).
liberar(Cola, _) :- thread_send_message(Cola, iniciar).
recibir(Cola, Hilo, R) :-
    thread_join(Hilo, true), thread_get_message(Cola, resultado(Hilo, R)).
en_hilo(Cola, Plantilla, Goal) :-
    thread_get_message(Cola, iniciar), resultado(Goal, R),
    thread_self(Hilo), thread_send_message(Cola, resultado(Hilo, R-Plantilla)).

test(registro_concurrente_reserva_un_id,
     [setup(abrir([], Dir, Db)), cleanup(limpiar(Dir))]) :-
    datos(Datos), correo(Correo),
    competir([I-registrar(Db, Datos, I), J-registrar(Db, Datos.put(Correo), J)], R),
    findall(Id, member(exito-Id, R), Ganados), assertion(Ganados == [1]),
    findall(E, member(error(E)-_, R), Errores),
    assertion(Errores == [error_api(409, "El correo ya está registrado.")]),
    registrar(Db, Datos.put(correo, "otra@example.invalid"), Siguiente), assertion(Siguiente == 2).

test(restablecimiento_concurrente_consume_una_vez_y_no_deja_sesion_antigua,
     [setup(abrir([], Dir, Db)), cleanup(limpiar(Dir))]) :-
    datos(Datos), correo(Correo), registrar(Db, Datos, 1), ingresar(Db, Datos, sin_token, _, Anterior),
    solicitar_recuperacion(Db, demo, Correo), leer_buzon_demo(Db, demo, Correo.correo, Token, _),
    A = "OtraClave2026!", B = "TerceraClave2026!",
    competir([A-restablecer_clave(Db, demo, _{token:Token, clave:A}),
              B-restablecer_clave(Db, demo, _{token:Token, clave:B}),
              T-iniciar_sesion(Db, Datos, Anterior, _, T, _)], [R1, R2, Acceso]),
    memberchk(exito-Ganadora, [R1, R2]),
    memberchk(error(error_api(400, "El enlace de recuperación no es válido o ha vencido."))-Perdedora,
              [R1, R2]),
    reabrir(Db), assertion(\+ usuario_sesion(Db, Anterior, _)),
    ( Acceso = exito-Par -> assertion(\+ usuario_sesion(Db, Par, _))
    ; assertion(Acceso = error(error_api(401, "Correo o contraseña incorrectos."))-_) ),
    assertion(\+ leer_buzon_demo(Db, demo, Correo.correo, _, _)),
    sin_acceso(Db, Datos), sin_acceso(Db, Datos.put(clave, Perdedora)),
    ingresar(Db, Datos.put(clave, Ganadora), sin_token, _, _).

test(sembrar_cuentas_demo_conserva_las_cinco_y_no_sobrescribe,
     [setup(abrir([usuario(1,"María Fernández","Ingeniería de Sistemas"),
                   usuario(2,"Ana Torres","Ingeniería de Sistemas"),
                   usuario(3,"Luis Mendoza","Matemáticas"),
                   usuario(4,"Carlos Gómez","Ingeniería de Sistemas"),
                   usuario(5,"Natalia Castro","Psicología")], Dir, Db)), cleanup(limpiar(Dir))]) :-
    ClaveDemo = "PamplonaDemo2026!",
    Maria = _{correo:"maria@unipamplona.edu.co", clave:ClaveDemo},
    sin_acceso(Db, Maria), sembrar_cuentas_demo(Db),
    forall(member(Id-Nombre, [1-maria, 2-ana, 3-luis, 4-carlos, 5-natalia]),
           ( atomics_to_string([Nombre, "@unipamplona.edu.co"], Correo),
             ingresar(Db, _{correo:Correo, clave:ClaveDemo}, sin_token, U, _), assertion(U.id == Id) )),
    solicitar_recuperacion(Db, demo, Maria), leer_buzon_demo(Db, demo, Maria.correo, Token, _),
    Nueva = "Distinta2026!", restablecer_clave(Db, demo, _{token:Token, clave:Nueva}),
    reabrir(Db), leer_archivo(Db, Antes), sembrar_cuentas_demo(Db), assertion(leer_archivo(Db, Antes)),
    sin_acceso(Db, Maria), ingresar(Db, Maria.put(clave, Nueva), sin_token, U, _),
    verificar_usuario(U, 1, "María Fernández").

:- end_tests(autenticacion_nativa).
