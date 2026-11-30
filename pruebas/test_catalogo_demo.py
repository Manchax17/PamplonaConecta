import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
from collections import defaultdict
from contextlib import ExitStack
from pathlib import Path

import fixtures_nativas as nativas
import test_integracion as integracion
import test_social as social


SCRIPT = nativas.RAIZ / "scripts" / "poblar_red.pl"
CATALOGO = nativas.RAIZ / "datos" / "catalogo-social.json"
MODULOS = ("semillas.pl", "catalogo_ficticio.pl", "autenticacion.pl", "grafo_nativo.pl", "persistencia.pl")
USO = "Uso: swipl -q -s scripts/poblar_red.pl -- --salida ARCHIVO_DB\n"
INVALIDO = (1, "", "Error: el catálogo social es inválido o no es de versión 1.\n")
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

    def cli(self, *args, script=SCRIPT, entorno=None):
        return nativas.ejecutar_pl(script, *args, entorno=entorno, timeout=45)

    def generar(self, nombre="red de prueba.db"):
        base = self.raiz / nombre
        self.assertEqual(self.cli("--salida", base), (0, f"Base de demostración creada: {base}\n", ""))
        self.assertEqual(base.stat().st_mode & 0o777, 0o600)
        return base

    def hechos(self, base):
        colecciones = defaultdict(list)
        for tipo, *campos in nativas.leer_base(base):
            colecciones[tipo].append(tuple(campos))
        return colecciones

    def proyeccion_catalogo(self, hechos):
        correos = {id_: correo for id_, correo, _ in hechos["cuenta"]}
        return {
            "usuarios": [
                {"id": id_, "nombre": nombre, "programa": programa, "correo": correos[id_]}
                for id_, nombre, programa in sorted(hechos["usuario"])
            ],
            "amistades": [list(par) for par in sorted(hechos["amistad"])],
            "perfiles_privados": sorted(id_ for id_, _, publico in hechos["perfil"] if publico == 0),
            "reportes": [
                {"actor_id": a, "destinatario_id": b, "motivo": motivo, "comentario": comentario}
                for a, b, motivo, comentario in sorted(hechos["reporte"])
            ],
            "mensajes": [
                {"remitente_id": a, "destinatario_id": b, "texto": texto, "enviado_en": envio}
                for _, a, b, texto, envio in sorted(hechos["mensaje"], key=lambda m: (m[-1], m[0]))
            ],
            "ocultamientos": [
                {"actor_id": a, "destinatario_id": b} for a, b in sorted(hechos["oculto"])
            ],
        }

    def bases_previas(self):
        copias = {}
        for id_, nombre in enumerate(("demo.db", "preexistente.db"), 1):
            ruta = self.raiz / nombre
            nativas.crear_base(ruta, [("usuario", id_, nombre, "Intacto")])
            copias[ruta] = ruta.read_bytes()
        return copias

    def test_salida_es_obligatoria(self):
        self.assertEqual(self.cli(), (2, "", USO))
        self.assertEqual(list(self.raiz.iterdir()), [])

    @staticmethod
    def salida_ocupada(ruta):
        return (1, "", f"Error: la salida ya existe; no se sobrescribió nada: {ruta}\n")

    def test_no_reemplaza_bases_directorios_ni_enlaces(self):
        copia, _ = self.preparar_catalogo(1)
        copias = self.bases_previas()
        base, _ = copias
        enlace = self.raiz / "enlace.db"
        enlace.symlink_to(base)
        ausente = self.raiz / "no-crear.db"
        colgante = self.raiz / "colgante.db"
        colgante.symlink_to(ausente)
        directorio = self.raiz / "directorio.db"
        directorio.mkdir()
        antes = set(self.raiz.iterdir())
        for ruta in [*copias, enlace, colgante, directorio]:
            with self.subTest(ruta=ruta.name):
                self.assertEqual(self.cli("--salida", ruta, script=copia), self.salida_ocupada(ruta))
                self.assertEqual(set(self.raiz.iterdir()), antes)
                self.assertEqual({p: p.read_bytes() for p in copias}, copias)
                self.assertEqual(enlace.readlink(), base)
                self.assertEqual(colgante.readlink(), ausente)
                self.assertFalse(ausente.exists())
                self.assertEqual(list(directorio.iterdir()), [])

    def herramienta_sync(self, codigo):
        binarios = self.raiz / "binarios"
        binarios.mkdir()
        sync = binarios / "sync"
        sync.write_text(f"#!{sys.executable}\n{codigo}", encoding="utf-8")
        sync.chmod(0o700)
        return {**os.environ, "PATH": f"{binarios}{os.pathsep}{os.environ['PATH']}"}

    def test_fallo_de_sincronizacion_no_publica_ni_deja_temporales(self):
        copia, _ = self.preparar_catalogo(1)
        entorno = self.herramienta_sync("raise SystemExit(1)\n")
        base = self.raiz / "falla.db"
        antes = set(self.raiz.iterdir())
        self.assertEqual(self.cli("--salida", base, script=copia, entorno=entorno),
                         (1, "", f"Error: no se pudo crear la base de demostración: {base}\n"))
        self.assertEqual(set(self.raiz.iterdir()), antes)

    def test_catalogo_malformado_no_publica_ni_deja_temporales(self):
        copia, catalogo = self.preparar_catalogo(1)
        fuente = '{"version":'
        catalogo.write_text(fuente, encoding="utf-8")
        antes = set(self.raiz.iterdir())
        self.assertEqual(self.cli("--salida", self.raiz / "falla.db", script=copia), INVALIDO)
        self.assertEqual(set(self.raiz.iterdir()), antes)
        self.assertEqual(catalogo.read_text(encoding="utf-8"), fuente)

    def test_rehusa_un_enlace_creado_entre_comprobacion_y_publicacion(self):
        copia, _ = self.preparar_catalogo(1)
        salida, ausente = self.raiz / "carrera.db", self.raiz / "no-crear.db"
        listo, continuar = self.raiz / "listo", self.raiz / "continuar"
        sync_real = shutil.which("sync")
        self.assertIsNotNone(sync_real)
        # Pausa después de preparar el snapshot, justo antes de publicar por enlace duro.
        entorno = self.herramienta_sync(f"""import os, sys, time
from pathlib import Path
Path({str(listo)!r}).touch()
limite = time.monotonic() + 10
while not Path({str(continuar)!r}).exists():
    if time.monotonic() >= limite:
        raise SystemExit(1)
    time.sleep(0.01)
os.execv({sync_real!r}, [{sync_real!r}, *sys.argv[1:]])
""")
        antes = set(self.raiz.iterdir())
        with subprocess.Popen(nativas.comando_pl(copia, "--salida", salida), cwd=self.raiz, env=entorno,
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE, encoding="utf-8") as proceso:
            try:
                limite = time.monotonic() + 5
                while not listo.exists() and proceso.poll() is None and time.monotonic() < limite:
                    time.sleep(0.01)
                self.assertTrue(listo.exists(), "La publicación no llegó a la sincronización")
                salida.symlink_to(ausente)
                continuar.touch()
                stdout, stderr = proceso.communicate(timeout=5)
            finally:
                if proceso.poll() is None:
                    continuar.touch()
                    proceso.kill()
                    proceso.communicate()
        self.assertEqual((proceso.returncode, stdout, stderr), self.salida_ocupada(salida))
        self.assertEqual(salida.readlink(), ausente)
        self.assertFalse(ausente.exists())
        self.assertEqual(set(self.raiz.iterdir()), antes | {salida, listo, continuar})

    def test_catalogo_versionado_coincide_con_la_base_generada(self):
        self.assertTrue(CATALOGO.is_file(), "Debe versionarse el catálogo social, no una base binaria")
        datos = json.loads(CATALOGO.read_text(encoding="utf-8"))
        self.assertEqual(set(datos), {"version", "usuarios", "amistades", "perfiles_privados",
                                     "reportes", "mensajes", "ocultamientos"})
        self.assertIs(type(datos["version"]), int)
        self.assertEqual(datos["version"], 1)
        generado = self.proyeccion_catalogo(self.hechos(self.generar()))
        self.assertEqual(datos, {"version": 1, **generado})
        self.assertEqual(len(datos["amistades"]), 400)
        self.assertEqual(datos["ocultamientos"], [])

    def preparar_catalogo(self, version):
        copia = self.raiz / "scripts" / SCRIPT.name
        copia.parent.mkdir()
        shutil.copyfile(SCRIPT, copia)
        backend = self.raiz / "backend"
        backend.mkdir()
        for modulo in MODULOS:
            shutil.copyfile(nativas.RAIZ / "backend" / modulo, backend / modulo)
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
        base = self.raiz / "alternativa.db"
        self.assertEqual(self.cli("--salida", base, script=copia), (0, f"Base de demostración creada: {base}\n", ""))
        hechos = self.hechos(base)
        self.assertEqual({"version": 1, **self.proyeccion_catalogo(hechos)}, json.loads(fuente))
        self.assertEqual(hechos["perfil"], [(2, "Perfil ficticio con lista de amigos privada.", 0)])
        self.assertEqual(hechos["mensaje"], [(1, 3, 1, "Hola", 111)])
        self.assertEqual(catalogo.read_bytes(), fuente)
        self.assertEqual(set(self.raiz.iterdir()), antes | {base})

    def test_version_no_admitida_no_publica_ni_modifica_bases_previas(self):
        copia, catalogo = self.preparar_catalogo(2)
        fuente = catalogo.read_bytes()
        copias = self.bases_previas()
        antes = set(self.raiz.iterdir())
        base = self.raiz / "falla.db"
        self.assertEqual(self.cli("--salida", base, script=copia), INVALIDO)
        self.assertEqual(set(self.raiz.iterdir()), antes)
        self.assertEqual({p: p.read_bytes() for p in copias}, copias)
        self.assertEqual(catalogo.read_bytes(), fuente)

    def test_datos_semanticos_repetibles_y_grafo_con_anclas(self):
        primera = self.generar()
        segunda = self.generar("otra.db")
        hechos, otros = self.hechos(primera), self.hechos(segunda)
        self.assertEqual(set(hechos), {"usuario", "cuenta", "amistad", "perfil", "reporte", "mensaje"})
        self.assertEqual(set(otros), set(hechos))
        for tipo in set(hechos) - {"cuenta"}:
            with self.subTest(tipo=tipo):
                self.assertCountEqual(hechos[tipo], otros[tipo])
        cuentas = sorted((id_, correo) for id_, correo, _ in hechos["cuenta"])
        self.assertEqual(cuentas, sorted((id_, correo) for id_, correo, _ in otros["cuenta"]))
        self.assertEqual(set(self.raiz.iterdir()), {primera, segunda})
        usuarios = sorted(hechos["usuario"])
        self.assertEqual([id for id, _, _ in usuarios], list(range(1, 101)))
        self.assertEqual(len({nombre for _, nombre, _ in usuarios}), 100)
        self.assertEqual(len({programa for _, _, programa in usuarios}), 10)
        self.assertEqual(usuarios[:5], [
            (1, "María Fernández", "Ingeniería de Sistemas"), (2, "Ana Torres", "Ingeniería de Sistemas"),
            (3, "Luis Mendoza", "Matemáticas"), (4, "Carlos Gómez", "Ingeniería de Sistemas"),
            (5, "Natalia Castro", "Psicología"),
        ])
        self.assertEqual(cuentas, [
            *[(id, f"{nombre}@unipamplona.edu.co")
              for id, nombre in enumerate(("maria", "ana", "luis", "carlos", "natalia"), 1)],
            *[(id, f"demo{id:03}@example.invalid") for id in range(6, 101)],
        ])
        sales = {hash_ for _, _, hash_ in hechos["cuenta"]}
        otras_sales = {hash_ for _, _, hash_ in otros["cuenta"]}
        self.assertEqual((len(sales), len(otras_sales)), (100, 100))
        self.assertTrue(sales.isdisjoint(otras_sales))
        self.assertNotIn(CLAVE, sales | otras_sales)
        privados = {id_ for id_, _, publico in hechos["perfil"] if publico == 0}
        self.assertEqual(len(hechos["perfil"]), 10)
        self.assertEqual(len(privados), 10)
        self.assertIn(5, privados)
        reportes = [(a, b) for a, b, _, _ in hechos["reporte"]]
        self.assertCountEqual(reportes, [(actor, 7) for actor in range(11, 16)] +
                              [(actor, 8) for actor in range(16, 21)])
        filas = hechos["amistad"]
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
        # Todos los hechos hacen referencia a usuarios de este mismo catálogo.
        ids = set(vecinos)
        self.assertCountEqual([id_ for id_, _ in cuentas], ids)
        self.assertTrue(privados <= ids)
        self.assertTrue(all(a in ids and b in ids and a != b for a, b in reportes))
        self.assertTrue(all(a in ids and b in ids and a != b for _, a, b, _, _ in hechos["mensaje"]))
        self.assertEqual(sorted(m[0] for m in hechos["mensaje"]), list(range(1, len(hechos["mensaje"]) + 1)))
        for candidato, esperado in ((4, "Resultado: 2 puente(s) visible(s)."),
                                    (6, "Resultado: sin recomendación lógica.")):
            estado, salida, error = nativas.ejecutar_pl("backend/diagnostico_sld.pl", primera, 1, candidato)
            self.assertEqual((estado, error), (0, ""), salida)
            lineas = salida.splitlines()
            self.assertEqual(lineas[-1], esperado)
            self.assertEqual([linea for linea in lineas if linea.startswith("Solución:")],
                             ["Solución: Puente = 2", "Solución: Puente = 3"] if candidato == 4 else [])

    def entrar(self, correo, usuario, restringido=False):
        integracion.Integracion.preparar_cliente(self)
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
            self.url = nativas.iniciar(base, servidor.callback)  # Sin --demo ni buzón.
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
        hechos = self.hechos(base)
        self.assertEqual(len(hechos["reporte"]), 10)
        self.assertEqual(hechos["buzon_demo"], [])
        self.assertEqual(hechos["recuperacion"], [])
        self.assertEqual({p: p.read_bytes() for p in copias}, copias)
        self.assertFalse(base.with_name(base.name + ".correo.db").exists())
