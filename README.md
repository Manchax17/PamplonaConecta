# Pamplona Conecta: demo de recomendaciones

Al abrir la página, el frontend le pide una recomendación a SWI-Prolog. Prolog lee el grafo de amistades de SQLite, deduce quiénes son amigos de amigos y devuelve en JSON los nombres que explican cada sugerencia.

## Ejecutar la demo

Necesitas SWI-Prolog y el ejecutable `sqlite3` (con opción `-json`, disponible desde SQLite 3.33). Desde `pamplona-conecta/`:

```bash
sqlite3 -bail backend/datos.sqlite < backend/demo.sql
swipl -q -s backend/servidor.pl -- 8093 backend/datos.sqlite
```

Ejecuta el primer comando solo para crear una base nueva; para volver a abrir la demo, basta con iniciar el servidor. Abre <http://127.0.0.1:8093/> y despliega **2 amigos en común** en la tarjeta de Carlos Gómez. Deben aparecer Ana Torres y Luis Mendoza. No abras `index.html` directamente: SWI-Prolog sirve tanto la página como la API desde el mismo origen.

Si SWI-Prolog dice `Address already in use`, otro servicio ya usa ese puerto. Cambia `8093` por un puerto libre en el comando y en la URL.

## Cómo viajan los datos

| Capa | Responsabilidad |
| --- | --- |
| `backend/demo.sql` | Crea los datos ficticios: usuarios y amistades confirmadas. |
| `backend/base_datos.pl` | Lee un grafo consistente por petición con una consulta SQLite de solo lectura. No mantiene una copia global de hechos. |
| `backend/motor_logico.pl` | Interpreta la amistad en ambos sentidos, deduce candidatos de segundo grado y descarta a la propia usuaria y a sus amigos directos. Agrupa los puentes sin repetir candidatos. |
| `backend/servidor.pl` | Sirve la página y responde a `GET /api/recomendaciones` con `usuario` y `recomendaciones`. |
| `frontend/src/cliente_api.js` | Consume ese JSON mediante `fetch` y muestra la explicación social. No calcula recomendaciones. |

Puedes consultar la misma respuesta sin navegador:

```bash
curl -fsS http://127.0.0.1:8093/api/recomendaciones
```

## Verificar

```bash
python3 -m unittest discover -s pruebas -v
```

Las pruebas levantan un servidor y una base SQLite temporal. Comprueban la página, el JSON de recomendaciones y que una amistad nueva cambia el resultado sin reiniciar Prolog.

## Alcance

La demo escucha solo en la máquina local y usa a María, una usuaria ficticia fija. Aún no implementa cuentas, chat, solicitudes de amistad, privacidad ni moderación. El detalle de amigos en común es una explicación social, **no** un árbol SLD; el diagnóstico técnico queda para la sustentación.
