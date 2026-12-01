# Reglas de Prolog conectadas — Evidencia de código

Este documento muestra las líneas de código exactas de cada regla de Prolog
conectada en el motor de recomendaciones de Pamplona Conecta.

---

## `backend/motor_logico.pl`

### `amigo/3` — Líneas 8-9

```prolog
amigo(Amistades, A, B) :- member(enlace(A, B), Amistades).
amigo(Amistades, A, B) :- member(enlace(B, A), Amistades).
```

Reconoce una amistad en ambas direcciones.

---

### `amistades_visibles/4` — Líneas 12-14

```prolog
amistades_visibles(Yo, Usuarios, Amistades, Visibles) :-
    findall(Id, member(usuario(Id, _, _, _, 0), Usuarios), Privados),
    include(enlace_visible(Yo, Privados), Amistades, Visibles).
```

Proyecta las aristas visibles para el espectador.

---

### `enlace_visible/3` — Líneas 16-20

```prolog
enlace_visible(Yo, Privados, enlace(A, B)) :-
    (   ( Yo == A ; Yo == B )
    ->  true
    ;   \+ memberchk(A, Privados), \+ memberchk(B, Privados)
    ).
```

Autoriza la vista de una arista según privacidad.

---

### `puente/4` — Líneas 22-25

```prolog
puente(Visibles, Yo, Candidato, Puente) :-
    amigo(Visibles, Yo, Puente),
    amigo(Visibles, Puente, Candidato),
    dif(Yo, Candidato).
```

Identifica un intermediario compartido.

---

### `sugerencia/4` — Líneas 28-30

```prolog
sugerencia(Visibles, Yo, Candidato, Puente) :-
    puente(Visibles, Yo, Candidato, Puente),
    \+ amigo(Visibles, Yo, Candidato).
```

Encuentra candidatos de segundo grado sin amistad directa.

---

### `recomendar/4` — Líneas 32-38

```prolog
recomendar(Yo, Usuarios, Amistades, Recomendaciones) :-
    amistades_visibles(Yo, Usuarios, Amistades, Visibles),
    (   setof(Candidato-Puente, sugerencia(Visibles, Yo, Candidato, Puente), Pares)
    ->  group_pairs_by_key(Pares, Grupos),
        maplist(tarjeta(Usuarios), Grupos, Recomendaciones)
    ;   Recomendaciones = []
    ).
```

Genera recomendaciones básicas agrupando puentes.

---

### `amigos_de/4` — Líneas 40-42

```prolog
amigos_de(Usuario, Usuarios, Visibles, Amigos) :-
    ( setof(Id, amigo(Visibles, Usuario, Id), Ids) -> true ; Ids = [] ),
    maplist(resumen_usuario(Usuarios), Ids, Amigos).
```

Lista los amigos visibles de un usuario.

---

### `amigos_en_comun/5` — Líneas 44-46

```prolog
amigos_en_comun(Yo, Persona, Usuarios, Visibles, Amigos) :-
    ( setof(Id, puente(Visibles, Yo, Persona, Id), Ids) -> true ; Ids = [] ),
    maplist(resumen_usuario(Usuarios), Ids, Amigos).
```

Enumera amigos en común visibles sin duplicados.

---

### `tarjeta/3` — Líneas 48-53

```prolog
tarjeta(Usuarios, Id-Puentes, Tarjeta) :-
    memberchk(usuario(Id, Nombre, Programa, _, _), Usuarios),
    maplist(resumen_usuario(Usuarios), Puentes, Amigos),
    length(Amigos, Total),
    Tarjeta = _{id:Id, nombre:Nombre, programa:Programa,
                total_amigos_en_comun:Total, amigos_en_comun:Amigos}.
```

Construye la tarjeta de recomendación del motor lógico.

---

### `resumen_usuario/3` — Líneas 55-56

```prolog
resumen_usuario(Usuarios, Id, _{id:Id, nombre:Nombre}) :-
    memberchk(usuario(Id, Nombre, _, _, _), Usuarios).
```

Resume un usuario a `{id, nombre}`.

---

## `backend/reglas_sociales.pl`

### `recomendar_evolucion/3` — Líneas 11-22

```prolog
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
```

Ordena candidatos elegibles por puntaje.

---

### `evaluar_candidato/4` — Líneas 24-35

```prolog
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
```

Devuelve tarjeta o motivo de exclusión.

---

### `grafo_visible/3` — Líneas 38-41

```prolog
grafo_visible(contexto(Usuarios, Amistades, _, _), Yo, Visibles) :-
    usuario_conocido(Usuarios, Yo),
    include(enlace_confirmado(Usuarios), Amistades, Confirmadas),
    amistades_visibles(Yo, Usuarios, Confirmadas, Visibles).
```

Proyecta el subgrafo visible para el espectador.

---

### `usuario_conocido/2` — Líneas 43-44

```prolog
usuario_conocido(Usuarios, Id) :-
    memberchk(usuario(Id, _, _, _, _), Usuarios).
```

Verifica que un ID existe en la lista de usuarios.

---

### `enlace_confirmado/2` — Líneas 46-47

```prolog
enlace_confirmado(Usuarios, enlace(A, B)) :-
    dif(A, B), usuario_conocido(Usuarios, A), usuario_conocido(Usuarios, B).
```

Verifica que una arista une usuarios conocidos y distintos.

---

### `perfil_privado/2` — Líneas 50-51

```prolog
perfil_privado(Usuarios, Persona) :-
    memberchk(usuario(Persona, _, _, _, 0), Usuarios).
```

Detecta si una persona tiene su lista de amigos privada.

---

### `puede_ver_lista_amigos/3` — Líneas 53-55

```prolog
puede_ver_lista_amigos(Usuarios, Yo, Persona) :-
    usuario_conocido(Usuarios, Yo), usuario_conocido(Usuarios, Persona),
    ( Yo == Persona -> true ; \+ perfil_privado(Usuarios, Persona) ).
```

Autoriza ver la lista completa de amigos.

---

### `ruta_deductiva/4` — Líneas 59-64

```prolog
ruta_deductiva(Visibles, Yo, Id, [Yo, Puente, Id]) :-
    sugerencia(Visibles, Yo, Id, Puente),
    dif(Yo, Puente), dif(Puente, Id).
ruta_deductiva(Visibles, Yo, Id, [Yo, Primero, Segundo, Id]) :-
    camino_simple(Visibles, Id, 3, [Yo], [Primero, Segundo, Id]),
    \+ amigo(Visibles, Yo, Id).
```

Prueba caminos visibles de dos o tres saltos.

---

### `camino_simple/5` — Líneas 66-72

```prolog
camino_simple(_, Id, 0, [Id|_], []).
camino_simple(Visibles, Id, Saltos, [Actual|Visitados], [Siguiente|Resto]) :-
    Saltos > 0,
    amigo(Visibles, Actual, Siguiente),
    \+ memberchk(Siguiente, [Actual|Visitados]),
    Quedan is Saltos - 1,
    camino_simple(Visibles, Id, Quedan, [Siguiente,Actual|Visitados], Resto).
```

Recorre una longitud exacta sin repetir nodos.

---

### `grado_social/4` — Líneas 74-77

```prolog
grado_social(Visibles, Yo, Id, Grado) :-
    % Id libre agrupa por candidato; cada grupo tiene un único grado mínimo.
    setof(G, Ruta^Largo^(ruta_deductiva(Visibles, Yo, Id, Ruta),
                         length(Ruta, Largo), G is Largo - 1), [Grado|_]).
```

Obtiene el menor grado social de un candidato.

---

### `motivo_exclusion/5` — Líneas 80-88

```prolog
motivo_exclusion(contexto(Usuarios, _, Reportes, Ocultos), Visibles, Yo, Id, Motivo) :-
    (   \+ usuario_conocido(Usuarios, Id) -> Motivo = candidato_desconocido
    ;   Yo == Id -> Motivo = perfil_propio
    ;   amigo(Visibles, Yo, Id) -> Motivo = amistad_directa
    ;   oculta_para_espectador(Ocultos, Yo, Id) -> Motivo = ocultado_por_ti
    ;   reportada_por_espectador(Reportes, Yo, Id) -> Motivo = reportado_por_ti
    ;   reporteros_distintos(Reportes, Id, Actores), length(Actores, Total),
        restringido(Total) -> Motivo = cuenta_restringida
    ).
```

Resuelve impedimentos simultáneos por precedencia.

---

### `oculta_para_espectador/3` — Líneas 90-91

```prolog
oculta_para_espectador(Ocultos, Yo, Id) :-
    memberchk(oculto(Yo, Id), Ocultos).
```

Detecta si el espectador ocultó a la persona.

---

### `reportada_por_espectador/3` — Líneas 93-94

```prolog
reportada_por_espectador(Reportes, Yo, Id) :-
    memberchk(reporte(Yo, Id), Reportes).
```

Detecta si el espectador reportó a la persona.

---

### `reporteros_distintos/3` — Líneas 96-97

```prolog
reporteros_distintos(Reportes, Id, Actores) :-
    ( setof(Actor, member(reporte(Actor, Id), Reportes), Actores) -> true ; Actores = [] ).
```

Agrupa reportes de actores distintos por destinatario.

---

### `mismo_programa/3` — Líneas 99-102

```prolog
mismo_programa(Usuarios, Yo, Id) :-
    memberchk(usuario(Yo, _, ProgramaYo, _, _), Usuarios),
    memberchk(usuario(Id, _, Programa, _, _), Usuarios),
    ProgramaYo == Programa.
```

Comprueba que ambos usuarios comparten programa.

---

### `afinidad_alta/2` — Líneas 104-105

```prolog
afinidad_alta(Puentes, Mismo) :-
    Puentes >= 2, Mismo == true.
```

Combina dos o más puentes con el mismo programa.

---

### `afinidad_media/2` — Líneas 107-109

```prolog
afinidad_media(Puentes, Mismo) :-
    \+ afinidad_alta(Puentes, Mismo),
    ( Puentes >= 1 -> true ; Mismo == true ).
```

Detecta cercanía social o académica sin afinidad alta.

---

### `afinidad_exploratoria/3` — Líneas 111-112

```prolog
afinidad_exploratoria(Puentes, Mismo, Grado) :-
    Grado == 3, Puentes == 0, Mismo == false.
```

Detecta conexión de tercer grado sin otros indicios.

---

### `clasificar_afinidad/4` — Líneas 114-116

```prolog
clasificar_afinidad(Puentes, Mismo, _, alta) :- afinidad_alta(Puentes, Mismo).
clasificar_afinidad(Puentes, Mismo, _, media) :- afinidad_media(Puentes, Mismo).
clasificar_afinidad(Puentes, Mismo, Grado, exploratoria) :- afinidad_exploratoria(Puentes, Mismo, Grado).
```

Clasifica la afinidad como `alta`, `media` o `exploratoria`.

---

### `puntaje_relevancia/4` — Líneas 118-121

```prolog
puntaje_relevancia(Puentes, Mismo, Grado, Puntaje) :-
    ( Mismo == true -> BonoPrograma = 4 ; BonoPrograma = 0 ),
    ( Grado == 3 -> BonoGrado = 2 ; BonoGrado = 0 ),
    Puntaje is Puentes * 10 + BonoPrograma + BonoGrado.
```

Pondera puentes, programa y grado mínimo.

---

### `razon_social/4` — Líneas 123-128

```prolog
razon_social(Puentes, Mismo, Programa, Razon) :-
    (   Puentes == 0 -> Base = "Conexión de tercer grado"
    ;   Puentes == 1 -> Base = "1 amigo en común"
    ;   format(string(Base), '~d amigos en común', [Puentes])
    ),
    ( Mismo == true -> format(string(Razon), '~s y comparten ~s', [Base, Programa]) ; Razon = Base ).
```

Genera la explicación textual de la recomendación.

---

### `tarjeta_social/6` — Líneas 130-140

```prolog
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
```

Construye la tarjeta social completa de recomendación.

---

## `backend/moderacion.pl`

### `restringido/1` — Línea 9

```prolog
restringido(Total) :- Total >= 5.
```

Aplica el umbral comunitario de reportes (≥5 reporteros distintos).

---

### `cantidad_reportes/3` — Líneas 11-12

```prolog
cantidad_reportes(Base, Id, Total) :-
    con_lectura(Base, contar_reportes(Base, Id, Total)).
```

Cuenta reportes leyendo desde la base de datos.

---

### `contar_reportes/3` — Líneas 14-16

```prolog
contar_reportes(Base, Id, Total) :-
    findall(Actor, hecho(Base, reporte(Actor, Id, _, _)), Actores),
    sort(Actores, Distintos), length(Distintos, Total).
```

Cuenta actores distintos que reportaron a una persona.

---

### `filtrar_recomendaciones/4` — Líneas 18-19

```prolog
filtrar_recomendaciones(Base, Yo, Candidatos, Lista) :-
    con_lectura(Base, exclude(candidato_excluido(Base, Yo), Candidatos, Lista)).
```

Filtra candidatos excluidos por moderación.

---

### `candidato_excluido/3` — Líneas 21-26

```prolog
candidato_excluido(Base, Yo, Persona) :-
    Id = Persona.id,
    (   hecho(Base, oculto(Yo, Id)) -> true
    ;   hecho(Base, reporte(Yo, Id, _, _)) -> true
    ;   contar_reportes(Base, Id, Total), restringido(Total)
    ).
```

Determina si un candidato debe excluirse por ocultamiento, reporte propio o restricción.

---

### `registrar_reporte/5` — Líneas 28-36

```prolog
registrar_reporte(Base, Yo, Id, Motivo, Comentario) :-
    con_transaccion(Base,
        ( validar_accion(Base, Yo, Id, "No puedes reportarte."),
          ( memberchk(Motivo, ["perfil_falso", "spam", "acoso", "otro"]),
            string(Comentario), string_length(Comentario, Largo), Largo =< 500 -> true
          ; throw(error_api(400, "Petición inválida.")) ),
          ( hecho(Base, reporte(Yo, Id, _, _))
          -> throw(error_api(409, "Ya reportaste a esta persona."))
          ; agregar(Base, reporte(Yo, Id, Motivo, Comentario)) ) )).
```

Registra un reporte validando motivo, comentario y duplicados.

---

### `ocultar_persona/3` — Líneas 38-41

```prolog
ocultar_persona(Base, Yo, Id) :-
    con_transaccion(Base,
        ( validar_accion(Base, Yo, Id, "No puedes ocultarte."),
          ( hecho(Base, oculto(Yo, Id)) -> true ; agregar(Base, oculto(Yo, Id)) ) )).
```

Oculta una persona para el usuario actual.

---

### `validar_accion/4` — Líneas 44-47

```prolog
validar_accion(Base, Yo, Id, TextoPropio) :-
    ( Yo == Id -> throw(error_api(400, TextoPropio)) ; true ),
    ( hecho(Base, usuario(Id, _, _)), hecho(Base, usuario(Yo, _, _)), hecho(Base, cuenta(Yo, _, _))
    -> true ; no_hay_persona ).
```

Valida que el actor y destino existan y no sean la misma persona.

---

## Resumen

| Archivo | Reglas |
|---------|--------|
| `backend/motor_logico.pl` | 10 |
| `backend/reglas_sociales.pl` | 22 |
| `backend/moderacion.pl` | 8 |
| **Total** | **40** |
