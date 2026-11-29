import json
import socket
import sqlite3
import subprocess
import tempfile
import time
import unittest
from contextlib import closing
from pathlib import Path
from urllib.error import URLError
from urllib.request import urlopen


RAIZ = Path(__file__).resolve().parents[1]


class Integracion(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        temporal = tempfile.TemporaryDirectory()
        cls.addClassCleanup(temporal.cleanup)
        cls.base = Path(temporal.name) / "demo.sqlite"
        subprocess.run(
            ["sqlite3", "-bail", str(cls.base)],
            input=(RAIZ / "backend" / "demo.sql").read_text(),
            text=True,
            check=True,
        )
        with socket.socket() as socket_puerto:
            socket_puerto.bind(("127.0.0.1", 0))
            puerto = socket_puerto.getsockname()[1]
        cls.url = f"http://127.0.0.1:{puerto}"
        with (Path(temporal.name) / "servidor.log").open("w+") as log:
            proceso = subprocess.Popen(
                ["swipl", "-q", "-s", str(RAIZ / "backend" / "servidor.pl"),
                 "--", str(puerto), str(cls.base)],
                stdout=log,
                stderr=log,
                cwd=temporal.name,
            )
            cls.addClassCleanup(cls.detener, proceso)
            limite = time.monotonic() + 5
            while time.monotonic() < limite and proceso.poll() is None:
                try:
                    with urlopen(cls.url + "/", timeout=0.2):
                        return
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

    def recomendaciones(self):
        tipo, cuerpo = self.leer("/api/recomendaciones")
        self.assertEqual(tipo, "application/json")
        return json.loads(cuerpo)

    def test_frontend_servido_desde_el_mismo_origen(self):
        tipo, html = self.leer("/")
        self.assertEqual(tipo, "text/html")
        self.assertIn('src="/src/cliente_api.js"', html)
        self.assertIn('href="/estilos.css"', html)
        _, cliente = self.leer("/src/cliente_api.js")
        self.assertIn('fetch("/api/recomendaciones")', cliente)
        tipo_css, _ = self.leer("/estilos.css")
        self.assertEqual(tipo_css, "text/css")

    def test_prolog_recomienda_amigos_de_amigos_con_sus_puentes(self):
        self.assertEqual(self.recomendaciones(), {
            "usuario": {"id": 1, "nombre": "María Fernández"},
            "recomendaciones": [{
                "id": 4,
                "nombre": "Carlos Gómez",
                "programa": "Ingeniería de Sistemas",
                "total_amigos_en_comun": 2,
                "amigos_en_comun": [
                    {"id": 2, "nombre": "Ana Torres"},
                    {"id": 3, "nombre": "Luis Mendoza"},
                ],
            }],
        })

    def test_una_amistad_directa_excluye_al_candidato_sin_reiniciar_prolog(self):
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


if __name__ == "__main__":
    unittest.main()
