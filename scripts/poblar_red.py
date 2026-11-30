#!/usr/bin/env python3
"""Genera un catálogo ficticio de Pamplona Conecta en una ruta nueva."""

import argparse
import os
import random
import sqlite3
import subprocess
import sys
import tempfile
from contextlib import closing
from itertools import combinations, product
from pathlib import Path


ESQUEMA = Path(__file__).resolve().parents[1] / "backend" / "esquema.sql"
CLAVE_DEMO = "PamplonaDemo2026!"
TOTAL_USUARIOS = 100
TOTAL_AMISTADES = 400
PROGRAMAS = (
    "Ingeniería de Sistemas", "Matemáticas", "Psicología", "Arquitectura",
    "Biología", "Economía", "Enfermería", "Filosofía", "Física", "Historia",
)
BASE = (
    (1, "María Fernández", PROGRAMAS[0], "maria@unipamplona.edu.co"),
    (2, "Ana Torres", PROGRAMAS[0], "ana@unipamplona.edu.co"),
    (3, "Luis Mendoza", PROGRAMAS[1], "luis@unipamplona.edu.co"),
    (4, "Carlos Gómez", PROGRAMAS[0], "carlos@unipamplona.edu.co"),
    (5, "Natalia Castro", PROGRAMAS[2], "natalia@unipamplona.edu.co"),
)
NOMBRES = ("Alba", "Berta", "Celia", "Diana", "Elisa", "Fabio", "Gael", "Hugo", "Inés", "Joel")
APELLIDOS = ("Abad", "Bravo", "Cano", "Duque", "Espejo", "Faro", "Gala", "Heras", "Iglesias", "Jara")
PRIVADOS = {5, *range(92, 101)}
REPORTES = [
    (actor, destino, "spam", "Comentario confidencial de la demo.")
    for destino, reporteros in ((7, range(11, 16)), (8, range(16, 21)))
    for actor in reporteros
]
MENSAJES = (
    (2, 1, "Nos vemos en la biblioteca para preparar la demo."),
    (1, 2, "De acuerdo, Ana. Llevo mis apuntes."),
    (7, 1, "Mensaje ficticio para comprobar la bandeja SPAM."),
    (1, 8, "Mensaje saliente de prueba sin respuesta."),
)


def usuarios_demo():
    adicionales = {
        6: "Vera Camino", 7: "Bruno Plaza", 8: "Eva Ronda", 10: "Dalia Prado",
    }
    nombres = (f"{nombre} {apellido}" for nombre, apellido in product(NOMBRES, APELLIDOS))
    usuarios = list(BASE)
    for id_usuario in range(len(BASE) + 1, TOTAL_USUARIOS + 1):
        nombre = adicionales[id_usuario] if id_usuario in adicionales else next(nombres)
        programa = PROGRAMAS[(id_usuario - 1) % len(PROGRAMAS)]
        usuarios.append((id_usuario, nombre, programa, f"demo{id_usuario:03}@example.invalid"))
    return usuarios


def amistades_demo():
    amistades = {
        (1, 2), (1, 3), (2, 3), (2, 4), (3, 4),  # Ana y Luis, puentes visibles.
        (1, 5), (4, 5),  # Natalia es un puente privado.
        (4, 6), (6, 9),  # Vera queda a tres saltos de María, sin atajos.
        (2, 7), (3, 8),  # Dos posibles recomendaciones excluidas por restricción.
        (2, 10),  # Dalia también puede ver a Carlos; sirve de control para el ocultamiento.
    }
    # El relleno no toca a 1–8. Una cadena conecta a todos antes de añadir enlaces.
    amistades.update((id_usuario, id_usuario + 1) for id_usuario in range(9, TOTAL_USUARIOS))
    candidatas = [par for par in combinations(range(9, TOTAL_USUARIOS + 1), 2) if par not in amistades]
    amistades.update(random.Random(2026).sample(candidatas, TOTAL_AMISTADES - len(amistades)))
    return sorted(amistades)


def hashes_demo(total):
    # El mismo primitivo que usa autenticacion.pl al registrar y verificar cuentas.
    objetivo = (
        "use_module(library(crypto)), read_line_to_string(user_input, Clave), "
        f"forall(between(1, {total}, _), (crypto_password_hash(Clave, Hash), writeln(Hash)))"
    )
    try:
        resultado = subprocess.run(
            ["swipl", "-q", "-f", "none", "-g", objetivo, "-t", "halt"],
            input=CLAVE_DEMO + "\n", text=True, encoding="utf-8", capture_output=True,
            check=True, timeout=60,
        )
    except FileNotFoundError as error:
        raise RuntimeError("se necesita SWI-Prolog (swipl) para generar las credenciales.") from error
    except subprocess.SubprocessError as error:
        raise RuntimeError("SWI-Prolog no pudo generar las credenciales de demostración.") from error
    hashes = resultado.stdout.splitlines()
    if len(set(hashes)) != total or len(hashes) != total or "" in hashes or CLAVE_DEMO in hashes:
        raise RuntimeError("SWI-Prolog no devolvió un hash distinto por cuenta.")
    return hashes


def crear_base(archivo):
    fd = os.open(archivo, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    try:
        os.fchmod(fd, 0o600)
    finally:
        os.close(fd)
    with closing(sqlite3.connect(archivo)) as base:
        base.execute("PRAGMA foreign_keys = ON")
        base.executescript(ESQUEMA.read_text(encoding="utf-8"))
        usuarios = usuarios_demo()
        hashes = hashes_demo(len(usuarios))
        with base:
            base.executemany("INSERT INTO usuarios (id, nombre, programa) VALUES (?, ?, ?)",
                             ((id_usuario, nombre, programa) for id_usuario, nombre, programa, _ in usuarios))
            base.executemany("INSERT INTO cuentas (usuario_id, correo, clave_hash) VALUES (?, ?, ?)",
                             ((fila[0], fila[3], clave_hash) for fila, clave_hash in zip(usuarios, hashes)))
            base.executemany("INSERT INTO perfiles (usuario_id, biografia, amigos_publicos) VALUES (?, ?, ?)",
                             ((id_usuario, "Perfil ficticio con lista de amigos privada.", 0)
                              for id_usuario in sorted(PRIVADOS)))
            base.executemany("INSERT INTO amistades (usuario_a, usuario_b) VALUES (?, ?)", amistades_demo())
            base.executemany("INSERT INTO reportes (actor_id, destinatario_id, motivo, comentario) VALUES (?, ?, ?, ?)",
                             REPORTES)
            base.executemany("INSERT INTO mensajes_directos (remitente_id, destinatario_id, texto, enviado_en) "
                             "VALUES (?, ?, ?, ?)",
                             ((*mensaje, 1767225600 + orden) for orden, mensaje in enumerate(MENSAJES)))
        if (base.execute("PRAGMA integrity_check").fetchall() != [("ok",)] or
                base.execute("PRAGMA foreign_key_check").fetchone() is not None):
            raise sqlite3.IntegrityError("la base generada no superó las comprobaciones de SQLite")


def main():
    parser = argparse.ArgumentParser(prog="poblar_red.py", allow_abbrev=False,
                                     description="Crea una base local con 100 usuarios ficticios, sin sobrescribir.")
    parser.add_argument("--salida", required=True, help="ruta nueva del archivo SQLite (obligatoria)")
    salida = parser.parse_args().salida
    try:
        # Diagnóstico temprano sin seguir el enlace final; la garantía está en os.link.
        if os.path.lexists(salida):
            raise FileExistsError(salida)
        with tempfile.TemporaryDirectory(prefix=".poblar-red-", dir=Path(salida).parent) as temporal:
            archivo = Path(temporal) / "catalogo.sqlite"
            crear_base(archivo)
            # SQLite ya está cerrado. Un enlace duro publica el archivo completo o falla
            # si apareció otro destino. No se usa un rename que pueda reemplazarlo.
            os.link(archivo, salida, follow_symlinks=False)
    except FileExistsError:
        print(f"Error: la salida ya existe; no se sobrescribió nada: {salida}", file=sys.stderr)
        return 1
    except RuntimeError as error:
        print(f"Error: {error}", file=sys.stderr)
        return 1
    except (OSError, sqlite3.Error, ValueError) as error:
        print(f"Error: no se pudo crear la base de demostración: {error}", file=sys.stderr)
        return 1
    print(f"Base de demostración creada: {salida}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
