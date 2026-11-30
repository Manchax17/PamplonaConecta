import json
import socket
import sqlite3
import subprocess
import tempfile
import time
import unittest
from contextlib import ExitStack, closing
from http.cookiejar import CookieJar
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.request import HTTPCookieProcessor, Request, build_opener, urlopen


RAIZ = Path(__file__).resolve().parents[1]


class Integracion(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        temporal = tempfile.TemporaryDirectory()
        cls.addClassCleanup(temporal.cleanup)
        cls.base = Path(temporal.name) / "demo.sqlite"
        cls.crear_demo(cls.base)
        cls.url = cls.iniciar(cls.base, cls.addClassCleanup, "--demo")

    @staticmethod
    def crear_demo(base):
        subprocess.run(["sqlite3", "-bail", str(base)],
                       input=(RAIZ / "backend" / "demo.sql").read_text(), text=True, check=True)

    @classmethod
    def iniciar(cls, base, cleanup, *opciones):
        with socket.socket() as socket_puerto:
            socket_puerto.bind(("127.0.0.1", 0))
            puerto = socket_puerto.getsockname()[1]
        url = f"http://127.0.0.1:{puerto}"
        with (base.parent / f"servidor-{puerto}.log").open("w+") as log:
            proceso = subprocess.Popen(
                ["swipl", "-q", "-s", str(RAIZ / "backend" / "servidor.pl"),
                 "--", str(puerto), str(base), *opciones],
                stdout=log,
                stderr=log,
                cwd=base.parent,
            )
            cleanup(cls.detener, proceso)
            limite = time.monotonic() + 5
            while time.monotonic() < limite and proceso.poll() is None:
                try:
                    with urlopen(url + "/", timeout=0.2):
                        return url
                except URLError:
                    time.sleep(0.05)
            log.seek(0)
            raise RuntimeError(f"El servidor no inició (salida: {proceso.poll()}):\n{log.read()}")

    @staticmethod
    def detener(proceso):
        proceso.terminate()
        try:
            proceso.wait(timeout=3)
        except subprocess.TimeoutExpired:
            proceso.kill()
            proceso.wait()

    def leer(self, ruta):
        with urlopen(self.url + ruta, timeout=2) as respuesta:
            self.assertEqual(respuesta.status, 200)
            return respuesta.headers.get_content_type(), respuesta.read().decode()

    def api(self, ruta, datos=None, cliente=None, cabecera=True, tipo="application/json", usar_prueba=True):
        cliente = cliente or self.cliente
        headers = {"Content-Type": tipo}
        if cabecera:
            headers["X-Pamplona-Request"] = "1"
        if usar_prueba and (prueba := self.pruebas_sesion.get(self.url)):
            headers["X-Pamplona-Session"] = prueba
        request = Request(self.url + "/api/" + ruta,
                          None if datos is None else json.dumps(datos).encode(), headers)
        try:
            respuesta = cliente.open(request, timeout=3)
        except HTTPError as error:
            respuesta = error
        with respuesta:
            self.assertEqual(respuesta.headers.get_content_type(), "application/json")
            return respuesta.status, json.load(respuesta), respuesta.headers

    def setUp(self):
        self.cliente = build_opener(HTTPCookieProcessor(CookieJar()))
        self.pruebas_sesion = {}

    def ingresar(self, correo="maria@unipamplona.edu.co", clave="PamplonaDemo2026!", cliente=None):
        respuesta = self.api("autenticacion/ingreso", {"correo": correo, "clave": clave}, cliente)
        if respuesta[0] == 200 and "prueba_sesion" in respuesta[1]:
            self.pruebas_sesion[self.url] = respuesta[1]["prueba_sesion"]
        return respuesta

    def test_sesion_requiere_cookie_y_prueba_del_origen(self):
        estado, cuerpo, headers = self.ingresar()
        self.assertEqual(estado, 200)
        sin_sesion = (401, {"error": "Inicia sesión para continuar."})
        ruta = "autenticacion/sesion"
        self.assertEqual(self.api(ruta, usar_prueba=False)[:2], sin_sesion)
        prueba = cuerpo["prueba_sesion"]
        self.assertRegex(prueba, r"\A[0-9a-f]{64}\Z")
        self.assertNotEqual(prueba, headers["Set-Cookie"].split(";", 1)[0].split("=", 1)[1])
        self.assertEqual(self.api(ruta, cliente=build_opener())[:2], sin_sesion)
        self.assertEqual(self.api(ruta)[:2], (200, {"usuario": cuerpo["usuario"]}))

    def test_reinicio_normal_lee_esquema_vigente_con_escritura_reservada(self):
        with tempfile.TemporaryDirectory() as temporal, ExitStack() as salida:
            base = Path(temporal) / "demo.sqlite"
            self.crear_demo(base)
            with ExitStack() as arranque:
                self.iniciar(base, arranque.callback, "--demo")
            with closing(sqlite3.connect(base)) as bloqueo:
                bloqueo.execute("BEGIN IMMEDIATE")
                self.url = self.iniciar(base, salida.callback)
                self.assertEqual(self.leer("/")[0], "text/html")
                self.assertEqual(self.ingresar(clave="clave incorrecta")[:2],
                                 (401, {"error": "Correo o contraseña incorrectos."}))

    def recomendaciones(self):
        estado, datos, _ = self.api("recomendaciones")
        self.assertEqual(estado, 200)
        return datos

    def test_frontend_servido_desde_el_mismo_origen(self):
        tipo, html = self.leer("/")
        self.assertEqual(tipo, "text/html")
        self.assertIn('src="/src/cliente_api.js"', html)
        self.assertIn('href="/estilos.css?v=2"', html)
        _, social = self.leer("/src/social.js")
        self.assertIn('"recomendaciones"', social)
        self.assertIn('id="form-ingreso"', html)
        self.assertIn('id="form-registro"', html)
        tipo_css, css = self.leer("/estilos.css?v=2")
        self.assertEqual(tipo_css, "text/css")
        self.assertEqual(self.leer("/estilos.css"), (tipo_css, css))

    def test_prolog_recomienda_amigos_de_amigos_con_sus_puentes(self):
        self.assertEqual(self.ingresar()[0], 200)
        self.assertEqual(self.recomendaciones(), {
            "usuario": {"id": 1, "nombre": "María Fernández"},
            "recomendaciones": [{
                "id": 4,
                "nombre": "Carlos Gómez",
                "programa": "Ingeniería de Sistemas",
                "total_amigos_en_comun": 2,
                "afinidad": "alta",
                "puntaje": 24,
                "mismo_programa": True,
                "grado": 2,
                "razon_social": "2 amigos en común y comparten Ingeniería de Sistemas",
                "amigos_en_comun": [
                    {"id": 2, "nombre": "Ana Torres"},
                    {"id": 3, "nombre": "Luis Mendoza"},
                ],
            }],
        })

    def test_una_amistad_directa_excluye_al_candidato_sin_reiniciar_prolog(self):
        self.assertEqual(self.ingresar()[0], 200)
        inicial = self.recomendaciones()
        with closing(sqlite3.connect(self.base)) as base:
            with base:
                base.execute("INSERT INTO amistades VALUES (1, 4)")
            try:
                self.assertEqual(self.recomendaciones(), {
                    "usuario": inicial["usuario"], "recomendaciones": [],
                })
            finally:
                with base:
                    base.execute("DELETE FROM amistades WHERE usuario_a = 1 AND usuario_b = 4")
        self.assertEqual(self.recomendaciones(), inicial)

    def test_registro_sesion_y_salida_protegen_las_recomendaciones(self):
        sin_sesion = (401, {"error": "Inicia sesión para continuar."})
        self.assertEqual(self.api("recomendaciones")[:2], sin_sesion)
        datos = {"nombre": "Inés O'Neill", "programa": "Sistemas",
                 "correo": "ines@UNIPAMPLONA.EDU.CO", "clave": "UnaClave2026!"}
        registro = "autenticacion/registro"
        self.assertEqual(self.api(registro, datos, cabecera=False)[:2],
                         (403, {"error": "Petición no autorizada."}))
        self.assertEqual(self.api(registro, datos, tipo="text/plain")[:2],
                         (403, {"error": "Petición no autorizada."}))
        estado, cuenta, _ = self.api(registro, datos)
        self.assertEqual(estado, 201)
        usuaria = {"id": cuenta["usuario_id"], "nombre": "Inés O'Neill"}
        self.assertEqual(self.api(registro, {**datos, "correo": datos["correo"].lower()})[:2],
                         (409, {"error": "El correo ya está registrado."}))
        self.assertEqual(self.ingresar(datos["correo"], "clave incorrecta")[:2],
                         (401, {"error": "Correo o contraseña incorrectos."}))
        estado, cuerpo, headers = self.ingresar(datos["correo"], datos["clave"])
        self.assertEqual((estado, cuerpo), (200, {"usuario": usuaria, "prueba_sesion": self.pruebas_sesion.get(self.url)}))
        self.assertNotIn("Access-Control-Allow-Origin", headers)
        self.assertEqual(self.api("autenticacion/sesion")[:2], (200, {"usuario": usuaria}))
        cookie = headers["Set-Cookie"]
        for atributo in ("HttpOnly", "SameSite=Strict", "Path=/", "Max-Age=28800"):
            self.assertIn(atributo, cookie)
        self.assertEqual(self.recomendaciones(), {"usuario": usuaria, "recomendaciones": []})
        self.assertEqual(self.api("autenticacion/salir", {}, cabecera=False)[:2],
                         (403, {"error": "Petición no autorizada."}))
        self.assertEqual(self.api("autenticacion/sesion")[:2], (200, {"usuario": usuaria}))
        self.assertEqual(self.api("autenticacion/salir", {})[:2], (200, {"estado": "ok"}))
        self.assertEqual(self.api("recomendaciones")[:2], sin_sesion)
        capturada = cookie.split(";", 1)[0]
        request = Request(self.url + "/api/autenticacion/sesion",
                          headers={"Cookie": capturada, "X-Pamplona-Session": cuerpo["prueba_sesion"]})
        with self.assertRaises(HTTPError) as err:
            urlopen(request, timeout=3)
        with err.exception as respuesta:
            self.assertEqual((respuesta.code, json.load(respuesta)), sin_sesion)

    def test_demo_requiere_opcion_y_no_reemplaza_cuentas_existentes(self):
        temporal = tempfile.TemporaryDirectory()
        self.addCleanup(temporal.cleanup)
        base = Path(temporal.name) / "demo.sqlite"
        self.crear_demo(base)
        sin_credenciales = (401, {"error": "Correo o contraseña incorrectos."})
        datos = {"nombre": "Otra María", "programa": "Sistemas",
                 "correo": "maria@unipamplona.edu.co", "clave": "UnaClave2026!"}
        with ExitStack() as salida:
            self.url = self.iniciar(base, salida.callback)
            self.assertEqual(self.ingresar()[:2], sin_credenciales)
            self.assertEqual(self.api("autenticacion/registro", datos)[0], 201)
        self.url = self.iniciar(base, self.addCleanup, "--demo")
        self.assertEqual(self.ingresar()[:2], sin_credenciales)
        estado, cuerpo, _ = self.ingresar(datos["correo"], datos["clave"])
        self.assertEqual(estado, 200)
        self.assertEqual(cuerpo["usuario"]["nombre"], datos["nombre"])
        self.assertEqual(self.ingresar("ana@unipamplona.edu.co")[0], 200)
        self.assertEqual(self.recomendaciones()["usuario"], {"id": 2, "nombre": "Ana Torres"})


if __name__ == "__main__":
    unittest.main()
