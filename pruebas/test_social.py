import unittest
from concurrent.futures import ThreadPoolExecutor
from http.cookiejar import CookieJar
from urllib.error import HTTPError
from urllib.parse import urlencode
from urllib.request import HTTPCookieProcessor, build_opener, urlopen

import fixtures_nativas as nativas
import test_integracion as integracion


SIN_SESION = (401, {"error": "Inicia sesión para continuar."})
NO_AUTORIZADA = (403, {"error": "Petición no autorizada."})
INVALIDA = (400, {"error": "Petición inválida."})
NO_PERSONA = (404, {"error": "No encontramos a esa persona."})
NO_SOLICITUD = (404, {"error": "No encontramos esa solicitud pendiente."})
CONFLICTO = (409, {"error": "Ya hay una conexión o solicitud pendiente."})
OK = (200, {"estado": "ok"})
VACIA = (200, {"solicitudes": []})
ENVIAR = "solicitudes/enviar"
ACEPTAR = "solicitudes/aceptar"
EDITAR = "perfil/editar"
ANA = {"id": 2, "nombre": "Ana Torres"}
LUIS = {"id": 3, "nombre": "Luis Mendoza"}
CARLOS = {"id": 4, "nombre": "Carlos Gómez"}
MARIA = {"id": 1, "nombre": "María Fernández"}
EDITADO = {"biografia": "Programación lógica\nY música", "amigos_publicos": False}


class Social(unittest.TestCase):
    api = integracion.Integracion.api
    ingresar = integracion.Integracion.ingresar
    leer = integracion.Integracion.leer

    def setUp(self):
        self.base = nativas.base_temporal(self)
        self.url = nativas.iniciar(self.base, self.addCleanup, "--demo")
        integracion.Integracion.preparar_cliente(self)

    def entrar(self, nombre):
        self.cliente = build_opener(HTTPCookieProcessor(CookieJar()))
        self.assertEqual(self.ingresar(f"{nombre}@unipamplona.edu.co")[0], 200)

    def social(self, ruta, datos=None, **opciones):
        estado, cuerpo, headers = self.api(ruta, datos, **opciones)
        self.assertEqual(headers.get("Cache-Control"), "no-store")
        self.assertNotIn("Set-Cookie", headers)
        return estado, cuerpo

    def buscar(self, q):
        return self.social("personas?" + urlencode({"q": q}))

    def perfil(self, id):
        estado, cuerpo = self.social(f"perfil?id={id}")
        self.assertEqual(estado, 200)
        return cuerpo["perfil"]

    def test_busqueda_autenticada_por_nombre_y_programa_sin_datos_privados(self):
        self.entrar("maria")
        ruta = "personas?q=torres"
        self.assertEqual(self.social(ruta, usar_prueba=False), SIN_SESION)
        self.assertEqual(self.social(ruta, cliente=build_opener()), SIN_SESION)
        programa = "Ingeniería de Sistemas"
        self.assertEqual(self.buscar("  GÓMEZ  "), (200, {"personas": [{**CARLOS, "programa": programa}]}))
        self.assertEqual(self.buscar(programa),
                         (200, {"personas": [{**ANA, "programa": programa}, {**CARLOS, "programa": programa}]}))
        for q in ("ana@unipamplona.edu.co", "%'", "sin resultados"):
            self.assertEqual(self.buscar(q), (200, {"personas": []}))
        for q in ("  ", "x" * 121):
            self.assertEqual(self.buscar(q), INVALIDA)
        self.assertEqual(self.social("personas"), INVALIDA)

    def test_perfil_edicion_propia_y_privacidad_ajena(self):
        self.entrar("ana")
        self.assertEqual(self.social("perfil?id=2", usar_prueba=False), SIN_SESION)
        self.assertEqual(self.social("perfil?id=2", cliente=build_opener()), SIN_SESION)
        self.assertEqual(self.social("perfil?id=999"), NO_PERSONA)
        self.assertEqual(self.social("perfil?id=2+OR+1"), INVALIDA)
        original = {**ANA, "programa": "Ingeniería de Sistemas", "biografia": "",
                    "amigos_publicos": True, "amigos": [MARIA, LUIS, CARLOS],
                    "amigos_en_comun": [], "total_amigos_en_comun": 0, "conexion": "propia"}
        self.assertEqual(self.perfil(2), original)
        self.assertEqual(self.social(EDITAR, EDITADO, usar_prueba=False), SIN_SESION)
        self.assertEqual(self.social(EDITAR, EDITADO, cliente=build_opener()), SIN_SESION)
        self.assertEqual(self.social(EDITAR, EDITADO, cabecera=False), NO_AUTORIZADA)
        for datos in ({**EDITADO, "usuario_id": 1}, {**EDITADO, "amigos_publicos": "false"},
                      {**EDITADO, "biografia": "x" * 501}):
            self.assertEqual(self.social(EDITAR, datos), INVALIDA)
            self.assertEqual(self.perfil(2), original)
        self.assertEqual(self.social(EDITAR, EDITADO), OK)
        self.assertEqual(self.perfil(2), {**original, **EDITADO})

        self.entrar("maria")
        self.assertEqual(self.perfil(2), {**original, **EDITADO, "amigos": [], "conexion": "amistad"})
        self.assertEqual(self.perfil(1)["biografia"], "")
        self.assertEqual(self.perfil(4)["amigos"], [LUIS])
        self.assertEqual(self.buscar("torres"), (200, {"personas": [{**ANA, "programa": original["programa"]}]}))
        self.entrar("ana")
        self.assertEqual(self.social(EDITAR, {**EDITADO, "amigos_publicos": True}), OK)
        self.entrar("maria")
        self.assertEqual(self.perfil(2), {**original, "biografia": EDITADO["biografia"], "conexion": "amistad",
                                         "amigos_en_comun": [LUIS], "total_amigos_en_comun": 1})

    def test_recomendacion_y_perfil_solo_explican_puentes_visibles(self):
        self.entrar("maria")
        estado, original = self.social("recomendaciones")
        self.assertEqual(estado, 200)
        ficha, = original["recomendaciones"]
        self.assertEqual((ficha["amigos_en_comun"], ficha["total_amigos_en_comun"]), ([ANA, LUIS], 2))
        self.entrar("carlos")
        self.assertEqual(self.social(EDITAR, EDITADO), OK)
        self.entrar("maria")
        self.assertEqual(self.social("recomendaciones"), (200, {**original, "recomendaciones": []}))
        self.assertEqual(self.perfil(4)["total_amigos_en_comun"], 0)
        self.entrar("carlos")
        self.assertEqual(self.social(EDITAR, {**EDITADO, "amigos_publicos": True}), OK)
        self.entrar("maria")
        self.assertEqual(self.social(EDITAR, EDITADO), OK)
        self.assertEqual(self.social("recomendaciones"), (200, original))
        self.entrar("ana")
        self.assertEqual(self.social(EDITAR, EDITADO), OK)
        self.entrar("maria")
        self.assertEqual(self.social("recomendaciones"), (200, {**original, "recomendaciones": [
            {**ficha, "amigos_en_comun": [LUIS], "total_amigos_en_comun": 1,
             "afinidad": "media", "puntaje": 14, "razon_social": "1 amigo en común y comparten Ingeniería de Sistemas"},
        ]}))
        perfil = self.perfil(4)
        self.assertEqual((perfil["amigos_en_comun"], perfil["total_amigos_en_comun"]), ([LUIS], 1))
        self.entrar("luis")
        self.assertEqual(self.social(EDITAR, EDITADO), OK)
        self.entrar("maria")
        self.assertEqual(self.social("recomendaciones"), (200, {**original, "recomendaciones": []}))
        perfil = self.perfil(4)
        self.assertEqual((perfil["amigos_en_comun"], perfil["total_amigos_en_comun"]), ([], 0))

    def test_solicitudes_se_envian_una_vez_sin_crear_amistad(self):
        self.entrar("maria")
        destino = {"destinatario_id": 4}
        antes = self.base.read_bytes()
        self.assertEqual(self.social("solicitudes", usar_prueba=False), SIN_SESION)
        self.assertEqual(self.social("solicitudes", cliente=build_opener()), SIN_SESION)
        self.assertEqual(self.social(ENVIAR, destino, usar_prueba=False), SIN_SESION)
        self.assertEqual(self.social(ENVIAR, destino, cliente=build_opener()), SIN_SESION)
        self.assertEqual(self.social(ENVIAR, destino, cabecera=False), NO_AUTORIZADA)
        self.assertEqual(self.social(ENVIAR, {"destinatario_id": 1}), (400, {"error": "No puedes conectarte contigo."}))
        self.assertEqual(self.social(ENVIAR, {"destinatario_id": 2}), CONFLICTO)
        self.assertEqual(self.social(ENVIAR, {"destinatario_id": 999}), NO_PERSONA)
        self.assertEqual(self.social(ENVIAR, {"destinatario_id": "4"}), INVALIDA)
        self.assertEqual(self.social(ENVIAR, {**destino, "remitente_id": 2}), INVALIDA)
        self.assertEqual(self.perfil(4)["conexion"], "ninguna")
        self.assertEqual(self.social("solicitudes"), VACIA)
        recomendaciones = self.social("recomendaciones")
        self.assertEqual(self.base.read_bytes(), antes)
        estado, cuerpo = self.social(ENVIAR, destino)
        solicitud = cuerpo["solicitud_id"]
        self.assertEqual((estado, cuerpo), (201, {"solicitud_id": solicitud}))
        self.assertIsInstance(solicitud, int)
        self.assertEqual(solicitud, 1)
        guardada = self.base.read_bytes()
        self.assertEqual(self.social(ENVIAR, destino), CONFLICTO)
        self.assertEqual(self.base.read_bytes(), guardada)
        self.assertEqual(self.perfil(4)["conexion"], "enviada")
        self.assertEqual(self.social("recomendaciones"), recomendaciones)
        self.assertEqual(self.social("solicitudes"), VACIA)

        self.entrar("carlos")
        entrada = (200, {"solicitudes": [{"id": solicitud, "remitente": MARIA}]})
        self.assertEqual(self.social("solicitudes"), entrada)
        self.assertEqual(self.social(ENVIAR, {"destinatario_id": 1}), CONFLICTO)
        self.assertEqual(self.perfil(1)["conexion"], "recibida")
        self.assertEqual(self.social("solicitudes"), entrada)
        self.entrar("ana")
        self.assertEqual(self.social("solicitudes"), VACIA)
        self.assertEqual(self.perfil(4)["conexion"], "amistad")
        self.entrar("maria")
        self.assertEqual(self.social(ENVIAR, {"destinatario_id": 5}), (201, {"solicitud_id": solicitud + 1}))

    def test_solo_destinatario_acepta_y_amistad_es_simetrica_sin_duplicados(self):
        self.entrar("maria")
        estado, cuerpo = self.social(ENVIAR, {"destinatario_id": 4})
        self.assertEqual(estado, 201)
        datos = {"solicitud_id": cuerpo["solicitud_id"]}
        recomendaciones = self.social("recomendaciones")
        self.assertEqual(self.social(ACEPTAR, datos), NO_SOLICITUD)
        self.assertEqual(self.perfil(4)["conexion"], "enviada")
        self.entrar("ana")
        self.assertEqual(self.social(ACEPTAR, datos), NO_SOLICITUD)
        self.entrar("carlos")
        entrada = (200, {"solicitudes": [{"id": datos["solicitud_id"], "remitente": MARIA}]})
        self.assertEqual(self.social("solicitudes"), entrada)
        pendiente = self.base.read_bytes()
        self.assertEqual(self.social(ACEPTAR, datos, usar_prueba=False), SIN_SESION)
        self.assertEqual(self.social(ACEPTAR, datos, cliente=build_opener()), SIN_SESION)
        self.assertEqual(self.social(ACEPTAR, datos, cabecera=False), NO_AUTORIZADA)
        self.assertEqual(self.social(ACEPTAR, {**datos, "destinatario_id": 4}), INVALIDA)
        self.assertEqual(self.social(ACEPTAR, {"solicitud_id": datos["solicitud_id"] + 1}), NO_SOLICITUD)
        self.assertEqual(self.social("solicitudes"), entrada)
        self.assertEqual(self.perfil(1)["conexion"], "recibida")
        self.assertEqual(self.perfil(4)["amigos"], [ANA, LUIS])
        self.assertEqual(self.base.read_bytes(), pendiente)
        self.entrar("maria")
        self.assertEqual(self.social("recomendaciones"), recomendaciones)
        self.entrar("carlos")
        with ThreadPoolExecutor(max_workers=2) as pool:
            intentos = list(pool.map(lambda _: self.social(ACEPTAR, datos), range(2)))
        self.assertCountEqual(intentos, [OK, NO_SOLICITUD])
        self.assertEqual(self.social("solicitudes"), VACIA)
        self.assertEqual(self.perfil(1)["conexion"], "amistad")
        self.assertEqual(self.perfil(4)["amigos"], [MARIA, ANA, LUIS])
        self.assertEqual(self.social(ENVIAR, {"destinatario_id": 1}), CONFLICTO)
        self.entrar("maria")
        self.assertEqual(self.perfil(4)["conexion"], "amistad")
        self.assertEqual(self.perfil(1)["amigos"], [ANA, LUIS, CARLOS])
        self.assertEqual(self.social("recomendaciones"), (200, {"usuario": MARIA, "recomendaciones": []}))

    def test_interfaz_social_servida_por_rutas_explicitas(self):
        _, html = self.leer("/")
        for id in ("form-personas", "dialogo-perfil", "dialogo-amigos", "solicitudes"):
            self.assertIn(f'id="{id}"', html)
        _, cliente = self.leer("/src/cliente_api.js")
        self.assertIn('from "./social.js"', cliente)
        tipo, modulo = self.leer("/src/social.js")
        self.assertIn(tipo, ("text/javascript", "application/javascript"))
        for ruta in ("personas?", "perfil?", EDITAR, ENVIAR, ACEPTAR):
            self.assertIn(ruta, modulo)
        with self.assertRaises(HTTPError) as error:
            urlopen(self.url + "/src/no-publicado.js", timeout=2)
        with error.exception as respuesta:
            self.assertEqual(respuesta.code, 404)
