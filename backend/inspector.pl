:- module(inspector, [catalogo_inspector/1, caso_inspector/4]).

:- use_module(catalogo_ficticio).
:- use_module(catalogo_reglas).
:- use_module(arbol_sld).
:- use_module(reglas_sociales, [evaluar_candidato/4, grafo_visible/3]).
:- use_module(moderacion, [restringido/1]).
:- use_module(library(ordsets)).

catalogo_inspector(_{version_catalogo:Version, reglas:Reglas, usuarios:Lista}) :-
    cargar_catalogo(Version, contexto(Usuarios, _, _, _)),
    catalogo_reglas(Reglas),
    findall(_{id:Id, nombre:Nombre}, member(usuario(Id, Nombre, _, _, _), Usuarios), Lista).

caso_inspector(Yo, Id, Hipotesis, Datos) :-
    cargar_catalogo(Version, Contexto),
    Contexto = contexto(Usuarios, _, _, _),
    conocido(Usuarios, Yo), conocido(Usuarios, Id), Yo \== Id,
    validar(Hipotesis, Usuarios, Cambios),
    simular(Cambios, Yo, Contexto, Nuevo),
    evaluar_candidato(Nuevo, Yo, Id, Veredicto),
    grafo_visible(Nuevo, Yo, Visibles),
    traza_rutas(Visibles, Yo, Id, Traza),
    Datos = _{version_catalogo:Version, espectador_id:Yo, candidato_id:Id,
              veredicto:Veredicto, traza:Traza}.

conocido(Usuarios, Id) :-
    integer(Id), memberchk(usuario(Id, _, _, _, _), Usuarios).

validar(Datos, U, cambios(Privados, Restringidos, Extra, Eliminados)) :-
    is_dict(Datos), dict_keys(Datos, Nombres),
    ord_subset(Nombres, [enlaces_eliminados, enlaces_extra, privados, restringidos]),
    lista(Datos, privados, conocido(U), Privados),
    lista(Datos, restringidos, conocido(U), Restringidos),
    aristas(Datos, enlaces_extra, U, Extra),
    aristas(Datos, enlaces_eliminados, U, Eliminados),
    ord_disjoint(Extra, Eliminados).

lista(Datos, Campo, Valida, Ordenada) :-
    arreglo(Datos, Campo, Lista), maplist(Valida, Lista),
    unicos(Lista, Ordenada).

aristas(Datos, Campo, U, Ordenadas) :-
    arreglo(Datos, Campo, Lista), maplist(enlace(U), Lista, Aristas),
    unicos(Aristas, Ordenadas).

arreglo(Datos, Campo, Lista) :-
    ( get_dict(Campo, Datos, Lista) -> true ; Lista = [] ),
    is_list(Lista), length(Lista, N), N =< 16.

unicos(Lista, Ordenada) :-
    sort(Lista, Ordenada), same_length(Lista, Ordenada).

enlace(U, [A, B], enlace(Menor, Mayor)) :-
    conocido(U, A), conocido(U, B), A \== B,
    Menor is min(A, B), Mayor is max(A, B).

simular(cambios(P, R, Agregar, Quitar), Yo, contexto(U, A, Reportes, O), contexto(U2, A2, R2, O)) :-
    ord_subset(Quitar, A), ord_disjoint(Agregar, A),
    ord_subtract(A, Quitar, A1), ord_union(A1, Agregar, A2),
    maplist(poner_privado(P), U, U2),
    foldl(poner_restringido(U, Yo), R, Reportes, R2).

poner_privado(Privados, usuario(Id, N, Prog, Bio, P), usuario(Id, N, Prog, Bio, P2)) :-
    ( ord_memberchk(Id, Privados) -> P2 = 0 ; P2 = P ).

poner_restringido(Usuarios, Yo, Id, Reportes, Nuevos) :-
    findall(A, member(reporte(A, Id), Reportes), Filas),
    sort(Filas, Actores), length(Actores, Total),
    findall(A, (member(usuario(A, _, _, _, _), Usuarios), A \== Yo, A \== Id,
                \+ ord_memberchk(A, Actores)), Disponibles),
    alcanzar_umbral(Total, Disponibles, Id, Reportes, Nuevos).

alcanzar_umbral(Total, Disponibles, Id, Reportes, Nuevos) :-
    (   restringido(Total)
    ->  Nuevos = Reportes
    ;   Disponibles = [Actor|Resto], N is Total + 1,
        alcanzar_umbral(N, Resto, Id, [reporte(Actor, Id)|Reportes], Nuevos)
    ).
