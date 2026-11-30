#!/usr/bin/env python3
"""Carga el catálogo ficticio de Pamplona Conecta en una base nueva."""

import argparse
import json
import os
import sqlite3
import subprocess
import sys
import tempfile
from contextlib import closing
from pathlib import Path


RAIZ = Path(__file__).resolve().parents[1]
ESQUEMA = RAIZ / "backend" / "esquema.sql"
CATALOGO = RAIZ / "datos" / "catalogo-social.json"
CLAVE_DEMO = "PamplonaDemo2026!"


def cargar_catalogo():
    datos = json.loads(CATALOGO.read_text(encoding="utf-8"))
    if not isinstance(datos, dict) or type(datos.get("version")) is not int or datos["version"] != 1:
        raise ValueError("versión de catálogo social no admitida (se esperaba 1)")
    campos_por_coleccion = {
        "usuarios": {"id", "nombre", "programa", "correo"},
        "reportes": {"actor_id", "destinatario_id", "motivo", "comentario"},
        "mensajes": {"remitente_id", "destinatario_id", "texto", "enviado_en"},
        "ocultamientos": {"actor_id", "destinatario_id"},
    }
    colecciones = {*campos_por_coleccion, "amistades", "perfiles_privados"}
    if datos.keys() != {"version", *colecciones} or any(not isinstance(datos[c], list) for c in colecciones):
        raise ValueError("colecciones del catálogo social no válidas")
    for coleccion, campos in campos_por_coleccion.items():
        if any(not isinstance(fila, dict) or fila.keys() != campos for fila in datos[coleccion]):
            raise ValueError(f"campos del catálogo social no válidos: {coleccion}")
    return datos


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
        datos = cargar_catalogo()
        usuarios = datos["usuarios"]
        hashes = hashes_demo(len(usuarios))
        with base:
            base.executemany("INSERT INTO usuarios (id, nombre, programa) VALUES (:id, :nombre, :programa)", usuarios)
            base.executemany("INSERT INTO cuentas (usuario_id, correo, clave_hash) VALUES (:id, :correo, :clave_hash)",
                             ({**usuario, "clave_hash": clave_hash} for usuario, clave_hash in zip(usuarios, hashes)))
            base.executemany("INSERT INTO perfiles (usuario_id, biografia, amigos_publicos) VALUES (?, ?, 0)",
                             ((id_usuario, "Perfil ficticio con lista de amigos privada.")
                              for id_usuario in datos["perfiles_privados"]))
            base.executemany("INSERT INTO amistades (usuario_a, usuario_b) VALUES (?, ?)", datos["amistades"])
            base.executemany("INSERT INTO reportes (actor_id, destinatario_id, motivo, comentario) "
                             "VALUES (:actor_id, :destinatario_id, :motivo, :comentario)", datos["reportes"])
            base.executemany("INSERT INTO mensajes_directos (remitente_id, destinatario_id, texto, enviado_en) "
                             "VALUES (:remitente_id, :destinatario_id, :texto, :enviado_en)", datos["mensajes"])
            base.executemany("INSERT INTO ocultamientos (actor_id, destinatario_id) "
                             "VALUES (:actor_id, :destinatario_id)", datos["ocultamientos"])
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
