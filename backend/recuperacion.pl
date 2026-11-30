:- module(recuperacion,
          [preparar_buzon/2, solicitar_recuperacion/3, restablecer_clave/3, leer_buzon_demo/5]).

:- use_module(library(crypto), [crypto_password_hash/2]).
:- use_module(autenticacion, [correo_normalizado/2, clave_nueva/2, parte_aleatoria/1,
                             parte_token/1, hash_credencial/2]).
:- use_module(persistencia, [con_transaccion/2, hecho/2, agregar/2, quitar/2, leer_archivo/2]).

% Compatibilidad con el arranque: el buzón ya no tiene una ruta independiente.
preparar_buzon(_, demo).

solicitar_recuperacion(Base, Modo, Datos) :-
    exigir_demo(Modo),
    (   correo_normalizado(Datos, Correo)
    ->  true
    ;   throw(error_api(400, "Revisa el correo electrónico."))
    ),
    parte_aleatoria(Atomo), atom_string(Atomo, Token),
    hash_credencial(Token, Hash),
    con_transaccion(Base,
        (   hecho(Base, cuenta(Id, Correo, _))
        ->  get_time(Reloj), Expira is floor(Reloj) + 900,
            quitar(Base, recuperacion(Id, _, _)),
            quitar(Base, buzon_demo(Correo, _, _)),
            \+ hecho(Base, recuperacion(_, Hash, _)),
            agregar(Base, recuperacion(Id, Hash, Expira)),
            agregar(Base, buzon_demo(Correo, Token, Expira))
        ;   true  % Misma respuesta y ningún cambio para una cuenta ausente.
        )).

restablecer_clave(Base, Modo, Datos) :-
    exigir_demo(Modo),
    (   get_dict(token, Datos, Token), string(Token), parte_token(Token)
    ->  true
    ;   enlace_invalido
    ),
    (   clave_nueva(Datos, Clave)
    ->  true
    ;   throw(error_api(400, "Revisa la nueva contraseña."))
    ),
    hash_credencial(Token, Hash),
    crypto_password_hash(Clave, ClaveAtomo), atom_string(ClaveAtomo, ClaveHash),
    con_transaccion(Base,
        (   get_time(Reloj),
            (   hecho(Base, recuperacion(Id, Hash, Expira)), Expira > Reloj,
                hecho(Base, cuenta(Id, Correo, HashAnterior)),
                hecho(Base, buzon_demo(Correo, Token, Expira))
            ->  quitar(Base, cuenta(Id, Correo, HashAnterior)),
                agregar(Base, cuenta(Id, Correo, ClaveHash)),
                quitar(Base, sesion(_, Id, _)),
                quitar(Base, recuperacion(Id, _, _)),
                quitar(Base, buzon_demo(Correo, _, _))
            ;   enlace_invalido
            )
        )).

% Solo para terminal local de confianza en una base de demostración. La lectura
% no adjunta la base, por lo que también funciona con el servidor activo.
leer_buzon_demo(Base, Modo, Destinatario, Token, Expira) :-
    Modo == demo,
    correo_normalizado(_{correo:Destinatario}, Correo),
    leer_archivo(Base, Hechos),
    get_time(Reloj),
    once(( member(buzon_demo(Correo, Token, Expira), Hechos), Expira > Reloj,
           parte_token(Token), hash_credencial(Token, Hash),
           member(cuenta(Id, Correo, _), Hechos),
           memberchk(recuperacion(Id, Hash, Expira), Hechos) )).

exigir_demo(Modo) :-
    (   Modo == demo
    ->  true
    ;   throw(error_api(503, "La recuperación solo está disponible en modo demostración."))
    ).

enlace_invalido :- throw(error_api(400, "El enlace de recuperación no es válido o ha vencido.")).
