# Pamplona Conecta — complete academic application
Branch: `feat/pamplona-conecta`; delivery: `ask-on-risk` (local commits only); forecast: approximately 2,600 authored lines across work units.
Runner: `cd pamplona-conecta && python3 -m unittest discover -s pruebas -v`; browser smoke on loopback.

## Specs

- **S1.** «sigas haciendo la implementacion hasta que termines todas las pantallas y todo y luego hablamos de la logica que esta implementado prolog aqui y esas cosas». UI references: `MOCKUPS/{CrearCuenta,RecuperarContraseña,BandejaMensajes,BandejaSPAM,AmigosComun,Perfil,Reporte,Informe}.png`. Acceptance: the actions across the reference screens run against the SWI-Prolog API, not client fixtures.
- **S2.** «prolog de backend (obligatorio)»; «se maneja bases de datos SQLite»; «lo mas importante es el hecho de que el frontend se pueda comunicar con el backend consumiendolo». Reference: `Especificacion Tecnica - Pamplona Conecta (Prolog).pdf`, §§2–3. Acceptance: use SWI-Prolog HTTP and rules, persist in SQLite, and exercise both layers together.
- **S3.** «Enviar una solicitud (recomendado)». Acceptance: the friendship is created only when the recipient accepts; it can then change recommendations and the inbox.
- **S4.** «Correo simulado local (recomendado)». Acceptance: a local test user can use the simulated email to reset the password without external mail.
- **S5.** «No, solo ocultarla para mí (recomendado)». Acceptance: the action hides the candidate for the requester only; it never counts as a global report.
- **S6.** «si, se deberia de poder ver las relaciones de un arbol SLD de prolog»; «para mi no tiene mucho sentido que el usuario pueda ver ese panel que para mi opinion es mas tecnico». Acceptance: the normal UI shows the social explanation; a separate local academic diagnostic shows actual rule resolution.

## Tasks

- **T1** S1–S2 — Establish verified baseline and start the feature branch. Inline; verified against application base `40b5f43`; local port fix committed with the tracking copy.
- **T2** S1–S2 — Implement registration, sign-in, sign-out and genuine API-backed session UI; preserve the existing demo database. Inline foundation; in progress; commit pending. Risk: item 2 (credentials and sessions).
- **T3** S1, S4 — Implement the local recovery form, simulated mail and one-use reset. Inline after T2 session contract; pending; commit pending. Risk: item 2 (password resets).
- **T4** S1–S3 — Implement search, profile, requests, acceptance, private friends and UI explanations. Pending; commit pending. Risk: item 2 (profile visibility).
- **T5** S1–S2, S5 — Implement reports, per-viewer hiding, restrictions and the warning UI. Pending; commit pending. Risk: item 2 (confidential reports).
- **T6** S1–S2 — Implement conversations, inbox/SPAM tab, and the reference three-column layout. Pending; commit pending. Risk: item 2 (message access).
- **T7** S1–S2, S6 — Add the separate SLD diagnostic; verify the whole demo across roles and screens. Pending; commit pending.

## Log

- **L1 — Request:** OK, esta bienm, ya veo, entonces me gustaria que sigas haciendo la implementacion hasta que termines todas las pantallas y todo y luego hablamos de la logica que esta implementado prolog aqui y esas cosas
- **L2 — Decisions:** «Enviar una solicitud (recomendado)»; «Correo simulado local (recomendado)»; «No, solo ocultarla para mí (recomendado)».
- **L3 — Baseline evidence:** 8093 returns the recommendation demo; Git has no commits and the PDF and mockups were already untracked. The configured explorer failed before running due to its unavailable model (`cline/liquid/lfm-3-1.7b:free:high`). No native Agent fallback is exposed; proceed only on understood evidence and keep required independent verification separate from self-checks.

- **L4 — Repository boundary:** User explicitly chose «Sí, usar el repositorio interno (recomendado)». The application repo is `PARADIGMAS/pamplona-conecta/`, base `40b5f43`, branch `feat/pamplona-conecta`. The mockups/PDF remain in the enclosing workspace. The historic outer commit `f70040e` contained only the initial plan, not source changes; no rollback or publication.
