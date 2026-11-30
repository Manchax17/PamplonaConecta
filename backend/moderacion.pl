:- module(moderacion,
          [registrar_reporte/5, ocultar_persona/3, filtrar_recomendaciones/4,
           cantidad_reportes/3, restringido/1]).

:- use_module(persistencia, [con_lectura/2, con_transaccion/2, hecho/2, agregar/2]).
:- use_module(social, [no_hay_persona/0]).

% Regla pura: el total debe representar reporteros distintos, nunca ocultamientos.
restringido(Total) :- Total >= 5.

cantidad_reportes(Base, Id, Total) :-
    con_lectura(Base, contar_reportes(Base, Id, Total)).

contar_reportes(Base, Id, Total) :-
    findall(Actor, hecho(Base, reporte(Actor, Id, _, _)), Actores),
    sort(Actores, Distintos), length(Distintos, Total).

filtrar_recomendaciones(Base, Yo, Candidatos, Lista) :-
    con_lectura(Base, exclude(candidato_excluido(Base, Yo), Candidatos, Lista)).

candidato_excluido(Base, Yo, Persona) :-
    Id = Persona.id,
    (   hecho(Base, oculto(Yo, Id)) -> true
    ;   hecho(Base, reporte(Yo, Id, _, _)) -> true
    ;   contar_reportes(Base, Id, Total), restringido(Total)
    ).

registrar_reporte(Base, Yo, Id, Motivo, Comentario) :-
    con_transaccion(Base,
        ( validar_accion(Base, Yo, Id, "No puedes reportarte."),
          ( memberchk(Motivo, ["perfil_falso", "spam", "acoso", "otro"]),
            string(Comentario), string_length(Comentario, Largo), Largo =< 500 -> true
          ; throw(error_api(400, "Petición inválida.")) ),
          ( hecho(Base, reporte(Yo, Id, _, _))
          -> throw(error_api(409, "Ya reportaste a esta persona."))
          ; agregar(Base, reporte(Yo, Id, Motivo, Comentario)) ) )).

ocultar_persona(Base, Yo, Id) :-
    con_transaccion(Base,
        ( validar_accion(Base, Yo, Id, "No puedes ocultarte."),
          ( hecho(Base, oculto(Yo, Id)) -> true ; agregar(Base, oculto(Yo, Id)) ) )).

% Un actor necesita cuenta; solo se requiere que la persona destino exista.
validar_accion(Base, Yo, Id, TextoPropio) :-
    ( Yo == Id -> throw(error_api(400, TextoPropio)) ; true ),
    ( hecho(Base, usuario(Id, _, _)), hecho(Base, usuario(Yo, _, _)), hecho(Base, cuenta(Yo, _, _))
    -> true ; no_hay_persona ).
