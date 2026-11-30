:- module(diagnostico_sld, [main/0]).

:- use_module(persistencia, [leer_archivo/2]).
:- use_module(grafo_nativo, [contexto_de_hechos/2]).
:- use_module(motor_logico, [amistades_visibles/4]).
:- use_module(library(dif), [dif/2]).
:- use_module(library(lists), [member/2]).
:- initialization(main, main).

main :-
    current_prolog_flag(argv, Args),
    (   Args = [Archivo, A, B], id_decimal(A, Yo), id_decimal(B, Candidato)
    ->  true
    ;   error_cli(2, 'Uso: swipl -q -s backend/diagnostico_sld.pl -- ARCHIVO_DB ID_ESPECTADOR ID_CANDIDATO')
    ),
    cargar_grafo(Archivo, Yo, Candidato, Visibles),
    format('Consulta SLD: sugerencia(grafo_visible, ~d, ~d, Puente)~n', [Yo, Candidato]),
    catch(trazar(sugerencia(Visibles, Yo, Candidato, Puente), Puente), Error, error_traza(Error)).

id_decimal(Texto, Id) :-
    atom_codes(Texto, Digitos), length(Digitos, Largo), between(1, 19, Largo),
    maplist(digito, Digitos), number_codes(Id, Digitos), between(1, 9223372036854775807, Id).

digito(Codigo) :- between(0'0, 0'9, Codigo).

cargar_grafo(Archivo, Yo, Candidato, Visibles) :-
    (   absolute_file_name(Archivo, Base, [access(read), file_errors(fail)]), exists_file(Base)
    ->  true
    ;   error_cli(2, 'La base Prolog debe ser un archivo local legible.')
    ),
    (   catch((leer_archivo(Base, Hechos),
               contexto_de_hechos(Hechos, contexto(Usuarios, Amistades, _, _))), _, fail)
    ->  true
    ;   error_cli(1, 'No se pudo leer el grafo Prolog de la demo.')
    ),
    (   memberchk(usuario(Yo, _, _, _, _), Usuarios), memberchk(usuario(Candidato, _, _, _, _), Usuarios)
    ->  true
    ;   error_cli(2, 'Ambos participantes deben existir en la base.')
    ),
    amistades_visibles(Yo, Usuarios, Amistades, Visibles),
    (   maplist(enlace_numerico, Visibles)
    ->  true
    ;   error_cli(1, 'El grafo visible contiene IDs no numéricos.')
    ).

enlace_numerico(enlace(A, B)) :- integer(A), integer(B).

error_cli(Codigo, Mensaje) :-
    format(user_error, '~a~n', [Mensaje]), halt(Codigo).

trazar(Meta, Puente) :-
    % Acotar tanto la salida como el trabajo, incluso dentro de member/2.
    Limite = pasos(240),
    call_with_inference_limit(
        findall(Puente, (resolver(Meta, 0, Limite), linea(0, Limite, 'Solución: Puente = ~d', [Puente])), Pruebas),
        100000, Estado),
    ( Estado == inference_limit_exceeded -> throw(limite_traza) ; true ),
    sort(Pruebas, Puentes),
    (   Puentes == []
    ->  writeln('Resultado: sin recomendación lógica.')
    ;   length(Puentes, Total), format('Resultado: ~d puente(s) visible(s).~n', [Total])
    ).

error_traza(limite_traza) :- !,
    writeln('Resultado incompleto: se alcanzó el límite de la traza.'), halt(3).
error_traza(fuera_de_alcance) :- !,
    error_cli(1, 'Traza incompleta: la regla usa un objetivo no admitido.').
error_traza(Error) :- throw(Error).

% Selección del objetivo más a la izquierda. Sin call/1 sobre objetivos leídos.
resolver(Meta, Nivel, Limite) :-
    ( nonvar(Meta) -> resolver_objetivo(Meta, Nivel, Limite) ; throw(fuera_de_alcance) ).

resolver_objetivo((A, B), N, L) :- !,
    resolver(A, N, L), resolver(B, N, L).
resolver_objetivo(true, _, _) :- !.
resolver_objetivo(\+ Meta, N, L) :- !,
    ( ground(Meta) -> true ; throw(fuera_de_alcance) ),
    linea(N, L, 'SLDNF: se intenta probar el objetivo positivo', []),
    Hijo is N + 1,
    (   resolver(Meta, Hijo, L)
    ->  linea(N, L, 'SLDNF: fallo; el objetivo positivo tiene una prueba', []), fail
    ;   linea(N, L, 'SLDNF: éxito por fallo finito', [])
    ).
resolver_objetivo(Meta, N, L) :-
    ( vista(Meta, Visible) -> true ; throw(fuera_de_alcance) ),
    mostrar(N, L, 'Objetivo', Visible),
    (   paso_resolucion(Meta, N, L)
    ;   linea(N, L, 'Fallo: sin más alternativas', []), fail
    ).

paso_resolucion(Meta, N, L) :-
    (   Meta = member(Enlace, Grafo)
    ->  mostrar_meta(N, L, 'Primitiva', Meta),
        member(Enlace, Grafo), mostrar_meta(N, L, 'Unifica', Meta)
    ;   Meta = dif(A, B)
    ->  mostrar_meta(N, L, 'Primitiva', Meta), dif(A, B), linea(N, L, 'Éxito: dif/2', [])
    ;   functor(Meta, Nombre, Aridad), functor(Cabeza, Nombre, Aridad),
        % La cabeza fresca permite mostrar la elección antes de unificar.
        nth_clause(motor_logico:Cabeza, Numero, Ref), clause(motor_logico:Cabeza, Cuerpo, Ref),
        format(atom(Etiqueta), 'Cláusula ~d', [Numero]), mostrar_meta(N, L, Etiqueta, Cabeza),
        (   Meta = Cabeza
        ->  mostrar_meta(N, L, 'Unifica', Meta), Hijo is N + 1, resolver(Cuerpo, Hijo, L)
        ;   linea(N, L, 'Fallo: la cabeza no unifica', []), fail
        )
    ).

% Lista cerrada de objetivos terminales. El grafo nunca se imprime como argumento.
vista(sugerencia(_, A, B, C), sugerencia(grafo_visible, A, B, C)).
vista(puente(_, A, B, C), puente(grafo_visible, A, B, C)).
vista(amigo(_, A, B), amigo(grafo_visible, A, B)).
vista(member(enlace(A, B), _), member(enlace(A, B), grafo_visible)).
vista(dif(A, B), dif(A, B)).

mostrar_meta(N, L, Etiqueta, Meta) :-
    vista(Meta, Visible), mostrar(N, L, Etiqueta, Visible).

mostrar(N, L, Etiqueta, Termino) :-
    copy_term_nat(Termino, Copia), numbervars(Copia, 0, _),
    linea(N, L, '~a: ~W', [Etiqueta, Copia, [numbervars(true), spacing(next_argument)]]).

linea(N, Limite, Formato, Args) :-
    arg(1, Limite, Restantes),
    ( Restantes > 0 -> Siguiente is Restantes - 1, nb_setarg(1, Limite, Siguiente) ; throw(limite_traza) ),
    Espacios is N * 2,
    format('~*c', [Espacios, 0' ]), format(Formato, Args), nl.
