import unittest
from contextlib import ExitStack
from urllib.request import build_opener

import fixtures_nativas as nativas
import test_integracion as integracion
import test_social as social
import test_moderacion as moderacion


BANDEJA = "mensajes"
ENVIAR = "mensajes/enviar"
VACIA = (200, {"conversaciones": [], "total_spam": 0})
AUTOMENSAJE = (400, {"error": "No puedes enviarte mensajes."})


def hilo(id, cursor=""):
    return f"mensajes/hilo?id={id}{cursor}"


def resumen(persona, texto, bandeja="principal"):
    return {"persona": persona, "ultimo_texto": texto, "bandeja": bandeja}


class Mensajes(unittest.TestCase):
    api, ingresar = social.Social.api, social.Social.ingresar
    entrar, social = social.Social.entrar, social.Social.social
    nueva_cuenta = moderacion.Moderacion.nueva_cuenta

    def setUp(self):
        self.base = nativas.base_temporal(self)
        self.servidor = self.enterContext(ExitStack())
        self.url = nativas.iniciar(self.base, self.servidor.callback, "--demo")
        integracion.Integracion.preparar_cliente(self)

    def enviar(self, destino, texto):
        estado, cuerpo = self.social(ENVIAR, {"destinatario_id": destino, "texto": texto})
        self.assertEqual((estado, cuerpo), (201, {"mensaje_id": cuerpo.get("mensaje_id")}))
        self.assertIsInstance(cuerpo["mensaje_id"], int)
        return cuerpo["mensaje_id"]

    def comprobar_hilo(self, persona, mensajes, bandeja="principal", anteriores=False, cursor=""):
        estado, cuerpo = self.social(hilo(persona["id"], cursor))
        self.assertEqual(estado, 200)
        self.assertEqual(set(cuerpo), {"persona", "bandeja", "mensajes", "hay_anteriores"})
        self.assertEqual((cuerpo["persona"], cuerpo["bandeja"], cuerpo["hay_anteriores"]),
                         (persona, bandeja, anteriores))
        self.assertEqual(len(cuerpo["mensajes"]), len(mensajes))
        for mensaje, (id, texto, propio) in zip(cuerpo["mensajes"], mensajes):
            self.assertIsInstance(mensaje["enviado_en"], int)
            self.assertGreater(mensaje["enviado_en"], 0)
            self.assertEqual(mensaje, {"id": id, "texto": texto, "propio": propio,
                                       "enviado_en": mensaje["enviado_en"]})
        return cuerpo

    def test_aislamiento_validacion_y_persistencia_tras_reinicio(self):
        self.entrar("maria")
        texto = "¿Hola?\n<script>literal</script> — ñ '"
        datos = {"destinatario_id": 4, "texto": texto}
        inicial_db = self.base.read_bytes()
        for ruta, cuerpo in [(BANDEJA, None), (hilo(4), None), (ENVIAR, datos)]:
            self.assertEqual(self.social(ruta, cuerpo, usar_prueba=False), social.SIN_SESION)
            self.assertEqual(self.social(ruta, cuerpo, cliente=build_opener()), social.SIN_SESION)
        self.assertEqual(self.social(ENVIAR, datos, cabecera=False), social.NO_AUTORIZADA)
        for ruta in ["mensajes?usuario_id=4", "mensajes/hilo", hilo("4+OR+1"),
                     hilo(4, "&id=2"), hilo(4, "&usuario_id=2"), hilo(4, "&antes=0"),
                     hilo(4, "&antes=1e2"), hilo("9223372036854775808"), hilo("1" * 300)]:
            self.assertEqual(self.social(ruta), social.INVALIDA)
        for invalido in [{"remitente_id": 2}, {"usuario_id": 4}, {"destinatario_id": "4"},
                         {"texto": "  \n\t"}, {"texto": "x" * 1001}, {"texto": "x" * 9000},
                         {"texto": "x\x00"}, {"texto": 4}]:
            self.assertEqual(self.social(ENVIAR, datos | invalido), social.INVALIDA)
        self.assertEqual(self.social(ENVIAR + "?remitente_id=2", datos), social.INVALIDA)
        self.assertEqual(self.social(ENVIAR, datos | {"destinatario_id": 999}), social.NO_PERSONA)
        self.assertEqual(self.social(ENVIAR, datos | {"destinatario_id": 1}), AUTOMENSAJE)
        self.assertEqual(self.social(hilo(1)), AUTOMENSAJE)
        self.assertEqual(self.social(hilo(999)), social.NO_PERSONA)
        self.assertEqual(self.social(BANDEJA), VACIA)
        self.comprobar_hilo(social.CARLOS, [])

        self.assertEqual(self.base.read_bytes(), inicial_db)
        enviado = self.enviar(4, texto)
        self.assertEqual(enviado, 1)
        self.entrar("ana")
        self.assertEqual(self.social(BANDEJA), VACIA)
        self.comprobar_hilo(social.CARLOS, [])
        self.comprobar_hilo(social.MARIA, [])
        otro = self.enviar(4, "Solo para Carlos, de Ana")
        self.entrar("carlos")
        self.assertEqual(self.social(BANDEJA), (200, {"total_spam": 0, "conversaciones": [
            resumen(social.ANA, "Solo para Carlos, de Ana"), resumen(social.MARIA, texto)]}))
        self.comprobar_hilo(social.MARIA, [(enviado, texto, False)])
        recibido = self.enviar(1, "Te leo")
        self.comprobar_hilo(social.ANA, [(otro, "Solo para Carlos, de Ana", False)])
        self.entrar("maria")
        self.assertEqual(self.social(BANDEJA), (200, {"total_spam": 0, "conversaciones": [
            resumen(social.CARLOS, "Te leo")]}))
        esperado = [(enviado, texto, True), (recibido, "Te leo", False)]
        previo = self.comprobar_hilo(social.CARLOS, esperado)
        self.comprobar_hilo(social.ANA, [])
        guardada = self.base.read_bytes()
        self.servidor.close()
        self.url = nativas.iniciar(self.base, self.addCleanup)
        self.assertEqual(self.base.read_bytes(), guardada)
        self.entrar("maria")
        self.assertEqual(self.comprobar_hilo(social.CARLOS, esperado), previo)
        self.assertEqual(self.enviar(4, "Después del reinicio"), recibido + 1)

    def test_cuatro_cinco_solo_saliente_y_amistad_confirmada(self):
        self.entrar("carlos")
        desde = self.enviar(1, "Hola María")
        self.enviar(2, "Hola Ana")
        self.entrar("natalia")
        hacia = self.enviar(4, "Hola Carlos")
        for cuenta in ("ana", "luis", "natalia", "maria"):
            self.entrar(cuenta)
            self.assertEqual(self.social("reportes", {"destinatario_id": 4, "motivo": "otro"}),
                             (201, {"estado": "ok"}))
        mensajes = [(desde, "Hola María", False)]
        self.assertEqual(self.social(BANDEJA), (200, {"total_spam": 0, "conversaciones": [
            resumen(social.CARLOS, "Hola María")]}))
        inicial = self.comprobar_hilo(social.CARLOS, mensajes)

        self.nueva_cuenta("quinto")
        self.assertEqual(self.social("reportes", {"destinatario_id": 4, "motivo": "spam"}),
                         (201, {"estado": "ok"}))
        self.entrar("ana")
        self.assertEqual(self.social(BANDEJA), (200, {"total_spam": 0, "conversaciones": [
            resumen(social.CARLOS, "Hola Ana")]}))
        self.entrar("natalia")
        self.assertEqual(self.social(BANDEJA), (200, {"total_spam": 0, "conversaciones": [
            resumen(social.CARLOS, "Hola Carlos")]}))
        self.comprobar_hilo(social.CARLOS, [(hacia, "Hola Carlos", True)])
        self.entrar("maria")
        spam = (200, {"total_spam": 1, "conversaciones": [resumen(social.CARLOS, "Hola María", "spam")]})
        self.assertEqual(self.social(BANDEJA), spam)
        self.assertEqual(self.comprobar_hilo(social.CARLOS, mensajes, "spam"), inicial | {"bandeja": "spam"})
        estado, solicitud = self.social("solicitudes/enviar", {"destinatario_id": 4})
        self.assertEqual(estado, 201)
        self.assertEqual(self.social(BANDEJA), spam)
        self.entrar("carlos")
        self.assertEqual(self.social("solicitudes/aceptar", solicitud), (200, {"estado": "ok"}))
        self.entrar("maria")
        self.assertEqual(self.social(BANDEJA), (200, {"total_spam": 0, "conversaciones": [
            resumen(social.CARLOS, "Hola María")]}))
        self.assertEqual(self.comprobar_hilo(social.CARLOS, mensajes), inicial)

    def test_historial_paginado_sin_perder_mensajes(self):
        self.entrar("maria")
        enviados = [(self.enviar(4, texto), texto, True) for texto in map(str, range(51))]
        self.comprobar_hilo(social.CARLOS, enviados[1:], anteriores=True)
        self.comprobar_hilo(social.CARLOS, enviados[:1], cursor=f"&antes={enviados[1][0]}")
        self.comprobar_hilo(social.CARLOS, [], cursor=f"&antes={enviados[0][0]}")
        self.assertEqual(self.social(BANDEJA), (200, {"conversaciones": [
            resumen(social.CARLOS, "50")], "total_spam": 0}))

    def test_interfaz_de_mensajes_servida(self):
        _, html = integracion.Integracion.leer(self, "/")
        for id in ("tab-mensajes", "tab-spam", "filtro-mensajes", "form-mensaje", "historial-mensajes"):
            self.assertIn(f'id="{id}"', html)
        tipo, modulo = integracion.Integracion.leer(self, "/src/mensajes.js")
        self.assertIn(tipo, ("text/javascript", "application/javascript"))
        self.assertIn("mensajes/enviar", modulo)
