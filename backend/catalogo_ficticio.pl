:- module(catalogo_ficticio, [cargar_catalogo/2, hechos_catalogo/2, catalogo_de_archivo/3]).

:- use_module(library(http/json), [json_read_dict/2]).
:- use_module(library(ordsets), [ord_memberchk/2]).
:- use_module(autenticacion, [correo_normalizado/2]).
:- use_module(grafo_nativo, [contexto_de_hechos/2]).

cargar_catalogo(1, Contexto) :-
    hechos_catalogo(Hechos, _),
    contexto_de_hechos(Hechos, Contexto).

hechos_catalogo(Hechos, Correos) :-
    source_file(catalogo_ficticio:hechos_catalogo(_, _), Fuente),
    file_directory_name(Fuente, Backend),
    directory_file_path(Backend, '../datos/catalogo-social.json', Archivo),
    catalogo_de_archivo(Archivo, Hechos, Correos).

% El catálogo es datos; se valida completo antes de generar cuentas o publicar.
catalogo_de_archivo(Archivo, Hechos, Correos) :-
    (   setup_call_cleanup(open(Archivo, read, Flujo, [encoding(utf8), encoding_errors(error)]),
                           leer_json(Flujo, Datos), close(Flujo)),
        validar_catalogo(Datos, Hechos, Correos)
    ->  true
    ;   throw(catalogo_ficticio_invalido)
    ).

leer_json(Flujo, Datos) :-
    catch(json_read_dict(Flujo, Datos), error(syntax_error(_), _), fail),
    read_string(Flujo, _, Resto), string_codes(Resto, Codigos),
    maplist(espacio_json, Codigos).

espacio_json(Codigo) :- memberchk(Codigo, [9, 10, 13, 32]).

validar_catalogo(Datos, Hechos, Correos) :-
    is_dict(Datos),
    dict_keys(Datos, [amistades, mensajes, ocultamientos, perfiles_privados, reportes, usuarios, version]),
    Datos.version == 1,
    maplist(is_list, [Datos.usuarios, Datos.perfiles_privados, Datos.amistades,
                     Datos.reportes, Datos.ocultamientos, Datos.mensajes]),
    maplist(usuario, Datos.usuarios, Usuarios, Correos),
    pairs_keys_values(Correos, Ids, Emails), unicos(Ids, Conocidos), unicos(Emails, _),
    unicos(Datos.perfiles_privados, Privados), maplist(perfil(Conocidos), Privados, Perfiles),
    maplist(amistad(Conocidos), Datos.amistades, Enlaces), unicos(Enlaces, Amistades),
    maplist(reporte(Conocidos), Datos.reportes, Reportes, Pares), unicos(Pares, _),
    maplist(oculto(Conocidos), Datos.ocultamientos, Ocultos), unicos(Ocultos, _),
    mensajes(Datos.mensajes, Conocidos, 1, Mensajes),
    append([Usuarios, Perfiles, Amistades, Reportes, Ocultos, Mensajes], Hechos).

unicos(Filas, Ordenadas) :- sort(Filas, Ordenadas), same_length(Filas, Ordenadas).

usuario(Datos, usuario(Id, Nombre, Programa), Id-Correo) :-
    campos(Datos, [correo-Correo, id-Id, nombre-Nombre, programa-Programa]),
    entero(Id, 1), texto(Nombre, 1, 120), texto(Programa, 1, 120),
    correo_normalizado(Datos, Normalizado), Correo == Normalizado.

perfil(Ids, Id, perfil(Id, "Perfil ficticio con lista de amigos privada.", 0)) :-
    ord_memberchk(Id, Ids).
amistad(Ids, [A, B], amistad(A, B)) :- par(Ids, A, B), A < B.
reporte(Ids, Datos, reporte(A, B, Motivo, Comentario), A-B) :-
    campos(Datos, [actor_id-A, comentario-Comentario, destinatario_id-B, motivo-Motivo]),
    par(Ids, A, B), memberchk(Motivo, ["perfil_falso", "spam", "acoso", "otro"]),
    texto(Comentario, 0, 500).
oculto(Ids, Datos, oculto(A, B)) :-
    campos(Datos, [actor_id-A, destinatario_id-B]), par(Ids, A, B).

mensajes([], _, _, []).
mensajes([Datos|Resto], Ids, Id, [mensaje(Id, A, B, Texto, Enviado)|Mensajes]) :-
    campos(Datos, [destinatario_id-B, enviado_en-Enviado, remitente_id-A, texto-Texto]),
    par(Ids, A, B), entero(Enviado, 0), texto(Texto, 1, 1000),
    normalize_space(string(NoVacio), Texto), NoVacio \== "",
    Siguiente is Id + 1, mensajes(Resto, Ids, Siguiente, Mensajes).

campos(Datos, Pares) :- is_dict(Datos), dict_pairs(Datos, _, Pares).
par(Ids, A, B) :- ord_memberchk(A, Ids), ord_memberchk(B, Ids), A \== B.
entero(Id, Min) :- integer(Id), between(Min, 9223372036854775807, Id).
texto(Texto, Min, Max) :-
    string(Texto), string_length(Texto, Largo), between(Min, Max, Largo),
    \+ sub_string(Texto, _, 1, _, "\u0000").
