# Motor puro de recomendaciones e inspección

`GET /api/recomendaciones` usa `backend/reglas_sociales.pl` para ordenar las tarjetas de la sesión autenticada. Una sola lectura nativa obtiene una instantánea de usuarios, amistades, pares de reporte y ocultamientos. El motor aplica la visibilidad y los filtros del espectador autenticado. El contexto vive solo durante la petición: al cliente se envía la lista de tarjetas, no el grafo ni los datos de moderación.

Para ejecutar las pruebas del motor sin iniciar el servidor:

```sh
swipl -q -g run_tests -t halt -s pruebas/reglas_sociales.pl
```

## Contrato del motor puro

Entradas instanciadas: `contexto(Usuarios, Amistades, Reportes, Ocultamientos)` contiene `usuario(Id, Nombre, Programa, Bio, Publico)` (ID entero único, texto y bandera `0`/`1`), `enlace(A,B)` no dirigido, `reporte(Actor,Dest)` y `oculto(Actor,Dest)`. Los reportes representan acciones válidas de la instantánea; el motor no autentica actores ni valida hipótesis. No necesita acceder a la base de datos: importa el umbral puro `moderacion:restringido/1`, aunque ese módulo también define operaciones de persistencia que aquí no se invocan.

| Exportación | Resultado |
|---|---|
| `recomendar_evolucion(+Contexto,+Yo,-Tarjetas)` | Una tarjeta por candidato, por puntaje descendente y luego ID ascendente. Devuelve `[]` si no hay candidatos o el espectador no existe. |
| `evaluar_candidato(+Contexto,+Yo,+Id,-Resultado)` | `veredicto{recomendable:true,tarjeta:Tarjeta}` o `veredicto{recomendable:false,razon:Atomo}`. No devuelve reporteros, recuentos de reportes, biografías, aristas privadas ni caminos crudos. |
| `grafo_visible(+Contexto,+Yo,-Visibles)` | Descarta autoenlaces y aristas con extremos ausentes; exige espectador conocido. Conserva sus propios enlaces; para terceros, ambos extremos deben ser públicos. |
| `ruta_deductiva(+Visibles,+Yo,?Id,-Ruta)` | Prueba caminos de dos y tres saltos hasta un candidato no directo; `Ruta` incluye ambos extremos. Solo recibe un grafo ya visible. Es una relación de prueba: aristas duplicadas pueden producir la misma ruta más de una vez. |
| `perfil_privado(+Usuarios,+Id)` y `puede_ver_lista_amigos(+Usuarios,+Yo,+Id)` | Estado privado y autorización de **lista completa**, respectivamente. Un espectador conocido puede ver su propia lista o la de un perfil público conocido. Conocer un enlace propio no autoriza ver la lista privada del otro extremo. |

La tarjeta conserva `id`, `nombre`, `programa`, `amigos_en_comun` (pares `id`/`nombre`) y `total_amigos_en_comun`; agrega `afinidad`, `puntaje`, `mismo_programa` (booleano), `razon_social` (texto) y `grado` (`2` o `3`, el menor alcanzable). Un puente de puntaje es un amigo **en común** visible distinto: un intermediario de una ruta de tres saltos no se cuenta como tal. El puntaje suma 10 por puente, 4 por programa idéntico y 2 solo si el grado mínimo es 3. Afinidad `alta`: dos puentes o más y mismo programa; `media`: al menos un puente o mismo programa, sin tener afinidad alta; `exploratoria`: grado 3 sin puentes ni mismo programa. Así, una conexión de grado 3 con mismo programa es `media` y puntúa 6.

El veredicto informa el primer impedimento: `espectador_desconocido`, `candidato_desconocido`, `perfil_propio`, `amistad_directa`, `ocultado_por_ti`, `reportado_por_ti`, `cuenta_restringida`, `sin_ruta_visible`. El último no distingue una arista privada de una ausente. Ocultar solo afecta al actor, no suma reportes y no cambia la visibilidad de las aristas. Cinco actores distintos activan el umbral existente; duplicar un reporte no lo acerca. La bandeja SPAM de producción conserva su condición independiente: remitente restringido, sin amistad, con mensaje entrante.

## Traza de cláusulas reales

El diagnóstico SLD de terminal proyecta el grafo de una instantánea sin adjuntar ni modificar la base. Sigue limitado a las cláusulas originales de segundo grado. La API normal no expone trazas ni veredictos.

Use `grafo_visible/3` antes de trazar `ruta_deductiva(Visibles, Yo, Id, Ruta)` para IDs fijos del catálogo ficticio. La cláusula de grado 2 usa `motor_logico:sugerencia/4` → `puente/4` → `amigo/3`, con guardas de no repetición. La de grado 3 usa `camino_simple/5`: la cláusula recursiva consume un salto y rechaza vecinos visitados; la base solo unifica con el destino al llegar a cero. El chequeo de amistad directa y el chequeo de visitados contienen negación por fallo finito, no resolución SLD positiva. La ruta no incorpora moderación: muestre por separado el veredicto de `evaluar_candidato/4` y no trate una ruta válida como recomendación suficiente.

En SWI-Prolog, se pueden enumerar las cláusulas en su orden real con una cabeza fresca:

```prolog
?- use_module(backend/reglas_sociales).
?- functor(Cabeza, ruta_deductiva, 4),
   nth_clause(reglas_sociales:Cabeza, Numero, Ref),
   clause(reglas_sociales:Cabeza, Cuerpo, Ref),
   clause_property(Ref, line_count(Linea)).
?- predicate_property(reglas_sociales:sugerencia(_,_,_,_), imported_from(Origen)).
```

`Origen = motor_logico`. Aplique `nth_clause/3` y `clause/3` en el módulo dueño de cada objetivo permitido y unifique después la cabeza fresca con el objetivo. Limite los símbolos a `ruta_deductiva/4`, `camino_simple/5`, `sugerencia/4`, `puente/4`, `amigo/3`, y las primitivas explícitas (`member/2`, `memberchk/2`, `dif/2`, `>/2`, `is/2`, conjunción y `\+/1`). Trate `true` como éxito de cláusula con cuerpo vacío y trace `\+` solo con meta interna instanciada. Mantenga límites de pasos/inferencias, oculte la lista de aristas al presentar sustituciones y no acepte metas arbitrarias. Ningún camino de ejemplo interviene en la deducción.

## Catálogo comprobable

Las consultas usan la instantánea `red(C)` de `pruebas/reglas_sociales.pl`. Para probarlas interactivamente, carga ese archivo y antepone el módulo de la tabla al predicado que quieras consultar. Por ejemplo, para comprobar el grado mínimo de Carlos:

```prolog
?- plunit_reglas_sociales:red(C), reglas_sociales:grafo_visible(C,1,V),
   reglas_sociales:grado_social(V,1,4,G).
G = 2.
```

Usa `C = contexto(U,A,[],[])` en las consultas que hacen referencia a `U` o `A`. Las pruebas llaman a las reglas reales, directamente o como parte del resultado público.

| # | Regla original (ubicación) | Deducción | Consulta de prueba → resultado |
|---|---|---|---|
| 1 | `motor_logico:amigo/3` | Amistad simétrica | `amigo([enlace(2,1)],1,2)` → sí |
| 2 | `motor_logico:puente/4` | Intermediario compartido | `puente(V,1,4,2)` → sí |
| 3 | `motor_logico:sugerencia/4` | Candidato no directo de segundo grado | `sugerencia([enlace(1,4)|V],1,4,2)` → no |
| 4 | `motor_logico:enlace_visible/3` | Permiso sobre una arista | `enlace_visible(1,[2],enlace(2,4))` → no |
| 5 | `motor_logico:amistades_visibles/4` | Proyecta toda la red para un espectador | `amistades_visibles(1,U,A,V)` → conserva `enlace(13,1)`, no `enlace(13,12)` |
| 6 | `motor_logico:amigos_en_comun/5` | Intersección ordenada y sin duplicados | `amigos_en_comun(1,4,U,V,L)` → IDs `[2,3]` |
| 7 | `moderacion:restringido/1` | Umbral comunitario existente | `restringido(4)` → no; `restringido(5)` → sí |

| # | Regla nueva (`reglas_sociales`) | Deducción | Consulta de prueba → resultado |
|---|---|---|---|
| 8 | `enlace_confirmado/2` | La arista pertenece a la red de usuarios conocidos y distintos | `grafo_visible(contexto(U,[enlace(2,99),enlace(2,2)\|A],[],[]),1,V)` → ninguna de las dos aristas nuevas |
| 9 | `perfil_privado/2` | La lista de contactos está reservada | `perfil_privado(U,13)` → sí; `perfil_privado(U,2)` → no |
| 10 | `puede_ver_lista_amigos/3` | Autoriza la vista de la lista completa | `puede_ver_lista_amigos(U,13,13)` → sí; `puede_ver_lista_amigos(U,1,13)` → no |
| 11 | `ruta_deductiva/4` | Caminos recomendables de segundo o tercer grado | `setof(R,ruta_deductiva(V,1,4,R),L)` → `[[1,2,4],[1,2,5,4],[1,3,4]]` |
| 12 | `camino_simple/5` | Recorrido recursivo de longitud exacta sin revisitas | `camino_simple([enlace(1,2),enlace(2,2)],1,3,[1],R)` → no: `1→2→2→1` repite |
| 13 | `grado_social/4` | Grado mínimo único por candidato | `grado_social(V,1,4,G)` → solo `2`, aunque existe ruta de 3 |
| 14 | `reporteros_distintos/3` | Agrega actores distintos por destino sin contar otras acciones | `reporteros_distintos([reporte(3,4),reporte(1,4),reporte(3,4),reporte(3,5)],4,L)` → `[1,3]` |
| 15 | `oculta_para_espectador/3` | Exclusión por ocultamiento del propio actor | `oculta_para_espectador([oculto(1,6)],1,6)` → sí; para el actor `2` → no |
| 16 | `reportada_por_espectador/3` | Exclusión por haber reportado personalmente | `reportada_por_espectador([reporte(1,5)],1,5)` → sí; para el actor `2` → no |
| 17 | `motivo_exclusion/5` | Resuelve impedimentos concurrentes en orden explícito | `motivo_exclusion(contexto(U,A,[reporte(1,4),reporte(2,4),reporte(3,4),reporte(5,4),reporte(6,4)],[oculto(1,4)]),V,1,4,M)` → `ocultado_por_ti` |
| 18 | `mismo_programa/3` | Coincidencia de carrera exacta | `mismo_programa(U,1,4)` → sí; `mismo_programa(U,1,5)` → no |
| 19 | `afinidad_alta/2` | Convergencia de puentes y carrera | `afinidad_alta(2,true)` → sí; `afinidad_alta(1,true)` → no |
| 20 | `afinidad_media/2` | Conexión cercana o académica que no llega a alta | `afinidad_media(0,true)` → sí; `afinidad_media(2,true)` → no |
| 21 | `afinidad_exploratoria/3` | Extensión de red sin evidencia cercana ni académica | `afinidad_exploratoria(0,false,3)` → sí; `afinidad_exploratoria(0,true,3)` → no |
| 22 | `puntaje_relevancia/4` | Pondera evidencia y grado mínimo | `puntaje_relevancia(2,true,2,P)` → `24`; `puntaje_relevancia(0,true,3,P)` → `6` |
| 23 | `evaluar_candidato/4` | Explica el resultado de la hipótesis sin inspeccionar conexiones privadas | `evaluar_candidato(C,1,12,R)` → `veredicto{recomendable:false,razon:sin_ruta_visible}` |
| 24 | `recomendar_evolucion/3` | Ordena y devuelve un conjunto de candidatos elegibles único por ID | `recomendar_evolucion(C,1,T)` → IDs `[4,6,5,9,8,7]` |

Total: **7 deducciones originales usadas por el motor + 17 nuevas**. `mensajes:bandeja/4` sigue activa en mensajería y se prueba aparte, sin sumarla al total. Tampoco se cuentan la proyección compuesta de `grafo_visible/3`, la presentación de `razon_social/4`, el ensamblaje JSON, los despachos, las cláusulas espejo o base por separado, los datos de prueba ni este catálogo. La meta-interpretación SVG/SLDNF corresponde a T3.
