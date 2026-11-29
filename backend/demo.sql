PRAGMA foreign_keys = ON;
BEGIN;

CREATE TABLE usuarios (
    id INTEGER PRIMARY KEY,
    nombre TEXT NOT NULL,
    programa TEXT NOT NULL
);

-- Cada amistad confirmada se guarda una sola vez, sin importar la dirección.
CREATE TABLE amistades (
    usuario_a INTEGER NOT NULL REFERENCES usuarios (id),
    usuario_b INTEGER NOT NULL REFERENCES usuarios (id),
    PRIMARY KEY (usuario_a, usuario_b),
    CHECK (usuario_a < usuario_b)
);

INSERT INTO usuarios (id, nombre, programa) VALUES
    (1, 'María Fernández', 'Ingeniería de Sistemas'),
    (2, 'Ana Torres', 'Ingeniería de Sistemas'),
    (3, 'Luis Mendoza', 'Matemáticas'),
    (4, 'Carlos Gómez', 'Ingeniería de Sistemas'),
    (5, 'Natalia Castro', 'Psicología');

INSERT INTO amistades VALUES (1, 2), (1, 3), (2, 3), (2, 4), (3, 4);

COMMIT;
