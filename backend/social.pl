:- module(social,
          [buscar_personas/4, leer_perfil/4, editar_perfil/4,
           listar_solicitudes/3, enviar_solicitud/4, aceptar_solicitud/3, no_hay_persona/0]).

:- use_module(persistencia, [con_lectura/2, con_transaccion/2, hecho/2,
                             agregar/2, quitar/2, siguiente_id/3]).
:- use_module(grafo_nativo, [leer_grafo/3, amistad_entre/3]).
:- use_module(motor_logico, [amigo/3, amistades_visibles/4, amigos_de/4, amigos_en_comun/5]).
:- use_module(library(pairs), [pairs_values/2]).

buscar_personas(Base, Yo, Consulta, Personas) :-
    string_lower(Consulta, Clave),
    con_lectura(Base, findall(Id-_{id:Id, nombre:Nombre, programa:Programa},
                             (hecho(Base, usuario(Id, Nombre, Programa)), Id \== Yo), Filas)),
    keysort(Filas, Orden),
    once(findnsols(25, Persona,
         (member(_-Persona, Orden), coincide(Clave, Persona)), Personas)).

coincide(Clave, Persona) :-
    ( contiene(Clave, Persona.nombre) -> true ; contiene(Clave, Persona.programa) ).

contiene(Clave, Texto) :-
    string_lower(Texto, Minusculas),
    once(sub_string(Minusculas, _, _, _, Clave)).

leer_perfil(Base, Yo, Id, Perfil) :-
    con_lectura(Base, ( leer_grafo(Base, Usuarios, Amistades),
                        perfil(Base, Yo, Id, Usuarios, Amistades, Perfil) )).

perfil(Base, Yo, Id, Usuarios, Amistades, Perfil) :-
    (   memberchk(usuario(Id, Nombre, Programa, Bio, Publicos), Usuarios)
    ->  true
    ;   no_hay_persona
    ),
    amistades_visibles(Yo, Usuarios, Amistades, Visibles),
    ( Publicos == 1 -> Publico = true ; Publico = false ),
    (   ( Yo == Id ; Publico == true )
    ->  amigos_de(Id, Usuarios, Visibles, Amigos)
    ;   Amigos = []
    ),
    amigos_en_comun(Yo, Id, Usuarios, Visibles, Puentes),
    length(Puentes, Total),
    estado_conexion(Base, Yo, Id, Amistades, Estado),
    Perfil = _{id:Id, nombre:Nombre, programa:Programa, biografia:Bio,
               amigos_publicos:Publico, amigos:Amigos, conexion:Estado,
               amigos_en_comun:Puentes, total_amigos_en_comun:Total}.

estado_conexion(Base, Yo, Id, Amistades, Estado) :-
    (   Yo == Id -> Estado = propia
    ;   amigo(Amistades, Yo, Id) -> Estado = amistad
    ;   solicitud_entre(Base, Yo, Id, Estado) -> true
    ;   Estado = ninguna
    ).

solicitud_entre(Base, Yo, Id, "enviada") :- hecho(Base, solicitud(_, Yo, Id)).
solicitud_entre(Base, Yo, Id, "recibida") :- hecho(Base, solicitud(_, Id, Yo)).

editar_perfil(Base, Yo, Bio, Publico) :-
    con_transaccion(Base,
        ( exigir_persona(Base, Yo),
          ( hecho(Base, cuenta(Yo, _, _)) -> true ; no_hay_persona ),
          ( string(Bio), string_length(Bio, Largo), Largo =< 500 -> true
          ; throw(error_api(400, "Petición inválida.")) ),
          ( Publico == true -> Valor = 1 ; Valor = 0 ),
          quitar(Base, perfil(Yo, _, _)), agregar(Base, perfil(Yo, Bio, Valor)) )).

listar_solicitudes(Base, Yo, Solicitudes) :-
    con_lectura(Base,
        findall(Id-_{id:Id, remitente:_{id:Remitente, nombre:Nombre}},
                ( hecho(Base, solicitud(Id, Remitente, Yo)),
                  hecho(Base, usuario(Remitente, Nombre, _)) ), Filas)),
    keysort(Filas, Orden), pairs_values(Orden, Solicitudes).

enviar_solicitud(Base, Yo, Destino, Id) :-
    con_transaccion(Base,
        ( ( Yo == Destino -> throw(error_api(400, "No puedes conectarte contigo.")) ; true ),
          exigir_persona(Base, Yo), exigir_persona(Base, Destino),
          ( ( amistad_entre(Base, Yo, Destino) ; solicitud_entre(Base, Yo, Destino, _) )
          -> throw(error_api(409, "Ya hay una conexión o solicitud pendiente."))
          ; siguiente_id(Base, solicitudes, Id), agregar(Base, solicitud(Id, Yo, Destino)) ) )).

% Ambas operaciones usan el destinatario autenticado y se confirman o revierten juntas.
aceptar_solicitud(Base, Yo, Id) :-
    con_transaccion(Base,
        ( ( hecho(Base, solicitud(Id, Remitente, Yo)) -> true
          ; throw(error_api(404, "No encontramos esa solicitud pendiente.")) ),
          exigir_persona(Base, Yo), exigir_persona(Base, Remitente),
          ( amistad_entre(Base, Remitente, Yo) -> true
          ; A is min(Remitente, Yo), B is max(Remitente, Yo), agregar(Base, amistad(A, B)) ),
          quitar(Base, solicitud(Id, Remitente, Yo)) )).

exigir_persona(Base, Id) :- ( hecho(Base, usuario(Id, _, _)) -> true ; no_hay_persona ).

no_hay_persona :- throw(error_api(404, "No encontramos a esa persona.")).
