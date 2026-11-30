:- module(mensajes, [listar_conversaciones/4, leer_hilo/5, guardar_mensaje/5]).

:- use_module(persistencia, [con_lectura/2, con_transaccion/2, hecho/2,
                             agregar/2, siguiente_id/3]).
:- use_module(grafo_nativo, [amistad_entre/3]).
:- use_module(moderacion, [restringido/1]).
:- use_module(moderacion, [cantidad_reportes/3]).
:- use_module(social, [no_hay_persona/0]).
:- use_module(library(pairs), [group_pairs_by_key/2, pairs_values/2]).

% La amistad y la existencia de entradas son relativas al titular del buzón.
bandeja(0, 1, Total, spam) :- restringido(Total), !.
bandeja(_, _, _, principal).

listar_conversaciones(Base, Yo, Conversaciones, TotalSpam) :-
    con_lectura(Base,
        ( findall(Par-Mensaje, mensaje_con(Base, Yo, Par, Mensaje), Pares),
          keysort(Pares, PorPersona), group_pairs_by_key(PorPersona, Grupos),
          findall(Id-Resumen,
                  (member(Par-Hilo, Grupos), resumen(Base, Yo, Par, Hilo, Id, Resumen)), Filas) )),
    keysort(Filas, Asc), reverse(Asc, Desc), pairs_values(Desc, Conversaciones),
    include(es_spam, Conversaciones, Spam), length(Spam, TotalSpam).

mensaje_con(Base, Yo, Par, mensaje(Id, De, Para, Texto, Enviado)) :-
    (   De = Yo, Para = Par, hecho(Base, mensaje(Id, De, Para, Texto, Enviado))
    ;   De = Par, Para = Yo, hecho(Base, mensaje(Id, De, Para, Texto, Enviado))
    ).

resumen(Base, Yo, Par, Hilo, Id,
        _{persona:_{id:Par, nombre:Nombre}, ultimo_texto:Texto, bandeja:Bandeja}) :-
    hecho(Base, usuario(Par, Nombre, _)),
    max_member(mensaje(Id, _, _, Texto, _), Hilo),
    bandeja_de_hilo(Base, Yo, Par, Bandeja).

bandeja_de_hilo(Base, Yo, Par, Bandeja) :-
    ( amistad_entre(Base, Yo, Par) -> Amistad = 1 ; Amistad = 0 ),
    ( hecho(Base, mensaje(_, Par, Yo, _, _)) -> Entrante = 1 ; Entrante = 0 ),
    cantidad_reportes(Base, Par, Reportes),
    bandeja(Amistad, Entrante, Reportes, Bandeja).

es_spam(Conversacion) :- Conversacion.bandeja == spam.

leer_hilo(Base, Yo, Id, Antes, Hilo) :-
    con_lectura(Base,
        ( exigir_otra_persona(Yo, Id), exigir_persona(Base, Id, Nombre),
          bandeja_de_hilo(Base, Yo, Id, Bandeja),
          findall(Mensaje,
                  ( mensaje_con(Base, Yo, Id, Mensaje),
                    Mensaje = mensaje(Clave, _, _, _, _),
                    ( Antes == 0 -> true ; Clave < Antes ) ), SinOrden) )),
    sort(1, @>=, SinOrden, Desc),
    pagina(Desc, Yo, Mensajes, HayAnteriores),
    Hilo = _{persona:_{id:Id, nombre:Nombre}, bandeja:Bandeja,
             mensajes:Mensajes, hay_anteriores:HayAnteriores}.

pagina(Filas, Yo, Mensajes, HayAnteriores) :-
    (   length(Pagina, 50), append(Pagina, [_|_], Filas)
    ->  HayAnteriores = true
    ;   Pagina = Filas, HayAnteriores = false
    ),
    reverse(Pagina, Ordenadas),
    maplist(mensaje(Yo), Ordenadas, Mensajes).

mensaje(Yo, mensaje(Id, Autor, _, Texto, Enviado),
        _{id:Id, texto:Texto, propio:Propio, enviado_en:Enviado}) :-
    ( Autor == Yo -> Propio = true ; Propio = false ).

guardar_mensaje(Base, Yo, Id, Texto, Mensaje) :-
    con_transaccion(Base,
        ( exigir_otra_persona(Yo, Id), exigir_persona(Base, Yo, _), exigir_persona(Base, Id, _),
          ( string(Texto), string_length(Texto, Largo), between(1, 1000, Largo) -> true
          ; throw(error_api(400, "Petición inválida.")) ),
          get_time(Ahora), Enviado is floor(Ahora),
          siguiente_id(Base, mensajes, Mensaje), agregar(Base, mensaje(Mensaje, Yo, Id, Texto, Enviado)) )).

exigir_persona(Base, Id, Nombre) :-
    ( hecho(Base, usuario(Id, Nombre, _)) -> true ; no_hay_persona ).

exigir_otra_persona(Yo, Id) :-
    ( Yo == Id -> throw(error_api(400, "No puedes enviarte mensajes.")) ; true ).
