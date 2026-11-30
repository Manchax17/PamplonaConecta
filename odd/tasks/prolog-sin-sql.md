# Replace SQLite with native Prolog persistence
Branch `feat/prolog-sin-sql` at `a703725`; local review slices, ask-on-risk; forecast ~2,400 authored lines.
Checks: SWI-Prolog tests, Python HTTP harness without SQLite, Node frontend, isolated browser and restart smoke.

## Specs

- **S1.** «no se puede usar que nada de SQL, todo meramente prolog». Reference `../plan_de_migraci_n_a_100_prolog.md`: use native SWI-Prolog storage, operations and catalog loader; no SQL sources, calls or SQLite dependency in the finished application or tests. HTML/CSS/JS frontend and Python HTTP test harness are not database mechanisms.
- **S2.** «Base Prolog nueva con el catálogo (recomendado)». Load the structured fictional catalog into a new `.db` using Prolog. Do not open for writing, import, delete, overwrite, or commit existing databases or recovery mailboxes.
- **S3.** Reference plan §§1–3: preserve routes, JSON and privacy/session behavior for authentication, recovery, social relationships, moderation, messaging/SPAM, recommendations, and the inspector. Keep the existing pure rules.
- **S4.** Reference plan §§2–4: serialize multi-fact changes, preserve durable state and ID counters on rejected operations and restarts, and treat persisted terms as data. Auth hashes and demo-only mailbox stay private. A mutex alone does not make several journal appends atomic; use one atomic same-directory native snapshot per accepted change.

## Tasks

- **T1** S1/S4 — Native store `a0b777c` plus correction `efee8ba`; 33 isolated cases observed. Independent verifier auth unavailable. Native lineage `review-dc373a6adea71ab9` stopped after targeted validator rejected GNU sync portability regression; original criteria passed, no further correction/retry. Risk item 4 (concurrent persistence) and item 2 (private state files).
- **T2** S3/S4 — Auth/recovery and social/moderation/messaging converted to native facts; included in runnable integration commit `21132d7`. Public integration and module checks pass; independent verifier unavailable. Risk item 2 (access and privacy).
- **T3** S1–S4 — Native startup, fixture tools and all tests ported; four legacy source files removed, existing databases untouched. Integration `21132d7` (2,556 lines) assessed high; `lens_context_budget_exceeded` stopped start without creating authority. No same-candidate retry. Risk item 2 (session and data changes) and item 4 (transaction ordering).
- **T4** S1–S4 — Functional verification done: job-1 exit 0, 50 Python, 76 Prolog and 18 Node cases. Local isolated preview job-2 at port 8095 uses `backend/catalogo-prolog.db` with a PATH containing only GNU sync and SWI-Prolog invoked by absolute path. Firefox validated login, recommendation, both inbox tabs, logout, and the inspector shell; detached SLD returned two visible bridges. No push.

## Log

- **L1 — Request:** Pasa una coas, el profeosr me habia pedido si es que no se puede usar que nada de SQL, todo meramente prolog, entonces podrias cambiar esto aplicando quizas el siguiente plan y al mas:

  @plan_de_migraci_n_a_100_prolog.md
- **L2 — Decision:** «Base Prolog nueva con el catálogo (recomendado)». Older local data stays intact. Standalone native persistence goes in first; existing API is not switched until the migrated domains are available together.
- **L3 — Routing:** Configured explorer failed authentication before reading. Prior known app contracts and the supplied plan suffice to route a bounded persistence unit; its worker handles implementation evidence. No mandate to use the plan's append-by-fact strategy if it cannot commit a logical operation as one write.
- **L4 — Retry and regression:** User asked «reintenta otra vez» after test-port worker network failure. Second worker preserved a failing demo test: an unrelated pre-existing account prevented Ana's missing account from being seeded. Fixed by using the existing per-account catalog match and uniqueness checks in demo mode instead of requiring the entire graph to match exactly. Existing credentials were not overwritten.
- **L5 — Review boundary:** `backend/persistencia.pl` and its tests stayed at `efee8ba`. Native review stopped on portability; the independent verifier could not authenticate. Runtime is verified on GNU/Linux only. For the distinct integration review, a future delivery needs smaller cohesive review candidates; no retry of the oversized commit or history rewrite was performed.
