# Pamplona Conecta

**Encuentra a tus compañeros de universidad y descubre qué te conecta con ellos.**

## Tu red universitaria, más allá de tu clase

Pamplona Conecta es una red académica para estudiantes que quieren ampliar su círculo. Crea una cuenta para buscar compañeros por nombre o programa, enviar y aceptar solicitudes de amistad y retomar conversaciones privadas desde su historial, con bandejas separadas de **Mensajes** y **SPAM**. Tú decides si compartes tu lista de amigos. También puedes quitar a alguien de tus sugerencias sin reportarlo o enviar un reporte confidencial. Un tutorial breve te guía por la interfaz.

La interfaz web en JavaScript se apoya en un servidor SWI-Prolog que guarda los datos en instantáneas nativas y calcula las recomendaciones mediante reglas. El motor busca conexiones a dos o tres saltos usando solo las amistades visibles para quien consulta. Cada sugerencia muestra los amigos en común que puedes ver o señala una conexión de red extendida, sin revelar vínculos privados.

## La aplicación en funcionamiento

Estas son capturas reales de la aplicación en ejecución con datos ficticios de demostración, no maquetas.

### Recomendaciones explicables

La sugerencia de Carlos Gómez explica por qué aparece: el detalle muestra a Ana Torres y Luis Mendoza como los dos amigos en común visibles.

![Detalle de la recomendación de Carlos Gómez con Ana Torres y Luis Mendoza como amigos en común visibles](docs/capturas/recomendaciones.png)

### Mensajes y SPAM

La bandeja principal de **Mis mensajes** muestra abierta la conversación privada con Ana.

![Bandeja principal de Mensajes con el hilo privado de Ana abierto](docs/capturas/mensajes.png)

En la pestaña **SPAM**, se ve el mensaje entrante de Bruno junto al aviso de que su cuenta está restringida.

![Hilo de Bruno en la bandeja SPAM con el mensaje recibido y el aviso de restricción](docs/capturas/spam.png)

### Inspector de Prolog (laboratorio opcional)

El inspector, separado de la interfaz habitual, muestra que se recomienda a Carlos con 24 puntos y cuatro rutas visibles.

![Inspector de Prolog con el resultado de la recomendación de Carlos, 24 puntos y cuatro rutas visibles](docs/capturas/inspector-prolog.png)

## Prueba la demo

Necesitas Linux o WSL, SWI-Prolog (`swipl`), GNU `sync` en un `PATH` de confianza y un sistema de archivos local que admita enlaces duros. En WSL, ejecuta los comandos dentro de la distribución Linux y guarda la base allí, no en `/mnt/c`. Windows nativo no está verificado.

1. Desde la raíz del repositorio, ejecuta `./iniciar-demo.sh`. El lanzador crea una base temporal con **100 cuentas ficticias** e intenta abrir la página local. Si no se abre, usa la URL que muestra la terminal.
2. Entra como `maria@unipamplona.edu.co` con la contraseña de prueba `PamplonaDemo2026!`. En **Personas que quizás conozcas**, pulsa **2 amigos en común** en la tarjeta de Carlos Gómez: aparecen **Ana Torres y Luis Mendoza**.
3. Abre **Mis mensajes** para comparar el hilo de Ana en **Mensajes** con el de Bruno en **SPAM**. Para consultar novedades, usa **Actualizar mensajes**: la bandeja no se actualiza en tiempo real.

Detén el servidor con `Ctrl+C`. El [guion de la demo](docs/demo-profesor.md) incluye más casos de privacidad, moderación y recomendaciones, entre ellos una conexión de tercer grado.

<details>
<summary>Elegir puerto, arrancar sin apertura automática o conservar la base</summary>

El lanzador también funciona por su ruta desde otro directorio. Puedes elegir puerto con `./iniciar-demo.sh 8095`. Si está ocupado, el script intenta una sola vez con un puerto libre asignado por el sistema y conserva la misma base. Muestra la URL efectiva, las credenciales ficticias y la ruta de la base. La apertura con `xdg-open` o `wslview` es independiente: `Ctrl+C` no cierra el navegador ni cancela una apertura pendiente.

Para arrancar sin apertura automática, ejecuta desde la raíz:

```bash
base="$(mktemp -d)/red.db" &&
  swipl -q -s scripts/poblar_red.pl -- --salida "$base" &&
  swipl -q -s backend/servidor.pl -- 8094 "$base"
```

Abre <http://127.0.0.1:8094/> solo cuando quieras usar la interfaz. Si el puerto está ocupado, cambia `8094` en el comando y en la URL. No abras `frontend/index.html` directamente ni añadas `--demo` o `--inspector` a este arranque.

`poblar_red.pl` genera una base nueva a partir del catálogo. Aunque el archivo termine en `.db`, contiene una instantánea Prolog. Tanto el lanzador como el bloque manual crean una base independiente cada vez; para conservar tus cambios, guarda la ruta que usaste y repite solo el comando del servidor con esa ruta.

El correo de María viene de [`datos/catalogo-social.json`](datos/catalogo-social.json). [`backend/semillas.pl`](backend/semillas.pl) define la contraseña de prueba y guarda únicamente su hash en la base generada. El [cliente web](frontend/src/cliente_api.js) envía el formulario a `POST /api/autenticacion/ingreso` y el [backend](backend/autenticacion.pl) verifica la contraseña. El frontend no lee la base ni recibe el hash.

</details>

## Cómo funciona

SWI-Prolog sirve la interfaz web y la API HTTP en el mismo origen, solo en la máquina local. Los datos se guardan en instantáneas nativas de Prolog, sin instalar un motor SQL ni importar una base. La [guía de arquitectura (PDF)](docs/Pamplona_Conecta_Arquitectura.pdf) sigue una petición desde el navegador hasta la persistencia; el [contrato del motor](docs/reglas-prolog.md) documenta cómo se calculan el puntaje y los filtros.

<details>
<summary>Reglas de privacidad, mensajería y moderación</summary>

- **Perfil y amistades.** En **Mi perfil** puedes editar tu biografía y ocultar tu lista de amigos; el programa y la biografía siguen visibles para otras personas con sesión iniciada. Cada persona puede ver sus vínculos propios. Para un tercero, una amistad solo es visible si ambas personas muestran su lista. **Ver perfil → Conectar** envía una solicitud: la amistad se confirma cuando quien la recibe pulsa **Aceptar**.
- **Recomendaciones.** El detalle y el recuento de amigos en común solo incluyen enlaces visibles. Las sugerencias de **Red extendida** explican la conexión de tercer grado sin ofrecer un recuento ni un detalle de amigos en común. Desde ambas tarjetas puedes abrir el perfil y conectar.
- **Mensajes.** Abre **Ver perfil → Enviar mensaje** para iniciar una conversación. En **Mis mensajes** puedes filtrar por contacto y pulsar **Ver mensajes anteriores** para ampliar el historial. Solo pasa a **SPAM** un hilo con al menos un mensaje entrante de una cuenta restringida que no es tu amiga. Los hilos solo salientes o entre amigos permanecen en **Mensajes**. El quinto reporte de una cuenta distinta puede mover un hilo a **SPAM**; confirmar la amistad lo devuelve a **Mensajes** sin alterar el historial.
- **Reportes y ocultamiento.** En **Ver perfil → Reportar usuario**, elige un motivo y, si quieres, añade un comentario. Solo puedes reportar una vez a cada persona. **No deseo ver a esta persona** solo la quita de tus sugerencias y no genera un reporte. Reportarla también la quita de tus sugerencias. Con cinco reportes de cuentas distintas, la cuenta deja de recomendarse a todos, pero sigue en la búsqueda con un aviso sin cifras. Solo la persona titular ve su recuento al iniciar sesión o recargar; la API no divulga quién reportó ni el contenido del reporte. No hay flujo de apelación.

</details>

## Verificar

Ejecuta las pruebas desde la raíz. Para comprobar las reglas de recomendación sin iniciar el servidor:

```bash
swipl -q -g run_tests -t halt -s pruebas/reglas_sociales.pl
```

<details>
<summary>Pruebas de persistencia, sesiones, frontend e integración HTTP</summary>

```bash
swipl -q -g run_tests -t halt -s pruebas/persistencia.pl
swipl -q -g run_tests -t halt -s pruebas/autenticacion_nativa.pl
swipl -q -g run_tests -t halt -s pruebas/social_nativo.pl
swipl -q -g run_tests -t halt -s pruebas/semillas.pl
node --check frontend/src/cliente_api.js
node --check frontend/src/social.js
node --check frontend/src/moderacion.js
node --check frontend/src/mensajes.js
node --check frontend/src/inspector.js
node --test --test-reporter=dot pruebas/probar_*.mjs
python3 -B -m unittest discover -s pruebas -p 'test_*.py'
```

Las pruebas de Prolog y las pruebas HTTP de Python usan bases nativas temporales; no necesitan datos locales preexistentes. Las pruebas de DOM (Node.js 22) cubren tarjetas, pestañas y cambios de sesión durante consultas y envíos.

</details>

## Referencia técnica

<details>
<summary>Demo pequeña y recuperación local de contraseña</summary>

Desde la raíz, genera una base separada:

```bash
base_demo="$(mktemp -d)/demo.db"
swipl -q -s backend/servidor.pl -- 8093 "$base_demo" --demo
```

`--demo` habilita la recuperación local e instala un grafo de cinco cuentas ficticias si la base está vacía; no reemplaza cuentas existentes ni se combina con `--inspector`. En <http://127.0.0.1:8093/>, entra como María con las credenciales de arriba. Para probar la amistad, envía una solicitud a Carlos y cambia a `carlos@unipamplona.edu.co`, con la misma contraseña ficticia; en **Solicitudes recibidas**, pulsa **Aceptar**. Para probar mensajes, envía uno y cambia a la cuenta destinataria para leerlo. Si el puerto está ocupado, cámbialo en el comando y en la URL. Para conservar los cambios, reinicia con la misma ruta en vez de generar otra.

**No se envía correo real.** Desde **¿Olvidaste tu contraseña?**, indica el correo de prueba. En otra terminal local y privada, define `base_demo` con la ruta exacta de la base que estás usando y consulta el buzón de demostración:

```bash
swipl -q -s scripts/leer_buzon.pl -- "$base_demo" maria@unipamplona.edu.co
```

El comando imprime solo el token; si no hay uno vigente, sale con código `1`. Sustituye `TOKEN` en `http://127.0.0.1:8093/restablecer#token=TOKEN` (usa el puerto de la demo), cambia la contraseña y vuelve a iniciar sesión. El enlace vence a los 15 minutos y solo se usa una vez. Pedir otro invalida el anterior; cambiar la contraseña cierra todas las sesiones de esa cuenta. El buzón está en la instantánea, no en un archivo separado ni en un recurso HTTP. No compartas la base ni los tokens.

Para empezar sin datos ficticios, define `base` como una ruta nativa nueva en un directorio privado y ejecuta `swipl -q -s backend/servidor.pl -- 8093 "$base"` sin opciones. Abre **Crear cuenta** y luego inicia sesión. Sin `--demo`, la recuperación está deshabilitada.

</details>

<details>
<summary>Traza SLD en terminal e inspector optativo en el navegador</summary>

**Terminal.** Para seguir la recomendación de Carlos (4) para María (1), crea una base de prueba aparte. No hace falta iniciar el servidor:

```bash
base="$(mktemp -d)/red.db"
swipl -q -s scripts/poblar_red.pl -- --salida "$base" &&
swipl -q -s backend/diagnostico_sld.pl -- "$base" 1 4
```

La traza lee la instantánea sin adjuntarla ni escribir en ella, incluso si un servidor la usa. Muestra cláusulas, unificaciones, alternativas y fallos con IDs: en este caso, los puentes `2` y `3`. Solo resuelve las cláusulas de segundo grado de `motor_logico:sugerencia/4` con las mismas reglas de visibilidad que la API; no calcula puntajes ni evalúa los filtros posteriores de moderación u ocultamiento. `member/2` y `dif/2` aparecen como primitivas; `SLDNF` identifica la negación por fallo finito. Una prueba lógica no garantiza que la tarjeta aparezca. Las tarjetas normales muestran una explicación social, no la traza técnica.

Códigos de salida: `0` si termina, incluso sin recomendación; `2` para una ruta o participantes inválidos; `3` si se alcanza el límite de la traza; `1` si no puede leer el grafo o resolver la regla.

**Navegador.** Genera una base ficticia separada y arranca sin `--demo`:

```bash
base_inspector="$(mktemp -d)/red-inspector.db"
swipl -q -s scripts/poblar_red.pl -- --salida "$base_inspector" &&
  swipl -q -s backend/servidor.pl -- 8095 "$base_inspector" --inspector
```

Inicia sesión en <http://127.0.0.1:8095/> con la cuenta ficticia anterior y abre <http://127.0.0.1:8095/inspector> en el mismo navegador. La app no enlaza el inspector; sin `--inspector`, su página, sus archivos y sus rutas de diagnóstico responden 404. Los [tres escenarios reproducibles](docs/demo-profesor.md#laboratorio-aparte-inspector-en-el-navegador) permiten contrastar el veredicto y el puntaje con las pruebas SLD/SLDNF, simular cambios y restablecerlos.

Los tres endpoints requieren cookie y cabecera `X-Pamplona-Session`. `GET /api/diagnostico/reglas` lista 100 usuarios ficticios y 24 reglas. `GET /api/diagnostico/arbol?espectador_id=1&candidato_id=4` separa traza y veredicto. `POST /api/diagnostico/simular` recibe esos mismos IDs en JSON más `hipoteticos` (`privados`, `restringidos`, `enlaces_extra`, `enlaces_eliminados`, todos listas) y exige también `X-Pamplona-Request: 1`. La sesión solo controla el acceso: ninguno de estos endpoints lee el grafo de la cuenta ni guarda hipótesis.

</details>

<details>
<summary>Contrato de la API, sesiones y persistencia</summary>

| Petición | Resultado |
| --- | --- |
| `POST /api/autenticacion/registro` | Recibe `nombre`, `programa`, `correo` y `clave`; devuelve `usuario_id` sin iniciar sesión. |
| `POST /api/autenticacion/ingreso` | Recibe `correo` y `clave`; devuelve `usuario` y `prueba_sesion`, y crea una cookie de sesión HttpOnly y SameSite=Strict. |
| `GET /api/autenticacion/sesion` | Devuelve el `usuario` de la sesión o un 401. Tanto esta ruta como `ingreso` incluyen `aviso_restriccion.total_reportes` solo si la cuenta autenticada está restringida. |
| `GET /api/recomendaciones` | Devuelve `usuario` de la sesión y `recomendaciones` de segundo y tercer grado, por puntaje descendente y luego ID ascendente. No acepta un espectador distinto. |
| `GET /api/personas?q=…` | Devuelve hasta 25 `personas` distintas de quien consulta, por nombre o programa (1–120 caracteres). Cada resultado contiene solo `id`, `nombre` y `programa`. |
| `GET /api/perfil?id=…` | Devuelve `perfil` con la biografía, el programa, los amigos visibles y el estado de la conexión. No incluye correo; la lista privada ajena se devuelve vacía. Solo los perfiles restringidos incluyen `restringido: true`. |
| `POST /api/perfil/editar` | Recibe `biografia` (hasta 500 caracteres) y `amigos_publicos` (booleano). Solo modifica el perfil de la sesión. |
| `GET /api/solicitudes` | Devuelve las `solicitudes` pendientes recibidas, con su `id` y un resumen del `remitente`. |
| `POST /api/solicitudes/enviar` | Recibe `destinatario_id`. Devuelve 201 con `solicitud_id`, o 409 si ya hay amistad o una solicitud en cualquier sentido. |
| `POST /api/solicitudes/aceptar` | Recibe `solicitud_id`. Solo el destinatario puede confirmar la amistad. Si no tiene esa solicitud pendiente, responde 404. |
| `POST /api/reportes` | Recibe `destinatario_id`, `motivo` (`perfil_falso`, `spam`, `acoso` u `otro`) y, opcionalmente, `comentario` (hasta 500 caracteres). Responde 201 o 409 por duplicado; no permite autorreportes. |
| `POST /api/ocultamientos` | Recibe `destinatario_id`. Responde 200 incluso si ya estaba oculto para la cuenta de la sesión. No añade reportes. |
| `GET /api/mensajes` | Devuelve `conversaciones` con la persona, el último texto y la `bandeja` (`principal` o `spam`), y `total_spam` (número de hilos, no de mensajes). No admite parámetros. |
| `GET /api/mensajes/hilo?id=…[&antes=…]` | Devuelve hasta 50 `mensajes` del hilo propio con esa persona, en orden cronológico, con `propio` y `enviado_en` (segundos Unix), la `persona`, la `bandeja` y `hay_anteriores`. Usa el ID del primer mensaje como cursor para pedir la página anterior. |
| `POST /api/mensajes/enviar` | Recibe solo `destinatario_id` y `texto` (1–1000 caracteres, no solo espacios). Devuelve 201 con `mensaje_id`; un destinatario que no existe da 404 y no se permiten mensajes a uno mismo. |
| `POST /api/autenticacion/salir` | Recibe `{}`, revoca la sesión y borra la cookie. |
| `POST /api/autenticacion/recuperar` | En modo demo recibe `correo` y responde 202 con el mismo `mensaje` para direcciones válidas registradas o no. No devuelve el enlace. |
| `POST /api/autenticacion/restablecer` | En modo demo recibe `token` y `clave`; devuelve `mensaje` al cambiarla o un 400 si el enlace o la clave son inválidos. |

Cada recomendación conserva `id`, `nombre`, `programa`, `amigos_en_comun` y `total_amigos_en_comun`. Agrega `afinidad`, `puntaje`, `mismo_programa`, `razon_social` y `grado` (la distancia visible mínima, 2 o 3). No devuelve rutas, enlaces privados ni información de los reportes.

Las dos operaciones de recuperación responden 503 sin `--demo`. Las rutas sociales requieren sesión; sin ella responden 401.

Para usar o revocar una sesión se necesitan tanto la cookie como la cabecera `X-Pamplona-Session` con `prueba_sesion`. El navegador guarda la prueba solo en el almacenamiento del origen (incluido el puerto). Todos los POST requieren JSON y `X-Pamplona-Request: 1`; no se habilita CORS. La base guarda hashes, no las contraseñas ni el par de credenciales de sesión en claro. Las sesiones vencen a las ocho horas.

Cada cambio aceptado publica una instantánea completa; los rechazos no avanzan los contadores. La base y el archivo hermano `*.persistencia.lock` usan permisos `0600`: usa un directorio privado, no uses alias por enlace y conserva el candado. Usa una ruta nativa nueva, no reutilices una base SQLite ni su buzón: no se importan, sobrescriben ni eliminan. De forma predeterminada, la lista de amigos es pública para personas con sesión iniciada.

</details>
