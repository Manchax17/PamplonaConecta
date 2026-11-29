# Pamplona Conecta: perfiles, amistades y recomendaciones

Inicia sesión para buscar personas, ver perfiles y enviar solicitudes de amistad. SWI-Prolog sirve la página y la API en el mismo origen y guarda cuentas, sesiones y amistades en SQLite.

## Probar la demo

Necesitas SWI-Prolog y el ejecutable `sqlite3` (3.38 o posterior). Desde la raíz del proyecto:

```bash
sqlite3 -bail backend/demo.sqlite < backend/demo.sql
swipl -q -s backend/servidor.pl -- 8093 backend/demo.sqlite --demo
```

1. Ejecuta el primer comando **solo para crear una base de demostración nueva**; si ya tienes una base con los datos de ejemplo, usa su ruta en el segundo comando.
2. Abre <http://127.0.0.1:8093/> e inicia sesión como `maria@unipamplona.edu.co` con `PamplonaDemo2026!`.
3. Abre **2 amigos en común** en la tarjeta de Carlos Gómez: aparecen Ana Torres y Luis Mendoza. También puedes buscar a Carlos por nombre o programa.
4. Abre **Ver perfil → Conectar**. La amistad aún no existe. Cierra sesión y entra como `carlos@unipamplona.edu.co` con la misma contraseña de demostración. En **Solicitudes recibidas**, pulsa **Aceptar** para confirmar la amistad.

En **Mi perfil** puedes editar tu biografía y dejar de mostrar tu lista de amigos. La biografía y el programa siguen visibles a otras personas con sesión iniciada. Cada persona puede ver sus propios enlaces; para un tercero, un enlace solo es visible si ambas personas publican su lista. El detalle y el recuento de amigos en común usan únicamente enlaces visibles.

`--demo` añade credenciales conocidas a los usuarios de ejemplo que ya están en la base, sin reemplazar cuentas existentes. Úsalo solo con una base de demostración separada. Para una base nueva sin esos usuarios, ejecuta `sqlite3 -bail backend/local.sqlite < backend/esquema.sql` e inicia el servidor con `swipl -q -s backend/servidor.pl -- 8093 backend/local.sqlite` (sin `--demo`). Abre **Crear cuenta** y luego inicia sesión con esa cuenta. El arranque normal no instala credenciales de demostración.

El servidor escucha solo en la máquina local. Si el puerto 8093 está ocupado, cambia el puerto en el comando y en la URL. No abras `index.html` directamente.

## Recuperar una contraseña en la demo

1. Desde **Iniciar sesión**, abre **¿Olvidaste tu contraseña?** e ingresa el correo de tu cuenta de prueba. No se envía correo real.
2. En una terminal local y privada, consulta el buzón SQLite separado. Usa la misma ruta de base de datos y el mismo puerto con los que iniciaste el servidor:

   ```bash
   sqlite3 -readonly backend/demo.sqlite.correo.sqlite "SELECT correo, 'http://127.0.0.1:8093/restablecer#token=' || token AS enlace FROM mensajes WHERE expira > unixepoch();"
   ```

3. Abre el enlace de tu cuenta en el navegador, confirma la contraseña nueva y vuelve a iniciar sesión.

Cada enlace vence tras 15 minutos y se usa una sola vez. Pedir otro enlace invalida el anterior; completar el cambio cierra todas las sesiones de esa cuenta. Usa `--demo` solo en una base de prueba dentro de un directorio bajo tu control. No publiques ni compartas el buzón ni su salida: contiene enlaces activos y no se sirve por HTTP. Sin `--demo` la recuperación está deshabilitada y no se abre el buzón.

El buzón se crea con permisos `0600` (solo lectura y escritura para su propietario). Si ya existe y no es un archivo regular con esos permisos, el modo demo no arranca. Revisa la ruta del buzón: no debe ser un enlace simbólico.

## Contrato de la API

| Petición | Resultado |
| --- | --- |
| `POST /api/autenticacion/registro` | Recibe `nombre`, `programa`, `correo` y `clave`; devuelve `usuario_id` sin iniciar sesión. |
| `POST /api/autenticacion/ingreso` | Recibe `correo` y `clave`; devuelve `usuario` y `prueba_sesion`, y crea una cookie de sesión HttpOnly y SameSite=Strict. |
| `GET /api/autenticacion/sesion` | Devuelve el `usuario` de la sesión o un 401. |
| `GET /api/recomendaciones` | Devuelve `usuario` y `recomendaciones` con el detalle de amigos en común visibles. |
| `GET /api/personas?q=…` | Devuelve hasta 25 `personas` distintas de quien consulta, por nombre o programa (1–120 caracteres). Cada resultado contiene solo `id`, `nombre` y `programa`. |
| `GET /api/perfil?id=…` | Devuelve `perfil` con la biografía, el programa, los amigos visibles y el estado de la conexión. No incluye correo; la lista privada ajena se devuelve vacía. |
| `POST /api/perfil/editar` | Recibe `biografia` (hasta 500 caracteres) y `amigos_publicos` (booleano). Solo modifica el perfil de la sesión. |
| `GET /api/solicitudes` | Devuelve las `solicitudes` pendientes recibidas, con su `id` y un resumen del `remitente`. |
| `POST /api/solicitudes/enviar` | Recibe `destinatario_id`. Devuelve 201 con `solicitud_id`, o 409 si ya hay amistad o una solicitud en cualquier sentido. |
| `POST /api/solicitudes/aceptar` | Recibe `solicitud_id`. Solo el destinatario puede confirmar la amistad. Si no tiene esa solicitud pendiente, responde 404. |
| `POST /api/autenticacion/salir` | Recibe `{}`, revoca la sesión y borra la cookie. |
| `POST /api/autenticacion/recuperar` | En modo demo recibe `correo` y responde 202 con el mismo `mensaje` para direcciones válidas registradas o no. No devuelve el enlace. |
| `POST /api/autenticacion/restablecer` | En modo demo recibe `token` y `clave`; devuelve `mensaje` al cambiarla o un 400 si el enlace o la clave son inválidos. |

Las dos operaciones de recuperación responden 503 sin `--demo`. Las rutas sociales requieren sesión; sin ella responden 401.

Para usar o revocar una sesión se necesitan tanto la cookie como la cabecera `X-Pamplona-Session` con `prueba_sesion`. El navegador guarda la prueba solo en el almacenamiento del origen (incluido el puerto). Todos los POST requieren JSON y `X-Pamplona-Request: 1`; no se habilita CORS. SQLite solo guarda hashes de las contraseñas y del par de credenciales de sesión; las sesiones vencen a las ocho horas.

La migración aditiva al esquema v3 no reemplaza usuarios ni amistades previas. Sin un ajuste explícito, la lista de amigos es pública para las personas con sesión iniciada. Si el esquema ya está actualizado, el arranque normal sin `--demo` solo comprueba su versión en modo de lectura.

## Verificar

```bash
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s pruebas -v
node --check frontend/src/cliente_api.js
node --check frontend/src/social.js
```

Las pruebas levantan SWI-Prolog con SQLite temporal y verifican cuentas, recuperación local, privacidad y aceptación de solicitudes sin reiniciar el servidor. El detalle de amigos en común es una explicación social, no un árbol SLD.
