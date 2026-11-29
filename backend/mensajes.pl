:- module(mensajes, [listar_conversaciones/4, leer_hilo/5, guardar_mensaje/5]).

:- use_module(base_datos, [sqlite_consulta/5]).
:- use_module(moderacion, [restringido/1]).
:- use_module(social, [no_hay_persona/0]).

% La amistad y la existencia de entradas son relativas al titular del buzón.
bandeja(0, 1, Total, spam) :- restringido(Total), !.
bandeja(_, _, _, principal).

listar_conversaciones(Base, Yo, Conversaciones, TotalSpam) :-
    number_string(Yo, Titular),
    sqlite_consulta(Base, lectura,
        "WITH pares AS (
             SELECT destinatario_id AS par, id, 0 AS entrante FROM mensajes_directos WHERE remitente_id = @yo
             UNION ALL
             SELECT remitente_id, id, 1 FROM mensajes_directos WHERE destinatario_id = @yo
         ), hilos AS (
             SELECT par, max(id) AS ultimo, max(entrante) AS entrante FROM pares GROUP BY par
         )
         SELECT u.id, u.nombre, m.texto, h.entrante,
                EXISTS (SELECT 1 FROM amistades WHERE usuario_a = min(u.id, CAST(@yo AS INTEGER))
                          AND usuario_b = max(u.id, CAST(@yo AS INTEGER))) AS amistad,
                (SELECT count(DISTINCT actor_id) FROM reportes WHERE destinatario_id = u.id) AS reportes
         FROM hilos h JOIN usuarios u ON u.id = h.par JOIN mensajes_directos m ON m.id = h.ultimo
         ORDER BY h.ultimo DESC;",
        [yo-Titular], Filas),
    maplist(resumen, Filas, Conversaciones),
    include(es_spam, Conversaciones, Spam),
    length(Spam, TotalSpam).

resumen(Fila, _{persona:_{id:Fila.id, nombre:Fila.nombre}, ultimo_texto:Fila.texto, bandeja:Bandeja}) :-
    bandeja(Fila.amistad, Fila.entrante, Fila.reportes, Bandeja).

es_spam(Conversacion) :- Conversacion.bandeja == spam.

leer_hilo(Base, Yo, Id, Antes, Hilo) :-
    exigir_otra_persona(Yo, Id),
    number_string(Yo, Titular), number_string(Id, Par), number_string(Antes, Cursor),
    sqlite_consulta(Base, lectura,
        "WITH historial AS (
             SELECT id, texto, enviado_en, remitente_id = CAST(@yo AS INTEGER) AS propio
             FROM mensajes_directos
             WHERE ((remitente_id = @yo AND destinatario_id = @par)
                 OR (remitente_id = @par AND destinatario_id = @yo))
               AND (@antes = '0' OR id < @antes)
             ORDER BY id DESC LIMIT 51
         )
         SELECT u.id, u.nombre, h.id AS mensaje_id, h.texto, h.enviado_en, h.propio,
                EXISTS (SELECT 1 FROM amistades WHERE usuario_a = min(u.id, CAST(@yo AS INTEGER))
                          AND usuario_b = max(u.id, CAST(@yo AS INTEGER))) AS amistad,
                EXISTS (SELECT 1 FROM mensajes_directos WHERE remitente_id = u.id AND destinatario_id = @yo) AS entrante,
                (SELECT count(DISTINCT actor_id) FROM reportes WHERE destinatario_id = u.id) AS reportes
         FROM usuarios u LEFT JOIN historial h ON 1
         WHERE u.id = @par ORDER BY h.id DESC;",
        [yo-Titular, par-Par, antes-Cursor], Filas),
    ( Filas = [Primera|_] -> true ; no_hay_persona ),
    bandeja(Primera.amistad, Primera.entrante, Primera.reportes, Bandeja),
    pagina(Filas, Mensajes, HayAnteriores),
    Hilo = _{persona:_{id:Primera.id, nombre:Primera.nombre}, bandeja:Bandeja,
             mensajes:Mensajes, hay_anteriores:HayAnteriores}.

pagina([Fila], [], false) :- Fila.mensaje_id == null, !.
pagina(Filas, Mensajes, HayAnteriores) :-
    (   length(Pagina, 50), append(Pagina, [_], Filas)
    ->  HayAnteriores = true
    ;   Pagina = Filas, HayAnteriores = false
    ),
    reverse(Pagina, Ordenadas),
    maplist(mensaje, Ordenadas, Mensajes).

mensaje(Fila, _{id:Fila.mensaje_id, texto:Fila.texto, propio:Propio, enviado_en:Fila.enviado_en}) :-
    ( Fila.propio == 1 -> Propio = true ; Propio = false ).

guardar_mensaje(Base, Yo, Id, Texto, Mensaje) :-
    exigir_otra_persona(Yo, Id),
    number_string(Yo, Titular), number_string(Id, Par),
    sqlite_consulta(Base, escritura,
        "INSERT INTO mensajes_directos (remitente_id, destinatario_id, texto)
         SELECT @yo, id, @texto FROM usuarios WHERE id = @par RETURNING id;",
        [yo-Titular, par-Par, texto-Texto], Filas),
    ( Filas = [Fila] -> Mensaje = Fila.id ; no_hay_persona ).

exigir_otra_persona(Yo, Id) :-
    ( Yo == Id -> throw(error_api(400, "No puedes enviarte mensajes.")) ; true ).
