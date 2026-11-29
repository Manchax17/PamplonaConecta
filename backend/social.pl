:- module(social,
          [buscar_personas/4, leer_perfil/4, editar_perfil/4,
           listar_solicitudes/3, enviar_solicitud/4, aceptar_solicitud/3, no_hay_persona/0]).

:- use_module(base_datos, [leer_grafo/3, sqlite_consulta/5]).
:- use_module(motor_logico, [amigo/3, amistades_visibles/4, amigos_de/4, amigos_en_comun/5]).

buscar_personas(Base, Yo, Consulta, Personas) :-
    number_string(Yo, Usuario),
    sqlite_consulta(Base, lectura,
        "SELECT id, nombre, programa FROM usuarios WHERE id <> @yo ORDER BY id;",
        [yo-Usuario], Filas),
    string_lower(Consulta, Clave),
    once(findnsols(25, Persona,
         (member(Persona, Filas), coincide(Clave, Persona)), Personas)).

coincide(Clave, Persona) :-
    ( contiene(Clave, Persona.nombre) -> true ; contiene(Clave, Persona.programa) ).

contiene(Clave, Texto) :-
    string_lower(Texto, Minusculas),
    once(sub_string(Minusculas, _, _, _, Clave)).

leer_perfil(Base, Yo, Id, Perfil) :-
    leer_grafo(Base, Usuarios, Amistades),
    (   memberchk(usuario(Id, Nombre, Programa, Bio, Publicos), Usuarios)
    ->  true
    ;   no_hay_persona
    ),
    amistades_visibles(Yo, Usuarios, Amistades, Visibles),
    ( Publicos == 1 -> Publico = true ; Publico = false ),
    (   ( Yo == Id ; Publico == true )
    ->  amigos_de(Id, Usuarios, Visibles, Amigos)
    ;   Amigos = []
    ),
    amigos_en_comun(Yo, Id, Usuarios, Visibles, Puentes),
    length(Puentes, Total),
    estado_conexion(Base, Yo, Id, Amistades, Estado),
    Perfil = _{id:Id, nombre:Nombre, programa:Programa, biografia:Bio,
               amigos_publicos:Publico, amigos:Amigos, conexion:Estado,
               amigos_en_comun:Puentes, total_amigos_en_comun:Total}.

estado_conexion(Base, Yo, Id, Amistades, Estado) :-
    (   Yo == Id -> Estado = propia
    ;   amigo(Amistades, Yo, Id) -> Estado = amistad
    ;   number_string(Yo, Usuario), number_string(Id, Persona),
        sqlite_consulta(Base, lectura,
            "SELECT CASE WHEN remitente_id = @yo THEN 'enviada' ELSE 'recibida' END AS estado
             FROM solicitudes WHERE min(remitente_id, destinatario_id) = min(CAST(@yo AS INTEGER), CAST(@id AS INTEGER))
              AND max(remitente_id, destinatario_id) = max(CAST(@yo AS INTEGER), CAST(@id AS INTEGER));",
            [yo-Usuario, id-Persona], Filas),
        ( Filas = [Fila] -> Estado = Fila.estado ; Estado = ninguna )
    ).

editar_perfil(Base, Yo, Bio, Publico) :-
    number_string(Yo, Usuario),
    ( Publico == true -> Valor = "1" ; Valor = "0" ),
    sqlite_consulta(Base, escritura,
        "INSERT INTO perfiles (usuario_id, biografia, amigos_publicos) VALUES (@yo, @bio, @publico)
         ON CONFLICT(usuario_id) DO UPDATE SET biografia = excluded.biografia,
                                              amigos_publicos = excluded.amigos_publicos;",
        [yo-Usuario, bio-Bio, publico-Valor], []).

listar_solicitudes(Base, Yo, Solicitudes) :-
    number_string(Yo, Usuario),
    sqlite_consulta(Base, lectura,
        "SELECT s.id, u.id AS remitente_id, u.nombre FROM solicitudes s
         JOIN usuarios u ON u.id = s.remitente_id WHERE s.destinatario_id = @yo ORDER BY s.id;",
        [yo-Usuario], Filas),
    maplist(resumen_solicitud, Filas, Solicitudes).

resumen_solicitud(Fila, _{id:Fila.id, remitente:_{id:Fila.remitente_id, nombre:Fila.nombre}}).

enviar_solicitud(Base, Yo, Destino, Id) :-
    ( Yo == Destino -> throw(error_api(400, "No puedes conectarte contigo.")) ; true ),
    number_string(Yo, Remitente), number_string(Destino, Destinatario),
    sqlite_consulta(Base, escritura,
        "BEGIN IMMEDIATE;
         WITH par(menor, mayor) AS (
             SELECT min(CAST(@yo AS INTEGER), CAST(@destino AS INTEGER)),
                    max(CAST(@yo AS INTEGER), CAST(@destino AS INTEGER))
         )
         INSERT INTO solicitudes (remitente_id, destinatario_id)
         SELECT @yo, @destino FROM par WHERE EXISTS (SELECT 1 FROM usuarios WHERE id = @destino)
           AND NOT EXISTS (SELECT 1 FROM amistades WHERE usuario_a = menor AND usuario_b = mayor)
           AND NOT EXISTS (SELECT 1 FROM solicitudes WHERE min(remitente_id, destinatario_id) = menor
                                                        AND max(remitente_id, destinatario_id) = mayor);
         SELECT CASE WHEN changes() = 1 THEN last_insert_rowid()
                     WHEN EXISTS (SELECT 1 FROM usuarios WHERE id = @destino) THEN 0 ELSE -1 END AS id;
         COMMIT;",
        [yo-Remitente, destino-Destinatario], [Fila]),
    (   Fila.id == -1 -> no_hay_persona
    ;   Fila.id == 0 -> throw(error_api(409, "Ya hay una conexión o solicitud pendiente."))
    ;   Id = Fila.id
    ).

% Ambas operaciones usan el destinatario autenticado y se confirman o revierten juntas.
aceptar_solicitud(Base, Yo, Id) :-
    number_string(Yo, Destinatario), number_string(Id, Solicitud),
    sqlite_consulta(Base, escritura,
        "BEGIN IMMEDIATE;
         INSERT INTO amistades (usuario_a, usuario_b)
         SELECT min(remitente_id, destinatario_id), max(remitente_id, destinatario_id)
         FROM solicitudes WHERE id = @id AND destinatario_id = @yo
         ON CONFLICT(usuario_a, usuario_b) DO NOTHING;
         DELETE FROM solicitudes WHERE id = @id AND destinatario_id = @yo RETURNING id;
         COMMIT;",
        [yo-Destinatario, id-Solicitud], Filas),
    ( Filas = [_] -> true ; throw(error_api(404, "No encontramos esa solicitud pendiente.")) ).

no_hay_persona :- throw(error_api(404, "No encontramos a esa persona.")).
