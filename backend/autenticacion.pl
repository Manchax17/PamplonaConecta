:- module(autenticacion,
          [sembrar_cuentas_demo/1, registrar/3, iniciar_sesion/6,
           usuario_sesion/3, cerrar_sesion/2, correo_normalizado/2,
           clave_nueva/2, parte_aleatoria/1, parte_token/1, hash_credencial/2]).

:- use_module(library(crypto)).
:- use_module(library(pcre), [re_match/2]).
:- use_module(base_datos).

sembrar_cuentas_demo(Base) :-
    crypto_password_hash("PamplonaDemo2026!", Hash),
    aplicar_sql(Base, 'cuentas_demo.sql', [clave_hash-Hash]).

registrar(Base, Datos, Id) :-
    (   campo_perfil(Datos, nombre, Nombre),
        campo_perfil(Datos, programa, Programa),
        correo_normalizado(Datos, Correo),
        clave_nueva(Datos, Clave)
    ->  true
    ;   throw(error_api(400, "Revisa los datos de la cuenta."))
    ),
    crypto_password_hash(Clave, Hash),
    sqlite_consulta(Base, escritura,
        "BEGIN IMMEDIATE;
         INSERT INTO usuarios (nombre, programa)
         SELECT @nombre, @programa WHERE NOT EXISTS (SELECT 1 FROM cuentas WHERE correo = @correo);
         INSERT INTO cuentas (usuario_id, correo, clave_hash)
         SELECT last_insert_rowid(), @correo, @hash WHERE changes() = 1
         RETURNING usuario_id;
         COMMIT;",
        [nombre-Nombre, programa-Programa, correo-Correo, hash-Hash], Filas),
    (   Filas = [Fila]
    ->  Id = Fila.usuario_id
    ;   throw(error_api(409, "El correo ya está registrado."))
    ).

iniciar_sesion(Base, Datos, Anterior, Usuario, partes(Cookie, Prueba), Duracion) :-
    (   correo_normalizado(Datos, Correo), clave(Datos, Clave),
        sqlite_consulta(Base, lectura,
            "SELECT u.id, u.nombre, c.clave_hash
             FROM cuentas c JOIN usuarios u ON u.id = c.usuario_id WHERE c.correo = @correo;",
            [correo-Correo], [Fila]),
        atom_string(HashClave, Fila.clave_hash),
        crypto_password_hash(Clave, HashClave)
    ->  Usuario = _{id:Fila.id, nombre:Fila.nombre}
    ;   throw(error_api(401, "Correo o contraseña incorrectos."))
    ),
    ( hash_token(Anterior, HashAnterior) -> true ; HashAnterior = "" ),
    parte_aleatoria(Cookie),
    parte_aleatoria(Prueba),
    hash_token(partes(Cookie, Prueba), Hash),
    Duracion = 28800,
    number_string(Duracion, Segundos),
    sqlite_consulta(Base, escritura,
        "BEGIN IMMEDIATE;
         DELETE FROM sesiones WHERE expira <= unixepoch() OR token_hash = @anterior;
         INSERT INTO sesiones (token_hash, usuario_id, expira)
         SELECT @hash, usuario_id, unixepoch() + @segundos
         FROM cuentas WHERE correo = @correo AND clave_hash = @clave_hash
         RETURNING usuario_id;
         COMMIT;",
        [hash-Hash, anterior-HashAnterior, segundos-Segundos, correo-Correo, clave_hash-HashClave],
        [_]).

usuario_sesion(Base, Token, Usuario) :-
    hash_token(Token, Hash),
    sqlite_consulta(Base, lectura,
        "SELECT u.id, u.nombre FROM sesiones s JOIN usuarios u ON u.id = s.usuario_id
         WHERE s.token_hash = @hash AND s.expira > unixepoch();",
        [hash-Hash], [Usuario]).

cerrar_sesion(Base, Token) :-
    (   hash_token(Token, Hash)
    ->  sqlite_consulta(Base, escritura,
            "DELETE FROM sesiones WHERE token_hash = @hash;", [hash-Hash], [])
    ;   true
    ).

parte_aleatoria(Parte) :-
    crypto_n_random_bytes(32, Bytes),
    hex_bytes(Parte, Bytes).

hash_token(partes(Cookie, Prueba), Hash) :-
    parte_token(Cookie),
    parte_token(Prueba),
    atom_concat(Cookie, Prueba, Token),
    hash_credencial(Token, Hash).

parte_token(Parte) :- re_match("\\A[0-9a-f]{64}\\z", Parte).
hash_credencial(Token, Hash) :- crypto_data_hash(Token, Hash, [algorithm(sha256)]).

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
