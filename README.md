# Pamplona Conecta: mensajes, perfiles y amistades

Inicia sesión para enviar mensajes, buscar personas y confirmar amistades. SWI-Prolog sirve la página y la API en el mismo origen; SQLite conserva los mensajes, las cuentas y las conexiones.

## Inicio rápido: probar la aplicación con el catálogo ficticio

Necesitas Python 3, SWI-Prolog y el ejecutable `sqlite3` (3.38 o posterior). Desde la raíz del proyecto, crea una base nueva y arranca la aplicación normal:

```bash
base="$(mktemp -d)/red.sqlite"
python3 scripts/poblar_red.py --salida "$base" &&
  swipl -q -s backend/servidor.pl -- 8094 "$base"
```

Abre <http://127.0.0.1:8094/> y entra como `maria@unipamplona.edu.co` con la contraseña ficticia `PamplonaDemo2026!`. El [guion para el profesor](docs/demo-profesor.md) describe las 100 cuentas, las recomendaciones de Carlos y Vera, y las bandejas de mensajes. No se necesita `--demo` ni `--inspector` para usar la aplicación normal.

## Probar la demo pequeña con recuperación local

Desde la raíz del proyecto:

```bash
sqlite3 -bail backend/demo.sqlite < backend/demo.sql
swipl -q -s backend/servidor.pl -- 8093 backend/demo.sqlite --demo
```

1. Ejecuta el primer comando **solo para crear una base de demostración nueva**; si ya tienes una base con los datos de ejemplo, usa su ruta en el segundo comando.
2. Abre <http://127.0.0.1:8093/> e inicia sesión como `maria@unipamplona.edu.co` con `PamplonaDemo2026!`.
3. Abre **2 amigos en común** en la tarjeta de Carlos Gómez: aparecen Ana Torres y Luis Mendoza. También puedes buscar a Carlos por nombre o programa.
4. Abre **Ver perfil → Conectar**. La amistad aún no existe. Cierra sesión y entra como `carlos@unipamplona.edu.co` con la misma contraseña de demostración. En **Solicitudes recibidas**, pulsa **Aceptar** para confirmar la amistad.

En **Mi perfil** puedes editar tu biografía y dejar de mostrar tu lista de amigos. La biografía y el programa siguen visibles a otras personas con sesión iniciada. Cada persona puede ver sus propios enlaces; para un tercero, un enlace solo es visible si ambas personas publican su lista. El detalle y el recuento de amigos en común usan únicamente enlaces visibles.

Las recomendaciones usan caminos visibles de dos o tres saltos. Las tarjetas de **Red extendida** explican la conexión sin ofrecer un recuento ni un detalle de amigos en común. Puedes abrir el perfil y conectar como con cualquier otra recomendación. El [catálogo ficticio](docs/demo-profesor.md) permite probar ambos tipos de tarjeta.

`--demo` añade credenciales conocidas a los usuarios de ejemplo que ya están en la base, sin reemplazar cuentas existentes. Úsalo solo con una base de demostración separada. Para una base nueva sin esos usuarios, ejecuta `sqlite3 -bail backend/local.sqlite < backend/esquema.sql` e inicia el servidor con `swipl -q -s backend/servidor.pl -- 8093 backend/local.sqlite` (sin `--demo`). Abre **Crear cuenta** y luego inicia sesión con esa cuenta. El arranque normal no instala credenciales de demostración.

El servidor escucha solo en la máquina local. Si el puerto 8093 está ocupado, cambia el puerto en el comando y en la URL. No abras `index.html` directamente.

## Enviar y leer mensajes

1. Busca a alguien por su nombre. Abre **Ver perfil → Enviar mensaje** y escribe el primer mensaje.
2. Vuelve a **Mis mensajes** para abrir la conversación desde **Mensajes** o **SPAM**. Puedes filtrar por contacto y usar **Ver mensajes anteriores** para ampliar el historial.
3. Pulsa **Actualizar mensajes** para ver nuevos mensajes o cambios de bandeja. La demo no inserta conversaciones de ejemplo: envía un mensaje y entra con la cuenta destinataria para leerlo.

Solo pasa a **SPAM** una conversación en la que recibiste al menos un mensaje de una cuenta restringida que no es tu amiga. Una conversación solo saliente o entre amigos permanece en **Mensajes**. El quinto reporte de una cuenta distinta puede mover un hilo a **SPAM**; aceptar la amistad lo devuelve a **Mensajes** sin tocar el historial. El aviso no revela quién reportó ni el contenido de los reportes.

## Reportar u ocultar a una persona

Abre **Ver perfil → Reportar usuario**, elige un motivo y, si quieres, escribe un comentario. Puedes reportar a cada persona una sola vez. Los reportes, sus motivos y los nombres de quienes reportan son confidenciales: la API no publica esos datos.

**No deseo ver a esta persona** la quita solo de tus recomendaciones y no genera un reporte. Un reporte también quita a esa persona de tus recomendaciones. Con cinco reportes de cuentas distintas, el perfil deja de recomendarse a todos, pero sigue en la búsqueda y muestra un aviso sin cifras. La persona titular ve su recuento y el aviso al iniciar sesión o recargar. Esta versión no incluye apelaciones.

## Recuperar una contraseña en la demo

1. Desde **Iniciar sesión**, abre **¿Olvidaste tu contraseña?** e ingresa el correo de tu cuenta de prueba. No se envía correo real.
2. En una terminal local y privada, consulta el buzón SQLite separado. Usa la misma ruta de base de datos y el mismo puerto con los que iniciaste el servidor:

   ```bash
   sqlite3 -readonly backend/demo.sqlite.correo.sqlite "SELECT correo, 'http://127.0.0.1:8093/restablecer#token=' || token AS enlace FROM mensajes WHERE expira > unixepoch();"
   ```

3. Abre el enlace de tu cuenta en el navegador, confirma la contraseña nueva y vuelve a iniciar sesión.

Cada enlace vence tras 15 minutos y se usa una sola vez. Pedir otro enlace invalida el anterior; completar el cambio cierra todas las sesiones de esa cuenta. Usa `--demo` solo en una base de prueba dentro de un directorio bajo tu control. No publiques ni compartas el buzón ni su salida: contiene enlaces activos y no se sirve por HTTP. Sin `--demo` la recuperación está deshabilitada y no se abre el buzón.

El buzón se crea con permisos `0600` (solo lectura y escritura para su propietario). Si ya existe y no es un archivo regular con esos permisos, el modo demo no arranca. Revisa la ruta del buzón: no debe ser un enlace simbólico.

## Ver la resolución SLD en una terminal

Para seguir la recomendación de Carlos (4) para María (1), crea una base de prueba aparte. No hace falta iniciar el servidor:

```bash
base="$(mktemp -d)/demo.sqlite"
sqlite3 -bail "$base" < backend/demo.sql &&
sqlite3 -bail "$base" < backend/esquema.sql &&
swipl -q -s backend/diagnostico_sld.pl -- "$base" 1 4
```

La traza resuelve solo las cláusulas de segundo grado de `motor_logico:sugerencia/4`, con las mismas reglas de visibilidad de aristas que la API. No busca rutas de tercer grado ni calcula puntajes. Muestra cláusulas, unificaciones, alternativas y fallos; en esta demo devuelve los puentes `2` y `3`. `member/2` y `dif/2` aparecen como primitivas; `SLDNF` marca la negación por fallo finito, separada de los pasos SLD positivos.

El diagnóstico abre SQLite en modo de lectura y solo muestra IDs. No consulta cuentas, recuperaciones ni mensajes. Tampoco evalúa los filtros posteriores de moderación u ocultamiento: una prueba lógica no garantiza que se muestre la tarjeta. La interfaz muestra una explicación social, no la traza técnica. El código de salida es `0` si termina (incluso sin recomendación), `2` si la ruta o los participantes son inválidos, `3` si se alcanza el límite de la traza y `1` si no puede leer el grafo o resolver la regla.

## Laboratorio ficticio en el navegador (opcional)

En otra terminal, genera una **base de prueba separada** y arranca sin `--demo`:

```bash
base_inspector="$(mktemp -d)/red-inspector.sqlite"
python3 scripts/poblar_red.py --salida "$base_inspector" &&
  swipl -q -s backend/servidor.pl -- 8095 "$base_inspector" --inspector
```

Inicia sesión en <http://127.0.0.1:8095/> con la cuenta ficticia anterior y abre directamente <http://127.0.0.1:8095/inspector>. Sin el modo optativo, la página, sus archivos y las rutas de diagnóstico devuelven 404; la app no enlaza el inspector. Sigue los [tres escenarios reproducibles](docs/demo-profesor.md#laboratorio-aparte-inspector-en-el-navegador) para contrastar el veredicto y puntaje con las pruebas SLD/SLDNF, simular y restablecer.

Los tres endpoints requieren cookie y cabecera `X-Pamplona-Session`. `GET /api/diagnostico/reglas` lista 100 usuarios ficticios y 24 reglas. `GET /api/diagnostico/arbol?espectador_id=1&candidato_id=4` separa traza y veredicto. `POST /api/diagnostico/simular` recibe esos mismos IDs en JSON más `hipoteticos` (`privados`, `restringidos`, `enlaces_extra`, `enlaces_eliminados`, todos listas) y exige también `X-Pamplona-Request: 1`. La sesión solo controla el acceso: ninguno de estos endpoints lee el grafo de la cuenta ni guarda hipótesis.

## Contrato de la API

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

Cada recomendación conserva `id`, `nombre`, `programa`, `amigos_en_comun` y `total_amigos_en_comun`. Agrega `afinidad`, `puntaje`, `mismo_programa`, `razon_social` y `grado` (la distancia visible mínima, 2 o 3). No devuelve rutas, enlaces privados ni información de los reportes. Consulta el [contrato del motor](docs/reglas-prolog.md) para ver los pesos y filtros.

Las dos operaciones de recuperación responden 503 sin `--demo`. Las rutas sociales requieren sesión; sin ella responden 401.

Para usar o revocar una sesión se necesitan tanto la cookie como la cabecera `X-Pamplona-Session` con `prueba_sesion`. El navegador guarda la prueba solo en el almacenamiento del origen (incluido el puerto). Todos los POST requieren JSON y `X-Pamplona-Request: 1`; no se habilita CORS. SQLite solo guarda hashes de las contraseñas y del par de credenciales de sesión; las sesiones vencen a las ocho horas.

La migración aditiva al esquema v5 crea la tabla de mensajes y conserva los datos de las versiones anteriores, incluida v4. Sin un ajuste explícito, la lista de amigos es pública para las personas con sesión iniciada. Si el esquema ya está actualizado, el arranque normal sin `--demo` solo comprueba su versión en modo de lectura.

## Verificar

```bash
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s pruebas -v
node --check frontend/src/cliente_api.js
node --check frontend/src/social.js
node --check frontend/src/moderacion.js
node --check frontend/src/mensajes.js
node --check frontend/src/inspector.js
node --test --test-reporter=dot pruebas/probar_*.mjs
swipl -q -g run_tests -t halt -s pruebas/reglas_sociales.pl
```

Las pruebas levantan SWI-Prolog con SQLite temporal y verifican cuentas, recuperación local, solicitudes, recomendaciones, privacidad y reclasificación de mensajes. También ejecutan el diagnóstico por terminal. Las pruebas de DOM cubren las tarjetas, las pestañas y los cambios de sesión durante consultas y envíos.
