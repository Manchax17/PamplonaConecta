# Pamplona Conecta: mensajes, perfiles y amistades

Pamplona Conecta permite iniciar sesión, buscar personas, confirmar amistades y enviar mensajes. SWI-Prolog sirve la página y la API en el mismo origen. Los datos se guardan en una instantánea nativa de Prolog; no se necesita instalar un motor SQL ni traer una base existente.

Para entender cómo arranca el servidor, cómo se atiende una petición y dónde se guardan los datos, consulta la [guía de arquitectura (PDF)](docs/Pamplona_Conecta_Arquitectura.pdf).

## Inicio rápido: arrancar con 100 cuentas de prueba

Usa Linux con SWI-Prolog (`swipl`), GNU `sync` en un `PATH` de confianza y un sistema de archivos local que admita enlaces duros. En Windows, para probar la app desde WSL, ejecuta los comandos en la terminal de la distribución Linux y guarda la base dentro de WSL, no en `/mnt/c`. Windows nativo no está verificado.

Para el arranque automático, desde la raíz ejecuta `./iniciar-demo.sh` (o `./iniciar-demo.sh 8095` para elegir otro puerto). Si el puerto elegido está ocupado, intenta una sola vez con un puerto libre elegido por el sistema, usando la misma base. Tras iniciar, intenta abrir la URL local con `xdg-open` o `wslview`; si no puede, ábrela manualmente. El proceso que abre el navegador se independiza del servidor: `Ctrl+C` detiene el servidor, no cierra el navegador ni cancela una apertura pendiente. Muestra la URL efectiva, las credenciales ficticias y la ruta de la base; termina con `Ctrl+C`. Cada ejecución crea una demo independiente en un directorio temporal privado, sin reemplazar tu base. También puedes ejecutar el script por su ruta desde otro directorio. Los comandos manuales siguen disponibles:

1. Abre una terminal en la raíz de `pamplona-conecta`, donde están `backend/`, `frontend/` y `scripts/`. Ejecuta:

   ```bash
   base="$(mktemp -d)/red.db" &&
     swipl -q -s scripts/poblar_red.pl -- --salida "$base" &&
     swipl -q -s backend/servidor.pl -- 8094 "$base"
   ```

   `poblar_red.pl` genera una base nueva con el catálogo ficticio e imprime la ruta. El servidor abre ese mismo archivo. Aunque termina en `.db`, su formato es Prolog. No agregues `--demo` ni `--inspector` para este arranque.
2. Cuando aparezca la URL en la terminal, abre <http://127.0.0.1:8094/> en tu navegador. No abras `frontend/index.html` directamente. Entra con `maria@unipamplona.edu.co` y la contraseña ficticia `PamplonaDemo2026!`.
3. En **Personas que quizás conozcas**, abre **2 amigos en común** en la tarjeta de Carlos Gómez. Deben aparecer **Ana Torres y Luis Mendoza**. El [guion para el profesor](docs/demo-profesor.md) incluye más casos de recomendaciones, privacidad y mensajes.

Deja el servidor abierto mientras uses la app y detenlo con `Ctrl+C`. Si el puerto está ocupado, cambia `8094` tanto en el comando como en la URL. Para conservar los cambios al reiniciar, guarda la ruta de la base y vuelve a ejecutar solo el comando del servidor con esa ruta. Repetir el bloque completo genera otra base desde cero.

### De dónde salen las credenciales de prueba

El correo de María viene de [`datos/catalogo-social.json`](datos/catalogo-social.json). [`backend/semillas.pl`](backend/semillas.pl) define la contraseña ficticia y guarda únicamente su hash en la base generada. El [cliente web](frontend/src/cliente_api.js) envía los datos del formulario a `POST /api/autenticacion/ingreso`; el [backend](backend/autenticacion.pl) verifica la contraseña. El frontend no lee la base ni recibe el hash.

## Probar la demo pequeña con recuperación local

Desde la raíz del proyecto:

```bash
base_demo="$(mktemp -d)/demo.db"
swipl -q -s backend/servidor.pl -- 8093 "$base_demo" --demo
```

1. Usa una ruta nueva para esta prueba. Si quieres conservar los cambios de esta demo tras reiniciar, vuelve a usar esa misma ruta nativa.
2. Abre <http://127.0.0.1:8093/> e inicia sesión como `maria@unipamplona.edu.co` con `PamplonaDemo2026!`.
3. Abre **2 amigos en común** en la tarjeta de Carlos Gómez: aparecen Ana Torres y Luis Mendoza. También puedes buscar a Carlos por nombre o programa.
4. Abre **Ver perfil → Conectar**. La amistad aún no existe. Cierra sesión y entra como `carlos@unipamplona.edu.co` con la misma contraseña de demostración. En **Solicitudes recibidas**, pulsa **Aceptar** para confirmar la amistad.

En **Mi perfil** puedes editar tu biografía y dejar de mostrar tu lista de amigos. La biografía y el programa siguen visibles a otras personas con sesión iniciada. Cada persona puede ver sus propios enlaces; para un tercero, un enlace solo es visible si ambas personas publican su lista. El detalle y el recuento de amigos en común usan únicamente enlaces visibles.

Las recomendaciones usan caminos visibles de dos o tres saltos. Las tarjetas de **Red extendida** explican la conexión sin ofrecer un recuento ni un detalle de amigos en común. Puedes abrir el perfil y conectar como con cualquier otra recomendación. El [catálogo ficticio](docs/demo-profesor.md) permite probar ambos tipos de tarjeta.

`--demo` habilita la recuperación local y, si la base está vacía, instala el grafo pequeño de cinco usuarios con credenciales de prueba. No reemplaza cuentas existentes. Úsalo solo en una base de demostración separada; no se combina con `--inspector`. Para empezar sin datos de ejemplo, usa una ruta nueva y ejecuta `swipl -q -s backend/servidor.pl -- 8093 "$base"` sin opciones. Abre **Crear cuenta** y luego inicia sesión con esa cuenta.

El servidor escucha solo en la máquina local. Si el puerto 8093 está ocupado, cambia el puerto en el comando y en la URL. No abras `index.html` directamente.

## Enviar y leer mensajes

1. Busca a alguien por su nombre. Abre **Ver perfil → Enviar mensaje** y escribe el primer mensaje.
2. Vuelve a **Mis mensajes** para abrir la conversación desde **Mensajes** o **SPAM**. Puedes filtrar por contacto y usar **Ver mensajes anteriores** para ampliar el historial.
3. Pulsa **Actualizar mensajes** para ver nuevos mensajes o cambios de bandeja. El catálogo de 100 cuentas incluye conversaciones de ejemplo; en la demo pequeña (`--demo`), envía un mensaje y entra con la cuenta destinataria para leerlo.

Solo pasa a **SPAM** una conversación en la que recibiste al menos un mensaje de una cuenta restringida que no es tu amiga. Una conversación solo saliente o entre amigos permanece en **Mensajes**. El quinto reporte de una cuenta distinta puede mover un hilo a **SPAM**; aceptar la amistad lo devuelve a **Mensajes** sin tocar el historial. El aviso no revela quién reportó ni el contenido de los reportes.

## Reportar u ocultar a una persona

Abre **Ver perfil → Reportar usuario**, elige un motivo y, si quieres, escribe un comentario. Puedes reportar a cada persona una sola vez. Los reportes, sus motivos y los nombres de quienes reportan son confidenciales: la API no publica esos datos.

**No deseo ver a esta persona** la quita solo de tus recomendaciones y no genera un reporte. Un reporte también quita a esa persona de tus recomendaciones. Con cinco reportes de cuentas distintas, el perfil deja de recomendarse a todos, pero sigue en la búsqueda y muestra un aviso sin cifras. La persona titular ve su recuento y el aviso al iniciar sesión o recargar. Esta versión no incluye apelaciones.

## Recuperar una contraseña en la demo

1. Desde **Iniciar sesión**, abre **¿Olvidaste tu contraseña?** e ingresa el correo de tu cuenta de prueba. No se envía correo real.
2. En otra terminal local y privada, usa la ruta exacta de la base de la demo y consulta el token vigente de tu cuenta:

   ```bash
   swipl -q -s scripts/leer_buzon.pl -- "$base_demo" maria@unipamplona.edu.co
   ```

   El comando devuelve solo el token por stdout; si no hay uno vigente, sale con código 1. Usa la ruta de la demo aunque no hayas definido `base_demo` en esta terminal.
3. Abre `http://127.0.0.1:8093/restablecer#token=TOKEN` sustituyendo `TOKEN` por la salida anterior y usando el puerto de la demo. Confirma la contraseña nueva y vuelve a iniciar sesión.

Cada enlace vence tras 15 minutos y se usa una sola vez. Pedir otro enlace invalida el anterior; completar el cambio cierra todas las sesiones de esa cuenta. El buzón es parte de la instantánea de prueba, no un archivo separado ni un recurso HTTP. No compartas la base ni los tokens. Sin `--demo` la recuperación está deshabilitada.

## Ver la resolución SLD en una terminal

Para seguir la recomendación de Carlos (4) para María (1), crea una base de prueba aparte. No hace falta iniciar el servidor:

```bash
base="$(mktemp -d)/red.db"
swipl -q -s scripts/poblar_red.pl -- --salida "$base" &&
swipl -q -s backend/diagnostico_sld.pl -- "$base" 1 4
```

La traza resuelve solo las cláusulas de segundo grado de `motor_logico:sugerencia/4`, con las mismas reglas de visibilidad de aristas que la API. No busca rutas de tercer grado ni calcula puntajes. Muestra cláusulas, unificaciones, alternativas y fallos; en esta demo devuelve los puentes `2` y `3`. `member/2` y `dif/2` aparecen como primitivas; `SLDNF` marca la negación por fallo finito, separada de los pasos SLD positivos.

El diagnóstico lee una instantánea sin adjuntar ni escribir la base, incluso mientras el servidor la usa. Solo proyecta el grafo y muestra IDs; no revela cuentas, recuperaciones ni mensajes. Tampoco evalúa los filtros posteriores de moderación u ocultamiento: una prueba lógica no garantiza que se muestre la tarjeta. La interfaz muestra una explicación social, no la traza técnica. El código de salida es `0` si termina (incluso sin recomendación), `2` si la ruta o los participantes son inválidos, `3` si se alcanza el límite de la traza y `1` si no puede leer el grafo o resolver la regla.

## Laboratorio ficticio en el navegador (opcional)

En otra terminal, genera una **base de prueba separada** y arranca sin `--demo`:

```bash
base_inspector="$(mktemp -d)/red-inspector.db"
swipl -q -s scripts/poblar_red.pl -- --salida "$base_inspector" &&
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

Para usar o revocar una sesión se necesitan tanto la cookie como la cabecera `X-Pamplona-Session` con `prueba_sesion`. El navegador guarda la prueba solo en el almacenamiento del origen (incluido el puerto). Todos los POST requieren JSON y `X-Pamplona-Request: 1`; no se habilita CORS. La base solo guarda hashes de las contraseñas y del par de credenciales de sesión; las sesiones vencen a las ocho horas.

Cada cambio aceptado publica una instantánea completa; los rechazos no avanzan los contadores. La base y el archivo hermano `*.persistencia.lock` usan permisos `0600`: usa un directorio privado, no uses alias por enlace y conserva el candado. Usa una ruta nativa nueva, no reutilices una base SQLite ni su buzón: no se importan, sobrescriben ni eliminan. Sin un ajuste explícito, la lista de amigos es pública para personas con sesión iniciada.

## Verificar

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
swipl -q -g run_tests -t halt -s pruebas/reglas_sociales.pl
python3 -B -m unittest discover -s pruebas -p 'test_*.py'
```

Ejecuta los comandos desde la raíz del proyecto. Las pruebas de Prolog y las pruebas HTTP de Python usan bases nativas temporales; no requieren datos locales preexistentes. Las pruebas de DOM verifican tarjetas, pestañas y cambios de sesión durante consultas y envíos.
