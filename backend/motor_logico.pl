:- module(motor_logico, [recomendar/4, sugerencia/4]).

:- use_module(library(apply)).
:- use_module(library(pairs)).

amigo(Amistades, A, B) :- member(enlace(A, B), Amistades).
amigo(Amistades, A, B) :- member(enlace(B, A), Amistades).

% Primero se ligan Candidato y Puente; después se descarta la amistad directa.
sugerencia(Amistades, Yo, Candidato, Puente) :-
    amigo(Amistades, Yo, Puente),
    amigo(Amistades, Puente, Candidato),
    dif(Yo, Candidato),
    \+ amigo(Amistades, Yo, Candidato).

recomendar(Yo, Usuarios, Amistades, Recomendaciones) :-
    (   setof(Candidato-Puente,
              sugerencia(Amistades, Yo, Candidato, Puente), Pares)
    ->  group_pairs_by_key(Pares, Grupos),
        maplist(tarjeta(Usuarios), Grupos, Recomendaciones)
    ;   Recomendaciones = []
    ).

tarjeta(Usuarios, Id-Puentes, Tarjeta) :-
    memberchk(usuario(Id, Nombre, Programa), Usuarios),
    maplist(resumen_usuario(Usuarios), Puentes, Amigos),
    length(Amigos, Total),
    Tarjeta = _{id:Id, nombre:Nombre, programa:Programa,
                total_amigos_en_comun:Total, amigos_en_comun:Amigos}.

resumen_usuario(Usuarios, Id, _{id:Id, nombre:Nombre}) :-
    memberchk(usuario(Id, Nombre, _), Usuarios).
