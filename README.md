# Pamplona Conecta: cuentas y recomendaciones

Crea una cuenta o entra con una cuenta de demostración. SWI-Prolog sirve la página y la API en el mismo origen, mantiene las sesiones en SQLite y explica las recomendaciones mediante los amigos en común.

## Probar la demo

Necesitas SWI-Prolog y el ejecutable `sqlite3` (3.38 o posterior). Desde la raíz del proyecto:

```bash
sqlite3 -bail backend/demo.sqlite < backend/demo.sql
swipl -q -s backend/servidor.pl -- 8093 backend/demo.sqlite --demo
```

1. Ejecuta el primer comando **solo para crear una base de demostración nueva**; si ya tienes una base con los datos de ejemplo, usa su ruta en el segundo comando.
2. Abre <http://127.0.0.1:8093/> e inicia sesión como `maria@unipamplona.edu.co` con `PamplonaDemo2026!`.
3. Despliega **2 amigos en común** en la tarjeta de Carlos Gómez: aparecen Ana Torres y Luis Mendoza. Cierra sesión para volver a la pantalla de acceso.

`--demo` añade credenciales conocidas a los usuarios de ejemplo que ya están en la base, sin reemplazar cuentas existentes. Úsalo solo con una base de demostración separada. Para una base nueva sin esos usuarios, ejecuta `sqlite3 -bail backend/local.sqlite < backend/esquema.sql` e inicia el servidor con `swipl -q -s backend/servidor.pl -- 8093 backend/local.sqlite` (sin `--demo`). Abre **Crear cuenta** y luego inicia sesión con esa cuenta. El arranque normal no instala credenciales de demostración.

El servidor escucha solo en la máquina local. Si el puerto 8093 está ocupado, cambia el puerto en el comando y en la URL. No abras `index.html` directamente.

## Contrato de la API

| Petición | Resultado |
| --- | --- |
| `POST /api/autenticacion/registro` | Recibe `nombre`, `programa`, `correo` y `clave`; devuelve `usuario_id` sin iniciar sesión. |
| `POST /api/autenticacion/ingreso` | Recibe `correo` y `clave`; devuelve `usuario` y `prueba_sesion`, y crea una cookie de sesión HttpOnly y SameSite=Strict. |
| `GET /api/autenticacion/sesion` | Devuelve el `usuario` de la sesión o un 401. |
| `GET /api/recomendaciones` | Devuelve `usuario` y `recomendaciones` para la sesión activa o un 401. |
| `POST /api/autenticacion/salir` | Recibe `{}`, revoca la sesión y borra la cookie. |

Para usar o revocar una sesión se necesitan tanto la cookie como la cabecera `X-Pamplona-Session` con `prueba_sesion`. El navegador guarda la prueba solo en el almacenamiento del origen (incluido el puerto). Todos los POST requieren JSON y `X-Pamplona-Request: 1`; no se habilita CORS. SQLite solo guarda hashes de las contraseñas y del par de credenciales de sesión; las sesiones vencen a las ocho horas.

La migración del esquema no reemplaza usuarios ni amistades previas. Si el esquema ya está actualizado, el arranque normal sin `--demo` solo comprueba su versión en modo de lectura.

## Verificar

```bash
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s pruebas -v
node --check frontend/src/cliente_api.js
```

Las pruebas levantan SWI-Prolog con SQLite temporal y verifican registro, acceso, sesión, salida y el efecto de una amistad nueva sin reiniciar el servidor. El detalle de amigos en común es una explicación social, no un árbol SLD.
