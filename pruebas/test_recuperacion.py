import unittest
from contextlib import ExitStack
from http.cookiejar import CookieJar
from urllib.error import HTTPError
from urllib.request import HTTPCookieProcessor, build_opener, urlopen

import fixtures_nativas as nativas
import test_integracion as integracion


SOLICITAR = "autenticacion/recuperar"
RESTABLECER = "autenticacion/restablecer"
SESION = "autenticacion/sesion"
CORREO = "maria@unipamplona.edu.co"
ANTERIOR = "PamplonaDemo2026!"
NUEVA = "UnaClaveNueva2026!"
ACEPTADA = (202, {"mensaje": "Si el correo está registrado, habrá un enlace de recuperación en el buzón de demostración."})
INVALIDO = (400, {"error": "El enlace de recuperación no es válido o ha vencido."})
SIN_SESION = (401, {"error": "Inicia sesión para continuar."})
SIN_ACCESO = (401, {"error": "Correo o contraseña incorrectos."})
SIN_DEMO = (503, {"error": "La recuperación solo está disponible en modo demostración."})
SIN_ENLACE = (1, "", "No hay un enlace vigente para ese correo o no se pudo leer la base.\n")


class Recuperacion(unittest.TestCase):
    api = integracion.Integracion.api
    ingresar = integracion.Integracion.ingresar
    leer = integracion.Integracion.leer

    def setUp(self):
        self.base = nativas.base_temporal(self)
        integracion.Integracion.preparar_cliente(self)

    def iniciar(self, *opciones, salida=None):
        self.url = nativas.iniciar(self.base, salida or self.addCleanup, *opciones)

    def buzon(self, correo=CORREO):
        return nativas.ejecutar_pl("scripts/leer_buzon.pl", self.base, correo)

    def solicitar(self):
        estado, cuerpo, headers = self.api(SOLICITAR, {"correo": f" {CORREO.upper()} "})
        self.assertEqual((estado, cuerpo), ACEPTADA)
        self.assertEqual(headers.get("Cache-Control"), "no-store")
        self.assertNotIn("Set-Cookie", headers)
        self.assertEqual(self.base.stat().st_mode & 0o777, 0o600)
        estado, salida, error = self.buzon()
        token = salida.removesuffix("\n")
        self.assertEqual((estado, salida, error), (0, f"{token}\n", ""))
        self.assertRegex(token, r"\A[0-9a-f]{64}\Z")
        return token

    def restablecer(self, token, clave=NUEVA, **opciones):
        return self.api(RESTABLECER, {"token": token, "clave": clave}, **opciones)[:2]

    def test_buzon_privado_se_conserva_en_la_base_tras_reiniciar(self):
        with ExitStack() as demo:
            self.iniciar("--demo", salida=demo.callback)
            token = self.solicitar()
        inicial = self.base.stat()
        self.assertEqual(inicial.st_mode & 0o777, 0o600)
        contenido = self.base.read_bytes()
        self.iniciar("--demo")
        self.assertEqual(self.buzon(), (0, f"{token}\n", ""))
        self.assertEqual((self.base.stat().st_ino, self.base.stat().st_mode, self.base.read_bytes()),
                         (inicial.st_ino, inicial.st_mode, contenido))

    def test_base_insegura_no_se_modifica(self):
        nativas.crear_base(self.base)
        self.base.chmod(0o640)
        antes = self.base.read_bytes()
        self.assertEqual(nativas.arrancar_rechazado(self.base, "--demo"), (1, "", nativas.ERROR_ARRANQUE))
        self.assertEqual(self.buzon(), SIN_ENLACE)
        self.assertEqual((self.base.stat().st_mode & 0o777, self.base.read_bytes()), (0o640, antes))
        self.assertEqual(set(self.base.parent.iterdir()), {self.base})

    def test_base_no_sigue_un_enlace_simbolico(self):
        destino = self.base.with_name("destino.db")
        nativas.crear_base(destino)
        antes = destino.read_bytes()
        self.base.symlink_to(destino)
        self.assertEqual(nativas.arrancar_rechazado(self.base, "--demo"), (1, "", nativas.ERROR_ARRANQUE))
        self.assertEqual(self.buzon(), SIN_ENLACE)
        self.assertEqual(self.base.readlink(), destino)
        self.assertEqual((destino.stat().st_mode & 0o777, destino.read_bytes()), (0o600, antes))
        self.assertEqual(set(self.base.parent.iterdir()), {self.base, destino})

    def test_solicitud_generica_y_restablecimiento_de_un_solo_uso(self):
        self.iniciar("--demo")
        otro_cliente = build_opener(HTTPCookieProcessor(CookieJar()))
        _, otra_sesion, _ = self.ingresar(cliente=otro_cliente)
        self.assertEqual(self.ingresar()[0], 200)
        viejo, token = self.solicitar(), self.solicitar()
        self.assertNotEqual(viejo, token)
        correo = self.buzon()
        antes = self.base.read_bytes()
        estado, cuerpo, headers = self.api(SOLICITAR, {"correo": "ausente@example.org"})
        self.assertEqual((estado, cuerpo), ACEPTADA)
        self.assertEqual(headers.get("Cache-Control"), "no-store")
        self.assertNotIn("Set-Cookie", headers)
        self.assertEqual(self.api(SOLICITAR, {"correo": "sin-arroba"})[:2],
                         (400, {"error": "Revisa el correo electrónico."}))
        self.assertEqual(self.api(SOLICITAR, {"correo": CORREO}, cabecera=False)[:2],
                         (403, {"error": "Petición no autorizada."}))
        self.assertEqual(self.restablecer(token, cabecera=False), (403, {"error": "Petición no autorizada."}))
        self.assertEqual(self.restablecer(token, "corta"), (400, {"error": "Revisa la nueva contraseña."}))
        self.assertEqual(self.restablecer(viejo), INVALIDO)
        self.assertEqual(self.restablecer("inválido"), INVALIDO)
        self.assertEqual(self.buzon(), correo)
        self.assertEqual(self.buzon("ausente@example.org"), SIN_ENLACE)
        self.assertEqual(self.base.read_bytes(), antes)
        self.assertEqual(self.api(SESION)[:2], (200, {"usuario": {"id": 1, "nombre": "María Fernández"}}))
        self.assertEqual(self.restablecer(token), (200, {"mensaje": "Contraseña restablecida. Ya puedes iniciar sesión."}))
        self.assertEqual(self.api(SESION)[:2], SIN_SESION)
        self.pruebas_sesion[self.url] = otra_sesion["prueba_sesion"]
        self.assertEqual(self.api(SESION, cliente=otro_cliente)[:2], SIN_SESION)
        self.assertEqual(self.buzon(), SIN_ENLACE)
        restablecida = self.base.read_bytes()
        self.assertEqual(self.restablecer(token, "OtraClave2026!"), INVALIDO)
        self.assertEqual(self.ingresar(CORREO, ANTERIOR)[:2], SIN_ACCESO)
        self.assertEqual(self.base.read_bytes(), restablecida)
        self.assertEqual(self.ingresar(CORREO, NUEVA)[0], 200)
        for log in self.base.parent.glob("servidor-*.log"):
            self.assertNotIn(token, log.read_text())
            self.assertNotIn(viejo, log.read_text())

    def test_enlace_vencido_no_restablece_ni_revoca(self):
        with ExitStack() as demo:
            self.iniciar("--demo", salida=demo.callback)
            estado, sesion, _ = self.ingresar()
            self.assertEqual(estado, 200)
            token = self.solicitar()
        # Expiración coherente en otra base, sin cambiar el reloj ni el snapshot original.
        original = self.base
        antes = original.read_bytes()
        hechos = nativas.leer_base(original)
        self.assertCountEqual([fila[0] for fila in hechos if fila[0] in ("recuperacion", "buzon_demo")],
                              ["recuperacion", "buzon_demo"])
        self.base = original.with_name("vencido.db")
        nativas.crear_base(self.base, [
            (*fila[:-1], 1) if fila[0] in ("recuperacion", "buzon_demo") else fila for fila in hechos
        ])
        self.iniciar("--demo")
        self.pruebas_sesion[self.url] = sesion["prueba_sesion"]
        vencida = self.base.read_bytes()
        self.assertEqual(self.buzon(), SIN_ENLACE)
        self.assertEqual(self.restablecer(token), INVALIDO)
        self.assertEqual(self.api(SESION)[:2], (200, {"usuario": sesion["usuario"]}))
        self.assertEqual(self.ingresar(CORREO, NUEVA)[:2], SIN_ACCESO)
        self.assertEqual(self.base.read_bytes(), vencida)
        self.assertEqual(original.read_bytes(), antes)
        self.assertEqual(self.ingresar(CORREO, ANTERIOR)[0], 200)

    def test_modo_normal_no_emite_ni_acepta_enlaces(self):
        with ExitStack() as demo:
            self.iniciar("--demo", salida=demo.callback)
            token = self.solicitar()
        self.iniciar()
        correo = self.buzon()
        self.assertEqual(correo, (0, f"{token}\n", ""))
        antes = self.base.read_bytes()
        self.assertEqual(self.api(SOLICITAR, {"correo": CORREO})[:2], SIN_DEMO)
        self.assertEqual(self.restablecer(token), SIN_DEMO)
        self.assertEqual(self.buzon(), correo)
        self.assertEqual(self.ingresar(CORREO, NUEVA)[:2], SIN_ACCESO)
        self.assertEqual(self.base.read_bytes(), antes)
        self.assertEqual(self.ingresar(CORREO, ANTERIOR)[0], 200)

    def test_modo_normal_conserva_registro_ingreso_sesion_y_salida_sin_buzon(self):
        self.iniciar()
        datos = {"nombre": "Érika O'Neill", "programa": "Sistemas",
                 "correo": "erika@EXAMPLE.ORG", "clave": "01234567", "token": "no se usa"}
        registro = "autenticacion/registro"
        self.assertEqual(self.api(registro, {**datos, "clave": "0123456"})[:2],
                         (400, {"error": "Revisa los datos de la cuenta."}))
        estado, cuenta, _ = self.api(registro, datos)
        self.assertEqual(estado, 201)
        self.assertEqual(self.api(SESION)[:2], SIN_SESION)
        self.assertEqual(self.ingresar("erika@example.org", datos["clave"])[0], 200)
        usuario = {"id": cuenta["usuario_id"], "nombre": datos["nombre"]}
        self.assertEqual(self.api(SESION)[:2], (200, {"usuario": usuario}))
        self.assertEqual(self.api("recomendaciones")[:2], (200, {"usuario": usuario, "recomendaciones": []}))
        self.assertEqual(self.api("autenticacion/salir", {"token": "no se usa"})[:2], (200, {"estado": "ok"}))
        self.assertEqual(self.api(SESION)[:2], SIN_SESION)
        self.assertEqual(self.api(SOLICITAR, {"correo": datos["correo"]})[:2], SIN_DEMO)
        self.assertEqual(self.buzon(datos["correo"]), SIN_ENLACE)
        self.assertEqual({ruta.name for ruta in self.base.parent.iterdir() if ruta.suffix != ".log"},
                         {self.base.name, self.base.name + ".persistencia.lock"})

    def test_pantallas_servidas_y_buzon_no_publicado(self):
        self.iniciar("--demo")
        self.assertIn('href="/recuperar"', self.leer("/")[1])
        self.assertIn('id="form-recuperar"', self.leer("/recuperar")[1])
        self.assertIn('id="form-restablecer"', self.leer("/restablecer")[1])
        token = self.solicitar()
        for nombre in (self.base.name, self.base.name + ".persistencia.lock", self.base.name + ".correo.db"):
            with self.subTest(nombre=nombre), self.assertRaises(HTTPError) as error:
                urlopen(f"{self.url}/{nombre}", timeout=2)
            with error.exception as respuesta:
                self.assertEqual(respuesta.code, 404)
                self.assertNotIn(token.encode(), respuesta.read())
