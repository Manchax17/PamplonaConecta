:- module(reglas_sociales,
          [recomendar_evolucion/3, evaluar_candidato/4, grafo_visible/3,
           ruta_deductiva/4, perfil_privado/2, puede_ver_lista_amigos/3]).

:- use_module(motor_logico, [amigo/3, amistades_visibles/4, sugerencia/4, amigos_en_comun/5]).
:- use_module(moderacion, [restringido/1]).
:- use_module(library(apply), [include/3]).
:- use_module(library(dif), [dif/2]).
:- use_module(library(pairs), [pairs_values/2]).

recomendar_evolucion(Contexto, Yo, Tarjetas) :-
    (   grafo_visible(Contexto, Yo, Visibles)
    ->  Contexto = contexto(Usuarios, _, _, _),
        findall(Clave-Tarjeta,
                ( grado_social(Visibles, Yo, Id, Grado),
                  \+ motivo_exclusion(Contexto, Visibles, Yo, Id, _),
                  tarjeta_social(Usuarios, Visibles, Yo, Id, Grado, Tarjeta),
                  Negativo is -Tarjeta.puntaje, Clave = Negativo-Id
                ), Pares),
        keysort(Pares, Ordenados), pairs_values(Ordenados, Tarjetas)
    ;   Tarjetas = []
    ).

evaluar_candidato(Contexto, Yo, Id, Resultado) :-
    (   grafo_visible(Contexto, Yo, Visibles)
    ->  (   motivo_exclusion(Contexto, Visibles, Yo, Id, Motivo)
        ->  Resultado = veredicto{recomendable:false, razon:Motivo}
        ;   grado_social(Visibles, Yo, Id, Grado)
        ->  Contexto = contexto(Usuarios, _, _, _),
            tarjeta_social(Usuarios, Visibles, Yo, Id, Grado, Tarjeta),
            Resultado = veredicto{recomendable:true, tarjeta:Tarjeta}
        ;   Resultado = veredicto{recomendable:false, razon:sin_ruta_visible}
        )
    ;   Resultado = veredicto{recomendable:false, razon:espectador_desconocido}
    ).

% La proyección es relativa al espectador. Las hipótesis no crean usuarios por accidente.
grafo_visible(contexto(Usuarios, Amistades, _, _), Yo, Visibles) :-
    usuario_conocido(Usuarios, Yo),
    include(enlace_confirmado(Usuarios), Amistades, Confirmadas),
    amistades_visibles(Yo, Usuarios, Confirmadas, Visibles).

usuario_conocido(Usuarios, Id) :-
    memberchk(usuario(Id, _, _, _, _), Usuarios).

enlace_confirmado(Usuarios, enlace(A, B)) :-
    dif(A, B), usuario_conocido(Usuarios, A), usuario_conocido(Usuarios, B).

% La autorización de una lista completa no es la de cada arista individual.
perfil_privado(Usuarios, Persona) :-
    memberchk(usuario(Persona, _, _, _, 0), Usuarios).

puede_ver_lista_amigos(Usuarios, Yo, Persona) :-
    usuario_conocido(Usuarios, Yo), usuario_conocido(Usuarios, Persona),
    ( Yo == Persona -> true ; \+ perfil_privado(Usuarios, Persona) ).

% Raíz de la traza: recibe exclusivamente el subgrafo visible. Los dos grados
% son alternativas de prueba; la tarjeta usa el menor, no el primero encontrado.
ruta_deductiva(Visibles, Yo, Id, [Yo, Puente, Id]) :-
    sugerencia(Visibles, Yo, Id, Puente),
    dif(Yo, Puente), dif(Puente, Id).
ruta_deductiva(Visibles, Yo, Id, [Yo, Primero, Segundo, Id]) :-
    camino_simple(Visibles, Id, 3, [Yo], [Primero, Segundo, Id]),
    \+ amigo(Visibles, Yo, Id).

camino_simple(_, Id, 0, [Id|_], []).
camino_simple(Visibles, Id, Saltos, [Actual|Visitados], [Siguiente|Resto]) :-
    Saltos > 0,
    amigo(Visibles, Actual, Siguiente),
    \+ memberchk(Siguiente, [Actual|Visitados]),
    Quedan is Saltos - 1,
    camino_simple(Visibles, Id, Quedan, [Siguiente,Actual|Visitados], Resto).

grado_social(Visibles, Yo, Id, Grado) :-
    % Id libre agrupa por candidato; cada grupo tiene un único grado mínimo.
    setof(G, Ruta^Largo^(ruta_deductiva(Visibles, Yo, Id, Ruta),
                         length(Ruta, Largo), G is Largo - 1), [Grado|_]).

% Precedencia estable. Los reportes de otros solo se manifiestan en el umbral.
motivo_exclusion(contexto(Usuarios, _, Reportes, Ocultos), Visibles, Yo, Id, Motivo) :-
    (   \+ usuario_conocido(Usuarios, Id) -> Motivo = candidato_desconocido
    ;   Yo == Id -> Motivo = perfil_propio
    ;   amigo(Visibles, Yo, Id) -> Motivo = amistad_directa
    ;   oculta_para_espectador(Ocultos, Yo, Id) -> Motivo = ocultado_por_ti
    ;   reportada_por_espectador(Reportes, Yo, Id) -> Motivo = reportado_por_ti
    ;   reporteros_distintos(Reportes, Id, Actores), length(Actores, Total),
        restringido(Total) -> Motivo = cuenta_restringida
    ).

oculta_para_espectador(Ocultos, Yo, Id) :-
    memberchk(oculto(Yo, Id), Ocultos).

reportada_por_espectador(Reportes, Yo, Id) :-
    memberchk(reporte(Yo, Id), Reportes).

reporteros_distintos(Reportes, Id, Actores) :-
    ( setof(Actor, member(reporte(Actor, Id), Reportes), Actores) -> true ; Actores = [] ).

mismo_programa(Usuarios, Yo, Id) :-
    memberchk(usuario(Yo, _, ProgramaYo, _, _), Usuarios),
    memberchk(usuario(Id, _, Programa, _, _), Usuarios),
    ProgramaYo == Programa.

afinidad_alta(Puentes, Mismo) :-
    Puentes >= 2, Mismo == true.

afinidad_media(Puentes, Mismo) :-
    \+ afinidad_alta(Puentes, Mismo),
    ( Puentes >= 1 -> true ; Mismo == true ).

afinidad_exploratoria(Puentes, Mismo, Grado) :-
    Grado == 3, Puentes == 0, Mismo == false.

clasificar_afinidad(Puentes, Mismo, _, alta) :- afinidad_alta(Puentes, Mismo).
clasificar_afinidad(Puentes, Mismo, _, media) :- afinidad_media(Puentes, Mismo).
clasificar_afinidad(Puentes, Mismo, Grado, exploratoria) :- afinidad_exploratoria(Puentes, Mismo, Grado).

puntaje_relevancia(Puentes, Mismo, Grado, Puntaje) :-
    ( Mismo == true -> BonoPrograma = 4 ; BonoPrograma = 0 ),
    ( Grado == 3 -> BonoGrado = 2 ; BonoGrado = 0 ),
    Puntaje is Puentes * 10 + BonoPrograma + BonoGrado.

razon_social(Puentes, Mismo, Programa, Razon) :-
    (   Puentes == 0 -> Base = "Conexión de tercer grado"
    ;   Puentes == 1 -> Base = "1 amigo en común"
    ;   format(string(Base), '~d amigos en común', [Puentes])
    ),
    ( Mismo == true -> format(string(Razon), '~s y comparten ~s', [Base, Programa]) ; Razon = Base ).

tarjeta_social(Usuarios, Visibles, Yo, Id, Grado, Tarjeta) :-
    memberchk(usuario(Id, Nombre, Programa, _, _), Usuarios),
    amigos_en_comun(Yo, Id, Usuarios, Visibles, Amigos), length(Amigos, Total),
    ( mismo_programa(Usuarios, Yo, Id) -> Mismo = true ; Mismo = false ),
    once(clasificar_afinidad(Total, Mismo, Grado, Afinidad)),
    puntaje_relevancia(Total, Mismo, Grado, Puntaje),
    razon_social(Total, Mismo, Programa, Razon),
    Tarjeta = tarjeta{id:Id, nombre:Nombre, programa:Programa,
                      amigos_en_comun:Amigos, total_amigos_en_comun:Total,
                      grado:Grado, afinidad:Afinidad, mismo_programa:Mismo,
                      puntaje:Puntaje, razon_social:Razon}.
