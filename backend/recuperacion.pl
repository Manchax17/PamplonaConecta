:- module(recuperacion, [preparar_buzon/2, solicitar_recuperacion/3, restablecer_clave/3]).

:- use_module(library(crypto), [crypto_password_hash/2]).
:- use_module(library(error), [permission_error/3]).
:- use_module(library(filesex), [chmod/2, link_file/3]).
:- use_module(autenticacion, [correo_normalizado/2, clave_nueva/2, parte_aleatoria/1,
                             parte_token/1, hash_credencial/2]).
:- use_module(base_datos, [sqlite_consulta/5]).

preparar_buzon(Base, Buzon) :-
    atom_concat(Base, '.correo.sqlite', Buzon),
    asegurar_buzon_privado(Buzon),
    sqlite_consulta(Buzon, escritura,
        "CREATE TABLE IF NOT EXISTS mensajes (
             correo TEXT PRIMARY KEY NOT NULL, token TEXT NOT NULL, expira INTEGER NOT NULL
         );", [], []).

asegurar_buzon_privado(Buzon) :-
    (   read_link(Buzon, _, _)
    ->  permission_error(open, private_mailbox, Buzon)
    ;   % file_mode_/2 es el stat que usa library(filesex) para chmod/2.
        catch(files_ex:file_mode_(Buzon, Modo), error(existence_error(file, Buzon), _), Modo = ausente),
        (   Modo == ausente -> crear_buzon_privado(Buzon)
        ;   Modo == 0o100600 -> true  % Archivo regular con modo 0600.
        ;   permission_error(open, private_mailbox, Buzon)
        )
    ).

crear_buzon_privado(Buzon) :-
    file_directory_name(Buzon, Directorio),
    current_prolog_flag(tmp_dir, Anterior),
    % SWI crea el temporal con O_EXCL y como máximo 0600, en el mismo sistema de archivos.
    setup_call_cleanup(set_prolog_flag(tmp_dir, Directorio),
        tmp_file_stream(Temporal, Flujo, [encoding(binary)]), set_prolog_flag(tmp_dir, Anterior)),
    setup_call_cleanup(true,
        ( close(Flujo), chmod(Temporal, 0o600), link_file(Temporal, Buzon, hard) ),
        delete_file(Temporal)).

solicitar_recuperacion(Base, Buzon, Datos) :-
    (   correo_normalizado(Datos, Correo)
    ->  true
    ;   throw(error_api(400, "Revisa el correo electrónico."))
    ),
    parte_aleatoria(Token),
    hash_credencial(Token, Hash),
    sqlite_consulta(Base, privada,
        "ATTACH DATABASE @buzon AS correo_demo;
         BEGIN IMMEDIATE;
         INSERT OR REPLACE INTO recuperaciones (usuario_id, token_hash, expira)
         SELECT usuario_id, @hash, unixepoch() + 900 FROM cuentas WHERE correo = @correo;
         INSERT OR REPLACE INTO correo_demo.mensajes (correo, token, expira)
         SELECT @correo, @token, expira FROM recuperaciones WHERE token_hash = @hash;
         COMMIT;",
        [buzon-Buzon, correo-Correo, hash-Hash, token-Token], []).

restablecer_clave(Base, Buzon, Datos) :-
    (   get_dict(token, Datos, Token), string(Token), parte_token(Token)
    ->  true
    ;   enlace_invalido
    ),
    (   clave_nueva(Datos, Clave)
    ->  true
    ;   throw(error_api(400, "Revisa la nueva contraseña."))
    ),
    hash_credencial(Token, Hash),
    crypto_password_hash(Clave, ClaveHash),
    % Se decide la vigencia una vez, con el cerrojo de escritura ya adquirido.
    sqlite_consulta(Base, privada,
        "ATTACH DATABASE @buzon AS correo_demo;
         BEGIN IMMEDIATE;
         CREATE TEMP TABLE objetivo AS
         SELECT usuario_id FROM recuperaciones WHERE token_hash = @hash AND expira > unixepoch();
         UPDATE cuentas SET clave_hash = @clave_hash WHERE usuario_id IN (SELECT usuario_id FROM objetivo)
         RETURNING usuario_id;
         DELETE FROM sesiones WHERE usuario_id IN (SELECT usuario_id FROM objetivo);
         DELETE FROM correo_demo.mensajes WHERE correo IN
             (SELECT correo FROM cuentas JOIN objetivo USING (usuario_id));
         DELETE FROM recuperaciones WHERE usuario_id IN (SELECT usuario_id FROM objetivo);
         COMMIT;",
        [buzon-Buzon, hash-Hash, clave_hash-ClaveHash], Filas),
    ( Filas = [_] -> true ; enlace_invalido ).

enlace_invalido :- throw(error_api(400, "El enlace de recuperación no es válido o ha vencido.")).
