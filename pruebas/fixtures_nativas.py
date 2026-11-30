"""Servidores y snapshots aislados para las pruebas HTTP y de terminal."""

import json
import socket
import subprocess
import time
from contextlib import ExitStack
from pathlib import Path
from tempfile import TemporaryDirectory
from urllib.error import URLError
from urllib.request import urlopen


RAIZ = Path(__file__).resolve().parents[1]
FIXTURES = "pruebas/fixtures_nativas.pl"
ERROR_ARRANQUE = "No se pudo abrir la base Prolog; usa un archivo nativo privado o una ruta nueva.\n"


def comando_pl(script, *args):
    return ["swipl", "-q", "-s", str(RAIZ / script), "--", *map(str, args)]


def ejecutar_pl(script, *args, entrada=None, entorno=None, timeout=5):
    proceso = subprocess.run(comando_pl(script, *args), cwd=RAIZ, input=entrada,
                             env=entorno, capture_output=True, encoding="utf-8", timeout=timeout)
    return proceso.returncode, proceso.stdout, proceso.stderr


def base_temporal(caso, nombre="demo.db"):
    return Path(caso.enterContext(TemporaryDirectory())) / nombre


def comando_servidor(base, *opciones):
    with socket.socket() as socket_puerto:
        socket_puerto.bind(("127.0.0.1", 0))
        puerto = socket_puerto.getsockname()[1]
    return puerto, comando_pl("backend/servidor.pl", puerto, base, *opciones)


def arrancar_rechazado(base, *opciones):
    _, comando = comando_servidor(base, *opciones)
    proceso = subprocess.run(comando, cwd=base.parent, capture_output=True, encoding="utf-8",
                             timeout=5, umask=0)
    return proceso.returncode, proceso.stdout, proceso.stderr


def iniciar(base, cleanup, *opciones):
    puerto, comando = comando_servidor(base, *opciones)
    url = f"http://127.0.0.1:{puerto}"
    with (base.parent / f"servidor-{puerto}.log").open("w+", encoding="utf-8") as log:
        proceso = subprocess.Popen(comando, stdout=log, stderr=log, cwd=base.parent, umask=0)
        cleanup(detener, proceso)
        limite = time.monotonic() + 5
        while time.monotonic() < limite and proceso.poll() is None:
            try:
                with urlopen(url + "/", timeout=0.2):
                    return url
            except URLError:
                time.sleep(0.05)
        log.seek(0)
        raise RuntimeError(f"El servidor no inició (salida: {proceso.poll()}):\n{log.read()}")


def detener(proceso):
    if proceso.poll() is None:
        proceso.terminate()
        try:
            proceso.wait(timeout=3)
        except subprocess.TimeoutExpired:
            proceso.kill()
            proceso.wait()


def crear_demo(base):
    """Inicializa una base nueva por el CLI público y libera su candado."""
    with ExitStack() as servidor:
        iniciar(base, servidor.callback, "--demo")


def crear_base(base, hechos=()):
    estado, salida, error = ejecutar_pl(FIXTURES, "crear", base, entrada=json.dumps(list(hechos)))
    if (estado, salida, error) != (0, "", ""):
        raise RuntimeError(f"No se creó la fixture (salida: {estado}): {error}")


def leer_base(base):
    estado, salida, error = ejecutar_pl(FIXTURES, "leer", base)
    if (estado, error) != (0, ""):
        raise RuntimeError(f"No se leyó la fixture (salida: {estado}): {error}")
    return [tuple(fila) for fila in json.loads(salida)]
