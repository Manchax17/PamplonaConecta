# Demostrar recomendaciones, privacidad y SPAM sin tocar tu base

Crea una base de prueba con **100 usuarios ficticios**, diez programas, 400 amistades confirmadas y diez listas de amigos privadas. El repositorio incluye los datos en el [catálogo social JSON (versión 1)](../datos/catalogo-social.json), no en una base binaria. Puedes mostrar las recomendaciones y las bandejas desde el primer inicio de sesión, sin preparar casos a mano.

## 1. Crear y abrir la demo

Con SWI-Prolog en Linux o WSL, GNU `sync` y un sistema de archivos local, desde la raíz ejecuta `./iniciar-demo.sh`. Opcionalmente indica el puerto: `./iniciar-demo.sh 8095`. El script también funciona por su ruta desde otro directorio. Si el puerto elegido está ocupado, reintenta una vez con un puerto libre elegido por el sistema y la misma base. Tras iniciar intenta abrir la URL local con `xdg-open` o `wslview`; si no puede, abre manualmente la URL mostrada. La apertura se ejecuta independientemente: detener el servidor no cierra el navegador ni cancela una apertura pendiente. Muestra la URL efectiva, las credenciales ficticias y la ruta de la base; detén el servidor con `Ctrl+C`. Cada ejecución crea una demo independiente en un directorio temporal privado y no reemplaza bases existentes.

También puedes usar los comandos manuales desde la raíz del proyecto:

```bash
directorio_demo="$(mktemp -d)"
base_demo="$directorio_demo/red-profesor.db"
swipl -q -s scripts/poblar_red.pl -- --salida "$base_demo" &&
  swipl -q -s backend/servidor.pl -- 8094 "$base_demo"
```

Abre <http://127.0.0.1:8094/>. Si el puerto está ocupado, cambia `8094` en el comando y en la URL. Deja el servidor en esa terminal y usa `Ctrl+C` al terminar. **No uses `--demo`:** las cuentas ya tienen contraseña y el arranque normal no habilita la recuperación local.

La contraseña compartida es **`PamplonaDemo2026!`**, solo para pruebas. Los correos son identificadores de inicio de sesión; los cinco primeros se conservan por compatibilidad y no se usan para enviar correo. No uses datos ni credenciales reales.

| ID | Persona | Inicio de sesión | Caso |
| --- | --- | --- | --- |
| 1 | María Fernández | `maria@unipamplona.edu.co` | Cuenta para comenzar |
| 2 | Ana Torres | `ana@unipamplona.edu.co` | Puente visible y conversación principal |
| 3 | Luis Mendoza | `luis@unipamplona.edu.co` | Puente visible |
| 4 | Carlos Gómez | `carlos@unipamplona.edu.co` | Primera recomendación de María: 24 puntos |
| 5 | Natalia Castro | `natalia@unipamplona.edu.co` | Puente con lista privada |
| 6 | Vera Camino | `demo006@example.invalid` | Recomendación de red extendida, a tres saltos de María |
| 7 | Bruno Plaza | `demo007@example.invalid` | Restringido; mensaje entrante en SPAM |
| 8 | Eva Ronda | `demo008@example.invalid` | Restringida; mensaje solo saliente en principal |
| 10 | Dalia Prado | `demo010@example.invalid` | Cuenta de control para el ocultamiento |

## 2. Mostrar las bandejas y las recomendaciones visibles

1. **Mensajes.** Entra como María y abre **Mis mensajes → Mensajes**. Ana tiene un hilo de dos mensajes: «Nos vemos en la biblioteca para preparar la demo.» y la respuesta de María. Eva también figura aquí: solo María le escribió, así que el hilo no pasa a SPAM aunque Eva esté restringida.
2. **SPAM.** Abre **SPAM 1** y selecciona a Bruno. Aparece su mensaje entrante y un aviso: es una cuenta restringida que no es amiga de María. Busca a Bruno o a Eva por nombre: el perfil sigue disponible y muestra «Esta cuenta tiene restricciones activas.», sin revelar quién reportó, los motivos, los comentarios ni la cifra. Para ver la diferencia, entra como Bruno: el aviso de su propia cuenta sí dice que recibió **5 reportes de distintos miembros**. Vuelve a entrar como María.
3. **Amigos en común.** En **Personas que quizás conozcas**, pulsa **2 amigos en común** en la tarjeta de Carlos. Solo aparecen **Ana Torres y Luis Mendoza**. María y Carlos también son amigos de Natalia, pero María no puede ver el enlace entre Carlos y Natalia. Busca a Natalia y abre **Ver perfil**: ves su biografía y programa, y «Lista de amigos privada». Si entras como Natalia y abres **Mi perfil**, su propia lista sí muestra a **María y Carlos**.
4. **Red extendida.** Vuelve a entrar como María y busca la tarjeta de Vera en las recomendaciones. Dice **Red extendida · Conexión de tercer grado**, sin botón de amigos en común. Desde **Ver perfil** se puede conectar o reportar igual que en otras tarjetas.
5. **Desempate (opcional).** Entra como Gael Iglesias (`demo078@example.invalid`). En sus recomendaciones, Alba Iglesias (18) aparece antes que Hugo Iglesias (88). Ambos tienen 14 puntos: el mismo programa que Gael y un puente visible, Gael Faro. En un empate gana el ID menor.

## 3. Probar al final: ocultar no es reportar

1. Entra como Dalia: también ve a Carlos en **Personas que quizás conozcas**, con **Ana** como único amigo en común visible.
2. Entra como María. Desde la tarjeta de Carlos, abre **Ver perfil → Reportar usuario**. Elige **No deseo ver a esta persona** y confirma con **Ocultar de mis recomendaciones**. La tarjeta desaparece para María, pero **Buscar personas** todavía encuentra a Carlos, sin aviso de restricción.
3. Vuelve a entrar como Dalia: la recomendación de Carlos sigue ahí. El ocultamiento es personal y no crea un reporte. Este paso modifica solo la base de esta demo; para repetir el guion con el estado inicial, genera otra base en una ruta nueva.

## Laboratorio aparte: inspector en el navegador

En otra terminal, desde la raíz del proyecto, crea una **segunda** base de prueba. No uses tu base habitual ni combines `--inspector` con `--demo`:

```bash
directorio_inspector="$(mktemp -d)"
base_inspector="$directorio_inspector/red-inspector.db"
swipl -q -s scripts/poblar_red.pl -- --salida "$base_inspector" &&
  swipl -q -s backend/servidor.pl -- 8095 "$base_inspector" --inspector
```

Inicia sesión como María con la contraseña de prueba anterior en <http://127.0.0.1:8095/>. En el **mismo origen y navegador**, abre directamente <http://127.0.0.1:8095/inspector>. No hay enlace desde la app normal; sin `--inspector` la página, sus archivos y las API de diagnóstico devuelven 404. La cuenta abre el laboratorio: los selectores siempre eligen personas del catálogo ficticio, no de la base de la cuenta. El puntaje es el usado para ordenar recomendaciones; el inspector no calcula una posición entre todos los candidatos ni modifica las recomendaciones de la cuenta.

1. **Una recomendación con prueba.** Con María (1) y Carlos (4), comprueba **24 puntos**, grado **2** y **cuatro rutas** (dos de dos saltos y dos de tres). En el SVG, explora **Primera rama con éxito**, **Primer fallo** y **Primera negación SLDNF**. Selecciona una cláusula con Intro, Espacio o clic para ver la cabeza, la línea y la sustitución registrada. El contador indica cuántos nodos recibidos ves; examina otras alternativas con los botones de paginación y vuelve con **Raíz**. Si el servidor trunca la búsqueda, se avisa: no es un fallo de la meta. El catálogo muestra **24 reglas** por tema.
2. **Una prueba sin recomendación.** Marca **Alcanzar el umbral de cinco reportes para el candidato** y pulsa **Recalcular**. Carlos deja de recomendarse aunque las mismas cuatro rutas sigan demostradas. Pulsa **Restablecer hipótesis y traza** para volver al caso original.
3. **Cambiar el grafo solo en memoria.** Marca **Agregar amistad entre espectador y candidato** y recalcula: el motor excluye a Carlos por amistad directa y la prueba no devuelve rutas. Restablece y marca las dos listas privadas: no queda ruta visible. Tras restablecer, puedes probar también quitar ambas amistades Ana–Carlos y Luis–Carlos: la prueba se queda sin rutas. Restablece de nuevo: regresan las cuatro rutas y los 24 puntos, sin cambios en la base.

Verifica los controles y el descarte de respuestas obsoletas con `node --test --test-reporter=dot pruebas/probar_*.mjs` (Node.js 22).

## Opcional: seguir la regla SLD en local

Usa la ruta `base_demo` que generaste antes. No hace falta detener el servidor para ejecutar el diagnóstico en otra terminal:

```bash
swipl -q -s backend/diagnostico_sld.pl -- "$base_demo" 1 4
swipl -q -s backend/diagnostico_sld.pl -- "$base_demo" 1 6
```

- **Carlos (4):** la traza termina con dos puentes visibles, `2` y `3`. El diagnóstico solo lee el grafo visible y no aplica los filtros posteriores de reportes u ocultamiento; por eso la traza no cambia si María oculta a Carlos.
- **Vera (6):** «Resultado: sin recomendación lógica.» La traza de terminal solo prueba amigos en común, por eso no recorre el camino de tres saltos **María → Ana → Carlos → Vera**. La API sí lo usa para recomendar a Vera, sin exponer la ruta.

## Qué garantiza el generador

`--salida` es obligatorio. Indica un archivo nuevo dentro de un directorio existente bajo tu control. El almacenamiento nativo escribe y sincroniza una instantánea privada junto a la salida. En Linux la publica completa mediante un enlace duro atómico, sin reemplazar nada: si la salida ya existe o aparece mientras se genera (incluso como enlace simbólico colgante), se rechaza. Usa un sistema de archivos local que admita enlaces duros.

El script lee el catálogo en cada ejecución y carga sus usuarios, amistades, listas privadas, reportes, mensajes y ocultamientos como hechos en el formato nativo de la aplicación. El JSON no incluye contraseñas, hashes, sesiones ni tokens. SWI-Prolog genera localmente un hash con una sal nueva por cuenta y por ejecución: los datos sociales se repiten, pero los archivos no son idénticos byte a byte.

No se abre ninguna base anterior ni buzón. La base nueva queda con permisos `0600`.
