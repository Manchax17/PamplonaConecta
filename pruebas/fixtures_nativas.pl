:- use_module('../backend/persistencia', [crear_db/2, leer_archivo/2]).
:- use_module(library(http/json), [json_read/3, json_write/2]).
:- initialization(main, main).

main([crear, Base]) :-
    json_read(current_input, Filas, [value_string_as(string)]),
    maplist(fila_hecho, Filas, Hechos),
    crear_db(Base, Hechos).
main([leer, Base]) :-
    leer_archivo(Base, Hechos),
    maplist(fila_hecho, Filas, Hechos),
    json_write(current_output, Filas),
    nl.

fila_hecho([Tipo|Campos], Hecho) :-
    (   nonvar(Tipo)
    ->  atom_string(Functor, Tipo),
        compound_name_arguments(Hecho, Functor, Campos)
    ;   compound_name_arguments(Hecho, Functor, Campos),
        atom_string(Functor, Tipo)
    ).
