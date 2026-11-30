# Demostrar privacidad y SPAM sin tocar tu base

Crea una base de prueba con **100 usuarios ficticios**, diez programas, 400 amistades confirmadas y diez listas de amigos privadas. El repositorio incluye los datos en el [catálogo social JSON (versión 1)](../datos/catalogo-social.json), no en una base binaria. Puedes mostrar las recomendaciones y las bandejas desde el primer inicio de sesión, sin preparar casos a mano.

## 1. Crear y abrir la demo

Desde la raíz del proyecto, con Python 3 (módulo `sqlite3`), SWI-Prolog y el ejecutable `sqlite3` (3.38 o posterior):

```bash
directorio_demo="$(mktemp -d)"
base_demo="$directorio_demo/red-profesor.sqlite"
python3 scripts/poblar_red.py --salida "$base_demo" &&
  swipl -q -s backend/servidor.pl -- 8094 "$base_demo"
```

Abre <http://127.0.0.1:8094/>. Si el puerto está ocupado, cambia `8094` en el comando y en la URL. Deja el servidor en esa terminal y usa `Ctrl+C` al terminar. **No uses `--demo`:** las cuentas ya tienen contraseña y el arranque normal no abre el buzón local.

La contraseña compartida es **`PamplonaDemo2026!`**, solo para pruebas. Los correos son identificadores de inicio de sesión; los cinco primeros se conservan por compatibilidad y no se usan para enviar correo. No uses datos ni credenciales reales.

| ID | Persona | Inicio de sesión | Caso |
| --- | --- | --- | --- |
| 1 | María Fernández | `maria@unipamplona.edu.co` | Cuenta para comenzar |
| 2 | Ana Torres | `ana@unipamplona.edu.co` | Puente visible y conversación principal |
| 3 | Luis Mendoza | `luis@unipamplona.edu.co` | Puente visible |
| 4 | Carlos Gómez | `carlos@unipamplona.edu.co` | Recomendación de María |
| 5 | Natalia Castro | `natalia@unipamplona.edu.co` | Puente con lista privada |
| 6 | Vera Camino | `demo006@example.invalid` | A tres saltos de María, sin recomendación |
| 7 | Bruno Plaza | `demo007@example.invalid` | Restringido; mensaje entrante en SPAM |
| 8 | Eva Ronda | `demo008@example.invalid` | Restringida; mensaje solo saliente en principal |
| 10 | Dalia Prado | `demo010@example.invalid` | Cuenta de control para el ocultamiento |

## 2. Mostrar las bandejas y la privacidad

1. **Mensajes.** Entra como María y abre **Mis mensajes → Mensajes**. Ana tiene un hilo de dos mensajes: «Nos vemos en la biblioteca para preparar la demo.» y la respuesta de María. Eva también figura aquí: solo María le escribió, así que el hilo no pasa a SPAM aunque Eva esté restringida.
2. **SPAM.** Abre **SPAM 1** y selecciona a Bruno. Aparece su mensaje entrante y un aviso: es una cuenta restringida que no es amiga de María. Busca a Bruno o a Eva por nombre: el perfil sigue disponible y muestra «Esta cuenta tiene restricciones activas.», sin revelar quién reportó, los motivos, los comentarios ni la cifra. Para ver la diferencia, entra como Bruno: el aviso de su propia cuenta sí dice que recibió **5 reportes de distintos miembros**. Vuelve a entrar como María.
3. **Amigos en común.** En **Personas que quizás conozcas**, pulsa **2 amigos en común** en la tarjeta de Carlos. Solo aparecen **Ana Torres y Luis Mendoza**. María y Carlos también son amigos de Natalia, pero María no puede ver el enlace entre Carlos y Natalia. Busca a Natalia y abre **Ver perfil**: ves su biografía y programa, y «Lista de amigos privada». Si entras como Natalia y abres **Mi perfil**, su propia lista sí muestra a **María y Carlos**.

## 3. Probar al final: ocultar no es reportar

1. Entra como Dalia: también ve a Carlos en **Personas que quizás conozcas**, con **Ana** como único amigo en común visible.
2. Entra como María. Desde la tarjeta de Carlos, abre **Ver perfil → Reportar usuario**. Elige **No deseo ver a esta persona** y confirma con **Ocultar de mis recomendaciones**. La tarjeta desaparece para María, pero **Buscar personas** todavía encuentra a Carlos, sin aviso de restricción.
3. Vuelve a entrar como Dalia: la recomendación de Carlos sigue ahí. El ocultamiento es personal y no crea un reporte. Este paso modifica solo la base de esta demo; para repetir el guion con el estado inicial, genera otra base en una ruta nueva.

## Opcional: seguir la regla SLD en local

Detén el servidor con `Ctrl+C` y ejecuta estos comandos en la misma terminal, donde `base_demo` apunta a la base nueva:

```bash
swipl -q -s backend/diagnostico_sld.pl -- "$base_demo" 1 4
swipl -q -s backend/diagnostico_sld.pl -- "$base_demo" 1 6
```

- **Carlos (4):** la traza termina con dos puentes visibles, `2` y `3`. El diagnóstico solo lee el grafo visible y no aplica los filtros posteriores de reportes u ocultamiento; por eso la traza no cambia si María oculta a Carlos.
- **Vera (6):** «Resultado: sin recomendación lógica.» Existe el camino de tres saltos **María → Ana → Carlos → Vera**, sin camino más corto. La regla actual solo recomienda por amigos en común; este catálogo no añade recomendaciones de tercer grado, reglas de puntuación ni cambios de orden.
- **Empate de datos para Gael Iglesias (78):** Alba Iglesias (18) y Hugo Iglesias (88) comparten con Gael el programa (Filosofía) y el mismo único puente visible (Gael Faro, 75). Ambos tienen siete vecinos visibles y ocho caminos visibles de tres saltos desde Gael. Este caso permite probar un desempate sin cambiar el guion de María.

## Qué garantiza el generador

`--salida` es obligatorio. Indica un archivo nuevo dentro de un directorio existente bajo tu control. El script prepara y verifica SQLite en un directorio temporal privado junto a la salida. En Linux publica el archivo completo con un enlace duro atómico, sin reemplazar nada: si la salida ya existe o aparece mientras se genera (incluso como enlace simbólico colgante), se rechaza. Usa un sistema de archivos local que admita enlaces duros.

El script lee el catálogo en cada ejecución y carga sus usuarios, amistades, listas privadas, reportes, mensajes y ocultamientos en el esquema normal de SQLite (versión 5). El JSON no incluye contraseñas, hashes, sesiones ni tokens. SWI-Prolog genera localmente un hash con una sal nueva por cuenta y por ejecución: los datos sociales se repiten, pero los archivos no son idénticos byte a byte.

No se abre ninguna base anterior ni buzón. La base nueva queda con permisos `0600`.
