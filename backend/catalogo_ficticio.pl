:- module(catalogo_ficticio, [cargar_catalogo/2]).

:- use_module(library(http/json), [json_read_dict/2]).
:- use_module(library(ordsets), [ord_memberchk/2]).

cargar_catalogo(Version, Contexto) :-
    % Localizador fijo, independiente de cwd, de la base SQLite y de la petición.
    source_file(catalogo_ficticio:cargar_catalogo(_, _), Fuente),
    file_directory_name(Fuente, Backend),
    directory_file_path(Backend, '../datos/catalogo-social.json', Archivo),
    setup_call_cleanup(open(Archivo, read, Flujo, [encoding(utf8)]),
                       json_read_dict(Flujo, Datos), close(Flujo)),
    (   Datos.version == 1,
        sort(Datos.perfiles_privados, Privados),
        maplist(usuario(Privados), Datos.usuarios, Usuarios),
        maplist(enlace, Datos.amistades, Aristas), sort(Aristas, Amistades),
        maplist(reporte, Datos.reportes, Reportes),
        maplist(oculto, Datos.ocultamientos, Ocultos)
    ->  Version = 1, Contexto = contexto(Usuarios, Amistades, Reportes, Ocultos)
    ;   throw(catalogo_ficticio_invalido)
    ).

usuario(Privados, Datos, usuario(Id, Nombre, Programa, "", Publico)) :-
    _{id:Id, nombre:Nombre, programa:Programa} :< Datos,
    integer(Id), string(Nombre), string(Programa),
    ( ord_memberchk(Id, Privados) -> Publico = 0 ; Publico = 1 ).

enlace([A, B], enlace(A, B)) :- integer(A), integer(B), A < B.
reporte(Datos, reporte(A, B)) :- par(Datos, A, B).
oculto(Datos, oculto(A, B)) :- par(Datos, A, B).
par(Datos, A, B) :-
    _{actor_id:A, destinatario_id:B} :< Datos, integer(A), integer(B), A \== B.
