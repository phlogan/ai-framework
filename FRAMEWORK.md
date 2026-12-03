# AI-Assisted Implementation Framework

> **TL;DR** — A portable repository template that lets AI agents do most implementation work without line-by-line human review, while preventing them from inventing business or architectural decisions. Humans approve *what* to build (story specs, rules, decisions); one agent, the Coder, builds it, tests first; hooks catch mistakes early and deterministic gates decide whether the result is good enough to merge; an AI reviewer and a short human review close the loop. The guiding rule: **the best code is code that did not need to be written.**

| | |
|---|---|
| Status | Design v2.0.0 — settled decisions plus clearly marked proposals |
| Last updated | 2026-12-03 |
| Companion | `ai-framework-template/` (https://github.com/phlogan/ai-framework-template) — the ready-to-copy repository skeleton described here, for brand-new projects |
| Distribution | Published in the public framework repository **and** shipped inside the template at `docs/framework/FRAMEWORK.md`, so every project keeps a copy. Agents do not read it: what they need is in `AGENTS.md`, `.agents/` and the project docs, and read guards keep this file out of their context (§8.4) |

---

## Contents

1. [Purpose and scope](#1-purpose-and-scope)
2. [How to use](#2-how-to-use)
3. [Core principles](#3-core-principles)
4. [Methodological foundations](#4-methodological-foundations)
5. [Macro view](#5-macro-view)
6. [Living documentation](#6-living-documentation)
7. [Repository structure](#7-repository-structure)
8. [Agent configuration](#8-agent-configuration)
9. [Roles](#9-roles)
10. [Workflows](#10-workflows)
11. [Decisions, discrepancies and pending items](#11-decisions-discrepancies-and-pending-items)
12. [Clean code rules and tiers](#12-clean-code-rules-and-tiers)
13. [Observability](#13-observability)
14. [Quality gates](#14-quality-gates)
15. [Tests, acceptance and traceability](#15-tests-acceptance-and-traceability)
16. [Human review](#16-human-review)
17. [Decision log](#17-decision-log)
18. [Trade-offs we accept](#18-trade-offs-we-accept)
19. [Known limitations](#19-known-limitations)
20. [Open questions and deferred work](#20-open-questions-and-deferred-work)
21. [Influences: what we took and what we rejected](#21-influences-what-we-took-and-what-we-rejected)
22. [Glossary](#22-glossary)

---

## 1. Purpose and scope

### Goal

Create a **portable repository template** for new projects that:

- Works with different AI agents and IDEs (Claude Code, Cursor, Copilot, Codex, Gemini CLI, Pi and others).
- Lives entirely in Git: versioned Markdown, configuration and scripts. No external service is required.
- Starts from an empty repository with reusable documentation, workflows and quality gates.
- Lets AI handle most implementation work **without line-by-line human review**.
- Prevents AI from **inventing business rules or architectural decisions**.

### In scope (current)

- Implementation of features, improvements and user stories (`/implement`).
- Planning and documentation (`/plan`).
- Bug fixing (`/bug-fix`).
- On-demand deep security audits and focused security reviews (`/security-audit`), backed by Cloudflare's vendored `security-audit` skill.
- Starting a **brand-new project with no code and no language chosen yet**: copy the template folder (`ai-framework-template/`) and run the `bootstrap` agent workflow. Bootstrap ends with a **walking skeleton**: the smallest runnable app per area that passes every gate, with no business features.
- Observability (logs, metrics, tracing) for all running code, through a tech-agnostic project interface (§13).

### Out of scope (for now)

- **Adopting the framework in an existing codebase** (D-61). The template and the bootstrap workflow assume an empty project; supporting existing code is deferred (§20).
- Generating application *features* during bootstrap. Bootstrap stops at the walking skeleton.
- Language-specific tool choices (each project picks them during bootstrap; see §14).
- Metrics such as velocity or complexity points (rejected for now; see §21).

---

## 2. How to use

### 2.1 First-time setup

```bash
# Copy the template into a new folder (hidden files included) and make it a repository
git clone https://github.com/phlogan/ai-framework-template.git
cp -R ai-framework-template/ai-framework-template my-project
cd my-project && git init -b main

# …or fetch only the template files
npx degit phlogan/ai-framework-template/ai-framework-template my-project
```

Then open your agent in the new folder and run the bootstrap workflow:

```
Follow .agents/workflows/bootstrap.md
```

The agent first checks that the folder holds no application code (existing codebases are not supported yet, D-61), asks for the project name and replaces the `{{PROJECT_NAME}}` placeholder. Then: interview about the product → choose language, framework and hosting per area (the agent proposes options with trade-offs when you have no preference) → choose observability tooling → build the walking skeleton → fill `ARCHITECTURE.md` and the first domain docs → pick deterministic tools for every gate and wire them into `scripts/gates/stack.conf` → regenerate tool adapters, run the gates and turn on strict mode.

**Updating `docs/framework/FRAMEWORK.md`** after a framework release: copy the new `FRAMEWORK.md` from the framework repository over it. Changes to agent files, gates or hooks are listed in the release notes and applied by hand; for 1.5 → 2.0, see the migration note in the framework's `README.md`.

### 2.2 Daily use

| You want to… | Run | Result |
|---|---|---|
| Think, research, decide, document | `/plan <idea>` | Story spec, decision records, diagrams. **No code.** Approved specs wait in `docs/stories/backlog/` |
| Build a planned story | `/implement ST-012` (or `/implement` to pick from the backlog) | Tests → code → refactor → gates → AI review → PR with human summary |
| Make a small change | `/implement <change>` | Same steps, no story spec needed. The agent suggests `/plan` if the change looks big (§10.3) |
| Fix a defect | `/bug-fix <symptom>` | Root cause → failing regression test → fix → all gates |
| Run a security review or audit | `/security-audit` | Read-only guidance review or 6-phase audit with verified findings; `confirmed` items feed into `/bug-fix` or `/plan` |
| Not sure | Just describe the request | The agent picks the workflow (§10.3) and states its choice in one line |

### 2.3 Commands you (or CI) run

```bash
scripts/gates/run                                  # default gate set (implement)
scripts/gates/run --workflow bug-fix               # gate set for a workflow
scripts/gates/run --scope all                      # whole repo instead of changed files
scripts/gates/run --pr-body pr.md                  # include PR-body checks (Reuse:, Dependency:, DEC-)
scripts/gates/run --workflow auto                  # read "Workflow: <name>" from the PR body (CI uses this)
scripts/gates/run --only doc-refs                  # a single gate
scripts/gates/run --list                           # gates in the selected workflow
scripts/agents/sync                                # regenerate CLAUDE.md, .cursor/rules, …
scripts/agents/sync --check                        # fail if generated files are stale or hand-edited
git config core.hooksPath scripts/hooks            # once per clone: turn on the pre-commit hook (§8.6)
```

Environment variables: `PR_BODY_FILE` (same as `--pr-body`), `GATES_BASE` (base ref to diff against; CI sets it to the PR target), `PERF_ENV` (enables the performance gate). The report is written to `.gates/report.md` with logs in `.gates/logs/` (gitignored).

### 2.4 What the template provides vs. what the agent does

| Template (`ai-framework-template/`, ready-made) | Bootstrap workflow (agent, judgment) |
|---|---|
| Folders, doc templates, `AGENTS.md`, `.agents/` files, gate scripts, hooks, `sync`, PR template, GitHub Actions wrapper | Checks the folder is empty of application code; asks for the project name and replaces the placeholder |
| This document at `docs/framework/FRAMEWORK.md`, with read guards so agents do not load it (§8.4) | Interviews the human; chooses the stack per area and builds the walking skeleton |
| Tool adapters already generated (`CLAUDE.md`, `.claude/`, `.codex/`, `.cursor/`, Copilot) | Fills `ARCHITECTURE.md` and domain docs (no invented rules) |
| `.gitignore` for `.gates/` and `.agents/runs/`; default areas `frontend` and `backend` | Chooses observability tooling; creates the observability module; adjusts the areas |
| Placeholders: `{{PROJECT_NAME}}`, empty `stack.conf`, `gates_strict: false` | Chooses tools per stack, records choices as decisions, fills `stack.conf`, configures linters, adds CI language setup, turns on the pre-commit hook, runs gates, turns on strict mode |

### 2.5 What the human reviews

Only the PR summary (§16): business rules touched, decisions made, pending items, risks, tests changed, gate report. Not every line of code.

---

## 3. Core principles

Each principle has a short reason. Rules derived from these live in §12.

1. **Code is implemented behavior; documentation is rules, intentions and decisions.**
   *Why:* the two drift when they repeat each other. Docs say *why* and *what must hold*; code says *how*.

2. **Documentation is concise — never so short it loses important information, never so long it becomes a burden.**
   *Why:* long docs are not read by humans and waste agent context. Enforced by size budgets (§6.4).

3. **When code and docs disagree, the agent never decides alone which one is wrong.**
   It records the discrepancy with evidence and surfaces it for review before merge (§11.3).
   *Why:* either side might hold the intended business rule; guessing silently corrupts one of them.

4. **Ask before, not during.** Before implementation, the agent asks about business rules, architecture, edge cases and acceptance criteria. Once the definition is approved, the workflow does not keep interrupting the human.
   *Why:* interruptions are expensive; ambiguity is cheapest to resolve up front.

5. **Decide from evidence, never invent.** After approval, the Coder resolves gaps itself: it inspects code, tests, domain docs, architecture, related stories and decisions, chooses the safest, most reversible option and records the decision. If evidence is insufficient to create a business rule, the gap becomes a **pending item that blocks automatic merge**.

6. **CI is mandatory for merge.** Human review focuses on rules, decisions, affected areas, risks and pending items.

7. **The best code is code that did not need to be written.** Prefer simple, small, safe, justified solutions. No framework, library or pattern without a concrete need.
   *Mechanisms:* reuse search before writing (repo, stdlib, existing deps) recorded as `Reuse:` in the PR; written reason for every new dependency (`Dependency:`); reviewer rejects speculative abstraction; diff size shown in the summary.

8. **Deterministic over non-deterministic.** If a script or tool can check something, a script checks it. AI is used for work that needs judgment: writing specs, tests and code, and **code review** (which is 100% AI).
   *Why:* scripts give the same answer every time, cost no tokens, and cannot be talked out of a result.

9. **Always green.** Work starts from a green baseline. A red gate found mid-task is fixed or logged as a pending item — never ignored. Dismissive phrases such as "pre-existing", "unrelated to this change", "not introduced by me" or "out of scope" are not acceptable reasons to ignore a red gate.

10. **Everything that runs is observable.** Every entry point and every call to the outside world produces logs, metrics and traces, through a project-owned interface that does not depend on a vendor (§13).
   *Why:* agents and humans debug from telemetry; code without it cannot be operated or diagnosed, and a vendor lock-in in every file makes switching tools a rewrite.

11. **Token economy is a design constraint.** One session does the work; a separate agent runs only to review it (§8.5). Small files, unique names, short agent rules and TL;DRs keep that session's context small.
   *Why:* every extra agent re-reads the spec, docs and code, and attention degrades well before the context limit.

---

## 4. Methodological foundations

### DDD — domain language and boundaries, not ceremony

DDD guides **domain language, business rules and context boundaries** when the problem justifies it. It does not force aggregates, entities, repositories or other tactical patterns onto every task. The glossary in the domain docs is the shared vocabulary for code, tests, specs and conversation.

### BDD — concrete examples humans can read

Requirements become **concrete examples and acceptance criteria** in plain language, written as *Given / When / Then* inside story specs. Each criterion has an ID (`ST-012-AC3`). We **do not use Cucumber or executable `.feature` files** (decision D-19; trade-off in §18).

### TDD — tests genuinely drive and validate

Write tests for the expected behavior, confirm they fail **for the intended reason**, implement until they pass, then simplify. Agents need not follow human TDD keystroke by keystroke, but tests must actually guide and validate the solution — not be written after the fact to match the code. The Coder writes both the tests and the code; gates, not a second agent, keep the tests honest (§9).

### Design patterns — tools, not requirements

Factory, Observer, Mediator, Adapter, Strategy and others are options for concrete problems. The implementer must justify a pattern by **the problem it solves and the cost it avoids**. A simple solution wins when it is sufficient.

### Clean code for agents

Uncle Bob's *Clean Code* re-weighted for an agent reader (after Akita, 2026): small units fit in one read; unique names are the agent's navigation API; explicit types remove guessing; comments carry *why* and provenance; duplication is dangerous because agents update one copy and miss others. Balanced with Ousterhout's *deep modules*: small functions inside, narrow interfaces at module boundaries. Full rules in §12.

---

## 5. Macro view

```mermaid
flowchart TB
  subgraph F[Foundations — shared]
    F1[Principles<br/>less code wins]
    F2[Methods<br/>DDD · BDD · TDD]
    F3[Clean code<br/>rules by tier]
    F4[Agent config<br/>AGENTS.md + models]
  end
  subgraph D[Living docs — shared]
    D1[ARCHITECTURE.md<br/>Mermaid maps]
    D2[Domain<br/>TL;DR + detail]
    D3[Decisions<br/>with evidence]
    D4[Story specs<br/>temporary]
  end
  subgraph W[Workflows]
    W1["/plan"]
    W2["/implement"]
    W4["/bug-fix"]
    W5["/security-audit"]
  end
  subgraph R[Agents]
    R1[Planner<br/>plans]
    R2[Coder<br/>red → green → refactor]
    R3[Reviewer<br/>separate agent]
  end
  subgraph K[Hooks — local, early feedback]
    K1[On edit<br/>docs structure]
    K2[On stop and commit<br/>docs · basics]
  end
  subgraph G[Gates — scripts, one entry point]
    G1[Basics<br/>build · unit]
    G2[Behavior<br/>acceptance · trace · test-first]
    G3[Quality<br/>mutation · CRAP · DRY]
    G4[Security<br/>SAST · secrets · deps]
  end
  H[Human review → merge]
  F --> D --> W --> R --> K --> G --> H
```

**How the layers relate**

- **Foundations** decide *how code is written*. Mechanical rules become gates; judgment rules go to the AI reviewer.
- **Living docs** decide *what gets built*. Story specs reference domain rules, affected modules and decisions.
- **Workflows** take a request to a PR. They share docs, rules and gates; they differ in depth.
- **Agents:** the main session acts as the Planner or the Coder, depending on the workflow; only the Reviewer is a separate agent (§8.5).
- **Hooks** run the gate checks early, while the agent edits (§8.6).
- **Gates** are deterministic scripts behind one entry point. CI is a thin wrapper.
- **Human review** reads a short summary, not the diff.

---

## 6. Living documentation

### 6.1 What exists and what each holds

| Doc | Location | Holds | Lifetime |
|---|---|---|---|
| Architecture map | `ARCHITECTURE.md` | Structure, system diagram, components, data stores (names only), integrations, security, dev/test environment | Permanent, updated with code |
| Domain docs | `docs/domain/<context>.md` | Business rules with IDs, invariants, glossary, examples | Permanent |
| Decision records | `docs/decisions/DEC-NNN-slug.md` | One decision: context, options, choice, evidence, impact, validation | Permanent; superseded, never rewritten |
| Story specs | `docs/stories/` (active), `docs/stories/backlog/` (approved, not started), `docs/stories/archive/` (done) | One planned change: problem, scope, criteria, examples, rules, modules, observability, decisions, status | **Temporary** — archived after implementation |
| Engineering rules | `docs/engineering/` | Code rules with tiers, exceptions | Permanent |
| Agent rules | `AGENTS.md` | Short imperative rules for agents | Permanent |
| Framework design | `docs/framework/FRAMEWORK.md` | This full document — for humans; agents open it only when a human asks | Refreshed on framework releases |

### 6.2 Two views in every doc

Every living doc has two parts:

- **`## TL;DR` — for humans.** At most 5 lines of plain language. It *summarizes*; it never adds a rule.
- **`## Detail` — for agents (and curious humans).** Structured, still plain language: rules with IDs (`PAY-R3: refunds never exceed the original charge`), invariants, code paths, Mermaid diagrams. **The detail section is authoritative.**

**Where a rule ID is defined.** A rule exists when it appears as the first cell of a domain doc's Rules table, or as a `PREFIX-R<n>: rule in full` line in a story spec (new rules, until promoted). Every other mention of a rule ID is a reference, and the `doc-refs` gate fails if it does not resolve to a definition.

*Why:* nontechnical readers get the gist in seconds; agents get precise, greppable, structured content. *Risk:* the two parts drift — mitigated by the doc-drift check (§14.5).

### 6.3 Story spec lifecycle

```mermaid
stateDiagram-v2
  [*] --> proposed: /plan drafts
  proposed --> approved: human approves, moved to backlog/
  approved --> in_progress: /implement starts, moved out of backlog/
  in_progress --> implemented: gates green + review done
  in_progress --> pending: blocking pending item
  pending --> in_progress: human resolves
  implemented --> in_progress: human review asks for changes
  implemented --> archived: lasting rules promoted to domain docs
  archived --> [*]
```

- Status lives in the spec's frontmatter, and **the folder must match the status**:

  | Folder | Allowed status |
  |---|---|
  | `docs/stories/backlog/` | `approved` only — planned and approved, not started |
  | `docs/stories/` | `proposed`, `in_progress`, `pending`, `implemented` |
  | `docs/stories/archive/` | `implemented` / `archived` (history; not checked) |

  A script checks this, so "what is ready to build" is always just the contents of `backlog/`.
- **Per-story workflow state** (current step, loop round) lives in the spec itself, not in a global state file — a single global file conflicts as soon as two branches run in parallel.
- Behavior statements are tagged **`ADDED` / `MODIFIED` / `REMOVED`** to distinguish desired behavior from current behavior.
- After implementation, any lasting rule moves into the relevant domain doc and the spec moves to `docs/stories/archive/`. *Why:* otherwise `docs/stories/` becomes a pile of half-current documents.

### 6.4 Size budgets (enforced by script)

| Doc | Budget (lines) |
|---|---|
| TL;DR section | ≤ 5 non-empty lines |
| Story spec | ≤ 150 |
| Decision record | ≤ 80 |
| Domain doc | ≤ 200 |
| `ARCHITECTURE.md` | ≤ 300 |
| `AGENTS.md` | ≤ 200 |

**Tolerance:** every line budget accepts up to **10% over** (`budget_tolerance_pct`) as a warning; beyond that the gate fails. The TL;DR limit has no tolerance. Exceeding a budget is a signal to split (one context per domain doc, one decision per record), not to squeeze more in. Values live in `.agents/config.md`.

### 6.5 Diagrams are text

All diagrams are **Mermaid** inside Markdown: `flowchart` for context and modules, `sequenceDiagram` for flows, `stateDiagram-v2` for lifecycles, `erDiagram` for data. *Why:* agents read and edit them like code, Git diffs them, GitHub/GitLab render them, and a script can validate syntax (`mmdc`). This is the text ↔ diagram round trip.

### 6.6 `ARCHITECTURE.md` format

Based on the architecture.md template (written for agents), trimmed:

1. TL;DR
2. Project structure (annotated tree)
3. System diagram (Mermaid, C4-level-1 style)
4. Modules and boundaries (name, responsibility, owns, depends on)
5. Data stores (type, purpose, key tables/collections — names only, no schemas)
6. External integrations (service, purpose, method)
7. Security (authn, authz, secrets, sensitive data)
8. Observability (backends for logs/metrics/traces, observability module, conventions, dashboards and alerts)
9. Development and testing (setup command, test commands, gate command)
10. Deployment (brief)

Moved elsewhere: glossary → domain docs; project identification → README; roadmap → `/plan` outputs.

---

## 7. Repository structure

This is the content of `ai-framework-template/`, i.e. what every new project starts with.

```
AGENTS.md                         # ≤200 lines, single source of agent rules
ARCHITECTURE.md                   # architecture map, Mermaid
README.md
docs/
  framework/
    FRAMEWORK.md                  # this document (humans; agents only when a human asks)
  domain/
    README.md                     # index of contexts + glossary pointer
    _template.md
  decisions/
    _template.md
  stories/
    _template.md
    ST-NNN-slug.md                # active: proposed, in_progress, pending, implemented
    backlog/                      # approved, not started
    archive/                      # implemented, history
  engineering/
    code-rules.md                 # rules, tiers, enforcers, rationale
    exceptions.md                 # waivers with reason and review date
frontend/                         # separate area, own tests by module
backend/                          # separate area, own tests by module
scripts/
  gates/
    run                           # single entry point
    lib.sh
    stack.conf                    # stack-specific gate commands (filled at bootstrap)
    checks/*.sh                   # framework checks (docs, refs, trace, diff rules…)
  hooks/                          # thin wrappers around checks/: pre-edit, post-edit, stop, pre-commit
  agents/
    sync                          # generates tool adapters from AGENTS.md + .agents/
.agents/
  config.md                       # frontmatter: models, thresholds, paths, regexes
  workflows/  bootstrap.md plan.md implement.md bug-fix.md security-audit.md
  roles/      planner.md coder.md reviewer.md
  skills/     load-context.md interview.md reuse-check.md tdd-loop.md record-decision.md draw-diagram.md security-audit/
  subtasks/   doc-drift-check.md
  runs/                           # /security-audit outputs (gitignored)
.github/
  pull_request_template.md        # human summary structure
  workflows/ci.yml                # thin CI wrapper (delete or replace if you use another CI)
.claude/settings.json             # read guard for FRAMEWORK.md + hooks (§8.6)
.cursorignore                     # read guard for Cursor
# generated by scripts/agents/sync — never edit by hand:
CLAUDE.md  .claude/commands/  .claude/agents/  .codex/agents/  .cursor/rules/  .github/copilot-instructions.md
.agents/agents/                   # Antigravity (opt-in adapter)
```

**Front-end and back-end are separate areas** sharing the same domain docs, architecture, workflows and gates. Tests are organized **by module** inside each area so a change to `payments` runs `payments` regression. Each area also has an **observability module** (path chosen at bootstrap, e.g. `backend/src/observability/`), the only place allowed to import telemetry vendor SDKs (§13).

**Where the framework lives.** The complete design (this document) and the template are published in the public framework repository, and every project also keeps a copy at `docs/framework/FRAMEWORK.md` so the rationale travels with the code. Because it is about 1,200 lines, agents are kept out of it by default (§8.4): everything they act on is already in `AGENTS.md`, `.agents/` and the project docs.

---

## 8. Agent configuration

### 8.1 One source, generated adapters

`AGENTS.md` and `.agents/` are the only hand-edited agent files. `scripts/agents/sync` generates each tool's format: Claude Code (`CLAUDE.md`, `.claude/commands/*.md`, `.claude/agents/*.md`), Codex (`.codex/agents/*.toml`), Cursor (`.cursor/rules/*.mdc`), GitHub Copilot (`.github/copilot-instructions.md`) and, opt-in, Antigravity (`.agents/agents/*.md`). Tools that read `AGENTS.md` natively need nothing generated. Generated files carry a `GENERATED by scripts/agents/sync` marker: `sync` never overwrites a hand-written file at a generated path (it reports it; `--force` overrides) and removes generated files that are no longer produced (a deleted role or adapter). A gate (`agents-sync`) fails if generated files are stale, hand-edited, orphaned or blocked by a hand-written file.
*Why:* portability without copies drifting apart.

### 8.2 `AGENTS.md` content rule

Only rules that **tools cannot check**, written as short imperatives: workflow pointers, "never" rules, code, tests, observability and docs rules. Budget: 200 lines (+10% tolerance). *Why:* agents re-read it every turn; a rule a linter already enforces is wasted tokens. The budget was raised from 100 to 200 lines to make room for observability rules without dropping anything important.

**The Coder is the default for any implementation.** `AGENTS.md` only says so and points to `/implement`. The steps live in the workflow file and the skills it uses: `load-context`, `reuse-check`, `tdd-loop`, `record-decision`. *Why:* details cost tokens only when they are needed.

### 8.3 Frontmatter for variables: models and their settings

Workflows, roles and subtasks declare their model settings in frontmatter. Settings are **configurable per agent tool**, because each tool names models differently.

```yaml
---
name: coder
kind: role                # role | skill | subtask | workflow
tier: medium              # small | medium | large → resolved per tool in .agents/config.md
effort: medium            # reasoning effort: low | medium | high (tool-specific values pass through)
max_turns:                # optional cap on agent turns (Claude Code sub-agents only)
model_claude:             # optional exact model for Claude Code; overrides the tier
model_codex:              # optional exact model for Codex
model_antigravity:        # optional: inherit | flash | pro
---
```

`.agents/config.md` holds the defaults:

| Key | Meaning |
|---|---|
| `claude_small` / `_medium` / `_large` | Model per tier for Claude Code (alias or full id) |
| `codex_small` / `_medium` / `_large` | Model per tier for Codex |
| `antigravity_small` / `_medium` / `_large` | Model tier for Antigravity (`flash`, `pro`, `inherit`) |
| `effort_small` / `_medium` / `_large` | Default reasoning effort per tier |

Resolution order for each tool: the file's `model_<tool>` → the tier's model for that tool → the tool's own default. Effort: the file's `effort` → the tier's default effort.

What each tool receives from `sync`:

| Tool | Workflows (main session) | Roles and subtasks |
|---|---|---|
| Claude Code | `model` and `effort` in each `.claude/commands/<workflow>.md` | `.claude/agents/<role>.md` with `model`, `effort`, `maxTurns` |
| Codex | Session model | `.codex/agents/<role>.toml` with `model`, `model_reasoning_effort`, `developer_instructions` |
| Antigravity (opt-in) | Session model | `.agents/agents/<role>.md` with `model` tier |
| Cursor, Copilot, others | Session model | Not supported (§8.5) |

`/implement` and `/bug-fix` use the Coder's settings (medium tier). *Why:* a large model writing all the code would cancel part of the token savings. Where the table says "session model", choose a medium model yourself.

### 8.4 Keeping agents out of the full framework document

Reading `docs/framework/FRAMEWORK.md` costs thousands of tokens and agents do not need it: their rules are in `AGENTS.md`, their procedures in `.agents/`, and the project's knowledge in the living docs. Three layers keep agents out of it:

| Layer | Tools | Effect |
|---|---|---|
| `AGENTS.md` rule: never open `FRAMEWORK.md` unless a human asks; if asked for one detail, read only that section | All agents | Instruction (non-deterministic) |
| `.claude/settings.json` → `permissions.ask: ["Read(./docs/framework/FRAMEWORK.md)"]` | Claude Code | The agent must get approval before reading it |
| `.cursorignore` entry | Cursor | Hard block: hidden from indexing and the agent. Remove the line temporarily if you want Cursor to read it |

Tools without an ignore mechanism rely on the `AGENTS.md` rule. Terminal commands can bypass tool-level guards; the rule still applies to them.

### 8.5 Main session and Reviewer

**One session does the work.** It acts as the **Planner** in `/plan` and as the **Coder** in `/implement` and `/bug-fix`, without spawning them. If a human asks for an implementation to run in a separate agent, the Coder is the agent to pick; `sync` generates it like any other role.

Separate agents run only for the review:

| Separate agent | When | Why |
|---|---|---|
| Reviewer | Before the PR, and again after P0/P1 findings are fixed | Fresh eyes on code the session wrote itself |
| `doc-drift-check` (small model) | During the review | Keeps the large model's context clean (§14.5) |

The framework spawns no other agents. The exception is `/security-audit`, whose vendored skill runs its own agents when a human asks for an audit. *Why:* every agent re-reads the spec, docs and code, and every handoff adds a round.

- **Inputs.** The Reviewer gets its role file, the diff, the story spec and the gate report, never the session's own reasoning. *Why:* it would pass on the session's blind spots.
- **Always fresh.** A second review is a new agent, not a resumed one. *Why:* small, predictable context that works in every tool.
- **Blocked.** The Reviewer cannot talk to the human. It returns `status: blocked`, and the session asks the human.

| Tool | How the Reviewer runs |
|---|---|
| Claude Code | Subagent in `.claude/agents/` |
| Codex | Custom agent in `.codex/agents/` |
| Antigravity | Custom subagent in `.agents/agents/` (opt-in adapter) |
| Tools without sub-agents | A **new chat or cleared context**, noted in the PR |

**Handoff report** — the Reviewer always ends with the same block:

```markdown
## reviewer · round <n>
status: done | blocked
did: <what was reviewed>
why: <reasons, decisions, evidence>
files: <paths>
commands: <command> → <result>
shortcuts: <what was not checked, and why>
open: <findings, questions, risks, pending items>
next: <suggested step> — <reason>
blocked_on: <what the human must answer>   (only when status is blocked)
```

**Instruction-driven, not a state machine.** The session follows `AGENTS.md` and the workflow files, so it can deviate. The round limit, the state in the spec, the hooks and the gates limit the damage.

### 8.6 Hooks

Hooks are a deterministic layer between the agent's instructions and the gates in CI. *Why:* instructions can be ignored, and CI answers late; a hook answers at the moment of the edit.

```mermaid
flowchart LR
  I[Instructions<br/>AGENTS.md · skills] --> K[Hooks<br/>local, immediate]
  K --> C[Gates in CI<br/>decide the merge]
  S[scripts/gates/checks/] -. same checks .-> K
  S -. same checks .-> C
```

**Hooks never duplicate gate logic.** The scripts in `scripts/hooks/` are thin wrappers that call the checks in `scripts/gates/checks/`; the docs checks accept a single file for this. *Why:* each rule lives in one place.

| Script | Runs on | Checks | On failure |
|---|---|---|---|
| `pre-edit` | Claude Code `PreToolUse`, file writes and edits | New `.md` file under `docs/` in the wrong place or with the wrong name (`docs-structure`); generated adapter files (`agents-sync`); `docs/framework/FRAMEWORK.md` | Blocks the edit and says where the change belongs |
| `post-edit` | Claude Code `PostToolUse`, edits to docs | The edited file only: `docs-structure` (including status vs. folder), `docs-size`, `doc-refs` | Returns the errors to the agent |
| `stop` | Claude Code `Stop` | Docs gates, including `mermaid`; basic gates if code changed | Blocks the stop and returns the report |
| `pre-commit` | Git, with any tool | Same as `stop` | Rejects the commit |

**Allowed places for new docs:**

| Folder | File name |
|---|---|
| `docs/domain/` | `<context>.md` |
| `docs/decisions/` | `DEC-NNN-slug.md` |
| `docs/stories/`, and its `backlog/` and `archive/` | `ST-NNN-slug.md` |
| `docs/engineering/` | Any `.md` |

The template's own files (`README.md`, `_template.md`, `docs/framework/FRAMEWORK.md`) are also valid.

**Rules**

- **The `stop` hook cannot loop.** It blocks once per turn (`stop_hook_active`) and skips when nothing changed since its last pass. *Why:* `Stop` fires at the end of every agent turn, including when the agent only asks a question.
- **Tests-only commits skip the basic gates in `pre-commit`.** *Why:* the tests are meant to fail at that point (§9).
- **Mermaid runs in `stop` and `pre-commit`, not on every edit.** *Why:* `mmdc` may be slow.
- **Planning is not enforced by hooks.** The agent suggests `/plan` for big changes (§10.3). *Why:* small changes should stay cheap.

**Wiring.** Claude Code hooks live in `.claude/settings.json`. Tools without hooks rely on the Git hook, which each clone turns on once with `git config core.hooksPath scripts/hooks`.

**Limitations.** Shell commands bypass the write and edit hooks. Hooks are local: they can be skipped (`git commit --no-verify`), disabled or never turned on, and a hook that crashes does not block. Hooks give fast feedback and early blocking; **the gates in CI decide the merge**.

---

## 9. Roles

There are three roles. Only the Reviewer runs as a separate agent. *History:* up to v1.5, three roles shared the Coder's work, each as a separate agent; they were merged to save tokens (D-63).

| Role | Runs as | Default tier | May change | Must not change |
|---|---|---|---|---|
| **Planner** | Main session, in `/plan` | large | Docs, diagrams, story specs, decision records | Production code, tests |
| **Coder** | Main session, in `/implement` and `/bug-fix` | medium | Production code, tests, docs, decision records, story status, PR summary | Existing test assertions without a `DEC-`; business rules without evidence |
| **Reviewer** | Separate agent, always in a fresh context | large | Review report | Code, tests, docs |

### Implementation loop

For each criterion in the spec, the Coder runs:

1. **Red.** Write the tests, named with the criterion ID. Confirm they fail for the intended reason. Commit only the tests.
2. **Green.** Search for something to reuse, then write the simplest code that passes. Commit.
3. **Refactor.** Improve the structure without changing behavior: remove duplicated knowledge, rename to glossary terms, reduce nesting, delete dead code. Commit separately. **"No changes" is a valid and encouraged result.**

| Rule | Enforced by | Why |
|---|---|---|
| Tests come before code | `test-first` | Tests written afterwards tend to match the code, not the criterion |
| Existing test assertions change only with a `DEC-` | `test-edits` | Tests guard behavior |
| Surviving mutants are killed with new tests | `mutation` | A surviving mutant is behavior that no test checks |
| Code that passes only because a test is weak gets a new failing test first | `mutation` + Reviewer | Refactoring cannot fix a weak test |
| No abstractions "for the future" | Reviewer | Less code |
| No new dependency without the `Dependency:` line | `pr-lines` | Each dependency has a lasting cost |
| Refactoring does not touch tests, dependencies or public interfaces beyond the story | `test-edits` + Reviewer | Structure changes must be safe to trust |
| Net line growth while refactoring needs a one-line reason | Reviewer | Refactoring should usually shrink code |
| Telemetry goes only through the observability module | `observability` | No vendor lock-in (§13) |

### Independence comes from gates, not from separate agents

The Coder writes the tests, the code and the decisions. **This is a trade-off:** a second agent would not share its blind spots, but it costs a full re-read of the context on every handoff. These gates replace it:

| Gate | What it prevents |
|---|---|
| `test-first` | Writing the code first and fitting the tests to it |
| `test-edits` | Changing existing tests to make them pass |
| `mutation` | Tests that run the code but check nothing |
| `traceability` | Criteria without a test |
| `skipped-tests` | Switching tests off |

**How `test-first` works.** For each criterion ID, the first commit on the branch that adds the ID to a test file must contain no production code, and a later commit must change production code. In `/bug-fix`, the same rule applies to the regression test. Stubs needed to compile can be committed before the tests. A criterion that existing code already meets needs an `EX-` exception.

*Why commit order:* it is the simplest proof that CI can repeat. A recorded failing run was rejected, because an agent can fabricate the record and local logs never reach CI. *Limit:* it proves the order of commits, not that the test was seen failing.

**Observability duties:** the Planner fills the spec's Observability section; the Coder emits telemetry through the observability module and asserts it with the fake adapter; the Reviewer flags entry points or outbound calls without telemetry (§13).

---

## 10. Workflows

### 10.1 Summary

| Workflow | Who does the work | Gates | Story spec |
|---|---|---|---|
| `/plan` | Planner | Doc checks + observability | Writes it; approved specs go to `backlog/` |
| `/implement` | Coder (implementation loop) → Reviewer | All, expensive ones selected by impact | Taken from `backlog/`; not needed for small changes |
| `/bug-fix` | Coder (root cause, then implementation loop) → Reviewer | All, plus regression test | Optional; bug report in PR |
| `/security-audit` | Standalone (the vendored skill's own parent/hunter/verifier flow) | None (read-only; runs the skill's `.cjs` validators) | None; `confirmed` findings feed into `/bug-fix` or `/plan` |

The workflows are **distinct**, not one workflow with steps removed. They share docs, criteria format, rules and gates.

### 10.2 Steps

**`/plan`** — read more, act less
1. Load context (skill `load-context`).
2. Interview, grounded in docs: ask only what docs and code cannot answer (skill `interview`).
3. Research reuse options (skill `reuse-check`).
4. Write or update the story spec: problem, scope/non-scope, criteria with IDs and Given/When/Then examples, rules referenced, affected modules, **observability (logs, metrics, traces, alerts)**, risks, validation strategy.
5. Record decisions with evidence (skill `record-decision`); draw diagrams (skill `draw-diagram`).
6. Run doc gates. Status → `proposed`. Human approves → status `approved` and the spec moves to `docs/stories/backlog/`.

**`/implement`** — one Coder, tests first
1. Take the story spec from `docs/stories/backlog/` (no ID given: list the backlog and ask which). Move it to `docs/stories/`, then set `in_progress`. No approved spec: see §10.3.
2. Check that the baseline gates are green, or log discovered defects as pending items.
3. Run the **implementation loop** for each criterion (§9, skill `tdd-loop`).
4. **Gate loop:** run `scripts/gates/run`, which selects module regression and expensive gates from the diff. The Coder fixes the findings. Stop when no P0/P1 remains.
5. Promote lasting rules to domain docs; update `ARCHITECTURE.md` if structure changed.
6. **Reviewer** (fresh context) reviews. The Coder fixes P0/P1 findings, runs the gates again and asks for a new review.
7. Write the PR summary and include the Reviewer's report as returned.
8. Status → `implemented` (or `pending` if a pending item is open).

`loop_max_rounds` (proposed 3) counts gate rounds and review rounds together. At the limit, everything still open becomes a pending item. The count lives in the spec's `state`; without a spec, the Coder keeps it and reports it in the PR summary.

```mermaid
flowchart LR
  R[Red<br/>failing tests] --> GR[Green<br/>simplest code] --> RF[Refactor<br/>or no changes]
  RF -->|next criterion| R
  RF --> G{Gates}
  G -->|findings: Coder fixes| R
  G -->|no P0/P1| RV[Reviewer]
  RV -->|P0/P1 findings| R
  RV -->|no P0/P1| PR[PR summary]
```

**`/bug-fix`** — the Coder understands the system before changing it
1. Check that the baseline gates are green, as in `/implement`.
2. Reproduce the bug, read logs/traces/architecture and find the root cause. Check whether the docs or the code was wrong; if unclear, record a discrepancy (§11.3) instead of choosing.
3. Write a regression test that fails for the bug's reason (acceptance-level if behavioral, unit-level if internal) and commit it.
4. Apply the minimal fix. If telemetry could not show this bug, add the missing log, metric or span as part of the fix. If the fix shows that the root cause was wrong, go back to step 2.
5. Run **all** gates (mutation incremental on changed code; perf only if a comparable environment exists) and fix the findings. **Refactor only if a structural gate (CRAP, duplication, size) fails**, limited to the code the fix touched. *Why:* bug fixes stay minimal.
6. **Reviewer**; the PR summary includes root cause, why the fix is minimal, and the signal added.

```mermaid
flowchart LR
  P[Find<br/>root cause] --> T[Failing<br/>regression test]
  T --> B[Minimal fix]
  B -->|root cause wrong| P
  B --> G{All gates}
  G -->|behavior, mutants, security| T
  G -->|structural only| RF[Refactor<br/>touched code]
  RF --> G
  G -->|no P0/P1| RV[Reviewer]
```

**`/security-audit`** — on-demand, read-only security review or full codebase audit (backed by Cloudflare's vendored `.agents/skills/security-audit/SKILL.md`):
- **Not a per-PR gate.** Fast deterministic security checks (`SAST`, secrets, dependency audit) cover PRs in `scripts/gates/run`. Run `/security-audit` **pre-release**, after **high-risk changes** (authn/authz, crypto, payments, multi-tenancy, new external integrations, LLM features, trust-boundary changes in `ARCHITECTURE.md`), and on a **periodic cadence** (monthly or quarterly).
- **Two modes:** *guidance mode* (default — security questions, focused review, triage; writes no files) and *full audit mode* (6-phase reconnaissance, coverage-led hunting, fresh independent verification, schema-validated `findings.json`, and reporting, with `quick`, `standard` or `deep` profiles and optional scoped paths).
- **Outputs stay outside Git** (`~/security-audit-skill/<repo-name>/run-<N>`, or gitignored `.agents/runs/security-audit/`).
- **Handoff into the framework:** `confirmed` findings open `/bug-fix` (or `/plan` for architectural/trust-boundary fixes); `needs_validation` findings surface as human-review items or backlog stories; mismatches between recon `architecture.md` and `ARCHITECTURE.md` are recorded as code–doc discrepancies (§11.3).
- **Prerequisites:** Node.js (for the skill's zero-dependency `.cjs` validators) and an OS-enforced sandbox with no external network before running any target code.

### 10.3 Automatic selection when no workflow is named

- The request describes a defect → `/bug-fix`.
- The request asks to think, research, decide or document → `/plan`.
- The request asks to build something → `/implement`:
  - an approved spec exists → use it;
  - no spec and the change is small → implement it directly;
  - no spec and the change looks big → suggest `/plan` first. **The human decides; planning is never mandatory.** *Why:* a spec pays off when a change is big enough to need one; for a small change it is only cost.
- The request asks for a security review or audit → `/security-audit`.

The agent states its choice in one line; the human can override.

### 10.4 Bootstrap workflow (one time)

Bootstrap runs in a single session, right after a new project is created from the template. It supports **brand-new projects only** (D-61): if the folder already holds application code, the agent stops and says so.

```mermaid
flowchart TD
  P[Preconditions<br/>no app code · git · project name] --> A1[Product interview]
  A1 --> A2[Choose stack per area<br/>agent proposes options]
  A2 --> A3[Choose observability tooling]
  A3 --> A4[Walking skeleton<br/>per area]
  A4 --> C[Fill ARCHITECTURE.md + domain docs]
  C --> D[Choose gate tools, fill stack.conf]
  D --> E[CI setup, sync, gates green, strict on]
```

0. **Preconditions:** no application code in the folder; a Git repository; the project name replaces the `{{PROJECT_NAME}}` placeholder; the template's "Start here" section is removed from `README.md`.
1. **Product interview:** purpose, users, core journeys, bounded contexts, non-functional needs (scale, latency, availability, personal data, compliance), team skills, hosting and budget constraints.
2. **Stack per area:** ask for preferences (language, framework, database, hosting). If there are none, propose 2–3 options with trade-offs. Selection criteria, in order: fits the needs; mainstream and boring; **mature deterministic tooling for every gate** (a language without usable mutation or CRAP tooling weakens the framework); least code to write. Record as a decision. Confirm the areas (add or remove `frontend`/`backend`).
3. **Observability tooling:** where logs, metrics and traces go, or "OpenTelemetry now, backend later". Record as a decision.
4. **Walking skeleton:** per area, the official minimal project setup, one health/hello entry point that goes end to end through the observability module (log, metric, span), one unit test, one acceptance test. **No business features.**
5. **Docs, tools and gates:** fill the docs, choose and configure tools for every gate (recorded as a decision), add CI language setup, run `sync`, turn on the pre-commit hook (§8.6), get the gates green and set `gates_strict: true`.

### 10.5 Shared skills (six + vendored security-audit)

| Skill | Purpose |
|---|---|
| `load-context` | Read the minimum: TL;DRs first, then the detail of affected contexts/modules |
| `interview` | Ask only what docs and code cannot answer; one question at a time; record answers in the spec |
| `reuse-check` | Search repo, stdlib, existing deps before writing; output the `Reuse:` line |
| `tdd-loop` | The whole implementation loop (§9): red → green → refactor, the commits for each step, and fixing gate findings |
| `record-decision` | Write a `DEC-` record with options, evidence, reversibility, validation |
| `draw-diagram` | Mermaid conventions per diagram type |
| `security-audit/` | Vendored Cloudflare `security-audit-skill` (MIT, pinned commit in `UPSTREAM.md`): playbooks, schemas and `.cjs` validators used by `/security-audit` |

Plus one subtask: `doc-drift-check` (small model).

---

## 11. Decisions, discrepancies and pending items

### 11.1 Decision records

`docs/decisions/DEC-NNN-slug.md` with: TL;DR, context, options considered, choice, **evidence** (code paths, tests, docs, prior decisions), reversibility, impact, validation method, who decided (`human` | `agent`). Decisions are superseded by new records, never edited away.

### 11.2 Agent-made decisions

When a gap appears after approval, the Coder consults existing sources, picks the **safest, most reversible** option and records it (skill `record-decision`). Every agent decision is listed in the PR summary. If no option is supported by evidence and a *new business rule* would be needed, it becomes a **pending item**.

### 11.3 Code–doc discrepancies

When code and docs disagree: record it (in the story spec or PR) with evidence from both sides, do not "fix" either silently, and list it as a pending item for review. Deterministic help: provenance comments (`// why: DEC-014`) and rule IDs make mismatches greppable, and the `doc-refs` gate fails on broken references.

### 11.4 Pending items

A pending item is anything that needs a human: unsupported business rule, unresolved discrepancy, gate finding left after the loop limit, discovered defect that could not be fixed. **Any open pending item blocks automatic merge.** They appear at the top of the PR summary, and the `pending-items` gate fails unless that section says `none`, so the rule does not depend on a human noticing.

---

## 12. Clean code rules and tiers

### 12.1 Tiers

| Tier | Meaning | Waived by |
|---|---|---|
| **P0 — never** | Integrity and safety; blocks merge | A human, recorded as a decision |
| **P1 — fix before merge** | Breaks framework guarantees or agent-workability | An entry in `docs/engineering/exceptions.md` |
| **P2 — fix or record** | Real cost, not urgent | Reviewer notes it; follow-up acceptable |
| **P3 — advisory** | Good practice | Never blocks; reviewer mentions at most 3 |

The gate loop stops when **no P0/P1** remains or after `loop_max_rounds`.

### 12.2 Rules

Thresholds marked *(proposed)* are defaults awaiting confirmation; all live in `.agents/config.md` and the stack's linter configs.

**Safety and integrity**

| Rule | Tier | Enforced by |
|---|---|---|
| Build, type check and existing tests pass | P0 | Script |
| No secrets in code, config or history | P0 | Secret scanner |
| No secrets/PII in error messages or logs | P0 | Reviewer (+ log-redaction helper by convention) |
| Existing tests changed, renamed or deleted only with a decision listed under "Tests changed" in the PR (or a `Tests-changed: DEC-<n>` commit trailer); the decision must exist | P0 | Script detects removed/changed lines, renames and deletions; reviewer judges the link |
| No open pending items at merge | P0 | Script (`pending-items`) |
| No skipped/disabled tests without `skip-reason:` (or a `DEC-`/`EX-` ID) on the same line | P0 | Script |
| Module dependency rules respected | P1 | Dependency tool |

**Less code**

| Rule | Tier | Enforced by |
|---|---|---|
| Reuse search done before writing (`Reuse:` line) | P1 | Script (line present) + reviewer (quality) |
| New dependency has a written reason (`Dependency:` line) | P1 | Script on manifest changes |
| No pattern/abstraction without a concrete need | P1 | Reviewer |
| Inject/wrap only at I/O boundaries or volatile deps | P2 | Reviewer |
| No dead or commented-out code | P1 | Linter |
| Diff size reported | P3 | Script |

**Size and shape**

| Rule | Tier | Enforced by |
|---|---|---|
| File ≤ 300 lines warn / ≤ 500 max *(proposed)* | P2 / P1 | Script |
| Function ≤ 20 lines warn / ≤ 40 max *(proposed)* | P2 / P1 | Linter |
| Max 2 nesting levels inside a function | P1 | Linter |
| CRAP below threshold | P1 | Tool |
| ≤ 3 parameters | P2 | Linter |
| Small functions inside, narrow interfaces at module boundaries | P2 | Reviewer |

**Naming and types**

| Rule | Tier | Enforced by |
|---|---|---|
| Strict types; no `any`; no untyped public functions | P1 | Type checker |
| No banned generic names (`data`, `handler`, `Manager`, `Service`, `utils`, …) | P1 | Linter with configurable list |
| Names reveal side effects | P2 | Reviewer |
| Domain terms match the glossary | P2 | Reviewer |
| Grep-unique names (aim < 5 hits) | P3 | Reviewer |

**Duplication**

| Rule | Tier | Enforced by |
|---|---|---|
| No duplicated *knowledge* (rules, constants, validations) | P1 | Reviewer |
| Duplicated blocks above threshold | P1 | Tool |
| Two similar blocks are fine; extract on the third | P3 | Reviewer |

**Comments**

| Rule | Tier | Enforced by |
|---|---|---|
| `DEC-` / `ST-` / rule-ID references resolve | P1 | Script |
| Existing comments not removed | P2 | Reviewer (script support possible later) |
| Comments say WHY, not WHAT | P2 | Reviewer |
| Non-obvious code links to its origin | P2 | Reviewer |
| Public functions: docstring with intent + one example | P2 | Linter (presence) + reviewer |

**Errors, logs, defensive code**

| Rule | Tier | Enforced by |
|---|---|---|
| Error messages: bad value, expected shape, fix hint | P2 | Reviewer |
| Throw errors; no sentinel returns | P2 | Reviewer |
| Structured logs (named fields); no raw prints in server code | P2 | Linter |
| Retry/timeout/fallback only where the story spec asks | P2 | Reviewer |

**Tests**

| Rule | Tier | Enforced by |
|---|---|---|
| One headless command per check | P1 | Template + CI |
| Tests assert observable outcomes via public interfaces | P1 | Mutation + reviewer |
| Tests committed before the code they cover (story criteria and bug fixes) | P1 | Script (`test-first`) |
| Mutation score on changed code above threshold | P1 | Tool |
| Bug fixes include a regression test | P1 | Script + reviewer |
| Fakes for external I/O are named classes | P3 | Reviewer |

**Formatting:** language-default formatter, auto-applied (P1, script). Never discussed in review.

**Observability:** rules and tiers are in §13.4.

### 12.3 How tiers shape behavior

- The AI reviewer reports **P0–P2 only, plus at most 3 P3**, and never comments on what a tool checks.
- Inline suppressions must cite an exception ID (`EX-NNN`); exceptions have a review date and a script warns when it expires.

---

## 13. Observability

### 13.1 Rule

**Every running piece of code is observable through logs, metrics and traces**, and the code never depends on a telemetry vendor directly.

"Every piece of code" is interpreted as **every entry point and every call to the outside world**, not every function. Instrumenting pure internal functions adds noise and code without adding diagnostic value, which would contradict "less code".

| Must be instrumented | Examples |
|---|---|
| Entry points | HTTP/RPC handlers, scheduled jobs, queue consumers, CLI commands, UI user journeys and errors |
| Outbound calls | HTTP clients, databases, caches, queues, third-party SDKs, file storage |
| Business decisions | Where a domain rule changes an outcome (log with the rule ID) |
| Errors | Every caught-and-handled or propagated error at a boundary |

### 13.2 Tech-agnostic by design

```mermaid
flowchart LR
  code[Application code] --> port[Observability module<br/>project-owned interface]
  port --> adapter[Adapter chosen at bootstrap]
  adapter --> backends[Logs · metrics · traces backends]
  port -. tests .-> fake[Fake telemetry<br/>in memory]
```

- Each area has an **observability module** (e.g. `backend/src/observability/`) exposing a small project-owned interface: structured log, counter/histogram, span. This is one of the "wrap at the boundary" cases allowed by D-32.
- **Only that module may import vendor SDKs.** A gate enforces it using `observability_vendor_regex` (e.g. `@opentelemetry/|dd-trace|pino|prom-client|structlog`).
- Recommended default adapter: **OpenTelemetry**, because it is the vendor-neutral standard and lets the backend be chosen or changed later. The backend (Grafana stack, Datadog, Honeycomb, cloud-native, etc.) is a bootstrap decision.
- A **fake telemetry adapter** (in memory) lets tests assert that an entry point logged, counted and traced what it should — turning observability into something deterministic tests can check.

### 13.3 Conventions

**Logs** — structured, one event per line, named fields:
- Required fields: `timestamp`, `level`, `event` (stable name, e.g. `refund.rejected`), `message`, `service`, `environment`, `trace_id`, `span_id`.
- Levels: `error` (needs action), `warn` (degraded but handled), `info` (business and lifecycle events), `debug` (off in production).
- Business decisions log the rule ID (`rule: PAY-R1`).
- Never secrets or personal data; use the module's redaction helper.

**Metrics**
- **RED for every entry point:** rate (requests), errors, duration (histogram).
- Outbound calls: duration and errors per dependency.
- Business metrics named in the story spec (e.g. `refunds_issued_total`).
- Naming: `<domain>_<thing>_<unit>` (`payments_refund_duration_seconds`).
- **Bounded label cardinality:** no user IDs, emails, raw URLs or free text as labels.

**Traces**
- Every entry point starts or continues a trace; context propagates across services (W3C `traceparent`).
- Every outbound call is a child span.
- Span names use domain terms (`payments.refund`), not technical noise.
- No personal data in span attributes.

**Front-end:** unhandled errors, key user journeys (as spans or events) and failed API calls, correlated to back-end traces where possible.

### 13.4 Rules and enforcement

| Rule | Tier | Enforced by |
|---|---|---|
| No secrets/PII in logs, metric labels or span attributes | P0 | Reviewer (+ redaction helper) |
| Vendor telemetry SDKs imported only inside the observability module | P1 | `observability` gate |
| Observability module exists in each configured area | P1 | `observability` gate |
| Story specs (approved and later) have a filled Observability section | P1 | `observability` gate |
| Every entry point: start/end/error logs, RED metrics, a span | P1 | Fake telemetry tests + reviewer |
| Every outbound call: a span, duration and error metrics, error log | P1 | Reviewer |
| Business metrics named in the spec are emitted and tested | P1 | Fake telemetry tests + reviewer |
| Bounded metric label cardinality | P1 | Reviewer |
| Log field and naming conventions | P2 | Reviewer (fake telemetry tests where useful) |
| Bug fix: add the signal that would have shown the bug | P2 | Reviewer |

### 13.5 Where it is recorded

- `ARCHITECTURE.md` → **Observability** section: backends, standard, module paths, conventions, where dashboards and alerts live.
- Story spec → **Observability** section: logs, metrics, traces and alerts the change adds, or `none — <reason>` for each.
- `.agents/config.md` → `observability_modules`, `observability_vendor_regex`.
- Decision record → the tooling choice made at bootstrap.

---

## 14. Quality gates

### 14.1 Principles

- **Deterministic tools only**, with fixed configuration, explicit pass criteria and a report.
- **One entry point:** `scripts/gates/run`. The same command runs locally, inside agent sessions and in CI.
- **CI-agnostic:** CI (GitHub Actions initially) is a thin wrapper — checkout, setup, run. Switching CI rewrites only the wrapper.
- **Impact-selected:** changed files and modules are exported to every gate (`CHANGED_FILES`, `CHANGED_MODULES`) so expensive tools run incrementally.
- **Hooks run some of these checks earlier**, on the developer's machine (§8.6). CI still decides the merge.

### 14.2 Gate catalogue

| Group | Gate | Kind | Notes |
|---|---|---|---|
| Basics | format, lint, typecheck, build, unit | Stack command | Every workflow except `/plan` |
| Behavior | acceptance | Stack command | Plain tests named with criterion IDs |
| Behavior | traceability | Framework script | Only when a story spec is `in_progress`/`implemented` |
| Quality | coverage | Stack command | A signal, not proof |
| Quality | mutation | Stack command | Incremental on changed code; full run nightly |
| Quality | CRAP | Stack command | Complexity × lack of coverage |
| Quality | duplication | Stack command | Blocks above threshold |
| Architecture | module dependency rules | Stack command | e.g. dependency-cruiser for JS/TS |
| Security | SAST, secrets, dependency audit | Stack command | e.g. CodeQL/Semgrep, Gitleaks, ecosystem audit |
| Performance | perf | Stack command | Only when `PERF_ENV` names a comparable environment with a baseline |
| Framework | docs-structure, docs-size, doc-refs, mermaid | Script | Every workflow. docs-structure also checks that docs sit in an allowed folder with a valid name (§8.6) and that story status matches its folder (`backlog/` = approved) |
| Framework | file-size, test-edits, skipped-tests | Script | Diff/code rules |
| Framework | test-first | Script | Tests committed before code (§9): story criteria and `/bug-fix` regression tests. Needs the branch's commits, so squash only when merging |
| Framework | pr-lines (`Reuse:`, `Dependency:`) | Script | When a PR body is provided |
| Framework | regression-test | Script | `/bug-fix` only |
| Framework | pending-items | Script | Every workflow, when a PR body is provided: the "Pending items" section must say `none` |
| Framework | observability | Script | Every workflow: module exists, vendor SDKs only inside it, specs have a filled Observability section |
| Framework | agents-sync | Script | Generated adapters up to date |

### 14.3 Gate sets per workflow

| Workflow | Gates |
|---|---|
| `/plan` | docs-structure, docs-size, doc-refs, mermaid, observability, agents-sync, pending-items. If the diff touches anything outside `docs/`, `ARCHITECTURE.md` or `README.md`, the runner uses the `implement` set instead, so a PR cannot skip code gates by declaring itself a plan |
| `/implement` (the default) | everything except regression-test |
| `/bug-fix` | everything, plus regression-test |

`--workflow` accepts `plan`, `implement`, `bug-fix` and `auto`. `auto` reads `Workflow: <name>` from the PR body and uses `implement` when it finds none.

### 14.4 Unconfigured gates and strict mode

Stack commands live in `scripts/gates/stack.conf` and are empty in the template. An empty command reports **NOT CONFIGURED**: a warning while `gates_strict: false`, a failure once the bootstrap workflow sets `gates_strict: true`. The same applies to an unconfigured `observability_modules` setting. *Why:* a fresh scaffold must not pretend to be checked.

### 14.5 Doc drift (the one AI check besides review)

- **Script part (deterministic):** referenced `DEC-`/`ST-`/rule IDs exist; code paths mentioned in docs exist; TL;DR present and within budget.
- **Semantic part (small model, isolated):** input is only the changed doc (+ related diff); output is a fixed list of statements not supported by the detail section or code, or `none`. It runs as a subtask so the main reviewer only sees the short result. It is **advisory**: findings go into the review summary and do not fail the build.

### 14.6 Tools referenced (choose per stack at bootstrap)

SonarQube (quality, coverage, duplication, new-code focus), Stryker (incremental mutation for JS/TS), Playwright (UI journeys), k6 (performance with thresholds), dependency-cruiser (module rules for JS/TS), CodeQL (security), Gitleaks (secrets), and Uncle Bob's mutation, CRAP and DRY tooling (stronger support for Go, Java and Clojure).

---

## 15. Tests, acceptance and traceability

- **Tests are organized by module** inside each area; a change runs the affected modules' regression.
- **Existing tests are behavior guardians.** They are not changed to make CI pass. An intentional rule change may update them only with a linked decision, highlighted in the summary. Deterministically: in an existing test file, *added* lines are fine; *removed or changed* lines, renames and deletions need a decision ID listed under "## Tests changed" in the PR body (or a `Tests-changed: DEC-<n>` commit trailer), and that decision record must exist. A `DEC-` mentioned anywhere else does not count.
- **Acceptance without Cucumber:** criteria are Given/When/Then examples in the story spec; the Coder writes ordinary acceptance tests whose name or tag contains the criterion ID (`ST-012-AC3`).
- **Traceability gate:** for every story spec in `in_progress` or `implemented`, each criterion ID must appear in at least one test file. A bug fix without a story spec has no criteria to trace.
- **Regression tests for bugs:** `/bug-fix` must add a test; the reviewer checks it fails without the fix.
- **Telemetry is tested:** using the fake telemetry adapter, tests for entry points assert the expected logs, metrics and spans; business metrics named in the spec are asserted too.
- **F.I.R.S.T.:** fast, independent, repeatable, self-validating, timely. No silent skips: a skipped test carries `skip-reason:` or a `DEC-`/`EX-` ID on the same line.

---

## 16. Human review

The PR template (`.github/pull_request_template.md`) defines the summary. The Coder (or the Planner, for `/plan`) writes it and includes the Reviewer's report as returned. In order:

1. **TL;DR** (≤ 5 lines)
2. **Pending items** — block automatic merge if any (enforced by the `pending-items` gate)
3. Workflow used (and why, if auto-selected) · story spec link
4. **Business rules** added/changed (rule IDs) and **decisions** (`DEC-`, human or agent)
5. Code–doc discrepancies found
6. Tests changed (existing assertions) with decision links
7. `Reuse:` and `Dependency:` lines
8. Observability added (logs, metrics, spans, alerts)
9. Agent flow: rounds used and refactor outcome
10. Risks and affected modules · diff size
11. Gate report (generated), Reviewer's report and doc-drift findings

---

## 17. Decision log

| ID | Decision | Why |
|---|---|---|
| D-01 | Portable template: Markdown, config and scripts in Git; agent/IDE-agnostic | Reuse across projects and tools without lock-in |
| D-02 | Code = behavior; docs = rules, intentions, decisions | Avoid duplication and drift |
| D-03 | Code–doc discrepancies are recorded and surfaced, never silently resolved | Either side may hold the intended rule |
| D-04 | Interview before implementation; no repeated interruptions after approval | Resolve ambiguity when cheapest |
| D-05 | Agent decisions from evidence; unsupported new rules become merge-blocking pending items | Prevent invented business rules |
| D-06 | CI mandatory; human reviews rules, decisions, risks, pending items | Human attention where it matters |
| D-07 | "Best code is code not written" with concrete mechanisms (reuse line, dependency line, reviewer) | Keep principle enforceable, not a slogan |
| D-08 | Distinct workflows: `/plan`, `/implement`, `/bug-fix` (plus one-time bootstrap) | Different jobs need different depth; planning separated from building |
| D-09 | Explicit command; when none is given, the agent picks the workflow from the request and says so | Low friction; the human can override |
| D-10 | *(Superseded by D-50)* Four roles (Planner, Tester, Builder, Reviewer) replacing seven | Fewer contexts; gates replaced judgment roles |
| D-11 | *(Superseded by D-71)* Decision agent merged into Planner (decide mode) | Same reading/evidence skills |
| D-12 | "Chunk" renamed **story spec** | Clearer; avoids confusion with RAG chunking |
| D-13 | Story specs are temporary; lasting rules promoted to domain docs; specs archived | Prevent doc pile-up |
| D-14 | Per-story workflow state lives in the spec, not a global state file | Avoid merge conflicts across branches |
| D-15 | `ADDED` / `MODIFIED` / `REMOVED` tags on behavior in specs | Distinguish desired vs current behavior |
| D-16 | Every living doc has TL;DR (human) + Detail (agent, authoritative) | Serve both audiences concisely |
| D-17 | Size budgets for docs, enforced by script | "Concise" needs a number to be enforceable |
| D-18 | `ARCHITECTURE.md` based on architecture.md, trimmed | Agent-oriented, proven sections |
| D-19 | No Cucumber / executable feature files; Given/When/Then in specs, plain acceptance tests with criterion IDs | Avoid glue layer, step sprawl and hollow steps; see §18 |
| D-20 | Mermaid for all diagrams; syntax validated | Text ↔ diagram, diffable, renderable, checkable |
| D-21 | Deterministic tools preferred; AI only for code review (plus advisory doc drift) | Repeatable, cheap, cannot be argued with |
| D-22 | Gates behind one entry point; CI thin wrapper; GitHub Actions initially | CI-agnostic |
| D-23 | Bug fixes run all gates (incremental mutation, perf only with comparable env) | Tokens are not the cost; wall-clock and env stability are |
| D-24 | Traceability only when a story spec exists | Bug fixes without a spec are not blocked |
| D-25 | Doc drift: script + small-model isolated subtask, advisory | Keep large-model context clean |
| D-26 | Model selection via frontmatter; tiers mapped in `.agents/config.md` | Exact control, one-line upgrades |
| D-27 | `AGENTS.md` single source; adapters generated; sync check gate | Portability without drift |
| D-28 | Clean code rules adopted from Akita/BigPowers, tiered P0–P3, each with an enforcer | Mechanical → gate; judgment → reviewer |
| D-29 | Loop stops at no P0/P1 or N rounds; leftovers become pending items | Objective stop; no endless style loops |
| D-30 | Reviewer reports P0–P2 + ≤ 3 P3; never what tools check | Short, non-pedantic review |
| D-31 | Small functions inside, deep modules at boundaries | Reconcile Akita and Ousterhout |
| D-32 | Inject/wrap only at I/O or volatile boundaries | Reconcile DI advice with "less code" |
| D-33 | DRY applies to knowledge; rule of three for similar code | Avoid premature abstraction |
| D-34 | Comments carry WHY and provenance links (`DEC-`, `ST-`, rule IDs) | Bridge code and docs; greppable drift detection |
| D-35 | Errors include value, expected shape, fix hint — never secrets/PII | Agent debugging without leaking data |
| D-36 | Always green; discovered defects fixed or logged; dismissive phrases banned | Red gates are never ignored |
| D-37 | Test-to-pass edits forbidden; additions allowed; removed/changed lines need `DEC-` | Tests guard behavior |
| D-38 | *(Superseded by D-60)* Bootstrap = deterministic script + agent workflow for judgment steps | Deterministic where possible |
| D-39 | Front-end and back-end separate areas sharing domain, architecture, workflows and gates | Clear ownership, one foundation |
| D-40 | `docs/stories/backlog/` holds approved, not-started specs; a script checks folder ↔ status | "What is ready to build" is visible at a glance |
| D-41 | Doc budgets get 10% tolerance (warn), fail beyond; TL;DR has none | Avoid failing on a few lines while keeping docs short |
| D-42 | `AGENTS.md` budget raised from 100 to 200 lines | Room for observability rules; still small enough to re-read every turn |
| D-43 | *(Superseded by D-49)* Full framework doc lives in a public repo; projects get only a summary | Essentials in every project without copying the full design |
| D-44 | Observability (logs, metrics, traces) mandatory for every entry point and outbound call, via a project-owned module; vendor SDKs only inside it | Operable, debuggable code; no vendor lock-in; telemetry testable with a fake |
| D-45 | OpenTelemetry as the recommended default adapter; backend chosen at bootstrap | Vendor-neutral standard |
| D-46 | *(Superseded by D-61)* Bootstrap asks first whether the project is brand-new; brand-new path chooses the stack and ends with a walking skeleton | Support starting from zero, including choosing the language |
| D-47 | Stack choice weighs availability of deterministic gate tooling | A stack without mutation/CRAP tools weakens the framework |
| D-48 | *(Superseded by D-61)* Existing code without telemetry is not retrofitted during bootstrap; a backlog story is created instead | Keep bootstrap bounded; make the debt visible |
| D-49 | Full framework doc copied into every project (`docs/framework/FRAMEWORK.md`) **and** published publicly; no summary; agents open it only when a human asks, enforced by an `AGENTS.md` rule plus tool read guards | Rationale travels with the code without burning agent tokens; one source, nothing to keep in sync |
| D-50 | *(Superseded by D-63)* Fifth role, the **Refactorer**, between Builder and gates; the Builder no longer refactors; the Refactorer can send the flow back to the Tester when code is behaviorally simplistic | Fresh eyes for the refactor step; weak tests are fixed by tests, not by refactoring |
| D-51 | *(Superseded by D-66)* An **orchestrator** (the session running the command) spawns every role as a separate agent with only its inputs and never writes code, tests or docs | Independence between roles; small, focused contexts |
| D-52 | *(Superseded by D-66)* Fixed **handoff report** for every role; send-backs restart the flow at the named role; one round counter (`loop_max_rounds`) covers send-backs and gate rounds | Predictable coordination; bounded loops |
| D-53 | *(Superseded by D-66)* Roles restart fresh with the accumulated handoff log by default; resuming a role's previous agent is configurable (`resume_roles`) | Keep context without carrying one role's bias into the next run |
| D-54 | *(Superseded by D-70)* Model, reasoning effort and turn limits configurable per agent tool for the orchestrator, roles and subtasks (frontmatter + tier defaults) | Each tool names models differently; exact control where supported |
| D-55 | Adapters for Codex (`.codex/agents/*.toml`) and, opt-in, Antigravity (`.agents/agents/*.md`) | Native sub-agents in more tools without a framework like LangChain |
| D-56 | *(Superseded by D-67)* In `/bug-fix`, the Refactorer runs only when a structural gate fails, on the touched code | Bug fixes stay minimal |
| D-57 | *(Superseded by D-66)* Orchestration is instruction-driven inside the agent tool; a deterministic runner (headless CLIs or an SDK) stays possible without changing roles | Portable, no extra software; upgrade path if control flow must be deterministic |
| D-58 | Test-edit decisions are read only from the PR's "Tests changed" section or a `Tests-changed:` commit trailer, and must exist in `docs/decisions/` | An unrelated `DEC-` elsewhere in the PR must not unlock test changes |
| D-59 | `pending-items` gate: CI fails unless the PR's "Pending items" section says `none` | Make "pending items block merge" (D-05) deterministic instead of relying on a human noticing |
| D-60 | A ready-made template folder (`ai-framework-template/`) replaces the `bootstrap.sh` generator; the agent workflow still does the judgment steps | Plug and play: what you copy is what you get, files are reviewable as files, and there is no generator script embedding every file to maintain |
| D-61 | The framework targets brand-new projects only, for now; the bootstrap workflow stops if application code exists | One simple path first; adopting existing codebases (mapping, telemetry retrofit) is deferred |
| D-62 | Vendor Cloudflare's `security-audit` skill under `.agents/skills/security-audit/` (MIT, pinned commit) behind a standalone, non-orchestrated `/security-audit` workflow | Keeps the template portable and version-pinned in Git (D-01) across all agent tools; separates deep, non-deterministic AI security audits (pre-release, high-risk changes, periodic sweeps) from fast deterministic per-PR gates (D-21) |
| D-63 | One role, the **Coder**, runs the whole implementation loop (red → green → refactor) and replaces the Tester, Builder and Refactorer; gates provide the independence that separate agents provided | Handoffs, send-backs and re-reading the context were the largest token cost |
| D-64 | `test-first` gate: the tests-only commit comes before the code commit, for story criteria and bug-fix regression tests | Simplest proof that CI can repeat; a recorded failing run can be fabricated |
| D-65 | `/implement` runs in the main session as the Coder, the default for any implementation; it spawns no agent except for the review | One clear entry point with its own model settings, without the cost of handoffs |
| D-66 | No orchestrator. Only the review runs in separate agents (the Reviewer and its doc-drift check), always fresh; the Reviewer keeps the handoff report; the main session acts as the Planner or the Coder; `resume_roles`, send-backs and the handoff log are removed; `loop_max_rounds` counts gate and review rounds | With one session doing the work, there is nothing left to orchestrate |
| D-67 | `/bug-fix` is run by the Coder (root cause, regression test, minimal fix), then all gates and the Reviewer; refactor only when a structural gate fails, on the touched code | Bug fixes stay minimal |
| D-68 | Hooks are thin wrappers over the gate checks: Claude Code hooks plus a Git pre-commit hook for every tool; CI decides the merge | Early, deterministic feedback without duplicating rules |
| D-69 | Planning is suggested, never enforced: the agent proposes `/plan` when a change looks big; small changes need no story spec | Keep small changes cheap |
| D-70 | Model settings are configurable per agent tool for workflows, roles and subtasks; `/implement` and `/bug-fix` use the Coder's medium tier | Exact control where supported; most tokens are spent writing code |
| D-71 | The Coder also records decisions, updates docs and writes the PR summary | Lean: no extra agents; the human sees every decision and changed test in the summary |

---

## 18. Trade-offs we accept

| We chose | We gain | We give up |
|---|---|---|
| No Cucumber | No step-definition glue, no hollow/duplicate steps, simpler debugging, no runner dependency per language | Docs-as-tests guarantee: a test named `ST-012-AC3` could check something other than the criterion text. Partly covered by reviewer and doc-drift check |
| Deterministic gates over AI checks | Repeatable, cheap, objective | Some judgment-only qualities (naming, design) are checked only by AI review |
| One Coder instead of separate agents | Far fewer tokens: no handoffs, no re-reading the context for each role | Test author and implementer are the same agent and share blind spots. Gates cover part of this; a stack without a mutation tool covers less. The session's context also grows with the story |
| The Coder writes decisions and the PR summary | No extra agents | It can write the decision that unlocks its own test edits, and it describes its own work. The Reviewer and the "Tests changed" section are the check |
| Planning suggested, not enforced | Small changes stay cheap | The agent can misjudge a big change as small; without a spec, there are no criteria to trace |
| Hooks as an early layer | Mistakes are caught at the edit, before CI | Hooks are local and can be bypassed; only CI is a guarantee |
| Instruction-driven workflows | Work in any agent tool with no extra software | The model can deviate; bounded by the round limit, spec state, hooks and gates |
| Temporary story specs | Docs stay current and short | History lives in the archive and Git, not in active docs |
| Size budgets | Docs stay readable | Occasionally forces splitting a doc that "wants" to be longer |
| Hard function limit at 40 (target 20) | Avoids fragmented code from a hard 20 | Some functions sit between 20 and 40 |
| Advisory doc drift | Large-model context stays clean, build not blocked by non-determinism | Drift can merge if reviewer and human miss the note |
| Full gates on bug fixes | Maximum safety | Longer wall-clock time |
| No global state file | No merge conflicts | No single place to see all in-flight work (use story statuses and folders) |
| Project-owned observability module | Vendor freedom, testable telemetry, one place to change | A thin layer of wrapper code; some vendor-specific features need explicit exposure |
| Telemetry on entry points and outbound calls only | Useful signals without noise | Internal logic failures are visible only through their boundary effects |
| Full doc in every project, agents kept out of it | Rationale always at hand for humans; one source with nothing to sync; low token cost for agents | Agents cannot consult the design rationale on their own; they ask, or a human points them to a section |
| Cursor read guard is a hard block | No accidental token burn in Cursor | Cursor cannot read the full doc even when asked, until the `.cursorignore` line is removed |
| 10% budget tolerance | Fewer pointless failures | Docs can sit slightly over budget indefinitely (they warn) |
| Template folder instead of a generator script | Plug and play; every file is visible and reviewable as itself; nothing to run before the agent starts | No command-line options: the project name, areas and CI are adjusted by the bootstrap workflow instead |
| Brand-new projects only | A single, simpler bootstrap path | Teams with an existing codebase cannot adopt the framework yet |

---

## 19. Known limitations

- **Brand-new projects only.** The template and bootstrap workflow do not support adding the framework to an existing codebase yet (D-61).
- **Stack commands are empty until bootstrap.** The framework is stack-neutral; quality depends on the tools chosen per language.
- **Mutation and CRAP tooling varies by language.** Some ecosystems lack mature tools; the gate then stays NOT CONFIGURED and must be waived explicitly.
- **Performance tests need a comparable environment and baseline.** Without one, results are noise; the gate runs only when `PERF_ENV` is set.
- **AI review is non-deterministic.** Two runs can differ. The tier rules and fixed output format reduce, not remove, variance.
- **Agent-tool support for frontmatter models differs.** Some tools cannot pin a model; `sync` falls back to defaults.
- **Diff-based checks need Git and a base branch.** Outside Git, scope falls back to the whole repo and diff checks are skipped with a warning.
- **Comment-removal detection is not automated yet** (reviewer only).
- **Role and workflow prompts are v0.** They encode the design but have not been tuned against real projects.
- **Diff checks compare against the merge base** (with `GATES_BASE`, else `origin/<base_branch>`, else the local base branch). A test file created on the current branch counts as new, so editing it freely is allowed; only tests that exist on the base branch are protected. Renames are treated as delete + add, so renaming an existing test also needs a decision reference.
- **The test-edits gate checks that a decision is listed and exists, not that it is about those tests.** The Coder may have written it; the reviewer confirms the link.
- **`pending-items` and `pr-lines` need the PR body.** Locally and on pushes without a PR they skip; in CI on pull requests they run.
- **Rule-ID detection is pattern-based** (`[A-Z]{2,6}-R<n>`). An unrelated token with that shape in code or docs would be reported as a broken reference.
- **The observability gate cannot prove every entry point is instrumented.** It checks the module, vendor imports and specs; full coverage relies on fake-telemetry tests and the reviewer.
- **Workflows depend on the agent following them.** They are not a programmed state machine; the round limit, spec state, hooks and gates catch deviations but do not prevent them.
- **`test-first` proves commit order, not a failing run.** Code written first and committed second passes the gate. Mutation testing and the Reviewer cover part of this.
- **Hooks are best-effort.** Shell commands bypass them, and each clone must turn on the pre-commit hook. Full Claude Code hooks exist only in Claude Code; other tools get the pre-commit hook.
- **Per-tool settings differ.** Claude Code accepts model, effort and turn limits per agent; Codex accepts model and reasoning effort per agent; Antigravity offers model tiers only. Unsupported settings are skipped.
- **The Antigravity adapter is opt-in and experimental.** Generated agents declare no tool list, because tool names have not been verified; check that the generated agents work before relying on it.
- **Tools without sub-agents** (e.g. Cursor, Copilot) run the review in a fresh chat or cleared context, which weakens its independence.
- **Read guards are best-effort.** Only Claude Code (ask rule) and Cursor (hard block) have tool-level guards; other tools follow the `AGENTS.md` rule, and terminal commands bypass tool guards everywhere.
- **The walking skeleton depends on each ecosystem's generators** (e.g. official project creators); their output changes over time, so the skeleton is built by the agent during bootstrap, not shipped in the template.
- **Tested on Linux with GNU tools.** Scripts avoid bash 4 features and GNU-only options so they should run on macOS's bash 3.2 and BSD tools, but that has not been tested yet.
- **`/security-audit` requires Node.js and an OS-enforced sandbox.** The vendored Cloudflare skill uses zero-dependency `.cjs` validators (requiring Node.js even on non-JS stacks) and requires a no-network OS sandbox before executing target code; without one, it stays read-only and marks execution-dependent checks `needs_validation`.

---

## 20. Open questions and deferred work

| Item | State |
|---|---|
| Confirm thresholds: files 300/500, functions 20/40, loop rounds 3 | Proposed |
| Writing style for nontechnical readers (e.g. a light controlled-English rule) | Open |
| Language-specific tool choices | Done per project at bootstrap |
| Application scaffolding (new app from scratch) | Partly done: the template plus the bootstrap workflow end at a walking skeleton; feature scaffolding stays out of scope |
| Adopting the framework in an existing codebase (map code, interview the gaps, telemetry retrofit as a backlog story) | Deferred (D-61); the existing-code path of the retired `bootstrap.sh` (v1.4.0, in Git history) is the starting point |
| Public repository URL for the full framework | Set: https://github.com/phlogan/ai-framework |
| Exact command syntax per IDE beyond what `sync` generates | Deferred |
| Metrics (cycle time, complexity points) | Rejected for now; revisit if velocity data is wanted |
| Automated detection of removed comments | Deferred |
| Stronger `test-first`: run the tests-only commit in CI and require it to fail | Deferred; needs a full setup of the project at an older commit, per stack |
| Tuning agent prompts on real projects | Next |

---

## 21. Influences: what we took and what we rejected

**Akita — *Clean Code for AI Agents* (2026).** Took: small functions/files, SRP, unique greppable names, explicit types, comments with WHY and provenance, DRY as refactor safety, headless tests with one command, predictable structure, DI at boundaries, shallow nesting, errors with context, default formatters, short imperative agent files, structured logging, explicit list of defensive categories. Adapted: DI/wrapping limited to boundaries; "every function gets a test" replaced by testing through public interfaces.

**BigPowers (Pi package, baseline).** Took: the lifecycle shape (discover/elaborate/plan → `/plan`, build-epic → `/implement`, fix-bug → `/bug-fix`), research-first, grill-with-docs, verify commands per criterion, traceability gate, always-green preflight, discovered-defect handling and banned dismissive phrases, risk tiers for rules, delta tags, fresh-context reviewer, contract validation idea, single source with generated adapters, resumable state (moved per story). Rejected: 80-skill catalog (we have 4 workflows + bootstrap, 3 roles and 6 skills), opaque 94% audit score, BCP sizing and cycle-time metrics, global `state.yaml`, catalog freeze/tombstones, dashboards, semver-per-feature lifecycle, ban on AI attribution (team choice).

**Uncle Bob — interview and SwarmForge.** Took: acceptance pipeline, mutation testing, CRAP, DRY tooling, role prompts that state what each role may change and verify. Tried and dropped: specialized agents for each step (D-63).

**Matt Pocock — Grill Me.** Took: rigorous interviewing before building (as the `interview` skill, grounded in docs).

**Lucas Montano — RFCs, Grill Me, quality gates.** Took: decision records before building, interview discipline, gates as merge criteria.

**architecture.md.** Took: agent-oriented `ARCHITECTURE.md` sections. Changed: Mermaid instead of ASCII; trimmed sections.

**Ousterhout — *A Philosophy of Software Design*.** Took: deep modules and narrow interfaces as the counterweight to small functions.

**Observability practice.** Took: OpenTelemetry as the vendor-neutral standard, the RED method (rate, errors, duration) for entry points, W3C trace-context propagation, structured logging with correlation IDs.

**Walking skeleton (Cockburn; Freeman & Pryce, *Growing Object-Oriented Software, Guided by Tests*).** Took: build the thinnest end-to-end slice first, with tests and deployment wired, before any feature.

**DDD / BDD / TDD (Fowler, Cucumber docs).** Took the intent; rejected mandatory ceremony and executable Gherkin.

**Cloudflare — `security-audit-skill` (MIT).** Vendored as `.agents/skills/security-audit/` and exposed through the on-demand `/security-audit` workflow: guidance vs. full-audit modes, coverage ledgers, independent fresh verifier agents, and zero-dependency schema/ledger validators.

---

## 22. Glossary

| Term | Meaning |
|---|---|
| Story spec | Short, temporary spec for one planned change (`ST-NNN`) |
| Criterion ID | Acceptance criterion identifier, `ST-NNN-ACn` |
| Rule ID | Business rule identifier in domain docs, e.g. `PAY-R3` |
| Decision record | `DEC-NNN` file with options, evidence and choice |
| Pending item | Anything needing a human; blocks automatic merge |
| Discrepancy | Code and docs disagree; recorded, never silently resolved |
| Gate | Deterministic check with fixed config, pass criteria and report |
| Stack command | A gate whose command depends on the language/tooling (`stack.conf`) |
| Framework check | A stack-neutral gate script shipped with the template |
| Tier (rules) | P0–P3 severity of a rule violation |
| Tier (models) | small / medium / large model class mapped to exact ids |
| Main session | The agent session the human talks to; it acts as the Planner or the Coder |
| Coder | Role that implements: tests, code and refactoring; the default for `/implement` and `/bug-fix` |
| Implementation loop | Red → green → refactor for each criterion, run by the Coder |
| Hook | Local script that runs gate checks while the agent edits, stops or commits; early feedback, not the merge decision |
| Handoff report | Fixed block the Reviewer returns: status, did, why, files, commands, shortcuts, open, next |
| Round | One pass through the gates or one review; both share the `loop_max_rounds` limit |
| Doc drift | TL;DR or docs no longer supported by detail or code |
| Adapter | Tool-specific agent file generated from `AGENTS.md` / `.agents/` |
| Strict mode | `gates_strict: true`; unconfigured gates fail |
| Backlog | `docs/stories/backlog/`: approved story specs not yet started |
| Budget tolerance | Percentage over a doc's line budget that only warns (default 10%) |
| Read guard | Tool setting that keeps agents out of a file (`.claude/settings.json` ask rule, `.cursorignore`) |
| Observability module | Project-owned telemetry interface per area; the only code allowed to import vendor SDKs |
| Fake telemetry | In-memory adapter used by tests to assert logs, metrics and spans |
| RED metrics | Rate, errors, duration — required for every entry point |
| Walking skeleton | Smallest runnable app per area that passes every gate, with no features |
| Template | `ai-framework-template/`: the ready-made skeleton copied to start a new project |
| Bootstrap workflow | One-time agent workflow that turns a fresh copy of the template into a walking skeleton with configured gates |
