import json
import unittest
from contextlib import ExitStack
from http.cookiejar import CookieJar
from urllib.error import HTTPError
from urllib.request import HTTPCookieProcessor, Request, build_opener, urlopen

import fixtures_nativas as nativas


class Integracion(unittest.TestCase):
    def setUp(self):
        self.base = nativas.base_temporal(self)
        self.url = nativas.iniciar(self.base, self.addCleanup, "--demo")
        self.preparar_cliente()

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

    def preparar_cliente(self):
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

    def test_candado_exclusivo_y_reinicio_normal_conservan_base_y_sesion(self):
        base = self.base.with_name("reinicio.db")
        otra_base = self.base.read_bytes()
        with ExitStack() as arranque:
            self.url = nativas.iniciar(base, arranque.callback, "--demo")
            estado, sesion, _ = self.ingresar()
            self.assertEqual(estado, 200)
            inicial = base.read_bytes()
            candado = base.with_name(base.name + ".persistencia.lock")
            self.assertEqual(candado.stat().st_mode & 0o777, 0o600)
            antes = set(base.parent.iterdir())
            self.assertEqual(nativas.arrancar_rechazado(base), (1, "", nativas.ERROR_ARRANQUE))
            self.assertEqual(set(base.parent.iterdir()), antes)
            self.assertEqual(base.read_bytes(), inicial)
            self.assertEqual(self.api("autenticacion/sesion")[:2], (200, {"usuario": sesion["usuario"]}))

        self.url = nativas.iniciar(base, self.addCleanup)
        self.pruebas_sesion[self.url] = sesion["prueba_sesion"]
        self.assertEqual(self.leer("/")[0], "text/html")
        self.assertEqual(self.api("autenticacion/sesion")[:2], (200, {"usuario": sesion["usuario"]}))
        self.assertEqual(self.ingresar(clave="clave incorrecta")[:2],
                         (401, {"error": "Correo o contraseña incorrectos."}))
        self.assertEqual(base.read_bytes(), inicial)
        self.assertEqual(self.base.read_bytes(), otra_base)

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
        destino = {"destinatario_id": 4}
        self.assertEqual(self.api("solicitudes/enviar", destino)[:2], (201, {"solicitud_id": 1}))
        self.assertEqual(self.recomendaciones(), inicial)  # Una solicitud no es una amistad.
        self.assertEqual(self.ingresar("carlos@unipamplona.edu.co")[0], 200)
        self.assertEqual(self.api("solicitudes/aceptar", {"solicitud_id": 1})[:2], (200, {"estado": "ok"}))
        self.assertEqual(self.ingresar()[0], 200)
        self.assertEqual(self.recomendaciones(), {
            "usuario": inicial["usuario"], "recomendaciones": [],
        })

    def test_registro_sesion_y_salida_protegen_las_recomendaciones(self):
        sin_sesion = (401, {"error": "Inicia sesión para continuar."})
        self.assertEqual(self.api("recomendaciones")[:2], sin_sesion)
        datos = {"nombre": "Inés O'Neill", "programa": "Sistemas",
                 "correo": "ines@UNIPAMPLONA.EDU.CO", "clave": "UnaClave2026!"}
        registro = "autenticacion/registro"
        inicial = self.base.read_bytes()
        self.assertEqual(self.api(registro, datos, cabecera=False)[:2],
                         (403, {"error": "Petición no autorizada."}))
        self.assertEqual(self.api(registro, datos, tipo="text/plain")[:2],
                         (403, {"error": "Petición no autorizada."}))
        self.assertEqual(self.base.read_bytes(), inicial)
        estado, cuenta, _ = self.api(registro, datos)
        self.assertEqual((estado, cuenta), (201, {"usuario_id": 6}))
        registrada = self.base.read_bytes()
        usuaria = {"id": cuenta["usuario_id"], "nombre": "Inés O'Neill"}
        self.assertEqual(self.api(registro, {**datos, "correo": datos["correo"].lower()})[:2],
                         (409, {"error": "El correo ya está registrado."}))
        self.assertEqual(self.ingresar(datos["correo"], "clave incorrecta")[:2],
                         (401, {"error": "Correo o contraseña incorrectos."}))
        self.assertEqual(self.base.read_bytes(), registrada)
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
        base = self.base.with_name("cuentas-existentes.db")
        grafo = [fila for fila in nativas.leer_base(self.base) if fila[0] != "cuenta"]
        nativas.crear_base(base, grafo)
        sin_credenciales = (401, {"error": "Correo o contraseña incorrectos."})
        datos = {"nombre": "Otra María", "programa": "Sistemas",
                 "correo": "maria@unipamplona.edu.co", "clave": "UnaClave2026!"}
        with ExitStack() as salida:
            self.url = nativas.iniciar(base, salida.callback)
            self.assertEqual(self.ingresar()[:2], sin_credenciales)
            self.assertEqual(self.api("autenticacion/registro", datos)[0], 201)
        self.url = nativas.iniciar(base, self.addCleanup, "--demo")
        self.assertEqual(self.ingresar()[:2], sin_credenciales)
        estado, cuerpo, _ = self.ingresar(datos["correo"], datos["clave"])
        self.assertEqual(estado, 200)
        self.assertEqual(cuerpo["usuario"]["nombre"], datos["nombre"])
        estado, cuerpo, _ = self.ingresar("ana@unipamplona.edu.co")
        ana = {"id": 2, "nombre": "Ana Torres"}
        self.assertEqual((estado, cuerpo.get("usuario")), (200, ana), cuerpo)
        self.assertEqual(self.recomendaciones()["usuario"], ana)


if __name__ == "__main__":
    unittest.main()
