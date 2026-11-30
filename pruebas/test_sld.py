import unittest

import fixtures_nativas as nativas


USO = "Uso: swipl -q -s backend/diagnostico_sld.pl -- ARCHIVO_DB ID_ESPECTADOR ID_CANDIDATO\n"


class DiagnosticoSLD(unittest.TestCase):
    def setUp(self):
        self.base = nativas.base_temporal(self, "demo local.db")
        nativas.crear_demo(self.base)

    def preparar(self, nombre, extras):
        hechos = nativas.leer_base(self.base)
        self.base = self.base.with_name(nombre)
        nativas.crear_base(self.base, [*hechos, *extras])

    def ejecutar(self, *args):
        archivos = {ruta.name: ruta.read_bytes() for ruta in self.base.parent.iterdir()}
        resultado = nativas.ejecutar_pl("backend/diagnostico_sld.pl", *args)
        self.assertEqual({ruta.name: ruta.read_bytes() for ruta in self.base.parent.iterdir()}, archivos)
        return resultado

    def traza(self, candidato=4, codigo=0):
        estado, salida, error = self.ejecutar(self.base, 1, candidato)
        self.assertEqual((estado, error), (codigo, ""), salida or error)
        self.assertEqual(salida.splitlines()[0], f"Consulta SLD: sugerencia(grafo_visible, 1, {candidato}, Puente)")
        return salida

    def comprobar_puentes(self, salida, puentes):
        lineas = salida.splitlines()
        self.assertEqual([linea for linea in lineas if linea.startswith("Solución:")],
                         [f"Solución: Puente = {id}" for id in puentes])
        self.assertEqual(lineas[-1], f"Resultado: {len(puentes)} puente(s) visible(s)." if puentes
                         else "Resultado: sin recomendación lógica.")

    def test_maria_carlos_tienen_dos_puentes_con_resolucion_y_retroceso(self):
        salida = self.traza()
        self.comprobar_puentes(salida, [2, 3])
        self.assertIn("Cláusula 1: sugerencia(grafo_visible, A, B, C)\n", salida)
        self.assertIn("Unifica: puente(grafo_visible, 1, 4, A)\n", salida)
        self.assertIn("Cláusula 2: amigo(grafo_visible, A, B)\n", salida)
        for id in (2, 3):
            self.assertIn(f"Unifica: member(enlace(1, {id}), grafo_visible)\n", salida)
        self.assertIn("Primitiva: dif(1, 4)\n", salida)
        self.assertIn("SLDNF: éxito por fallo finito\n", salida)
        self.assertIn("Fallo: sin más alternativas", salida)
        for dato in ("María", "Carlos", "Ingeniería", "usuario("):
            self.assertNotIn(dato, salida)

    def test_amigo_directo_cierra_la_rama_por_sldnf(self):
        self.preparar("directa.db", [("amistad", 1, 4)])
        salida = self.traza()
        self.comprobar_puentes(salida, [])
        self.assertIn("Unifica: member(enlace(1, 4), grafo_visible)\n", salida)
        self.assertIn("SLDNF: fallo; el objetivo positivo tiene una prueba\n", salida)

    def test_privacidad_conserva_enlace_propio_pero_excluye_puentes_privados(self):
        for privado, esperados in ((2, [3]), (3, [])):
            with self.subTest(privado=privado):
                self.preparar(f"privado-{privado}.db", [("perfil", privado, "Biografía reservada", 0)])
                salida = self.traza()
                self.comprobar_puentes(salida, esperados)
                self.assertIn(f"Unifica: member(enlace(1, {privado}), grafo_visible)\n", salida)
                for a, b in ((privado, 4), (4, privado)):
                    meta = f"member(enlace({a}, {b}), grafo_visible)"
                    self.assertIn(f"Primitiva: {meta}\n      Fallo: sin más alternativas\n", salida)
                    self.assertNotIn(f"Unifica: {meta}", salida)
                self.assertNotIn("Biografía reservada", salida)

    def test_argumentos_omitidos_invalidos_y_participantes_desconocidos(self):
        for args in ((), (self.base, 1), (self.base, 1, 4, "otro"), (self.base, "1e0", 4),
                     (self.base, 0, 4), (self.base, 1, -4), (self.base, 1, 2**63)):
            with self.subTest(args=args):
                self.assertEqual(self.ejecutar(*args), (2, "", USO))
        for ruta in (self.base.parent, self.base.with_name("no-existe.db")):
            self.assertEqual(self.ejecutar(ruta, 1, 4), (2, "", "La base Prolog debe ser un archivo local legible.\n"))
        for yo, candidato in ((7, 4), (1, 7)):
            self.assertEqual(self.ejecutar(self.base, yo, candidato),
                             (2, "", "Ambos participantes deben existir en la base.\n"))

    def test_limite_no_presenta_una_busqueda_parcial_como_completa(self):
        ids = range(6, 206)
        self.preparar("traza-grande.db", [
            *(("usuario", id_, "Prueba", "Prueba") for id_ in ids),
            *(("amistad", origen, id_) for origen in (1, 4) for id_ in ids),
        ])
        salida = self.traza(codigo=3)
        self.assertEqual(salida.splitlines()[-1], "Resultado incompleto: se alcanzó el límite de la traza.")
        self.assertNotIn("Resultado:", salida)
        self.assertLess(len(salida.splitlines()), 260)
