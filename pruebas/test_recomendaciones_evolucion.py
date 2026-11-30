import unittest
from contextlib import ExitStack

import test_catalogo_demo as catalogo
import test_integracion as integracion


class RecomendacionesEvolucion(unittest.TestCase):
    setUp, generar, cli = (catalogo.CatalogoDemo.setUp, catalogo.CatalogoDemo.generar,
                           catalogo.CatalogoDemo.cli)
    api, ingresar, entrar = (catalogo.CatalogoDemo.api, catalogo.CatalogoDemo.ingresar,
                             catalogo.CatalogoDemo.entrar)
    consultar = catalogo.CatalogoDemo.consultar

    def test_api_autenticada_rankea_por_puntaje_y_desempata_por_id(self):
        with ExitStack() as servidor:
            self.url = integracion.Integracion.iniciar(self.generar(), servidor.callback)
            self.entrar("maria@unipamplona.edu.co", catalogo.MARIA)
            # La ruta no admite otro espectador, aunque se incluya un ID en la URL.
            ruta = "recomendaciones?yo=78"
            self.assertEqual(self.consultar(ruta, usar_prueba=False),
                             (401, {"error": "Inicia sesión para continuar."}))
            estado, datos = self.consultar(ruta)
            self.assertEqual((estado, set(datos), datos["usuario"]),
                             (200, {"usuario", "recomendaciones"}, catalogo.MARIA))
            fichas = datos["recomendaciones"]
            self.assertEqual([f["id"] for f in fichas], [4, 10, 11, 6, 9, 23, 25, 57, 59])
            self.assertEqual(fichas[0], {**catalogo.CARLOS, "programa": "Ingeniería de Sistemas",
                "amigos_en_comun": [catalogo.ANA, catalogo.LUIS], "total_amigos_en_comun": 2,
                "afinidad": "alta", "puntaje": 24, "mismo_programa": True, "grado": 2,
                "razon_social": "2 amigos en común y comparten Ingeniería de Sistemas"})
            self.assertEqual(fichas[3], {"id": 6, "nombre": "Vera Camino", "programa": "Economía",
                "amigos_en_comun": [], "total_amigos_en_comun": 0, "afinidad": "exploratoria",
                "puntaje": 2, "mismo_programa": False, "grado": 3, "razon_social": "Conexión de tercer grado"})
            self.assertTrue(all(set(ficha) == set(fichas[0]) for ficha in fichas))

            gael = {"id": 78, "nombre": "Gael Iglesias"}
            self.entrar("demo078@example.invalid", gael)
            estado, datos = self.consultar("recomendaciones")
            self.assertEqual((estado, datos["usuario"]), (200, gael))
            self.assertEqual([(f["id"], f["puntaje"], f["grado"]) for f in datos["recomendaciones"]
                              if f["id"] in (18, 88)], [(18, 14, 2), (88, 14, 2)])
