# Replace SQLite with native Prolog persistence
Branch `feat/prolog-sin-sql` at `a703725`; local review slices, ask-on-risk; forecast ~2,400 authored lines.
Checks: SWI-Prolog tests, Python HTTP harness without SQLite, Node frontend, isolated browser and restart smoke.

## Specs

- **S1.** «no se puede usar que nada de SQL, todo meramente prolog». Reference `../plan_de_migraci_n_a_100_prolog.md`: use native SWI-Prolog storage, operations and catalog loader; no SQL sources, calls or SQLite dependency in the finished application or tests. HTML/CSS/JS frontend and Python HTTP test harness are not database mechanisms.
- **S2.** «Base Prolog nueva con el catálogo (recomendado)». Load the structured fictional catalog into a new `.db` using Prolog. Do not open for writing, import, delete, overwrite, or commit existing databases or recovery mailboxes.
- **S3.** Reference plan §§1–3: preserve routes, JSON and privacy/session behavior for authentication, recovery, social relationships, moderation, messaging/SPAM, recommendations, and the inspector. Keep the existing pure rules.
- **S4.** Reference plan §§2–4: serialize multi-fact changes, preserve durable state and ID counters on rejected operations and restarts, and treat persisted terms as data. Auth hashes and demo-only mailbox stay private. A mutex alone does not make several journal appends atomic; use one atomic same-directory native snapshot per accepted change.

## Tasks

- **T1** S1/S4 — Build and verify the native fact store and a public SWI-Prolog proof suite. Delegated (context backstop); in progress. Risk item 4 (concurrent persistence) and item 2 (private state files).
- **T2** S3/S4 — Migrate authentication/recovery and social/moderation/messaging as disjoint units over T1; verify isolated domain behaviors. Pending. Risk item 2 (access and privacy).
- **T3** S1–S4 — Wire native startup, snapshot reads, fixture generator, diagnostics and public test fixtures; remove SQL source/dependencies. Pending. Risk item 2 (session and data changes) and item 4 (transaction ordering).
- **T4** S1–S4 — Verify the whole application and the teacher's startup workflow using a new catalog; serve a local preview without disturbing existing processes. Pending.

## Log

- **L1 — Request:** Pasa una coas, el profeosr me habia pedido si es que no se puede usar que nada de SQL, todo meramente prolog, entonces podrias cambiar esto aplicando quizas el siguiente plan y al mas:

  @plan_de_migraci_n_a_100_prolog.md
- **L2 — Decision:** «Base Prolog nueva con el catálogo (recomendado)». Older local data stays intact. Standalone native persistence goes in first; existing API is not switched until the migrated domains are available together.
- **L3 — Routing:** Configured explorer failed authentication before reading. Prior known app contracts and the supplied plan suffice to route a bounded persistence unit; its worker handles implementation evidence. No mandate to use the plan's append-by-fact strategy if it cannot commit a logical operation as one write.
