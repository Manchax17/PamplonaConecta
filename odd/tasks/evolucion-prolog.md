# Evolve the Pamplona Conecta Prolog application
Branch: `feat/evolucion-prolog` at `56829ff`; delivery: ask-on-risk, local commits; budget forecast ~1,850 authored lines excluding generated fixture data.
Checks: Python unittest, Node DOM tests, SWI-Prolog rule proof cases, isolated SQLite/Firefox walkthrough.

## Specs

- **S1.** «de forma estructura pon datos en la base de datos sociales haciendo una gran cantidad de relaciones»; «en el repositorio de github tambien tienen que estar estos datos de prueba para mi compañero». The structured fictional social graph must be versioned and loadable into the regular database schema without overwriting a prior database or committing credentials/sessions. Use the 100-user/380+ relationship, privacy and restriction fixtures from the plan; the colleague can run the real application on this catalog.
- **S2.** «implementa las reglas (reglas diferentes, no por ejemplo la misma regla 20 veces»; «mas bien la palabra "unicas" las describe»; «Sí, mínimo 24 reglas distintas». Acceptance: 24 or more behaviorally distinct named deductions, with executable proof cases; facts, aliases, repeated variants and UI formatting do not pad the count. Reference: `Plan de Evolucion y Arquitectura Avanzada - Pamplona Conecta.pdf`, §§2, 5.1.
- **S3.** «ahora lo que me gustaria que hicieras es la aplicacion completa». Reference PDF §§2–3: actual production API adopts visible second-/third-degree candidates, meaningful affinity and scoring, stable tie-breaks, and restriction/relationship filters; preserve auth headers, established routes and existing behaviors unrelated to ranked recommendations.
- **S4.** «para mi no tiene mucho sentido que el usuario pueda ver ese panel que para mi opinion es mas tecnico». Reference PDF §§3–4: SVG diagnostic and rule catalog only in opt-in fictional-lab mode, not the normal UI. Show actual clause resolution and SLDNF as such, no unrestricted queries or real-account impersonation.
- **S5.** Reference PDF §3.2: simulate privacy, adding/removing a friendship and reaching the report threshold in request-local memory. Prove the result can change without altering SQLite or leaking another session's social state.

## Tasks

- **T1** S1–S2 — Build independent versioned catalog and pure Prolog inference units in parallel (disjoint writers, context backstop). In progress; two separate work-unit commits pending. Catalog is additive; pure rules remain out of HTTP until T2.
- **T2** S2–S3 — Adopt scored recommendations through the real API and UI, with exact moderation, visibility and identity gates. Pending; high risk item 2 (visibility and report privacy); commit pending.
- **T3** S2, S4–S5 — Implement actual bounded resolution, fictional inspector endpoints, and memory-only counterfactuals. Pending; high risk item 2 (inspectable actor and data scope); commit pending.
- **T4** S1, S4–S5 — Render SVG and hypothesis controls in the opt-in lab; complete professor/colleague walkthrough and verify whole app. Pending; commit pending.

## Log

- **L1 — Request:** OK, he subido el cambio correctamente, ahora lo que me gustaria que hicieras es la aplicacion completa y no tanto la "migracion" pues que yo por migracion me referia a insertar datos, osea de forma estructura pon datos en la base de datos sociales haciendo una gran cantidad de relaciones, implementa las reglas (reglas diferentes, no por ejemplo la misma regla 20 veces (con reglas diferentes me refiero a que poner estudiante(maria) y luego estudiante(miguel) no son 2 reglas diferentes, mas bien la palabra "unicas" las describe) en total pueden ser muchas reglas de estilo estudiante(miguel) o estudiante(maria), pero tienen que ser unicas, por asi decirlo

  Preguntame lo que quieras cuando quieras
- **L2 — Clarification:** «Sí, mínimo 24 reglas distintas». «Mira, puedes tocar lo que quieras, el punto es que en el repositorio de github tambien tienen que estar estos datos de prueba para mi compañero, osea que no sea ya una demo, sino que sea ya algo aplicable real, que es mas o menos lo que estamos haciendo».
- **L3 — Baseline and scope:** Inner repository clean at `56829ff`, user already published prior catalog generator; create new feature branch. Preserve earlier review authority and do not infer publish authorization. The structured fixture carries no passwords, hashes, sessions or real data; the generator provisions salted local credentials. Inspector uses only versioned fictional input, never the active account database.
