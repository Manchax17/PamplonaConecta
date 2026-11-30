:- begin_tests(reglas_sociales).

:- use_module('../backend/reglas_sociales').
:- use_module('../backend/motor_logico', []).
:- use_module('../backend/mensajes', []).

perfil(Id, Programa, Publico, usuario(Id, Nombre, Programa, "bio no expuesta", Publico)) :-
    format(string(Nombre), 'Persona ~d', [Id]).

red(contexto(Usuarios, Amistades, [], [])) :-
    maplist(perfil, [1,2,3,4,5,6,7,8,9,10,11,12,13],
            ["Sistemas","Datos","Derecho","Sistemas","Datos","Sistemas",
             "Datos","Sistemas","Datos","Datos","Datos","Sistemas","Datos"],
            [0,1,1,1,1,1,1,1,1,0,1,1,0], Usuarios),
    Amistades = [enlace(3,9), enlace(2,1), enlace(1,3), enlace(2,4), enlace(3,4),
                 enlace(2,5), enlace(3,6), enlace(5,7), enlace(6,8), enlace(7,11),
                 enlace(2,10), enlace(5,4), enlace(13,1), enlace(13,12),
                 enlace(1,2), enlace(4,2)].

% Contrato público: comprueba campos exactos, orden, duplicados y empates por ID.
test(recomendaciones) :-
    red(Ctx), recomendar_evolucion(Ctx, 1, Tarjetas),
    assertion(Tarjetas =@= [
        tarjeta{id:4,nombre:"Persona 4",programa:"Sistemas",grado:2,puntaje:24,
                afinidad:alta,mismo_programa:true,razon_social:"2 amigos en común y comparten Sistemas",
                total_amigos_en_comun:2,amigos_en_comun:[_{id:2,nombre:"Persona 2"},_{id:3,nombre:"Persona 3"}]},
        tarjeta{id:6,nombre:"Persona 6",programa:"Sistemas",grado:2,puntaje:14,
                afinidad:media,mismo_programa:true,razon_social:"1 amigo en común y comparten Sistemas",
                total_amigos_en_comun:1,amigos_en_comun:[_{id:3,nombre:"Persona 3"}]},
        tarjeta{id:5,nombre:"Persona 5",programa:"Datos",grado:2,puntaje:10,
                afinidad:media,mismo_programa:false,razon_social:"1 amigo en común",
                total_amigos_en_comun:1,amigos_en_comun:[_{id:2,nombre:"Persona 2"}]},
        tarjeta{id:9,nombre:"Persona 9",programa:"Datos",grado:2,puntaje:10,
                afinidad:media,mismo_programa:false,razon_social:"1 amigo en común",
                total_amigos_en_comun:1,amigos_en_comun:[_{id:3,nombre:"Persona 3"}]},
        tarjeta{id:8,nombre:"Persona 8",programa:"Sistemas",grado:3,puntaje:6,
                afinidad:media,mismo_programa:true,razon_social:"Conexión de tercer grado y comparten Sistemas",
                total_amigos_en_comun:0,amigos_en_comun:[]},
        tarjeta{id:7,nombre:"Persona 7",programa:"Datos",grado:3,puntaje:2,
                afinidad:exploratoria,mismo_programa:false,razon_social:"Conexión de tercer grado",
                total_amigos_en_comun:0,amigos_en_comun:[]}
    ]).

test(inspector_positivo_y_amistad_contrafactual) :-
    red(Ctx), Ctx = contexto(U,A,[],[]),
    evaluar_candidato(Ctx, 1, 4, veredicto{recomendable:true,tarjeta:Tarjeta}),
    recomendar_evolucion(Ctx, 1, [Primera|_]), assertion(Tarjeta =@= Primera),
    evaluar_candidato(contexto(U,[enlace(4,1)|A],[],[]), 1, 4, Rechazo),
    assertion(Rechazo == veredicto{recomendable:false,razon:amistad_directa}),
    evaluar_candidato(Ctx, 1, 4, veredicto{recomendable:true,tarjeta:Original}),
    assertion(Original =@= Tarjeta).

test(rechazo_sin_detalles, [forall(member(Yo-Candidato-Razon,
      [1-1-perfil_propio, 1-2-amistad_directa, 1-13-amistad_directa,
       1-10-sin_ruta_visible, 1-11-sin_ruta_visible, 1-12-sin_ruta_visible,
       1-99-candidato_desconocido, 99-4-espectador_desconocido]))]) :-
    red(Ctx), findall(V, evaluar_candidato(Ctx, Yo, Candidato, V), Veredictos),
    assertion(Veredictos == [veredicto{recomendable:false,razon:Razon}]).

test(orden_vacio) :-
    recomendar_evolucion(contexto([],[],[],[]), 1, Ausente), assertion(Ausente == []),
    red(contexto(U,_,_,_)),
    recomendar_evolucion(contexto(U,[],[],[]), 1, Aislado), assertion(Aislado == []).

test(contrafactual_privacidad) :-
    red(Ctx), Ctx = contexto(U,A,[],[]),
    selectchk(usuario(2,N,P,B,1), U, usuario(2,N,P,B,0), Privados),
    Alterado = contexto(Privados,A,[],[]),
    evaluar_candidato(Alterado, 1, 4, veredicto{recomendable:true,tarjeta:Tarjeta}),
    assertion(Tarjeta.amigos_en_comun =@= [_{id:3,nombre:"Persona 3"}]),
    assertion(Tarjeta.razon_social == "1 amigo en común y comparten Sistemas"),
    assertion(Tarjeta.puntaje == 14),
    evaluar_candidato(Alterado, 1, 7, Rechazo),
    assertion(Rechazo == veredicto{recomendable:false,razon:sin_ruta_visible}),
    evaluar_candidato(Ctx, 1, 7, veredicto{recomendable:true,tarjeta:Original}),
    assertion(Original.puntaje == 2).

test(moderacion_distinta_y_local) :-
    red(contexto(U,A,[],[])),
    Bajo = [reporte(2,4),reporte(2,4),reporte(3,4),reporte(5,4),reporte(6,4)],
    Ocultos = [oculto(2,4),oculto(7,4),oculto(1,6)],
    Antes = contexto(U,A,[reporte(1,5)|Bajo],Ocultos),
    recomendar_evolucion(Antes, 1, Permitidas),
    maplist(id_tarjeta, Permitidas, Ids), assertion(Ids == [4,9,8,7]),
    Despues = contexto(U,A,[reporte(7,4),reporte(1,5)|Bajo],Ocultos),
    recomendar_evolucion(Despues, 1, Restantes),
    maplist(id_tarjeta, Restantes, Ids2), assertion(Ids2 == [9,8,7]),
    evaluar_candidato(Despues, 1, 4, Restriccion),
    assertion(Restriccion == veredicto{recomendable:false,razon:cuenta_restringida}),
    evaluar_candidato(Antes, 1, 5, Reporte),
    assertion(Reporte == veredicto{recomendable:false,razon:reportado_por_ti}),
    evaluar_candidato(Antes, 1, 6, Ocultamiento),
    assertion(Ocultamiento == veredicto{recomendable:false,razon:ocultado_por_ti}),
    evaluar_candidato(Antes, 1, 4, veredicto{recomendable:true,tarjeta:Original}),
    assertion(Original.puntaje == 24).

id_tarjeta(Tarjeta, Id) :- Id = Tarjeta.id.

test(prioridad_del_veredicto) :-
    red(contexto(U,A,[],[])),
    Ctx = contexto(U,A,[reporte(1,4),reporte(2,4),reporte(3,4),reporte(5,4),reporte(6,4)],[oculto(1,4)]),
    evaluar_candidato(Ctx, 1, 4, V), assertion(V == veredicto{recomendable:false,razon:ocultado_por_ti}).

% Pruebas de cláusulas reales: nombres consumibles por el catálogo de T3.
test(grafo_visible) :-
    red(contexto(U,A,[],[])),
    grafo_visible(contexto(U,[enlace(2,99),enlace(2,2)|A],[],[]), 1, V),
    assertion(\+ memberchk(enlace(2,99), V)), assertion(\+ memberchk(enlace(2,2), V)),
    assertion(memberchk(enlace(13,1), V)), assertion(\+ memberchk(enlace(13,12), V)),
    assertion(\+ memberchk(enlace(2,10), V)), assertion(\+ memberchk(enlace(2,99), A)),
    assertion(\+ grafo_visible(contexto(U,A,[],[]), 99, _)).

test(privacidad_de_lista) :-
    red(contexto(U,_,_,_)),
    assertion(perfil_privado(U, 13)), assertion(\+ perfil_privado(U, 2)),
    assertion(puede_ver_lista_amigos(U, 13, 13)), assertion(puede_ver_lista_amigos(U, 1, 2)),
    assertion(\+ puede_ver_lista_amigos(U, 1, 13)), assertion(\+ puede_ver_lista_amigos(U, 99, 2)).

test(rutas_y_grado_minimo) :-
    red(Ctx), grafo_visible(Ctx, 1, V),
    setof(R, ruta_deductiva(V, 1, 4, R), Rutas),
    assertion(Rutas == [[1,2,4],[1,2,5,4],[1,3,4]]),
    findall(G, reglas_sociales:grado_social(V, 1, 4, G), Grados), assertion(Grados == [2]),
    assertion(\+ ruta_deductiva(V, 1, 2, _)), assertion(\+ ruta_deductiva(V, 1, 1, _)),
    assertion(\+ ruta_deductiva(V, 1, 11, _)).

test(recursion_no_repite_nodos) :-
    V = [enlace(1,2),enlace(2,3),enlace(3,4),enlace(4,2),enlace(2,2)],
    setof(R, reglas_sociales:camino_simple(V, 4, 3, [1], R), Rutas), assertion(Rutas == [[2,3,4]]),
    assertion(\+ reglas_sociales:camino_simple(V, 1, 3, [1], _)).

test(clases_exclusivas, [forall(member(P-M-G-E,
      [2-true-2-[alta], 2-false-2-[media], 1-true-2-[media], 1-false-2-[media],
       0-true-3-[media], 0-false-3-[exploratoria]]))]) :-
    findall(Clase, reglas_sociales:clasificar_afinidad(P, M, G, Clase), Clases),
    assertion(Clases == E).

test(reporteros_distintos) :-
    R = [reporte(3,4),reporte(1,4),reporte(3,4),reporte(3,5)],
    reglas_sociales:reporteros_distintos(R, 4, Actores), assertion(Actores == [1,3]),
    reglas_sociales:reporteros_distintos(R, 6, Ninguno), assertion(Ninguno == []).

test(reglas_originales_y_spam) :-
    V = [enlace(2,1),enlace(2,4),enlace(2,4)],
    assertion(motor_logico:amigo(V,1,2)), assertion(motor_logico:amigo(V,2,1)),
    assertion(motor_logico:puente(V,1,4,2)), assertion(motor_logico:sugerencia(V,1,4,2)),
    assertion(\+ motor_logico:sugerencia([enlace(1,4)|V],1,4,2)),
    assertion(motor_logico:enlace_visible(1,[1,2],enlace(2,1))),
    assertion(\+ motor_logico:enlace_visible(1,[2],enlace(2,4))),
    red(contexto(U,_,_,_)), motor_logico:amistades_visibles(1,U,V,G), assertion(G == V),
    motor_logico:amigos_en_comun(1,4,U,V,C), assertion(C =@= [_{id:2,nombre:"Persona 2"}]),
    assertion(\+ moderacion:restringido(4)), assertion(moderacion:restringido(5)),
    forall(member(A-E-R-B, [0-1-5-spam,0-1-4-principal,1-1-5-principal,0-0-5-principal]),
           (findall(T, mensajes:bandeja(A,E,R,T), Bandejas), assertion(Bandejas == [B]))).

:- end_tests(reglas_sociales).
