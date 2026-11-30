import unittest
from concurrent.futures import ThreadPoolExecutor
from http.cookiejar import CookieJar
from urllib.request import HTTPCookieProcessor, build_opener

import test_social as social


REPORTAR, OCULTAR = "reportes", "ocultamientos"
DESTINO = {"destinatario_id": 4}
REPORTE = {**DESTINO, "motivo": "spam", "comentario": "Texto confidencial: ñ, 'comillas'"}
CREADO = (201, {"estado": "ok"})
DUPLICADO = (409, {"error": "Ya reportaste a esta persona."})
CARLOS = {**social.CARLOS, "programa": "Ingeniería de Sistemas"}


class Moderacion(unittest.TestCase):
    setUp = social.Social.setUp
    api, ingresar = social.Social.api, social.Social.ingresar
    buscar, perfil = social.Social.buscar, social.Social.perfil
    entrar, social = social.Social.entrar, social.Social.social

    def nueva_cuenta(self, nombre):
        datos = {"nombre": nombre, "programa": "Pruebas", "correo": f"{nombre}@ejemplo.org",
                 "clave": "UnaClave2026!"}
        self.assertEqual(self.api("autenticacion/registro", datos)[0], 201)
        self.cliente = build_opener(HTTPCookieProcessor(CookieJar()))
        self.assertEqual(self.ingresar(datos["correo"], datos["clave"])[0], 200)

    def natalia_amiga_de_ana(self):
        self.entrar("ana")
        estado, solicitud = self.social("solicitudes/enviar", {"destinatario_id": 5})
        self.assertEqual(estado, 201)
        self.entrar("natalia")
        self.assertEqual(self.social("solicitudes/aceptar", solicitud), (200, {"estado": "ok"}))

    def recomendaciones(self, usuario):
        self.entrar(usuario)
        estado, cuerpo = self.social("recomendaciones")
        self.assertEqual(estado, 200)
        return cuerpo["recomendaciones"]

    def test_quinto_reportero_restringe_sin_filtrar_detalles(self):
        self.natalia_amiga_de_ana()
        fichas = self.recomendaciones("maria")
        self.assertEqual([f["id"] for f in fichas], [4, 5])
        perfil_antes = self.perfil(4)
        for cuenta, motivo in [("ana", "perfil_falso"), ("luis", "spam"), ("natalia", "acoso")]:
            self.entrar(cuenta)
            self.assertEqual(self.social(REPORTAR, {**REPORTE, "motivo": motivo}), CREADO)
        self.nueva_cuenta("cuarto")
        with ThreadPoolExecutor(max_workers=2) as pool:
            self.assertCountEqual(list(pool.map(lambda _: self.social(REPORTAR, REPORTE), range(2))),
                                  [CREADO, DUPLICADO])
        self.entrar("carlos")
        self.assertEqual(self.social(REPORTAR, REPORTE), (400, {"error": "No puedes reportarte."}))
        self.assertEqual(self.social("autenticacion/sesion"), (200, {"usuario": social.CARLOS}))
        self.assertEqual(self.recomendaciones("maria"), fichas)
        self.assertEqual(self.perfil(4), perfil_antes)

        self.nueva_cuenta("quinto")
        self.assertEqual(self.social(REPORTAR, {**DESTINO, "motivo": "otro"}), CREADO)
        self.assertEqual(self.social(REPORTAR, REPORTE), DUPLICADO)
        self.assertEqual(self.recomendaciones("maria"), fichas[1:])
        self.assertEqual(self.buscar("Carlos"), (200, {"personas": [CARLOS]}))
        self.assertEqual(self.perfil(4), {**perfil_antes, "restringido": True})
        self.assertEqual(self.social("autenticacion/sesion"), (200, {"usuario": social.MARIA}))
        estado, ingreso, _ = self.ingresar("carlos@unipamplona.edu.co")
        aviso = {"usuario": social.CARLOS, "aviso_restriccion": {"total_reportes": 5}}
        self.assertEqual((estado, ingreso), (200, {**aviso, "prueba_sesion": self.pruebas_sesion[self.url]}))
        self.assertEqual(self.social("autenticacion/sesion"), (200, aviso))

    def test_ocultar_y_reportar_excluyen_solo_para_el_actor_antes_del_umbral(self):
        self.natalia_amiga_de_ana()
        maria = self.recomendaciones("maria")
        natalia = self.recomendaciones("natalia")
        self.assertEqual([f["id"] for f in natalia], [1, 3, 4])
        self.entrar("maria")
        antes = self.base.read_bytes()
        for ruta, datos in [(REPORTAR, REPORTE), (OCULTAR, DESTINO)]:
            self.assertEqual(self.social(ruta, datos, usar_prueba=False), social.SIN_SESION)
            self.assertEqual(self.social(ruta, datos, cliente=build_opener()), social.SIN_SESION)
            self.assertEqual(self.social(ruta, datos, cabecera=False), social.NO_AUTORIZADA)
            self.assertEqual(self.social(ruta, {**datos, "destinatario_id": 999}), social.NO_PERSONA)
            self.assertEqual(self.social(ruta, {**datos, "actor_id": 2}), social.INVALIDA)
        for datos in [{**REPORTE, "motivo": "ocultar"}, {**REPORTE, "comentario": "x" * 501}]:
            self.assertEqual(self.social(REPORTAR, datos), social.INVALIDA)
        self.assertEqual(self.social(OCULTAR, {"destinatario_id": 1}), (400, {"error": "No puedes ocultarte."}))
        self.assertEqual(self.base.read_bytes(), antes)
        self.assertEqual(self.recomendaciones("maria"), maria)
        self.assertEqual(self.social(OCULTAR, DESTINO), (200, {"estado": "ok"}))
        ocultada = self.base.read_bytes()
        self.assertEqual(self.social(OCULTAR, DESTINO), (200, {"estado": "ok"}))
        self.assertEqual(self.base.read_bytes(), ocultada)
        self.assertEqual(self.recomendaciones("maria"), maria[1:])
        self.assertEqual(self.recomendaciones("natalia"), natalia)
        self.assertEqual(self.social(REPORTAR, REPORTE), CREADO)
        self.assertEqual(self.recomendaciones("natalia"), natalia[:-1])
        for cuenta in ("maria", "ana", "luis"):
            self.entrar(cuenta)
            self.assertEqual(self.social(REPORTAR, REPORTE), CREADO)
        self.entrar("carlos")
        self.assertEqual(self.social("autenticacion/sesion"), (200, {"usuario": social.CARLOS}))
        self.assertEqual(self.buscar("María")[1]["personas"][0]["id"], 1)
        self.assertNotIn("restringido", self.perfil(4))
        self.assertEqual(self.social(REPORTAR, {"destinatario_id": 1, "motivo": "otro"}), CREADO)
