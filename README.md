# AI-Assisted Implementation Framework

A portable repository template that lets AI agents do most of the implementation work **without line-by-line human review**, while stopping them from inventing business rules or architectural decisions.

Humans approve *what* gets built. Agents build it through four explicit workflows. Deterministic scripts decide whether the result can merge. An AI reviewer and a short human review close the loop.

> **The best code is code that did not need to be written.**

- Works with any agent or IDE that reads Markdown: one `AGENTS.md` source, with generated files for Claude Code, Cursor and GitHub Copilot.
- Everything lives in Git: Markdown, config and shell scripts. No service to run.
- Starts a project from zero (even before you've picked a language) or plugs into an existing codebase.

---

## How it works

```mermaid
flowchart TB
  F[Foundations<br/>principles · clean code rules · agent config] --> D
  D[Living docs<br/>architecture · domain rules · decisions · story specs] --> W
  W[Workflows<br/>/plan · /implement · /implement-lite · /bug-fix] --> R
  R[Roles<br/>Planner · Tester · Builder · Reviewer] --> G
  G[Gates<br/>deterministic scripts, one entry point] --> H
  H[Human review<br/>rules, decisions, risks, pending items]
```

1. **`/plan`** turns an idea into a short, approved **story spec**: problem, scope, acceptance criteria with IDs, rules and observability. Nothing is coded.
2. **`/implement`** builds it. A **Tester** writes tests first, a **Builder** writes the simplest code that passes, and the **gates** run until no blocking finding remains. A fresh-context **Reviewer** then writes a PR summary.
3. **The human** reads only the summary: business rules touched, decisions made, pending items, risks.
4. **Agents never invent rules.** When the evidence is missing, the gap becomes a *pending item* that blocks merge.

---

## Quick start

**Requirements:** bash 3.2+, git, and standard POSIX tools (`sed`, `awk`, `grep`). Optional: `mmdc` (Mermaid CLI) to validate diagrams.

```bash
# 1. Get the two files (keep them in the same folder)
git clone https://github.com/<owner>/<repo>.git ai-framework

# 2. Scaffold a project (new or existing folder)
bash ai-framework/bootstrap.sh \
  --dir my-project \
  --name "My Project" \
  --ci github \
  --framework-url https://github.com/<owner>/<repo>
```

```text
# 3. Open your agent inside my-project and say:
Follow .agents/workflows/bootstrap.md
```

The agent starts by asking **"Is this a brand-new project, or is there existing code?"**

| Brand-new | Existing code |
|---|---|
| Product interview | Maps the codebase |
| Helps you pick language, framework and hosting per area (proposes options if you have no preference) | Asks only what the code can't answer |
| Picks observability tooling | Detects current logging/metrics/tracing and picks a target |
| Builds a **walking skeleton**: the smallest runnable app per area that passes every gate | Logs missing telemetry as a backlog story instead of retrofitting it during setup |

Both paths then fill in `ARCHITECTURE.md` and the domain docs, choose deterministic tools for every gate, wire CI, and switch on strict mode.

### `bootstrap.sh` options

| Option | Purpose |
|---|---|
| `--name NAME` | Project name used in the generated files |
| `--dir PATH` | Target folder (default: current folder) |
| `--areas "frontend backend"` | Separate code areas (default: `frontend backend`) |
| `--ci github\|none` | Also write a thin GitHub Actions wrapper |
| `--framework-url URL` | Link to this repository, used in the project docs |
| `--force` | Overwrite existing files (by default nothing is overwritten) |
| `--update-framework-docs` | Refresh only `docs/framework/` after a framework release |

Re-running the script is safe: it skips every file that already exists.

---

## Daily use

| You want to… | Run |
|---|---|
| Think, research, decide, document | `/plan <idea>` |
| Build an approved story | `/implement ST-012` (or `/implement` to pick from the backlog) |
| Make a small, low-risk change | `/implement-lite <change>` |
| Fix a defect | `/bug-fix <symptom>` |
| Not sure | Describe the change; the agent picks lite or full and tells you why |

```bash
scripts/gates/run                              # all gates for the default workflow
scripts/gates/run --workflow implement-lite    # gate set for one workflow
scripts/gates/run --scope all                  # whole repo instead of changed files
scripts/agents/sync                            # regenerate CLAUDE.md, .cursor/rules, …
```

`/implement-lite` is for changes like "add a button": one module, no new business rule, no schema or API change, no new dependency, nothing sensitive. A gate re-checks those criteria against the actual diff.

---

## What gets created

```text
AGENTS.md                    # agent rules (single source)
ARCHITECTURE.md              # architecture map with Mermaid diagrams
docs/
  framework/
    FRAMEWORK.md             # full design, for humans
    SUMMARY.md               # what agents read
  domain/                    # business rules (with IDs) and glossary, per context
  decisions/                 # decision records, with evidence
  stories/                   # active story specs
    backlog/                 # approved, not started
    archive/                 # done
  engineering/               # code rules, tiers, exceptions
scripts/
  gates/                     # one entry point + deterministic checks
  agents/sync                # generates tool-specific agent files
.agents/
  config.md                  # models, thresholds, budgets, paths (frontmatter)
  workflows/                 # plan, implement, implement-lite, bug-fix, bootstrap
  roles/                     # planner, tester, builder, reviewer
  skills/                    # six shared procedures
  subtasks/                  # doc-drift check (small model)
.github/pull_request_template.md
```

**Token economy:** the full design is about 1,000 lines. Agents are pointed to the ~170-line `SUMMARY.md` instead. An `AGENTS.md` rule keeps them out of the full file, Claude Code asks your permission before reading it, and Cursor's `.cursorignore` hides it entirely.

---

## Core ideas

- **Docs are short and two-layered.** Every living doc has a human TL;DR (≤5 lines) and an authoritative Detail section, with line budgets enforced by script.
- **Deterministic over AI.** If a script can check it, a script checks it. AI writes specs, tests and code, and does the code review.
- **Clean code for agents.** Small files, unique names, explicit types, comments that explain *why* and link to decisions. Each rule has a tier (P0–P3) and an enforcer: a tool, or the reviewer.
- **Existing tests guard behavior.** Changing an existing assertion requires a linked decision. Adding tests is always fine.
- **Everything that runs is observable.** Entry points and outbound calls emit logs, metrics and traces through a project-owned module. Vendor SDKs stay inside that module, and tests check telemetry with an in-memory fake.
- **Always green.** A red gate is fixed or logged as a pending item. "Pre-existing" is not an excuse.

### Gates

| Group | Examples |
|---|---|
| Basics | format, lint, type check, build, unit tests |
| Behavior | acceptance tests named with criterion IDs, traceability |
| Quality | coverage, mutation testing, CRAP, duplication, module dependency rules |
| Security | static analysis, secret detection, dependency audit |
| Framework | doc structure and budgets, broken references, Mermaid syntax, test-edit protection, lite escalation, observability, adapter sync |

The framework checks ship as portable shell scripts. Stack-specific commands (your linter, test runner, mutation tool…) go in `scripts/gates/stack.conf` during bootstrap. Until they're filled in, those gates warn instead of passing silently.

CI just calls `scripts/gates/run`, so switching CI providers means rewriting only a thin wrapper.

---

## Customizing

Everything adjustable lives in the frontmatter of `.agents/config.md`:

- **Models:** `model_small` / `model_medium` / `model_large`. Any role or skill can pin its own `model:`.
- **Thresholds:** file and function sizes, nesting, parameters, the Builder ⇄ gates loop limit.
- **Doc budgets:** lines per doc type, with a 10% tolerance.
- **Paths and patterns:** areas, module roots, sensitive paths, schema files, dependency manifests, observability modules.

After editing `AGENTS.md` or anything in `.agents/`, run `scripts/agents/sync`. A gate fails if the generated files are stale or were edited by hand.

---

## Updating a project to a new framework version

```bash
bash ai-framework/bootstrap.sh --dir my-project --update-framework-docs
```

This rewrites `docs/framework/FRAMEWORK.md` and `SUMMARY.md` only. Nothing else in the project is touched.

---

## Status and known limitations

Version **1.2.0**. The design is settled; the agent prompts are a first draft.

- Role and workflow prompts haven't been tuned on real projects yet.
- Stack-specific gates are empty until the bootstrap workflow fills them, and mutation/CRAP tooling quality varies by language.
- Scripts avoid bash 4 and GNU-only features but have only been tested on Linux, not macOS.
- Read guards for the full design are best-effort. Only Claude Code and Cursor have tool-level guards, and terminal commands can bypass them.
- The observability gate checks structure (module exists, vendor imports confined, specs filled in). Full instrumentation relies on telemetry tests and the reviewer.

The full list, with trade-offs and open questions, is in [FRAMEWORK.md](FRAMEWORK.md) §18–20.

---

## Repository contents

| File | Purpose |
|---|---|
| [`FRAMEWORK.md`](FRAMEWORK.md) | Full design: every principle, decision (with rationale), trade-off and limitation |
| [`bootstrap.sh`](bootstrap.sh) | Scaffolds the framework into a project; also contains the embedded `SUMMARY.md` |
| `README.md` | This file |

### Maintainer note

`SUMMARY.md` is embedded inside `bootstrap.sh`. When you change the decision log or glossary in `FRAMEWORK.md`, update the summary in the script too, and bump `VERSION`.

---

## Influences

Robert C. Martin (*Clean Code*, acceptance pipelines, mutation, CRAP, SwarmForge) · Fabio Akita (*Clean Code for AI Agents*) · BigPowers (Pi package) · Matt Pocock (Grill Me) · Lucas Montano (RFCs, quality gates) · architecture.md · John Ousterhout (*A Philosophy of Software Design*) · DDD, BDD, TDD · OpenTelemetry and the RED method · the walking skeleton (Cockburn; Freeman & Pryce).

What was taken from each and what was rejected: [FRAMEWORK.md](FRAMEWORK.md) §21.

---

## License

*To be defined.*
