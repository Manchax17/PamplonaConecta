:- module(grafo_nativo,
          [leer_grafo/3, leer_contexto_recomendaciones/2, contexto_de_hechos/2,
           amistad_entre/3]).

:- use_module(persistencia, [con_lectura/2, hecho/2]).

leer_grafo(Base, Usuarios, Amistades) :-
    con_lectura(Base, grafo(hecho(Base), Usuarios, Amistades)).

% Contexto interno; las reglas proyectan los ocultamientos para el espectador.
leer_contexto_recomendaciones(Base, Contexto) :-
    con_lectura(Base, contexto(hecho(Base), Contexto)).

% El inspector puede pasar una instantánea sin adjuntarla ni modificarla.
contexto_de_hechos(Hechos, Contexto) :-
    contexto(desde_lista(Hechos), Contexto).

desde_lista(Hechos, Hecho) :- member(Hecho, Hechos).

contexto(Consultar, contexto(Usuarios, Amistades, Reportes, Ocultos)) :-
    grafo(Consultar, Usuarios, Amistades),
    findall(reporte(A, B), call(Consultar, reporte(A, B, _, _)), Reportes),
    findall(oculto(A, B), call(Consultar, oculto(A, B)), Ocultos).

grafo(Consultar, Usuarios, Amistades) :-
    findall(usuario(Id, Nombre, Programa, Bio, Publico),
            ( call(Consultar, usuario(Id, Nombre, Programa)),
              ( call(Consultar, perfil(Id, Bio, Publico)) -> true ; Bio = "", Publico = 1 )
            ), Filas),
    sort(1, @=<, Filas, Usuarios),
    findall(enlace(A, B), call(Consultar, amistad(A, B)), Amistades).

% Las altas escriben menor-mayor. Las consultas interpretan el enlace como simétrico.
amistad_entre(Base, A, B) :-
    ( hecho(Base, amistad(A, B)) -> true ; once(hecho(Base, amistad(B, A))) ).
