BEGIN IMMEDIATE;

CREATE TABLE IF NOT EXISTS usuarios (
    id INTEGER PRIMARY KEY,
    nombre TEXT NOT NULL,
    programa TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS amistades (
    usuario_a INTEGER NOT NULL REFERENCES usuarios (id),
    usuario_b INTEGER NOT NULL REFERENCES usuarios (id),
    PRIMARY KEY (usuario_a, usuario_b),
    CHECK (usuario_a < usuario_b)
);

CREATE TABLE IF NOT EXISTS cuentas (
    usuario_id INTEGER PRIMARY KEY REFERENCES usuarios (id) ON DELETE CASCADE,
    correo TEXT NOT NULL UNIQUE,
    clave_hash TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS sesiones (
    token_hash TEXT PRIMARY KEY NOT NULL,
    usuario_id INTEGER NOT NULL REFERENCES cuentas (usuario_id) ON DELETE CASCADE,
    expira INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS sesiones_expira ON sesiones (expira);

CREATE TABLE IF NOT EXISTS recuperaciones (
    usuario_id INTEGER PRIMARY KEY REFERENCES cuentas (usuario_id) ON DELETE CASCADE,
    token_hash TEXT NOT NULL UNIQUE,
    expira INTEGER NOT NULL
);

PRAGMA user_version = 2;
COMMIT;
