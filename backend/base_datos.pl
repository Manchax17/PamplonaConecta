:- module(base_datos, [preparar_base/3]).

:- use_module(persistencia, [crear_db/2, leer_archivo/2, iniciar_db/1]).
:- use_module(semillas, [sembrar_demo/1]).

preparar_base(Archivo, Demo, Base) :-
    % La misma normalización que usa persistencia para el ámbito y el candado.
    absolute_file_name(Archivo, Base),
    (   (read_link(Base, _, _) ; exists_file(Base) ; exists_directory(Base))
    ->  leer_archivo(Base, _)  % Rechazar datos ajenos antes de abrir el candado.
    ;   crear_db(Base, [])
    ),
    iniciar_db(Base),
    ( Demo == true -> sembrar_demo(Base) ; true ).
