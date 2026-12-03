import errno
import fcntl
import json
import os
import pty
import signal
import termios
import socket
import subprocess
import tempfile
import time
import unittest
from http.cookiejar import CookieJar
from pathlib import Path
from urllib.error import URLError
from urllib.request import HTTPCookieProcessor, Request, build_opener, urlopen


RAIZ = Path(__file__).resolve().parents[1]
LANZADOR = RAIZ / "iniciar-demo.sh"


class IniciarDemo(unittest.TestCase):
    def test_abre_servidor_listo_y_alterna_puerto_ocupado(self):
        for ocupado, predeterminado in ((False, False), (True, False), (True, True)):
            with self.subTest(ocupado=ocupado, predeterminado=predeterminado), tempfile.TemporaryDirectory() as temporal:
                ruta = Path(temporal)
                opener = ruta / 'xdg-open'
                opener.write_text('#!/bin/sh\nprintf "%s" "$1" > "$TMPDIR/url.tmp" && mv "$TMPDIR/url.tmp" "$TMPDIR/url"\n')
                opener.chmod(0o755)
                with socket.socket() as listener:
                    try:
                        listener.bind(('127.0.0.1', 8094 if predeterminado else 0))
                    except OSError as error:
                        if not predeterminado or error.errno != errno.EADDRINUSE:
                            raise
                        # Ya hay un servicio: no lo consultamos ni lo alteramos.
                        listener.close()
                    puerto = 8094 if predeterminado else listener.getsockname()[1]
                    if listener.fileno() != -1:
                        if ocupado:
                            listener.listen()
                        else:
                            listener.close()
                    env = {**os.environ, 'TMPDIR': temporal, 'PATH': temporal + os.pathsep + os.environ['PATH']}
                    with tempfile.TemporaryFile(mode='w+') as salida:
                        argumentos = [] if predeterminado else [str(puerto)]
                        proceso = subprocess.Popen(['bash', str(LANZADOR), *argumentos], env=env,
                                                   stdout=salida, stderr=subprocess.STDOUT, start_new_session=True)
                        try:
                            limite = time.monotonic() + 45
                            while time.monotonic() < limite and proceso.poll() is None and not (ruta / 'url').exists():
                                time.sleep(0.1)
                            salida.seek(0)
                            self.assertTrue((ruta / 'url').exists(), salida.read())
                            url = (ruta / 'url').read_text()
                            self.assertRegex(url, r'^http://127\.0\.0\.1:[0-9]+/$')
                            elegido = int(url.split(':')[-1][:-1])
                            self.assertEqual(elegido == puerto, not ocupado)
                            with urlopen(url, timeout=3) as respuesta:
                                self.assertEqual(respuesta.status, 200)
                            cliente = build_opener(HTTPCookieProcessor(CookieJar()))
                            peticion = Request(url + 'api/autenticacion/ingreso', json.dumps({
                                'correo': 'maria@unipamplona.edu.co', 'clave': 'PamplonaDemo2026!'
                            }).encode(), {'Content-Type': 'application/json', 'X-Pamplona-Request': '1'})
                            with cliente.open(peticion, timeout=3) as respuesta:
                                sesion = json.load(respuesta)
                            peticion = Request(url + 'api/recomendaciones', headers={
                                'X-Pamplona-Session': sesion['prueba_sesion']})
                            with cliente.open(peticion, timeout=3) as respuesta:
                                recomendaciones = json.load(respuesta)['recomendaciones']
                            carlos = next(r for r in recomendaciones if r['id'] == 4)
                            self.assertEqual((carlos['puntaje'], carlos['total_amigos_en_comun']), (24, 2))
                            peticion = Request(url + 'api/autenticacion/ingreso', json.dumps({
                                'correo': 'demo100@example.invalid', 'clave': 'PamplonaDemo2026!'
                            }).encode(), {'Content-Type': 'application/json', 'X-Pamplona-Request': '1'})
                            with cliente.open(peticion, timeout=3) as respuesta:
                                self.assertEqual(json.load(respuesta)['usuario']['id'], 100)
                            self.assertEqual(len(list(ruta.glob('*/*.db'))), 1)
                        finally:
                            if proceso.poll() is None:
                                os.killpg(proceso.pid, 15)
                            proceso.wait(timeout=10)

    def test_lanzamiento_y_catalogo_desde_otro_directorio(self):
        with tempfile.TemporaryDirectory() as temporal:
            with socket.socket() as s:
                s.bind(("127.0.0.1", 0))
                puerto = s.getsockname()[1]
            url = f"http://127.0.0.1:{puerto}"
            opener = Path(temporal) / 'xdg-open'
            opener.write_text('#!/bin/sh\nexit 0\n')
            opener.chmod(0o755)
            entorno = {**os.environ, "TMPDIR": temporal, "PATH": temporal + os.pathsep + os.environ['PATH']}
            with tempfile.TemporaryFile(mode="w+") as salida:
                proceso = subprocess.Popen(["bash", str(LANZADOR), str(puerto)], cwd=temporal,
                                           env=entorno, stdout=salida, stderr=subprocess.STDOUT)
                try:
                    limite = time.monotonic() + 45
                    while time.monotonic() < limite and proceso.poll() is None:
                        try:
                            with urlopen(url + "/", timeout=1) as respuesta:
                                self.assertEqual(respuesta.status, 200)
                            break
                        except URLError:
                            time.sleep(0.1)
                    else:
                        salida.seek(0)
                        self.fail(f"Servidor no inició (código {proceso.poll()}): {salida.read()}")
                    cliente = build_opener(HTTPCookieProcessor(CookieJar()))
                    peticion = Request(url + "/api/autenticacion/ingreso", json.dumps({
                        "correo": "maria@unipamplona.edu.co", "clave": "PamplonaDemo2026!"
                    }).encode(), {"Content-Type": "application/json", "X-Pamplona-Request": "1"})
                    with cliente.open(peticion, timeout=3) as respuesta:
                        sesion = json.load(respuesta)
                    self.assertEqual(sesion["usuario"]["nombre"], "María Fernández")
                    peticion = Request(url + "/api/recomendaciones", headers={
                        "X-Pamplona-Session": sesion["prueba_sesion"]})
                    with cliente.open(peticion, timeout=3) as respuesta:
                        recomendaciones = json.load(respuesta)["recomendaciones"]
                    carlos = next(r for r in recomendaciones if r["id"] == 4)
                    self.assertEqual((carlos["puntaje"], carlos["total_amigos_en_comun"]), (24, 2))
                    salida.seek(0)
                    texto = salida.read()
                    self.assertIn(url + "/", texto)
                    self.assertIn("maria@unipamplona.edu.co", texto)
                    self.assertIn("PamplonaDemo2026!", texto)
                    self.assertIn("Ctrl+C", texto)
                    bases = list(Path(temporal).glob("*/*.db"))
                    self.assertEqual(len(bases), 1)
                    self.assertIn(str(bases[0]), texto)
                    self.assertEqual(bases[0].parent.stat().st_mode & 0o777, 0o700)
                finally:
                    if proceso.poll() is None:
                        proceso.terminate()
                    proceso.wait(timeout=10)

    def test_abridores_fallan_o_usa_segundo(self):
        for falla_segundo in (False, True):
            with self.subTest(falla_segundo=falla_segundo), tempfile.TemporaryDirectory() as temporal:
                ruta = Path(temporal)
                for nombre, codigo in (('xdg-open', 1), ('wslview', int(falla_segundo))):
                    archivo = ruta / nombre
                    archivo.write_text(f'#!/bin/sh\nprintf "%s" "$1" > "$TMPDIR/{nombre}.tmp" '
                                       f'&& mv "$TMPDIR/{nombre}.tmp" "$TMPDIR/{nombre}.url"\nexit {codigo}\n')
                    archivo.chmod(0o755)
                with socket.socket() as s:
                    s.bind(('127.0.0.1', 0))
                    puerto = s.getsockname()[1]
                url = f'http://127.0.0.1:{puerto}/'
                env = {**os.environ, 'TMPDIR': temporal, 'PATH': temporal + os.pathsep + os.environ['PATH']}
                with tempfile.TemporaryFile(mode='w+') as salida, tempfile.TemporaryFile(mode='w+') as error:
                    proceso = subprocess.Popen(['bash', str(LANZADOR), str(puerto)], env=env,
                                               stdout=salida, stderr=error, start_new_session=True)
                    try:
                        limite = time.monotonic() + 45
                        while time.monotonic() < limite and proceso.poll() is None:
                            error.seek(0)
                            if (ruta / 'wslview.url').exists() and (not falla_segundo or 'manualmente' in error.read()):
                                break
                            time.sleep(0.1)
                        self.assertEqual((ruta / 'xdg-open.url').read_text(), url)
                        self.assertEqual((ruta / 'wslview.url').read_text(), url)
                        salida.seek(0)
                        self.assertIn('URL: ' + url, salida.read())
                        error.seek(0)
                        texto_error = error.read()
                        if falla_segundo:
                            self.assertIn('abre manualmente ' + url, texto_error)
                        else:
                            self.assertNotIn('manualmente', texto_error)
                        cliente = build_opener(HTTPCookieProcessor(CookieJar()))
                        peticion = Request(url + 'api/autenticacion/ingreso', json.dumps({
                            'correo': 'demo100@example.invalid', 'clave': 'PamplonaDemo2026!'
                        }).encode(), {'Content-Type': 'application/json', 'X-Pamplona-Request': '1'})
                        with cliente.open(peticion, timeout=3) as respuesta:
                            self.assertEqual(json.load(respuesta)['usuario']['id'], 100)
                        self.assertEqual(len(list(ruta.glob('*/*.db'))), 1)
                    finally:
                        if proceso.poll() is None:
                            proceso.terminate()
                        proceso.wait(timeout=10)

    def test_ctrl_c_no_mata_abridor_y_detiene_servidor(self):
        with tempfile.TemporaryDirectory() as temporal:
            ruta = Path(temporal)
            opener = ruta / 'xdg-open'
            opener.write_text('#!/bin/sh\nprintf "%s %s" "$$" "$1" > "$TMPDIR/abridor.tmp" '
                              '&& mv "$TMPDIR/abridor.tmp" "$TMPDIR/abridor"\nexec sleep 30\n')
            opener.chmod(0o755)
            segundo = ruta / 'wslview'
            segundo.write_text('#!/bin/sh\nexit 0\n')
            segundo.chmod(0o755)
            with socket.socket() as s:
                s.bind(('127.0.0.1', 0))
                puerto = s.getsockname()[1]
            env = {**os.environ, 'TMPDIR': temporal, 'PATH': temporal + os.pathsep + os.environ['PATH']}
            maestro, esclavo = pty.openpty()
            def terminal():
                os.setsid()
                fcntl.ioctl(esclavo, termios.TIOCSCTTY, 0)
            with tempfile.TemporaryFile(mode='w+') as salida:
                proceso = subprocess.Popen(['bash', str(LANZADOR), str(puerto)], stdin=esclavo,
                                           stdout=salida, stderr=salida, env=env, preexec_fn=terminal)
                os.close(esclavo)
                pid = None
                try:
                    limite = time.monotonic() + 45
                    while time.monotonic() < limite and proceso.poll() is None and not (ruta / 'abridor').exists():
                        time.sleep(0.1)
                    self.assertTrue((ruta / 'abridor').exists())
                    pid_texto, url = (ruta / 'abridor').read_text().split()
                    pid = int(pid_texto)
                    self.assertNotEqual(os.getpgid(pid), os.getpgid(proceso.pid))
                    with urlopen(url, timeout=3) as respuesta:
                        self.assertEqual(respuesta.status, 200)
                    os.write(maestro, b'\x03')
                    proceso.wait(timeout=10)
                    self.assertNotEqual(proceso.returncode, 0)
                    with socket.socket() as s:
                        s.bind(('127.0.0.1', puerto))
                    os.kill(pid, 0)  # El abridor puede ser el navegador del usuario.
                    with open(f'/proc/{pid}/stat') as estado:
                        self.assertNotEqual(estado.read().split(') ')[1][0], 'Z')
                finally:
                    if proceso.poll() is None:
                        proceso.kill()
                    proceso.wait(timeout=10)
                    if pid is not None:
                        try:
                            os.kill(pid, signal.SIGTERM)
                        except ProcessLookupError:
                            pass
                    os.close(maestro)

    def test_error_base_no_cambia_puerto_ni_abre(self):
        with tempfile.TemporaryDirectory() as temporal:
            ruta = Path(temporal)
            opener = ruta / 'xdg-open'
            opener.write_text('#!/bin/sh\nprintf abierto > "$TMPDIR/abierto"\n')
            opener.chmod(0o755)
            with socket.socket() as listener:
                listener.bind(('127.0.0.1', 0))
                listener.listen()
                puerto = listener.getsockname()[1]
                resultado = subprocess.run(['swipl', '-q', '-s', str(RAIZ / 'scripts/iniciar_demo.pl'),
                                            '--', str(puerto), str(ruta / 'ausente' / 'base.db')],
                    env={**os.environ, 'TMPDIR': temporal, 'PATH': temporal + os.pathsep + os.environ['PATH']},
                    capture_output=True, text=True, timeout=10)
            self.assertEqual(resultado.returncode, 1)
            self.assertEqual(resultado.stdout, '')
            self.assertIn('No se pudo abrir la base Prolog', resultado.stderr)
            self.assertNotIn('ocupado', resultado.stdout + resultado.stderr)
            self.assertEqual(sorted(p.name for p in ruta.iterdir()), ['xdg-open'])

    def test_fallo_temporal_no_abre_navegador(self):
        with tempfile.TemporaryDirectory() as temporal:
            ruta = Path(temporal)
            opener = ruta / 'xdg-open'
            opener.write_text('#!/bin/sh\ntouch "$TMPDIR-abierto"\n')
            opener.chmod(0o755)
            resultado = subprocess.run(['bash', str(LANZADOR)], env={**os.environ,
                'TMPDIR': str(ruta / 'inexistente'), 'PATH': temporal + os.pathsep + os.environ['PATH']},
                capture_output=True, text=True, timeout=10)
            self.assertNotEqual(resultado.returncode, 0)
            self.assertEqual(resultado.stdout, '')
            self.assertIn('mktemp', resultado.stderr)
            self.assertFalse((ruta / 'inexistente-abierto').exists())

    def test_dependencias_faltantes_no_crean_archivos(self):
        with tempfile.TemporaryDirectory() as temporal:
            ruta = Path(temporal)
            binarios = ruta / 'bin'
            binarios.mkdir()
            entorno = {**os.environ, 'PATH': str(binarios), 'TMPDIR': temporal}
            for dependencia in ('swipl', 'GNU sync'):
                with self.subTest(dependencia=dependencia):
                    resultado = subprocess.run(['/bin/bash', str(LANZADOR)], cwd=temporal, env=entorno,
                                               capture_output=True, text=True, timeout=5)
                    self.assertEqual((resultado.returncode, resultado.stdout, resultado.stderr),
                                     (1, '', f'Error: se necesita {dependencia} en PATH.\n'))
                    self.assertEqual(list(ruta.iterdir()), [binarios])
                if dependencia == 'swipl':
                    (binarios / 'swipl').symlink_to('/bin/false')

    def test_puertos_invalidos_no_crean_archivos(self):
        with tempfile.TemporaryDirectory() as temporal:
            for args in [("",), ("0",), ("65536",), ("abc",), ("-1",), ("1", "2")]:
                with self.subTest(args=args):
                    resultado = subprocess.run(["bash", str(LANZADOR), *args], cwd=temporal,
                                               env={**os.environ, "TMPDIR": temporal},
                                               capture_output=True, text=True, timeout=5)
                    self.assertEqual((resultado.returncode, resultado.stdout), (2, ""))
                    self.assertIn("puerto", resultado.stderr.lower())
                    self.assertEqual(list(Path(temporal).iterdir()), [])


if __name__ == "__main__":
    unittest.main()
