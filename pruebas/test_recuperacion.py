import os
import sqlite3
import subprocess
import tempfile
import unittest
from contextlib import ExitStack, closing
from http.cookiejar import CookieJar
from pathlib import Path
from urllib.error import HTTPError
from urllib.request import HTTPCookieProcessor, build_opener, urlopen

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


class Recuperacion(unittest.TestCase):
    api = integracion.Integracion.api
    ingresar = integracion.Integracion.ingresar
    leer = integracion.Integracion.leer

    def setUp(self):
        temporal = tempfile.TemporaryDirectory()
        self.addCleanup(temporal.cleanup)
        self.base = Path(temporal.name) / "demo.sqlite"
        integracion.Integracion.crear_demo(self.base)
        integracion.Integracion.setUp(self)

    def iniciar(self, *opciones, salida=None):
        self.url = integracion.Integracion.iniciar(self.base, salida or self.addCleanup, *opciones)

    def buzon(self):
        archivo = Path(f"{self.base}.correo.sqlite")
        self.assertEqual(os.stat(archivo).st_mode & 0o777, 0o600)
        sql = (f"SELECT correo, '{self.url}/restablecer#token=' || token AS enlace "
               "FROM mensajes WHERE expira > unixepoch();")
        resultado = subprocess.run(["sqlite3", "-readonly", str(archivo), sql],
                                   capture_output=True, text=True, check=False)
        self.assertEqual((resultado.returncode, resultado.stderr), (0, ""))
        return resultado.stdout

    def solicitar(self):
        estado, cuerpo, headers = self.api(SOLICITAR, {"correo": f" {CORREO.upper()} "})
        self.assertEqual((estado, cuerpo), ACEPTADA)
        self.assertEqual(headers.get("Cache-Control"), "no-store")
        self.assertNotIn("Set-Cookie", headers)
        correo = self.buzon()
        prefijo = f"{CORREO}|{self.url}/restablecer#token="
        self.assertTrue(correo.startswith(prefijo))
        token = correo[len(prefijo):].removesuffix("\n")
        self.assertRegex(token, r"\A[0-9a-f]{64}\Z")
        return token

    def restablecer(self, token, clave=NUEVA, **opciones):
        return self.api(RESTABLECER, {"token": token, "clave": clave}, **opciones)[:2]

    def preparar_buzon(self):
        resultado = subprocess.run(
            ["swipl", "-q", "-s", str(integracion.RAIZ / "backend" / "recuperacion.pl"),
             "-g", "current_prolog_flag(argv, [Base]), "
                   "catch(preparar_buzon(Base, Buzon), error(permission_error(open, private_mailbox, _), _), "
                   "(writeln(user_error, 'Buzón no privado'), halt(1))), writeln(Buzon), halt",
             "--", str(self.base)], cwd=self.base.parent, capture_output=True, text=True, timeout=5, umask=0)
        return resultado.returncode, resultado.stdout, resultado.stderr

    def test_buzon_privado_se_crea_y_se_reutiliza(self):
        archivo = Path(f"{self.base}.correo.sqlite")
        esperado = (0, f"{archivo}\n", "")
        self.assertEqual(self.preparar_buzon(), esperado)
        inicial = archivo.stat()
        self.assertEqual(inicial.st_mode & 0o777, 0o600)
        contenido = archivo.read_bytes()
        self.assertEqual(self.preparar_buzon(), esperado)
        self.assertEqual((archivo.stat().st_ino, archivo.stat().st_mode, archivo.read_bytes()),
                         (inicial.st_ino, inicial.st_mode, contenido))

    def test_buzon_inseguro_no_se_modifica(self):
        archivo = Path(f"{self.base}.correo.sqlite")
        archivo.touch()
        archivo.chmod(0o640)
        resultado = self.preparar_buzon()
        self.assertEqual((resultado, archivo.stat().st_mode & 0o777, archivo.stat().st_size),
                         ((1, "", "Buzón no privado\n"), 0o640, 0))

    def test_buzon_no_sigue_un_enlace_simbolico(self):
        archivo = Path(f"{self.base}.correo.sqlite")
        destino = self.base.with_name("destino.sqlite")
        destino.touch()
        destino.chmod(0o600)
        archivo.symlink_to(destino)
        resultado = self.preparar_buzon()
        self.assertEqual((resultado, archivo.readlink(), destino.stat().st_mode & 0o777, destino.stat().st_size),
                         ((1, "", "Buzón no privado\n"), destino, 0o600, 0))

    def test_solicitud_generica_y_restablecimiento_de_un_solo_uso(self):
        self.iniciar("--demo")
        otro_cliente = build_opener(HTTPCookieProcessor(CookieJar()))
        _, otra_sesion, _ = self.ingresar(cliente=otro_cliente)
        self.assertEqual(self.ingresar()[0], 200)
        viejo, token = self.solicitar(), self.solicitar()
        self.assertNotEqual(viejo, token)
        correo = self.buzon()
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
        self.assertEqual(self.api(SESION)[:2], (200, {"usuario": {"id": 1, "nombre": "María Fernández"}}))
        self.assertEqual(self.restablecer(token), (200, {"mensaje": "Contraseña restablecida. Ya puedes iniciar sesión."}))
        self.assertEqual(self.api(SESION)[:2], SIN_SESION)
        self.pruebas_sesion[self.url] = otra_sesion["prueba_sesion"]
        self.assertEqual(self.api(SESION, cliente=otro_cliente)[:2], SIN_SESION)
        self.assertEqual(self.buzon(), "")
        self.assertEqual(self.restablecer(token, "OtraClave2026!"), INVALIDO)
        self.assertEqual(self.ingresar(CORREO, ANTERIOR)[:2], SIN_ACCESO)
        self.assertEqual(self.ingresar(CORREO, NUEVA)[0], 200)
        for log in self.base.parent.glob("servidor-*.log"):
            self.assertNotIn(token, log.read_text())
            self.assertNotIn(viejo, log.read_text())

    def test_enlace_vencido_no_restablece_ni_revoca(self):
        self.iniciar("--demo")
        self.assertEqual(self.ingresar()[0], 200)
        token = self.solicitar()
        # Simula el transcurso de los 15 minutos sin esperar ni cambiar el reloj del servidor.
        with closing(sqlite3.connect(self.base)) as base, base:
            base.execute("UPDATE recuperaciones SET expira = unixepoch() - 1")
        self.assertEqual(self.restablecer(token), INVALIDO)
        self.assertEqual(self.api(SESION)[0], 200)
        self.assertEqual(self.ingresar(CORREO, NUEVA)[:2], SIN_ACCESO)
        self.assertEqual(self.ingresar(CORREO, ANTERIOR)[0], 200)

    def test_modo_normal_no_emite_ni_acepta_enlaces(self):
        with ExitStack() as demo:
            self.iniciar("--demo", salida=demo.callback)
            token = self.solicitar()
        self.iniciar()
        correo = self.buzon()
        self.assertEqual(self.api(SOLICITAR, {"correo": CORREO})[:2], SIN_DEMO)
        self.assertEqual(self.restablecer(token), SIN_DEMO)
        self.assertEqual(self.buzon(), correo)
        self.assertEqual(self.ingresar(CORREO, NUEVA)[:2], SIN_ACCESO)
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
        self.assertFalse(Path(f"{self.base}.correo.sqlite").exists())

    def test_pantallas_servidas_y_buzon_no_publicado(self):
        self.iniciar("--demo")
        self.assertIn('href="/recuperar"', self.leer("/")[1])
        self.assertIn('id="form-recuperar"', self.leer("/recuperar")[1])
        self.assertIn('id="form-restablecer"', self.leer("/restablecer")[1])
        with self.assertRaises(HTTPError) as error:
            urlopen(f"{self.url}/{self.base.name}.correo.sqlite", timeout=2)
        with error.exception as respuesta:
            self.assertEqual(respuesta.code, 404)
