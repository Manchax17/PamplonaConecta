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

- **T1** S1–S2 — Establish verified baseline and start the feature branch. Inline; done (`3200b33`; base `40b5f43`). Native assessment passive/not due.
- **T2** S1–S2 — Implement registration, sign-in, sign-out and genuine API-backed session UI; preserve the existing demo database. Delegated (context backstop); functional checks pass (7), independent verifier unavailable (provider authentication). Slice `3cfff49` plus bounded correction `7aaa4f3` (670 authored lines before correction, 104 correction diff lines). Native: high/high_risk, approved and acknowledged, `review-bb038d1b4be3df27`. Risk: item 2 (credentials and sessions).
- **T3** S1, S4 — Implement the local recovery form, simulated mail and one-use reset. Delegated (context backstop); functional checks pass (15), independent verifier capability unavailable. Slice `7bebe39` (+414 changed lines) and private mailbox correction `a6d09ae` (66 diff lines). Native: high/high_risk, approved and acknowledged, `review-137b142d5966b9b9`. Risk: item 2 (password resets).
- **T4** S1–S3 — Implement search, profile, requests, acceptance, private friends and UI explanations. Delegated; 21 HTTP and six frontend tests pass. Commits `f195ea1` and `5bea9af`. Native: high/high_risk, `review-698e7b863dfcce41` pending recovery (`scope_changed`, added regression test path); human authorizes recovery, exact `actor` and `reason` needed before fresh provider confirmation. Independent verifier unavailable. Risk: item 2 (profile visibility).
- **T5** S1–S2, S5 — Implement reports, per-viewer hiding, restrictions and the warning UI. Delegated; 23 HTTP + 10 frontend automated checks pass; Firefox moderation smoke passes. Snapshot `T5.patch` at `/tmp/gpcqcTDv/pamplona-social-zDmTwV/`, 440 authored lines; commit/native assessment wait for T4 recovery selector. Risk: item 2 (confidential reports).
- **T6** S1–S2 — Implement conversations, inbox/SPAM tab, and the reference three-column layout. Delegated; 27 HTTP + 13 frontend automated checks pass; Firefox verifies compose, reply, reload, SPAM and reclassification after acceptance. Snapshot `T6.patch` (incremental over T5), 783 authored lines. Commit/native assessment wait for T4 recovery selector. Risk: item 2 (message access).
- **T7** S1–S2, S6 — Add the separate SLD diagnostic; verify the whole demo across roles and screens. Delegated; 32 Python and 13 Node checks pass, including five CLI cases; Firefox also verifies the full reset link flow. Snapshot `T7.patch` (incremental over T6), 242 diff lines. Working tree only pending review recovery. The session's three incremental patches are in `/tmp/gpcqcTDv/pamplona-social-zDmTwV/`; HEAD and the real index stayed at `5bea9af`. No push.

## Log

- **L1 — Request:** OK, esta bienm, ya veo, entonces me gustaria que sigas haciendo la implementacion hasta que termines todas las pantallas y todo y luego hablamos de la logica que esta implementado prolog aqui y esas cosas
- **L2 — Decisions:** «Enviar una solicitud (recomendado)»; «Correo simulado local (recomendado)»; «No, solo ocultarla para mí (recomendado)».
- **L3 — Baseline evidence:** 8093 returns the recommendation demo; Git has no commits and the PDF and mockups were already untracked. The configured explorer failed before running due to its unavailable model (`cline/liquid/lfm-3-1.7b:free:high`). No native Agent fallback is exposed; proceed only on understood evidence and keep required independent verification separate from self-checks.

- **L4 — Repository boundary:** User explicitly chose «Sí, usar el repositorio interno (recomendado)». The application repo is `PARADIGMAS/pamplona-conecta/`, base `40b5f43`, branch `feat/pamplona-conecta`. The mockups/PDF remain in the enclosing workspace. The historic outer commit `f70040e` contained only the initial plan, not source changes; no rollback or publication.
