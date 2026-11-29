:- module(motor_logico,
          [recomendar/4, sugerencia/4, amigo/3, amistades_visibles/4,
           amigos_de/4, amigos_en_comun/5]).

:- use_module(library(apply)).
:- use_module(library(pairs)).

amigo(Amistades, A, B) :- member(enlace(A, B), Amistades).
amigo(Amistades, A, B) :- member(enlace(B, A), Amistades).

% Cada persona conoce sus propios enlaces. Un tercero solo ve el enlace si ambos lo publican.
amistades_visibles(Yo, Usuarios, Amistades, Visibles) :-
    findall(Id, member(usuario(Id, _, _, _, 0), Usuarios), Privados),
    include(enlace_visible(Yo, Privados), Amistades, Visibles).

enlace_visible(Yo, Privados, enlace(A, B)) :-
    (   ( Yo == A ; Yo == B )
    ->  true
    ;   \+ memberchk(A, Privados), \+ memberchk(B, Privados)
    ).

puente(Visibles, Yo, Candidato, Puente) :-
    amigo(Visibles, Yo, Puente),
    amigo(Visibles, Puente, Candidato),
    dif(Yo, Candidato).

% Las amistades directas del espectador nunca se filtran de su propio grafo.
sugerencia(Visibles, Yo, Candidato, Puente) :-
    puente(Visibles, Yo, Candidato, Puente),
    \+ amigo(Visibles, Yo, Candidato).

recomendar(Yo, Usuarios, Amistades, Recomendaciones) :-
    amistades_visibles(Yo, Usuarios, Amistades, Visibles),
    (   setof(Candidato-Puente, sugerencia(Visibles, Yo, Candidato, Puente), Pares)
    ->  group_pairs_by_key(Pares, Grupos),
        maplist(tarjeta(Usuarios), Grupos, Recomendaciones)
    ;   Recomendaciones = []
    ).

amigos_de(Usuario, Usuarios, Visibles, Amigos) :-
    ( setof(Id, amigo(Visibles, Usuario, Id), Ids) -> true ; Ids = [] ),
    maplist(resumen_usuario(Usuarios), Ids, Amigos).

amigos_en_comun(Yo, Persona, Usuarios, Visibles, Amigos) :-
    ( setof(Id, puente(Visibles, Yo, Persona, Id), Ids) -> true ; Ids = [] ),
    maplist(resumen_usuario(Usuarios), Ids, Amigos).

tarjeta(Usuarios, Id-Puentes, Tarjeta) :-
    memberchk(usuario(Id, Nombre, Programa, _, _), Usuarios),
    maplist(resumen_usuario(Usuarios), Puentes, Amigos),
    length(Amigos, Total),
    Tarjeta = _{id:Id, nombre:Nombre, programa:Programa,
                total_amigos_en_comun:Total, amigos_en_comun:Amigos}.

resumen_usuario(Usuarios, Id, _{id:Id, nombre:Nombre}) :-
    memberchk(usuario(Id, Nombre, _, _, _), Usuarios).
