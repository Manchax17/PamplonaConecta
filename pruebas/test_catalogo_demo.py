import errno
import json
import os
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import time
import unittest
from contextlib import ExitStack, closing
from pathlib import Path

import test_integracion as integracion
import test_social as social


SCRIPT = integracion.RAIZ / "scripts" / "poblar_red.py"
CATALOGO = integracion.RAIZ / "datos" / "catalogo-social.json"
CLAVE = "PamplonaDemo2026!"
ANA = social.ANA
LUIS = social.LUIS
CARLOS = social.CARLOS
MARIA = social.MARIA
NATALIA = {"id": 5, "nombre": "Natalia Castro"}
BRUNO = {"id": 7, "nombre": "Bruno Plaza"}
EVA = {"id": 8, "nombre": "Eva Ronda"}
REUNION = "Nos vemos en la biblioteca para preparar la demo."
RESPUESTA = "De acuerdo, Ana. Llevo mis apuntes."
ENTRANTE = "Mensaje ficticio para comprobar la bandeja SPAM."
SALIENTE = "Mensaje saliente de prueba sin respuesta."


class CatalogoDemo(unittest.TestCase):
    api, ingresar = integracion.Integracion.api, integracion.Integracion.ingresar
    consultar, perfil, buscar = social.Social.social, social.Social.perfil, social.Social.buscar
    social = consultar  # Los helpers de perfiles y búsqueda usan esta interfaz.

    def setUp(self):
        self.raiz = Path(self.enterContext(tempfile.TemporaryDirectory()))

    def cli(self, *args, script=SCRIPT, **entorno):
        proceso = subprocess.run([sys.executable, str(script), *map(str, args)], cwd=self.raiz,
                                 env={**os.environ, "LC_ALL": "C", **entorno},
                                 capture_output=True, text=True, encoding="utf-8", timeout=45)
        return proceso.returncode, proceso.stdout, proceso.stderr

    def generar(self, nombre="red de prueba.sqlite"):
        base = self.raiz / nombre
        self.assertEqual(self.cli("--salida", base), (0, f"Base de demostración creada: {base}\n", ""))
        self.assertEqual(base.stat().st_mode & 0o777, 0o600)
        return base

    def leer(self, base, sql):
        with closing(sqlite3.connect(base.as_uri() + "?mode=ro", uri=True)) as conexion:
            return conexion.execute(sql).fetchall()

    def bases_previas(self):
        copias = {}
        for nombre in ("demo.sqlite", "demo.sqlite.correo.sqlite"):
            ruta = self.raiz / nombre
            with closing(sqlite3.connect(ruta)) as conexion, conexion:
                conexion.execute("CREATE TABLE intacto (valor TEXT)")
                conexion.execute("INSERT INTO intacto VALUES (?)", (nombre,))
            copias[ruta] = ruta.read_bytes()
        return copias

    def test_salida_es_obligatoria(self):
        self.assertEqual(self.cli(), (2, "", "usage: poblar_red.py [-h] --salida SALIDA\n"
                                      "poblar_red.py: error: the following arguments are required: --salida\n"))
        self.assertEqual(list(self.raiz.iterdir()), [])

    def test_no_reemplaza_bases_directorios_ni_enlaces(self):
        copias = self.bases_previas()
        base, _ = copias
        enlace = self.raiz / "enlace.sqlite"
        enlace.symlink_to(base)
        ausente = self.raiz / "no-crear.sqlite"
        colgante = self.raiz / "colgante.sqlite"
        colgante.symlink_to(ausente)
        directorio = self.raiz / "directorio.sqlite"
        directorio.mkdir()
        antes = set(self.raiz.iterdir())
        for ruta in sorted(antes):
            with self.subTest(ruta=ruta.name):
                self.assertEqual(self.cli("--salida", ruta),
                                 (1, "", f"Error: la salida ya existe; no se sobrescribió nada: {ruta}\n"))
                self.assertEqual(set(self.raiz.iterdir()), antes)
                self.assertEqual({p: p.read_bytes() for p in copias}, copias)
                self.assertEqual(enlace.readlink(), base)
                self.assertEqual(colgante.readlink(), ausente)
                self.assertFalse(ausente.exists())
                self.assertEqual(list(directorio.iterdir()), [])

    def test_fallo_de_dependencia_no_publica_ni_deja_temporales(self):
        base = self.raiz / "falla.sqlite"
        self.assertEqual(self.cli("--salida", base, PATH=str(self.raiz)),
                         (1, "", "Error: se necesita SWI-Prolog (swipl) para generar las credenciales.\n"))
        self.assertEqual(list(self.raiz.iterdir()), [])

    def layout_temporal(self):
        copia = self.raiz / "scripts" / SCRIPT.name
        copia.parent.mkdir()
        shutil.copyfile(SCRIPT, copia)
        esquema = self.raiz / "backend" / "esquema.sql"
        esquema.parent.mkdir()
        return copia, esquema

    def test_esquema_invalido_no_publica_ni_deja_temporales(self):
        copia, esquema = self.layout_temporal()
        esquema.write_text("CREATE TABL invalida;", encoding="utf-8")
        base = self.raiz / "falla.sqlite"
        self.assertEqual(self.cli("--salida", base, script=copia),
                         (1, "", 'Error: no se pudo crear la base de demostración: near "TABL": syntax error\n'))
        self.assertEqual(set(self.raiz.iterdir()), {copia.parent, esquema.parent})

    def test_rehusa_un_enlace_creado_entre_comprobacion_y_publicacion(self):
        copia, esquema = self.layout_temporal()
        catalogo = self.raiz / "datos" / CATALOGO.name
        catalogo.parent.mkdir()
        shutil.copyfile(CATALOGO, catalogo)
        os.mkfifo(esquema)  # Pausa después de comprobar la ruta, sin simular SQLite ni Prolog.
        sql = (integracion.RAIZ / "backend" / "esquema.sql").read_text(encoding="utf-8")
        salida, ausente = self.raiz / "carrera.sqlite", self.raiz / "no-crear.sqlite"
        with subprocess.Popen([sys.executable, str(copia), "--salida", str(salida)], cwd=self.raiz,
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                              text=True, encoding="utf-8") as proceso:
            try:
                limite = time.monotonic() + 5
                while True:
                    try:
                        fd = os.open(esquema, os.O_WRONLY | os.O_NONBLOCK)
                        break
                    except OSError as error:
                        if error.errno != errno.ENXIO or time.monotonic() >= limite or proceso.poll() is not None:
                            raise
                        time.sleep(0.01)
                with os.fdopen(fd, "w", encoding="utf-8") as entrada:
                    os.set_blocking(fd, True)
                    salida.symlink_to(ausente)
                    entrada.write(sql)
                stdout, stderr = proceso.communicate(timeout=45)
            finally:
                if proceso.poll() is None:
                    proceso.kill()
                    proceso.communicate()
        self.assertEqual((proceso.returncode, stdout, stderr),
                         (1, "", f"Error: la salida ya existe; no se sobrescribió nada: {salida}\n"))
        self.assertEqual(salida.readlink(), ausente)
        self.assertFalse(ausente.exists())
        self.assertEqual(set(self.raiz.iterdir()), {salida, copia.parent, esquema.parent, catalogo.parent})

    def test_catalogo_versionado_coincide_con_la_base_generada(self):
        self.assertTrue(CATALOGO.is_file(), "Debe versionarse el catálogo social, no una base binaria")
        datos = json.loads(CATALOGO.read_text(encoding="utf-8"))
        self.assertEqual(set(datos), {"version", "usuarios", "amistades", "perfiles_privados",
                                     "reportes", "mensajes", "ocultamientos"})
        self.assertIs(type(datos["version"]), int)
        self.assertEqual(datos["version"], 1)
        base = self.generar()
        for clave, campos, origen in (
            ("usuarios", "id nombre programa correo", "usuarios JOIN cuentas ON id = usuario_id ORDER BY id"),
            ("amistades", "usuario_a usuario_b", "amistades ORDER BY usuario_a, usuario_b"),
            ("perfiles_privados", "usuario_id", "perfiles WHERE amigos_publicos = 0 ORDER BY usuario_id"),
            ("reportes", "actor_id destinatario_id motivo comentario", "reportes ORDER BY actor_id, destinatario_id"),
            ("mensajes", "remitente_id destinatario_id texto enviado_en", "mensajes_directos ORDER BY enviado_en, id"),
            ("ocultamientos", "actor_id destinatario_id", "ocultamientos ORDER BY actor_id, destinatario_id"),
        ):
            with self.subTest(coleccion=clave):
                columnas = campos.split()
                filas = self.leer(base, f"SELECT {', '.join(columnas)} FROM {origen}")
                if clave == "amistades":
                    esperado = [list(fila) for fila in filas]
                elif clave == "perfiles_privados":
                    esperado = [fila[0] for fila in filas]
                else:
                    esperado = [dict(zip(columnas, fila)) for fila in filas]
                self.assertEqual(datos[clave], esperado)
        self.assertEqual(len(datos["amistades"]), 400)
        self.assertEqual(datos["ocultamientos"], [])

    def preparar_catalogo(self, version):
        copia, esquema = self.layout_temporal()
        shutil.copyfile(integracion.RAIZ / "backend" / esquema.name, esquema)
        catalogo = self.raiz / "datos" / CATALOGO.name
        catalogo.parent.mkdir()
        datos = {
            "version": version,
            "usuarios": [{"id": i, "nombre": f"Persona {i}", "programa": "Prueba", "correo": f"p{i}@example.invalid"}
                         for i in (1, 2, 3)],
            "amistades": [[1, 2], [2, 3]],
            "perfiles_privados": [2],
            "reportes": [{"actor_id": 3, "destinatario_id": 2, "motivo": "otro", "comentario": "De prueba"}],
            "mensajes": [{"remitente_id": 3, "destinatario_id": 1, "texto": "Hola", "enviado_en": 111}],
            "ocultamientos": [{"actor_id": 3, "destinatario_id": 1}],
        }
        catalogo.write_text(json.dumps(datos), encoding="utf-8")
        return copia, catalogo

    def test_cli_carga_los_datos_del_catalogo_versionado(self):
        copia, catalogo = self.preparar_catalogo(1)
        fuente = catalogo.read_bytes()
        antes = set(self.raiz.iterdir())
        base = self.raiz / "alternativa.sqlite"
        self.assertEqual(self.cli("--salida", base, script=copia), (0, f"Base de demostración creada: {base}\n", ""))
        self.assertEqual(self.leer(base, "SELECT id, nombre, programa, correo FROM usuarios JOIN cuentas ON id = usuario_id ORDER BY id"),
                         [(i, f"Persona {i}", "Prueba", f"p{i}@example.invalid") for i in (1, 2, 3)])
        self.assertEqual(self.leer(base, "SELECT usuario_a, usuario_b FROM amistades ORDER BY 1, 2"), [(1, 2), (2, 3)])
        self.assertEqual(self.leer(base, "SELECT usuario_id, amigos_publicos FROM perfiles"), [(2, 0)])
        self.assertEqual(self.leer(base, "SELECT * FROM reportes"), [(3, 2, "otro", "De prueba")])
        self.assertEqual(self.leer(base, "SELECT remitente_id, destinatario_id, texto, enviado_en FROM mensajes_directos"),
                         [(3, 1, "Hola", 111)])
        self.assertEqual(self.leer(base, "SELECT actor_id, destinatario_id FROM ocultamientos"), [(3, 1)])
        self.assertEqual(catalogo.read_bytes(), fuente)
        self.assertEqual(set(self.raiz.iterdir()), antes | {base})

    def test_version_no_admitida_no_publica_ni_modifica_bases_previas(self):
        copia, catalogo = self.preparar_catalogo(2)
        fuente = catalogo.read_bytes()
        copias = self.bases_previas()
        antes = set(self.raiz.iterdir())
        base = self.raiz / "falla.sqlite"
        self.assertEqual(self.cli("--salida", base, script=copia),
                         (1, "", "Error: no se pudo crear la base de demostración: "
                                 "versión de catálogo social no admitida (se esperaba 1)\n"))
        self.assertEqual(set(self.raiz.iterdir()), antes)
        self.assertEqual({p: p.read_bytes() for p in copias}, copias)
        self.assertEqual(catalogo.read_bytes(), fuente)

    def test_datos_semanticos_repetibles_y_grafo_con_anclas(self):
        primera = self.generar()
        segunda = self.generar("otra.sqlite")
        for tabla in ("usuarios", "amistades", "perfiles", "reportes", "mensajes_directos",
                      "solicitudes", "ocultamientos", "sesiones", "recuperaciones", "sqlite_sequence"):
            with self.subTest(tabla=tabla):
                sql = f"SELECT * FROM {tabla} ORDER BY 1, 2"
                self.assertEqual(self.leer(primera, sql), self.leer(segunda, sql))
        cuentas = "SELECT usuario_id, correo FROM cuentas ORDER BY usuario_id"
        self.assertEqual(self.leer(primera, cuentas), self.leer(segunda, cuentas))
        self.assertEqual(set(self.raiz.iterdir()), {primera, segunda})
        self.assertEqual(self.leer(primera, "PRAGMA user_version"), [(5,)])
        self.assertEqual(self.leer(primera, "PRAGMA integrity_check"), [("ok",)])
        self.assertEqual(self.leer(primera, "PRAGMA foreign_key_check"), [])
        usuarios = self.leer(primera, "SELECT id, nombre, programa FROM usuarios ORDER BY id")
        self.assertEqual([id for id, _, _ in usuarios], list(range(1, 101)))
        self.assertEqual(len({nombre for _, nombre, _ in usuarios}), 100)
        self.assertEqual(len({programa for _, _, programa in usuarios}), 10)
        self.assertEqual(usuarios[:5], [
            (1, "María Fernández", "Ingeniería de Sistemas"), (2, "Ana Torres", "Ingeniería de Sistemas"),
            (3, "Luis Mendoza", "Matemáticas"), (4, "Carlos Gómez", "Ingeniería de Sistemas"),
            (5, "Natalia Castro", "Psicología"),
        ])
        self.assertEqual(self.leer(primera, cuentas), [
            *[(id, f"{nombre}@unipamplona.edu.co")
              for id, nombre in enumerate(("maria", "ana", "luis", "carlos", "natalia"), 1)],
            *[(id, f"demo{id:03}@example.invalid") for id in range(6, 101)],
        ])
        hashes = "SELECT clave_hash FROM cuentas"
        sales = set(self.leer(primera, hashes))
        otras_sales = set(self.leer(segunda, hashes))
        self.assertEqual((len(sales), len(otras_sales)), (100, 100))
        self.assertTrue(sales.isdisjoint(otras_sales))
        self.assertNotIn((CLAVE,), sales | otras_sales)
        self.assertEqual(self.leer(primera, "SELECT count(*) FROM perfiles WHERE amigos_publicos=0"), [(10,)])
        self.assertEqual(self.leer(primera, "SELECT amigos_publicos FROM perfiles WHERE usuario_id=5"), [(0,)])
        reportes = self.leer(primera, "SELECT actor_id, destinatario_id FROM reportes")
        self.assertCountEqual(reportes, [(actor, 7) for actor in range(11, 16)] +
                              [(actor, 8) for actor in range(16, 21)])
        filas = self.leer(primera, "SELECT usuario_a, usuario_b FROM amistades")
        self.assertGreaterEqual(len(filas), 380)
        self.assertEqual(len(filas), len(set(filas)))
        vecinos = {id: set() for id, _, _ in usuarios}
        for a, b in filas:
            self.assertLess(a, b)
            vecinos[a].add(b)
            vecinos[b].add(a)
        self.assertEqual(vecinos[1], {2, 3, 5})
        self.assertEqual(vecinos[1] & vecinos[4], {2, 3, 5})
        programas = {id: programa for id, _, programa in usuarios}
        privados = {id for (id,) in self.leer(primera, "SELECT usuario_id FROM perfiles WHERE amigos_publicos=0")}
        for candidato in (18, 88):  # Empate estructural ya presente para 78, sin cambiar anclas.
            self.assertNotIn(candidato, vecinos[78] | privados)
            self.assertEqual(programas[candidato], programas[78])
            self.assertEqual((vecinos[78] & vecinos[candidato]) - privados, {75})
            self.assertEqual(len(vecinos[candidato] - privados), 7)
            caminos = [(a, b) for a in vecinos[78] - privados for b in vecinos[a] - (privados | {78})
                       if b in vecinos[candidato]]
            self.assertEqual(len(caminos), 8)
        segundo_grado = set().union(*(vecinos[id] for id in vecinos[1]))
        self.assertNotIn(6, vecinos[1] | segundo_grado)
        self.assertTrue({(1, 2), (2, 4), (4, 6)} <= set(filas))
        vistos, pendientes = set(), [1]
        while pendientes:
            id = pendientes.pop()
            if id not in vistos:
                vistos.add(id)
                pendientes.extend(vecinos[id] - vistos)
        self.assertEqual(vistos, set(vecinos))
        # Ninguna solicitud se hace pasar por enlace confirmado ni se precargan sesiones o correos.
        for tabla in ("solicitudes", "ocultamientos", "sesiones", "recuperaciones"):
            self.assertEqual(self.leer(primera, f"SELECT count(*) FROM {tabla}"), [(0,)])
        for candidato, esperado in ((4, "Resultado: 2 puente(s) visible(s)."),
                                    (6, "Resultado: sin recomendación lógica.")):
            resultado = subprocess.run(
                ["swipl", "-q", "-s", "backend/diagnostico_sld.pl", "--", str(primera), "1", str(candidato)],
                cwd=integracion.RAIZ, capture_output=True, encoding="utf-8", timeout=5,
            )
            self.assertEqual((resultado.returncode, resultado.stderr), (0, ""), resultado.stdout)
            lineas = resultado.stdout.splitlines()
            self.assertEqual(lineas[-1], esperado)
            self.assertEqual([linea for linea in lineas if linea.startswith("Solución:")],
                             ["Solución: Puente = 2", "Solución: Puente = 3"] if candidato == 4 else [])

    def entrar(self, correo, usuario, restringido=False):
        integracion.Integracion.setUp(self)
        estado, sesion, _ = self.ingresar(correo)
        esperado = {"usuario": usuario}
        if restringido:
            esperado["aviso_restriccion"] = {"total_reportes": 5}
        self.assertEqual((estado, sesion), (200, {**esperado,
                         "prueba_sesion": self.pruebas_sesion.get(self.url)}))
        self.assertEqual(self.consultar("autenticacion/sesion"), (200, esperado))

    def recomendaciones(self):
        estado, datos = self.consultar("recomendaciones")
        self.assertEqual(estado, 200)
        self.assertEqual(set(datos), {"usuario", "recomendaciones"})
        return {ficha["id"]: ficha for ficha in datos["recomendaciones"]}

    def test_api_real_confirma_privacidad_mensajes_y_ocultamiento_sin_tocar_bases_previas(self):
        copias = self.bases_previas()
        base = self.generar()
        with ExitStack() as servidor:
            self.url = integracion.Integracion.iniciar(base, servidor.callback)  # Sin --demo ni buzón.
            self.entrar("maria@unipamplona.edu.co", MARIA)
            fichas = self.recomendaciones()
            self.assertEqual(set(fichas), {4, 6, 9, 10, 11, 23, 25, 57, 59})
            self.assertEqual(fichas[4], {**CARLOS, "programa": "Ingeniería de Sistemas",
                "amigos_en_comun": [ANA, LUIS], "total_amigos_en_comun": 2, "afinidad": "alta",
                "puntaje": 24, "mismo_programa": True, "grado": 2,
                "razon_social": "2 amigos en común y comparten Ingeniería de Sistemas"})
            carlos = self.perfil(4)
            self.assertEqual(carlos["amigos_en_comun"], [ANA, LUIS])
            self.assertEqual(carlos["total_amigos_en_comun"], 2)
            self.assertEqual(carlos["conexion"], "ninguna")
            self.assertEqual(carlos["amigos"], [ANA, LUIS, {"id": 6, "nombre": "Vera Camino"}])
            self.assertIn(NATALIA, self.perfil(1)["amigos"])
            natalia = {**NATALIA, "programa": "Psicología", "biografia": "Perfil ficticio con lista de amigos privada.",
                       "amigos_publicos": False, "amigos": [], "amigos_en_comun": [],
                       "total_amigos_en_comun": 0, "conexion": "amistad"}
            self.assertEqual(self.perfil(5), natalia)
            self.assertEqual(self.consultar("mensajes"), (200, {"total_spam": 1, "conversaciones": [
                {"persona": EVA, "ultimo_texto": SALIENTE, "bandeja": "principal"},
                {"persona": BRUNO, "ultimo_texto": ENTRANTE, "bandeja": "spam"},
                {"persona": ANA, "ultimo_texto": RESPUESTA, "bandeja": "principal"},
            ]}))
            for persona, bandeja, esperado in ((ANA, "principal", [(REUNION, False), (RESPUESTA, True)]),
                                              (BRUNO, "spam", [(ENTRANTE, False)]),
                                              (EVA, "principal", [(SALIENTE, True)])):
                estado, datos = self.consultar(f"mensajes/hilo?id={persona['id']}")
                self.assertEqual((estado, set(datos)), (200, {"persona", "bandeja", "mensajes", "hay_anteriores"}))
                self.assertEqual((datos["persona"], datos["bandeja"], datos["hay_anteriores"]),
                                 (persona, bandeja, False))
                self.assertEqual([(m["texto"], m["propio"]) for m in datos["mensajes"]], esperado)
                self.assertTrue(all(set(m) == {"id", "texto", "propio", "enviado_en"} for m in datos["mensajes"]))
            for persona in (BRUNO, EVA):
                perfil = self.perfil(persona["id"])
                self.assertEqual(set(perfil), {"id", "nombre", "programa", "biografia", "amigos_publicos",
                                               "amigos", "conexion", "amigos_en_comun", "total_amigos_en_comun",
                                               "restringido"})
                self.assertIs(perfil["restringido"], True)
                self.assertEqual(perfil["conexion"], "ninguna")
                self.assertEqual(self.buscar(persona["nombre"]), (200, {"personas": [
                    {**persona, "programa": perfil["programa"]},
                ]}))
            self.entrar("natalia@unipamplona.edu.co", NATALIA)
            self.assertEqual(self.perfil(5), {**natalia, "conexion": "propia", "amigos": [MARIA, CARLOS]})
            self.assertEqual(self.consultar("mensajes"), (200, {"total_spam": 0, "conversaciones": []}))
            self.entrar("demo007@example.invalid", BRUNO, restringido=True)
            self.entrar("demo010@example.invalid", {"id": 10, "nombre": "Dalia Prado"})
            self.assertEqual(self.recomendaciones()[4]["amigos_en_comun"], [ANA])
            self.entrar("maria@unipamplona.edu.co", MARIA)
            self.assertEqual(self.consultar("ocultamientos", {"destinatario_id": 4}), (200, {"estado": "ok"}))
            self.assertEqual(self.recomendaciones(),
                             {id: fichas[id] for id in (6, 9, 10, 11, 23, 25, 57, 59)})
            self.assertEqual(self.perfil(4), carlos)
            self.assertEqual(self.buscar("Carlos Gómez"), (200, {"personas": [
                {**CARLOS, "programa": "Ingeniería de Sistemas"},
            ]}))
            self.entrar("demo010@example.invalid", {"id": 10, "nombre": "Dalia Prado"})
            self.assertEqual(self.recomendaciones()[4]["amigos_en_comun"], [ANA])
        self.assertEqual(self.leer(base, "SELECT count(*) FROM reportes"), [(10,)])
        self.assertEqual({p: p.read_bytes() for p in copias}, copias)
        self.assertFalse(base.with_name(base.name + ".correo.sqlite").exists())
