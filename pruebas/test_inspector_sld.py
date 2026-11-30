import hashlib
import json
import sqlite3
import unittest
from contextlib import closing
from pathlib import Path
from tempfile import TemporaryDirectory
from urllib.error import HTTPError
from urllib.request import Request, build_opener, urlopen

import test_integracion as integracion

RAIZ = integracion.RAIZ


ARBOL = "diagnostico/arbol?espectador_id=1&candidato_id=4"
REGLAS = "diagnostico/reglas"
SIMULAR = "diagnostico/simular"
CASO = {"espectador_id": 1, "candidato_id": 4, "hipoteticos": {}}
RUTAS_CARLOS = [[1, 2, 3, 4], [1, 2, 4], [1, 3, 2, 4], [1, 3, 4]]
INVALIDA = (400, {"error": "Petición inválida."})
PROHIBIDA = (403, {"error": "Petición no autorizada."})
SIN_SESION = (401, {"error": "Inicia sesión para continuar."})
APAGADO = (404, {"error": "Diagnóstico no disponible."})


def nodos(nodo):
    yield nodo
    for hijo in nodo["hijos"]:
        yield from nodos(hijo)


class InspectorSLD(unittest.TestCase):
    api, ingresar = integracion.Integracion.api, integracion.Integracion.ingresar

    def setUp(self):
        integracion.Integracion.setUp(self)
        self.base = Path(self.enterContext(TemporaryDirectory())) / "aislada.sqlite"
        with closing(sqlite3.connect(self.base)) as db, db:
            db.executescript((RAIZ / "backend" / "esquema.sql").read_text(encoding="utf-8"))
            db.executemany("INSERT INTO usuarios VALUES (?, ?, 'Programa local')",
                           [(1, "Aislado María"), (4, "Aislado Carlos"),
                            (501, "Aislado Uno"), (502, "Aislado Dos")])

    def iniciar(self, *opciones):
        self.url = integracion.Integracion.iniciar(self.base, self.addCleanup, *opciones)

    def entrar(self):
        registro = {"nombre": "Cuenta Aislada", "programa": "Programa local",
                    "correo": "aislada@unipamplona.edu.co", "clave": "UnaClave2026!"}
        self.assertEqual(self.api("autenticacion/registro", registro)[:2], (201, {"usuario_id": 503}))
        estado, datos, self.cabeceras = self.ingresar(registro["correo"], registro["clave"])
        self.assertEqual((estado, datos["usuario"]), (200, {"id": 503, "nombre": registro["nombre"]}))
        self.assertEqual(self.api("autenticacion/sesion")[:2], (200, {"usuario": datos["usuario"]}))
        self.assertEqual(self.api("recomendaciones")[:2], (200, {"usuario": datos["usuario"], "recomendaciones": []}))

    def llamar(self, ruta, datos=None, **opciones):
        estado, cuerpo, cabeceras = self.api(ruta, datos, **opciones)
        self.assertEqual(cabeceras["Cache-Control"], "no-store")
        self.assertNotIn("Access-Control-Allow-Origin", cabeceras)
        return estado, cuerpo

    def test_apagado_en_arranque_normal_y_demo(self):
        for opciones in ((), ("--demo",)):
            with self.subTest(opciones=opciones):
                self.iniciar(*opciones)
                if not opciones:
                    self.entrar()
                for ruta, datos in ((ARBOL, None), (REGLAS, None), (SIMULAR, CASO)):
                    self.assertEqual(self.llamar(ruta, datos), APAGADO)
                self.assertEqual(self.cruda(REGLAS, {"Modo-Inspector": "true"}), APAGADO)

    def test_shell_y_activos_solo_en_modo_inspector(self):
        archivos = {"/inspector": ("text/html", '<script src="/src/inspector.js"'),
                    "/inspector.css": ("text/css", ".arbol"),
                    "/src/inspector.js": ("text/javascript", "pamplona_prueba_sesion")}
        for opciones in ((), ("--demo",), ("--inspector",)):
            with self.subTest(opciones=opciones):
                self.iniciar(*opciones)
                with urlopen(self.url + "/", timeout=3) as respuesta:
                    self.assertEqual(respuesta.status, 200)
                    self.assertNotIn(b"/inspector", respuesta.read())
                for ruta, (tipo, texto) in archivos.items():
                    if opciones == ("--inspector",):
                        with urlopen(self.url + ruta, timeout=3) as respuesta:
                            self.assertEqual(respuesta.status, 200)
                            self.assertIn(respuesta.headers.get_content_type(),
                                          {tipo, "application/javascript"} if ruta.endswith(".js") else {tipo})
                            self.assertEqual(respuesta.headers["Cache-Control"], "no-store")
                            contenido = respuesta.read().decode()
                            self.assertIn(texto, contenido)
                            self.assertNotIn("Carlos Gómez", contenido)
                    else:
                        with self.assertRaises(HTTPError) as error:
                            urlopen(self.url + ruta, timeout=3)
                        with error.exception as respuesta:
                            self.assertEqual(respuesta.code, 404)
                            self.assertNotIn(texto.encode(), respuesta.read())

    def cruda(self, ruta, cabeceras):
        try:
            respuesta = self.cliente.open(Request(self.url + "/api/" + ruta, headers=cabeceras), timeout=3)
        except HTTPError as error:
            respuesta = error
        with respuesta:
            return respuesta.status, json.load(respuesta)

    def test_inspector_exige_cookie_mas_prueba_y_guardas_del_api(self):
        self.iniciar("--inspector")
        for ruta, datos in ((ARBOL, None), (REGLAS, None), (SIMULAR, CASO)):
            self.assertEqual(self.llamar(ruta, datos), SIN_SESION)
        self.entrar()
        for ruta, datos in ((ARBOL, None), (REGLAS, None), (SIMULAR, CASO)):
            self.assertEqual(self.llamar(ruta, datos, usar_prueba=False), SIN_SESION)
            self.assertEqual(self.llamar(ruta, datos, cliente=build_opener()), SIN_SESION)
        self.assertEqual(self.llamar(SIMULAR, CASO, cabecera=False), PROHIBIDA)
        self.assertEqual(self.llamar(SIMULAR, CASO, tipo="text/plain"), PROHIBIDA)
        prueba = {"X-Pamplona-Session": self.pruebas_sesion[self.url]}
        self.assertEqual(self.cruda(ARBOL, {**prueba, "Host": "otro.example"}), PROHIBIDA)
        self.assertEqual(self.cruda(ARBOL, {**prueba, "Origin": "http://127.0.0.1:1"}), PROHIBIDA)
        self.assertEqual(self.cruda(REGLAS, {**prueba, "Origin": self.url})[0], 200)
        self.assertEqual(self.api("autenticacion/salir", {})[:2], (200, {"estado": "ok"}))
        self.assertEqual(self.llamar(ARBOL), SIN_SESION)

    def test_catalogo_y_resolucion_reales_no_consultan_la_red_sqlite(self):
        self.iniciar("--inspector")
        self.entrar()
        estado, datos = self.llamar(REGLAS)
        self.assertEqual((estado, set(datos), datos["version_catalogo"]),
                         (200, {"reglas", "usuarios", "version_catalogo"}, 1))
        fixture = json.loads((RAIZ / "datos" / "catalogo-social.json").read_text(encoding="utf-8"))
        self.assertEqual(datos["usuarios"], [{"id": u["id"], "nombre": u["nombre"]} for u in fixture["usuarios"]])
        reglas = datos["reglas"]
        self.assertEqual(len(reglas), 24)
        self.assertTrue(all(set(r) == {"modulo", "predicado", "aridad", "descripcion"} for r in reglas))
        self.assertEqual(len({(r["modulo"], r["predicado"], r["aridad"]) for r in reglas}), 24)
        for destino, rutas, grado in ((4, RUTAS_CARLOS, 2), (6, [[1, 2, 4, 6], [1, 3, 4, 6]], 3)):
            with self.subTest(destino=destino):
                estado, datos = self.llamar(ARBOL.replace("=4", f"={destino}"))
                self.assertEqual((estado, set(datos), datos["espectador_id"], datos["candidato_id"],
                                  datos["version_catalogo"]),
                                 (200, {"espectador_id", "candidato_id", "version_catalogo", "veredicto", "traza"},
                                  1, destino, 1))
                self.assertIs(datos["veredicto"]["recomendable"], True)
                self.assertEqual(datos["veredicto"]["tarjeta"]["grado"], grado)
                traza = datos["traza"]
                self.assertEqual((set(traza), traza["truncada"], traza["rutas"]),
                                 ({"arbol", "rutas", "truncada"}, False, rutas))
                resolucion = list(nodos(traza["arbol"]))
                clausulas = {(n["modulo"], n["predicado"], n["clausula"]) for n in resolucion
                             if n["tipo"] == "clausula" and n["estado"] == "exito"}
                self.assertIn(("reglas_sociales", "ruta_deductiva", grado - 1), clausulas)
                self.assertIn(("motor_logico", "amigo", 1), clausulas)
                self.assertTrue({"primitiva", "sldnf", "clausula"} <= {n["tipo"] for n in resolucion})
                self.assertTrue({"exito", "fallo"} <= {n["estado"] for n in resolucion})
                self.assertTrue(any(n["tipo"] == "sldnf" and n["estado"] == "exito"
                                    and n["hijos"][0]["estado"] == "fallo" for n in resolucion))
                for reservado in ("actor_id", "destinatario_id", "reportes", "contexto(", "[enlace(", "Aislado", "correo"):
                    self.assertNotIn(reservado, json.dumps(datos, ensure_ascii=False))

    def test_hipotesis_cambian_veredicto_sin_persistir_y_separan_traza(self):
        self.iniciar("--inspector")
        self.entrar()
        digest = hashlib.sha256(self.base.read_bytes()).digest()
        inicial = self.llamar(ARBOL)
        self.assertEqual(self.llamar(SIMULAR, CASO), inicial)
        for hipotesis, razon, rutas in (
            ({"privados": [2, 3]}, "sin_ruta_visible", []),
            ({"enlaces_eliminados": [[4, 2], [3, 4]]}, "sin_ruta_visible", []),
            ({"enlaces_extra": [[4, 1]]}, "amistad_directa", []),
            ({"restringidos": [4]}, "cuenta_restringida", RUTAS_CARLOS),
        ):
            with self.subTest(hipotesis=hipotesis):
                estado, datos = self.llamar(SIMULAR, {**CASO, "hipoteticos": hipotesis})
                self.assertEqual((estado, datos["veredicto"], datos["traza"]["rutas"]),
                                 (200, {"recomendable": False, "razon": razon}, rutas))
                self.assertIs(datos["veredicto"]["recomendable"], False)
                if razon == "cuenta_restringida":
                    self.assertEqual(datos["traza"], inicial[1]["traza"])
                if razon == "amistad_directa":
                    self.assertTrue(any(n["tipo"] == "sldnf" and n["estado"] == "fallo"
                                        for n in nodos(datos["traza"]["arbol"])))
        self.assertEqual(self.llamar(ARBOL), inicial)
        self.assertEqual(hashlib.sha256(self.base.read_bytes()).digest(), digest)

    def test_entradas_invalidas_y_conflictos_no_afectan_solicitudes_siguientes(self):
        self.iniciar("--inspector")
        self.entrar()
        estado_inicial = self.llamar(ARBOL)
        digest = hashlib.sha256(self.base.read_bytes()).digest()
        for ruta in (ARBOL.rsplit("&", 1)[0], ARBOL + "&candidato_id=6", ARBOL + "&meta=halt",
                     ARBOL.replace("=4", "=4e0"), ARBOL.replace("=4", "=1"),
                     ARBOL.replace("=4", "=501"), ARBOL.replace("=1", "=502"), REGLAS + "?id=1"):
            with self.subTest(ruta=ruta):
                self.assertEqual(self.llamar(ruta), INVALIDA)
        for datos in ({}, {**CASO, "espectador_id": "1"}, {**CASO, "candidato_id": 501},
                      {**CASO, "candidato_id": 1}, {**CASO, "candidato_id": 4.0},
                      {**CASO, "extra": []}, {**CASO, "hipoteticos": []}):
            self.assertEqual(self.llamar(SIMULAR, datos), INVALIDA)
        for h in ({"meta": []}, {"privados": [501]}, {"privados": [True]}, {"privados": [2, 2]},
                  {"privados": list(range(1, 18))}, {"restringidos": {}},
                  {"enlaces_extra": [[1, 1]]}, {"enlaces_extra": [[4, 501]]}, {"enlaces_extra": [[4]]},
                  {"enlaces_extra": [[1, 4], [4, 1]]}, {"enlaces_extra": [[1, 2]]},
                  {"enlaces_eliminados": [[1, 4]]},
                  {"enlaces_extra": [[1, 4]], "enlaces_eliminados": [[4, 1]]}):
            with self.subTest(hipoteticos=h):
                self.assertEqual(self.llamar(SIMULAR, {**CASO, "hipoteticos": h}), INVALIDA)
        self.assertEqual(self.llamar(SIMULAR + "?id=1", CASO), INVALIDA)
        self.assertEqual(self.llamar(ARBOL), estado_inicial)
        self.assertEqual(hashlib.sha256(self.base.read_bytes()).digest(), digest)

    def test_limite_de_traza_no_se_convierta_en_fallo_logico(self):
        self.iniciar("--inspector")
        self.entrar()
        fixture = json.loads((RAIZ / "datos" / "catalogo-social.json").read_text(encoding="utf-8"))
        extras = [[1, id_] for id_ in range(2, 92) if id_ != 4 and [1, id_] not in fixture["amistades"]][:16]
        estado, datos = self.llamar(SIMULAR, {**CASO, "hipoteticos": {"enlaces_extra": extras}})
        self.assertEqual(estado, 200)
        self.assertIs(datos["veredicto"]["recomendable"], True)
        traza = datos["traza"]
        self.assertIs(traza["truncada"], True)
        self.assertEqual(traza["arbol"]["estado"], "truncado")
        self.assertLessEqual(len(list(nodos(traza["arbol"]))), 1200)
