:- module(moderacion,
          [registrar_reporte/5, ocultar_persona/3, filtrar_recomendaciones/4,
           cantidad_reportes/3, restringido/1]).

:- use_module(base_datos, [sqlite_consulta/5]).
:- use_module(social, [no_hay_persona/0]).

% Regla pura: el total debe representar reporteros distintos, nunca ocultamientos.
restringido(Total) :- Total >= 5.

cantidad_reportes(Base, Id, Total) :-
    number_string(Id, Destino),
    sqlite_consulta(Base, lectura,
        "SELECT count(DISTINCT actor_id) AS total FROM reportes WHERE destinatario_id = @id;",
        [id-Destino], [Fila]),
    Total = Fila.total.

filtrar_recomendaciones(Base, Yo, Candidatos, Lista) :-
    number_string(Yo, Actor),
    sqlite_consulta(Base, lectura,
        "SELECT destinatario_id, count(DISTINCT actor_id) AS total,
                max(actor_id = CAST(@yo AS INTEGER)) AS propia
         FROM reportes GROUP BY destinatario_id
         UNION ALL
         SELECT destinatario_id, 0, 1 FROM ocultamientos WHERE actor_id = @yo;",
        [yo-Actor], Filas),
    findall(Id, (member(Fila, Filas), (Fila.propia == 1 -> true ; restringido(Fila.total)),
                 Id = Fila.destinatario_id), Excluidos),
    exclude(candidato_excluido(Excluidos), Candidatos, Lista).

candidato_excluido(Excluidos, Persona) :- memberchk(Persona.id, Excluidos).

registrar_reporte(Base, Yo, Id, Motivo, Comentario) :-
    ( Yo == Id -> throw(error_api(400, "No puedes reportarte.")) ; true ),
    guardar_accion(Base, Yo, Id, [motivo-Motivo, comentario-Comentario],
        "INSERT INTO reportes (actor_id, destinatario_id, motivo, comentario)
         SELECT @yo, id, @motivo, @comentario FROM usuarios WHERE id = @id
         ON CONFLICT(actor_id, destinatario_id) DO NOTHING;", Cambio),
    ( Cambio == 1 -> true ; throw(error_api(409, "Ya reportaste a esta persona.")) ).

ocultar_persona(Base, Yo, Id) :-
    ( Yo == Id -> throw(error_api(400, "No puedes ocultarte.")) ; true ),
    guardar_accion(Base, Yo, Id, [],
        "INSERT INTO ocultamientos (actor_id, destinatario_id)
         SELECT @yo, id FROM usuarios WHERE id = @id
         ON CONFLICT(actor_id, destinatario_id) DO NOTHING;", _).

% Conserva la distinción entre un destino inexistente y un par ya registrado.
guardar_accion(Base, Yo, Id, Campos, Insertar, Cambio) :-
    number_string(Yo, Actor), number_string(Id, Destino),
    atomics_to_string(["BEGIN IMMEDIATE;", Insertar,
        "SELECT changes() AS cambio FROM usuarios WHERE id = @id; COMMIT;"], "\n", SQL),
    sqlite_consulta(Base, privada, SQL, [yo-Actor, id-Destino|Campos], Filas),
    ( Filas = [Fila] -> Cambio = Fila.cambio ; no_hay_persona ).
