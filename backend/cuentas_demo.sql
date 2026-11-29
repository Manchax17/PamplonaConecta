BEGIN IMMEDIATE;

WITH demo(id, nombre, programa, correo) AS (VALUES
    (1, 'María Fernández', 'Ingeniería de Sistemas', 'maria@unipamplona.edu.co'),
    (2, 'Ana Torres', 'Ingeniería de Sistemas', 'ana@unipamplona.edu.co'),
    (3, 'Luis Mendoza', 'Matemáticas', 'luis@unipamplona.edu.co'),
    (4, 'Carlos Gómez', 'Ingeniería de Sistemas', 'carlos@unipamplona.edu.co'),
    (5, 'Natalia Castro', 'Psicología', 'natalia@unipamplona.edu.co')
)
INSERT INTO cuentas (usuario_id, correo, clave_hash)
SELECT u.id, d.correo, @clave_hash
FROM demo d JOIN usuarios u USING (id, nombre, programa)
WHERE 1
ON CONFLICT DO NOTHING;

COMMIT;
