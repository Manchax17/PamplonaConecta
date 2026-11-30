:- module(poblar_red, [main/0]).

:- use_module('../backend/semillas', [sembrar_catalogo/1]).
:- initialization(main, main).

main :-
    current_prolog_flag(argv, Args),
    (   Args = ['--salida', Base], Base \== ''
    ->  catch(sembrar_catalogo(Base), Error, fallo(Error, Base)),
        format('Base de demostración creada: ~a~n', [Base])
    ;   format(user_error, 'Uso: swipl -q -s scripts/poblar_red.pl -- --salida ARCHIVO_DB~n', []),
        halt(2)
    ).

fallo(error(permission_error(create, base_prolog, _), _), Base) :- !,
    format(user_error, 'Error: la salida ya existe; no se sobrescribió nada: ~a~n', [Base]),
    halt(1).
fallo(catalogo_ficticio_invalido, _) :- !,
    format(user_error, 'Error: el catálogo social es inválido o no es de versión 1.~n', []),
    halt(1).
fallo(_, Base) :-
    format(user_error, 'Error: no se pudo crear la base de demostración: ~a~n', [Base]),
    halt(1).
