:- module(semillas, [sembrar_demo/1, sembrar_catalogo/1]).

:- use_module(autenticacion, [sembrar_cuentas_demo/1]).
:- use_module(catalogo_ficticio, [hechos_catalogo/2]).
:- use_module(library(crypto), [crypto_password_hash/2]).
:- use_module(persistencia, [agregar/2, con_transaccion/2, crear_db/2, hecho/2]).

sembrar_catalogo(Base) :-
    hechos_catalogo(Grafo, Correos),
    maplist(cuenta_catalogo, Correos, Cuentas),
    append(Grafo, Cuentas, Hechos),
    crear_db(Base, Hechos).

cuenta_catalogo(Id-Correo, cuenta(Id, Correo, Hash)) :-
    crypto_password_hash("PamplonaDemo2026!", Atomo),
    atom_string(Atomo, Hash).

sembrar_demo(Base) :-
    grafo_demo(Grafo),
    con_transaccion(Base,
        ( hecho(Base, _) -> true ; maplist(agregar(Base), Grafo) )),
    % La semilla de cuentas comprueba cada usuario del catálogo por separado
    % y nunca reemplaza una cuenta existente, aunque falten otras de la demo.
    sembrar_cuentas_demo(Base).

grafo_demo([
    usuario(1, "María Fernández", "Ingeniería de Sistemas"),
    usuario(2, "Ana Torres", "Ingeniería de Sistemas"),
    usuario(3, "Luis Mendoza", "Matemáticas"),
    usuario(4, "Carlos Gómez", "Ingeniería de Sistemas"),
    usuario(5, "Natalia Castro", "Psicología"),
    amistad(1, 2), amistad(1, 3), amistad(2, 3), amistad(2, 4), amistad(3, 4)
]).
