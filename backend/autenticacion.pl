:- module(autenticacion,
          [sembrar_cuentas_demo/1, registrar/3, iniciar_sesion/6,
           usuario_sesion/3, cerrar_sesion/2, correo_normalizado/2,
           clave_nueva/2, parte_aleatoria/1, parte_token/1, hash_credencial/2]).

:- use_module(library(crypto)).
:- use_module(library(pcre), [re_match/2]).
:- use_module(persistencia, [con_lectura/2, con_transaccion/2, hecho/2,
                             agregar/2, quitar/2, siguiente_id/3]).

sembrar_cuentas_demo(Base) :-
    crypto_password_hash("PamplonaDemo2026!", HashAtomo),
    atom_string(HashAtomo, Hash),
    con_transaccion(Base,
        forall(( cuenta_demo(Id, Nombre, Programa, Correo),
                 hecho(Base, usuario(Id, Nombre, Programa)),
                 \+ hecho(Base, cuenta(Id, _, _)),
                 \+ hecho(Base, cuenta(_, Correo, _)) ),
               agregar(Base, cuenta(Id, Correo, Hash)))).

cuenta_demo(1, "María Fernández", "Ingeniería de Sistemas", "maria@unipamplona.edu.co").
cuenta_demo(2, "Ana Torres", "Ingeniería de Sistemas", "ana@unipamplona.edu.co").
cuenta_demo(3, "Luis Mendoza", "Matemáticas", "luis@unipamplona.edu.co").
cuenta_demo(4, "Carlos Gómez", "Ingeniería de Sistemas", "carlos@unipamplona.edu.co").
cuenta_demo(5, "Natalia Castro", "Psicología", "natalia@unipamplona.edu.co").

registrar(Base, Datos, Id) :-
    (   campo_perfil(Datos, nombre, Nombre),
        campo_perfil(Datos, programa, Programa),
        correo_normalizado(Datos, Correo),
        clave_nueva(Datos, Clave)
    ->  true
    ;   throw(error_api(400, "Revisa los datos de la cuenta."))
    ),
    crypto_password_hash(Clave, HashAtomo),
    atom_string(HashAtomo, Hash),
    con_transaccion(Base,
        (   hecho(Base, cuenta(_, Correo, _))
        ->  throw(error_api(409, "El correo ya está registrado."))
        ;   siguiente_id(Base, usuarios, Id),
            agregar(Base, usuario(Id, Nombre, Programa)),
            agregar(Base, cuenta(Id, Correo, Hash))
        )).

iniciar_sesion(Base, Datos, Anterior, Usuario, partes(Cookie, Prueba), Duracion) :-
    (   correo_normalizado(Datos, Correo), clave(Datos, Clave),
        con_lectura(Base, hecho(Base, cuenta(Id, Correo, HashClave))),
        atom_string(HashAtomo, HashClave),
        crypto_password_hash(Clave, HashAtomo)
    ->  true
    ;   credenciales_invalidas
    ),
    parte_aleatoria(Cookie), parte_aleatoria(Prueba),
    hash_token(partes(Cookie, Prueba), Hash),
    Duracion = 28800,
    con_transaccion(Base,
        (   % El hash verificado fuera del cerrojo debe seguir unido a la misma cuenta.
            ( hecho(Base, cuenta(Id, Correo, HashClave)), hecho(Base, usuario(Id, Nombre, _))
            -> true
            ;  credenciales_invalidas
            ),
            Usuario = _{id:Id, nombre:Nombre},
            get_time(Reloj), Ahora is floor(Reloj), Expira is Ahora + Duracion,
            forall(( hecho(Base, sesion(H, I, E)), E =< Ahora ),
                   quitar(Base, sesion(H, I, E))),
            revocar_token(Base, Anterior),
            \+ hecho(Base, sesion(Hash, _, _)),
            agregar(Base, sesion(Hash, Id, Expira))
        )).

credenciales_invalidas :- throw(error_api(401, "Correo o contraseña incorrectos.")).

usuario_sesion(Base, Token, Usuario) :-
    hash_token(Token, Hash),
    con_lectura(Base,
        (   get_time(Reloj),
            hecho(Base, sesion(Hash, Id, Expira)), Expira > Reloj,
            hecho(Base, usuario(Id, Nombre, _)),
            Usuario = _{id:Id, nombre:Nombre}
        )).

cerrar_sesion(Base, Token) :-
    (   hash_token(Token, Hash)
    ->  con_transaccion(Base, revocar_hash(Base, Hash))
    ;   true
    ).

revocar_token(Base, Token) :-
    ( hash_token(Token, Hash) -> revocar_hash(Base, Hash) ; true ).

revocar_hash(Base, Hash) :- quitar(Base, sesion(Hash, _, _)).

parte_aleatoria(Parte) :-
    crypto_n_random_bytes(32, Bytes),
    hex_bytes(Parte, Bytes).

hash_token(partes(Cookie, Prueba), Hash) :-
    parte_token(Cookie),
    parte_token(Prueba),
    atom_concat(Cookie, Prueba, Token),
    hash_credencial(Token, Hash).

parte_token(Parte) :- re_match("\\A[0-9a-f]{64}\\z", Parte).
hash_credencial(Token, Hash) :-
    crypto_data_hash(Token, Atomo, [algorithm(sha256)]), atom_string(Atomo, Hash).

campo_perfil(Datos, Campo, Valor) :-
    get_dict(Campo, Datos, Bruto), string(Bruto),
    normalize_space(string(Valor), Bruto),
    string_length(Valor, Largo), between(1, 120, Largo),
    \+ re_match("[[:cntrl:]]", Valor).

correo_normalizado(Datos, Correo) :-
    get_dict(correo, Datos, Bruto), string(Bruto),
    normalize_space(string(Limpio), Bruto),
    string_lower(Limpio, Correo),
    string_length(Correo, Largo), Largo =< 254,
    re_match("\\A[^@\\s[:cntrl:]]+@[^@\\s[:cntrl:].]+(?:\\.[^@\\s[:cntrl:].]+)+\\z", Correo).

clave_nueva(Datos, Clave) :-
    clave(Datos, Clave), string_length(Clave, Largo), Largo >= 8.

clave(Datos, Clave) :-
    get_dict(clave, Datos, Clave), string(Clave),
    string_length(Clave, Largo), between(1, 128, Largo),
    \+ sub_string(Clave, _, 1, _, "\u0000").
