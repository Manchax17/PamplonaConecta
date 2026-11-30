:- module(leer_buzon, [main/0]).

:- use_module('../backend/recuperacion', [leer_buzon_demo/5]).
:- initialization(main, main).

main :-
    current_prolog_flag(argv, Args),
    (   Args = [Base, Correo]
    ->  (   catch((atom_string(Correo, Destino),
                   leer_buzon_demo(Base, demo, Destino, Token, _)), _, fail)
        ->  format('~s~n', [Token])
        ;   format(user_error, 'No hay un enlace vigente para ese correo o no se pudo leer la base.~n', []),
            halt(1)
        )
    ;   format(user_error, 'Uso: swipl -q -s scripts/leer_buzon.pl -- ARCHIVO_DB CORREO~n', []),
        halt(2)
    ).
