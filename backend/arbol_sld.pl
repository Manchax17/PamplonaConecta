:- module(arbol_sld, [traza_rutas/4]).

:- use_module(reglas_sociales, []).
:- use_module(library(dif), [dif/2]).
:- use_module(library(lists), [member/2]).

traza_rutas(Visibles, Yo, Id, Traza) :-
    Meta = ruta_deductiva(Visibles, Yo, Id, Ruta),
    mostrar(Meta, Texto),
    Raiz = nodo(pendiente, consulta, Texto, _{}, null, []),
    Limite = limite(1199, []),
    catch(call_with_inference_limit(
              completar(Meta, Ruta, Raiz, Limite), 600000, Estado),
          limite_traza, Estado = inference_limit_exceeded),
    arg(2, Limite, Pruebas), sort(Pruebas, Rutas),
    (   Estado == inference_limit_exceeded -> Truncada = true, Resultado = truncado
    ;   Truncada = false, ( Rutas == [] -> Resultado = fallo ; Resultado = exito )
    ),
    nb_setarg(1, Raiz, Resultado),
    publicar(Raiz, Arbol),
    Traza = _{arbol:Arbol, rutas:Rutas, truncada:Truncada}.

completar(Meta, Ruta, Raiz, Limite) :-
    (   resolver(reglas_sociales, Meta, [], Raiz, Limite),
        arg(2, Limite, Rutas), nb_setarg(2, Limite, [Ruta|Rutas]), fail
    ;   true
    ).

% La continuación queda bajo la alternativa que la instanció, no como
% hermana de sus otras alternativas. Solo se selecciona la meta izquierda.
resolver(Modulo, Meta, Resto, Padre, Limite) :-
    ( nonvar(Meta) -> resolver_meta(Modulo, Meta, Resto, Padre, Limite) ; throw(meta_no_permitida) ).

resolver_meta(_, true, Resto, Padre, L) :- !,
    continuar(Resto, Padre, L).
resolver_meta(M, (A, B), Resto, Padre, L) :- !,
    resolver(M, A, [M:B|Resto], Padre, L).
resolver_meta(M, \+ Meta, Resto, Padre, L) :- !,
    ( ground(Meta) -> true ; throw(meta_no_permitida) ),
    rama(sldnf, \+ Meta, _{}, Padre, L, Nodo),
    (   resolver(M, Meta, [], Nodo, L)
    ->  nb_setarg(1, Nodo, fallo), fail
    ;   nb_setarg(1, Nodo, exito), continuar(Resto, Nodo, L)
    ).
resolver_meta(M, Meta, Resto, Padre, L) :-
    functor(Meta, Nombre, Aridad),
    (   clausulas(M, Nombre, Aridad, Dueno)
    ->  functor(Cabeza, Nombre, Aridad),
        nth_clause(Dueno:Cabeza, Numero, Ref), clause(Dueno:Cabeza, Cuerpo, Ref),
        clause_property(Ref, line_count(Linea)), mostrar(Cabeza, Texto),
        rama(clausula, Meta, _{modulo:Dueno, predicado:Nombre, aridad:Aridad,
                              clausula:Numero, linea:Linea, cabeza:Texto}, Padre, L, Nodo),
        resultado(Nodo, (Meta = Cabeza, mostrar(Meta, Instanciada),
                         nb_setarg(5, Nodo, Instanciada), resolver(Dueno, Cuerpo, Resto, Nodo, L)))
    ;   primitiva(M, Nombre, Aridad, Dueno)
    ->  rama(primitiva, Meta, _{modulo:Dueno, predicado:Nombre, aridad:Aridad}, Padre, L, Nodo),
        resultado(Nodo, (ejecutar(Meta), rama(unificacion, Meta, _{}, Nodo, L, Hijo),
                         resultado(Hijo, continuar(Resto, Hijo, L))))
    ;   throw(meta_no_permitida)
    ).

continuar([], _, _).
continuar([M:Meta|Resto], Padre, L) :- resolver(M, Meta, Resto, Padre, L).

% Call/1 solo recibe las continuaciones internas de arriba, jamás una meta leída.
resultado(Nodo, Paso) :-
    (   call(Paso), nb_setarg(1, Nodo, exito)
    ;   ( arg(1, Nodo, pendiente) -> nb_setarg(1, Nodo, fallo) ; true ), fail
    ).

clausulas(reglas_sociales, ruta_deductiva, 4, reglas_sociales).
clausulas(reglas_sociales, camino_simple, 5, reglas_sociales).
clausulas(reglas_sociales, sugerencia, 4, motor_logico).
clausulas(reglas_sociales, amigo, 3, motor_logico).
clausulas(motor_logico, puente, 4, motor_logico).
clausulas(motor_logico, amigo, 3, motor_logico).

primitiva(motor_logico, member, 2, lists).
primitiva(motor_logico, dif, 2, dif).
primitiva(reglas_sociales, dif, 2, dif).
primitiva(reglas_sociales, memberchk, 2, system).
primitiva(reglas_sociales, >, 2, system).
primitiva(reglas_sociales, is, 2, system).

ejecutar(member(Enlace, Grafo)) :- member(Enlace, Grafo).
ejecutar(dif(A, B)) :- dif(A, B).
ejecutar(memberchk(A, B)) :- memberchk(A, B).
ejecutar(A > B) :- A > B.
ejecutar(A is B) :- A is B.

% Solo se almacenan vistas seguras y estados locales, incluso al retroceder.
rama(Tipo, Meta, Datos, Padre, Limite, Nodo) :-
    arg(1, Limite, Quedan), ( Quedan > 0 -> true ; throw(limite_traza) ),
    N is Quedan - 1, nb_setarg(1, Limite, N),
    mostrar(Meta, Texto),
    Nodo = nodo(pendiente, Tipo, Texto, Datos, null, []),
    arg(6, Padre, Hijos), nb_linkarg(6, Padre, [Nodo|Hijos]).

publicar(nodo(Estado0, Tipo, Meta, Datos, Sustitucion, Hijos), Json) :-
    ( Estado0 == pendiente -> Estado = truncado ; Estado = Estado0 ),
    reverse(Hijos, Ordenados), maplist(publicar, Ordenados, Vistas),
    Json = Datos.put(_{tipo:Tipo, estado:Estado, meta:Meta, sustitucion:Sustitucion, hijos:Vistas}).

mostrar(Meta, Texto) :-
    ( vista(Meta, Vista) -> true ; throw(meta_no_permitida) ),
    copy_term_nat(Vista, Copia), numbervars(Copia, 0, _),
    format(string(Texto), '~W', [Copia, [numbervars(true), spacing(next_argument)]]).

vista(ruta_deductiva(_, A, B, R), ruta_deductiva(grafo_visible, A, B, R)).
vista(camino_simple(_, A, B, C, R), camino_simple(grafo_visible, A, B, C, R)).
vista(sugerencia(_, A, B, C), sugerencia(grafo_visible, A, B, C)).
vista(puente(_, A, B, C), puente(grafo_visible, A, B, C)).
vista(amigo(_, A, B), amigo(grafo_visible, A, B)).
vista(member(enlace(A, B), _), member(enlace(A, B), grafo_visible)).
vista(memberchk(A, B), memberchk(A, B)) :-
    integer(A), is_list(B), length(B, N), N =< 4, maplist(integer, B).
vista(dif(A, B), dif(A, B)).
vista(A > B, A > B).
vista(A is B, A is B).
vista(\+ Meta, \+ Vista) :- vista(Meta, Vista).
