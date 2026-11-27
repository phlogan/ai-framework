# AI-Assisted Implementation Framework

A portable repository template that lets AI agents do most of the implementation work **without line-by-line human review**, while stopping them from inventing business rules or architectural decisions.

Humans approve *what* gets built. An orchestrator runs explicit workflows in which five roles work as **separate agents**. Deterministic scripts decide whether the result can merge. An AI reviewer and a short human review close the loop.

> **The best code is no code at all.**

- Works with any agent or IDE that reads Markdown: one `AGENTS.md` source, with generated files for Claude Code, Codex, Cursor, GitHub Copilot and (opt-in) Antigravity.
- Native sub-agents where the tool has them (Claude Code, Codex, Antigravity). No LangChain or extra runtime.
- Everything lives in Git: Markdown, config and shell scripts. No service to run.
- Plug and play for **brand-new projects**: copy the template from [ai-framework-template](https://github.com/phlogan/ai-framework-template), and the agent takes you from zero (even before you've picked a language) to a walking skeleton with every gate wired. Existing codebases are not supported yet.

---

## How it works

```mermaid
flowchart TB
  F[Foundations<br/>principles · clean code rules · agent config] --> D
  D[Living docs<br/>architecture · domain rules · decisions · story specs] --> W
  W[Workflows<br/>/plan · /implement · /bug-fix · /security-audit<br/>run by an orchestrator] --> R
  R[Roles as separate agents<br/>Planner · Tester · Builder · Refactorer · Reviewer] --> G
  G[Gates<br/>deterministic scripts, one entry point] --> H
  H[Human review<br/>rules, decisions, risks, pending items]
```

1. **`/plan`** turns an idea into a short, approved **story spec**: problem, scope, acceptance criteria with IDs, rules and observability. Nothing is coded.
2. **`/implement`** builds it. The session that receives the command becomes the **orchestrator**: it never writes code, and spawns each role as a separate agent.
   - A **Tester** writes tests first.
   - A **Builder** writes the simplest code that passes, and reports what it did and why.
   - A **Refactorer** improves the structure with fresh eyes. If the code only passes because the tests are weak, it sends the flow back to the Tester.
   - The **gates** run until no blocking finding remains, each finding routed to the right role.
   - A fresh-context **Reviewer** writes the PR summary.
3. **The human** reads only the summary: business rules touched, decisions made, pending items, risks.
4. **Agents never invent rules.** When the evidence is missing, the gap becomes a *pending item* that blocks merge.

---

## Quick start

The template lives in its own repository: **https://github.com/phlogan/ai-framework-template**. This repository holds the design document.

**Requirements:** bash 3.2+, git, and standard POSIX tools (`sed`, `awk`, `grep`). Optional: `mmdc` (Mermaid CLI) to validate diagrams; Node.js to run `/security-audit` validators.

```bash
# 1. Copy the template into a new folder (hidden files included) and make it a repository
git clone https://github.com/phlogan/ai-framework-template.git
cp -R ai-framework-template/ai-framework-template my-project
cd my-project && git init -b main

# …or fetch only the template files
npx degit phlogan/ai-framework-template/ai-framework-template my-project
```

```text
# 2. Open your agent inside my-project and say (Claude Code: /bootstrap):
Follow .agents/workflows/bootstrap.md
```

The bootstrap workflow runs once:

1. Checks the folder has no application code, asks for the project name and fills the `{{PROJECT_NAME}}` placeholder.
2. Product interview.
3. Helps you pick language, framework and hosting per area (proposes options if you have no preference) and the observability tooling.
4. Builds a **walking skeleton**: the smallest runnable app per area that passes every gate.
5. Fills in `ARCHITECTURE.md` and the domain docs, chooses deterministic tools for every gate, wires CI, and switches on strict mode.

> **Brand-new projects only.** Adding the framework to an existing codebase is not supported yet (see [FRAMEWORK.md](FRAMEWORK.md) §20).

---

## Daily use

| You want to… | Run |
|---|---|
| Think, research, decide, document | `/plan <idea>` |
| Build an approved story | `/implement ST-012` (or `/implement` to pick from the backlog) |
| Fix a defect | `/bug-fix <symptom>` |
| Run a deep security review or audit (pre-release, high-risk changes, periodic) | `/security-audit` |
| Not sure | Describe the request; the agent picks the workflow and tells you why |

```bash
scripts/gates/run                              # all gates for the default workflow
scripts/gates/run --workflow bug-fix           # gate set for one workflow
scripts/gates/run --scope all                  # whole repo instead of changed files
scripts/agents/sync                            # regenerate CLAUDE.md, .cursor/rules, …
```

### How the agents work together

| Agent | Does | Changes |
|---|---|---|
| Orchestrator | Runs the workflow, spawns roles, routes handoffs and send-backs | Story spec status only |
| Planner | Interviews, specs, decisions, diagrams; root cause for bugs | Docs |
| Tester | Tests before code; kills surviving mutants | Tests |
| Builder | Simplest code that passes; no refactoring | Production code |
| Refactorer | Refactor, send back to Tester, or no changes | Code structure only |
| Reviewer | Fresh-context review and PR summary | PR summary |

Every role ends with the same **handoff report** (status, what, why, files, commands, deliberate shortcuts, open questions, next step). One round limit covers send-backs and gate retries, so loops always end. Tools without sub-agents run the roles one after another in fresh chats.

**`/bug-fix`:** Planner (root cause) → Tester (failing regression test) → Builder (minimal fix) → all gates → Reviewer. The Refactorer joins only if a structural gate fails, and only on the code the fix touched.

---

## What's in the template

```text
AGENTS.md                    # agent rules (single source)
ARCHITECTURE.md              # architecture map with Mermaid diagrams
docs/
  framework/
    FRAMEWORK.md             # copy of the full design, for humans (agents are kept out)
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
  orchestrator.md            # how workflows run; orchestrator model settings
  workflows/                 # plan, implement, bug-fix, bootstrap, security-audit
  roles/                     # planner, tester, builder, refactorer, reviewer
  skills/                    # six shared procedures + vendored Cloudflare security-audit/
  subtasks/                  # doc-drift check (small model)
.github/pull_request_template.md
.github/workflows/ci.yml     # thin CI wrapper around scripts/gates/run
frontend/  backend/          # default areas (the bootstrap workflow adjusts them)
# generated by scripts/agents/sync: CLAUDE.md, .claude/, .codex/, .cursor/rules/, .github/copilot-instructions.md
```

**Token economy:** the full design (about 1,100 lines) is copied into every project for humans, but agents don't need it: their rules are in `AGENTS.md` and their procedures in `.agents/`. An `AGENTS.md` rule keeps them out of it, Claude Code asks your permission before reading it, and Cursor's `.cursorignore` hides it entirely.

---

## Core ideas

- **Docs are short and two-layered.** Every living doc has a human TL;DR (≤5 lines) and an authoritative Detail section, with line budgets enforced by script.
- **Deterministic over AI.** If a script can check it, a script checks it. AI writes specs, tests and code, and does the code review.
- **Clean code for agents.** Small files, unique names, explicit types, comments that explain *why* and link to decisions. Each rule has a tier (P0–P3) and an enforcer: a tool, or the reviewer.
- **Existing tests guard behavior.** Changing, renaming or deleting an existing test requires a decision listed under "Tests changed" in the PR. Adding tests is always fine.
- **Pending items block merge.** Anything an agent couldn't decide from evidence is listed in the PR, and CI fails until that list says `none`.
- **Everything that runs is observable.** Entry points and outbound calls emit logs, metrics and traces through a project-owned module. Vendor SDKs stay inside that module, and tests check telemetry with an in-memory fake.
- **Always green.** A red gate is fixed or logged as a pending item. "Pre-existing" is not an excuse.

### Gates

| Group | Examples |
|---|---|
| Basics | format, lint, type check, build, unit tests |
| Behavior | acceptance tests named with criterion IDs, traceability |
| Quality | coverage, mutation testing, CRAP, duplication, module dependency rules |
| Security | static analysis, secret detection, dependency audit |
| Framework | doc structure and budgets, broken references, Mermaid syntax, test-edit protection, pending items, observability, adapter sync |

The framework checks ship as portable shell scripts. Stack-specific commands (your linter, test runner, mutation tool…) go in `scripts/gates/stack.conf` during bootstrap; the template ships it empty. Until they're filled in, those gates warn instead of passing silently.

CI just calls `scripts/gates/run`, so switching CI providers means rewriting only a thin wrapper.

---

## Customizing

Everything adjustable lives in the frontmatter of `.agents/config.md`:

- **Models and settings per agent tool:** `claude_*`, `codex_*` and `antigravity_*` map each tier (small/medium/large) to a model; `effort_*` sets the default reasoning effort. The orchestrator, any role or subtask can override with `effort`, `max_turns`, `model_claude`, `model_codex` or `model_antigravity` in its frontmatter.
- **Adapters:** which tools to generate files for (`adapters: claude codex cursor copilot`, add `antigravity` to opt in).
- **`resume_roles`:** when the flow returns to a role, start a **fresh agent** with the handoff log (default: independent, small context, works in every tool) or **resume its previous agent** (remembers earlier work, but keeps its blind spots and a growing context). Full trade-offs: [FRAMEWORK.md](FRAMEWORK.md) §8.5.
- **Thresholds:** file and function sizes, nesting, parameters, the round limit for send-backs and gate retries.
- **Doc budgets:** lines per doc type, with a 10% tolerance.
- **Paths and patterns:** areas, module roots, test files, skip markers, dependency manifests, observability modules.

After editing `AGENTS.md` or anything in `.agents/`, run `scripts/agents/sync`. A gate fails if the generated files are stale or were edited by hand.

---

## Updating a project to a new framework version

```bash
cp ai-framework/FRAMEWORK.md my-project/docs/framework/FRAMEWORK.md
```

Only the design document is refreshed. Changes to agent files or gate scripts in a new release are listed in its notes; apply the ones you want by hand.

---

## Status and known limitations

Version **1.5.0**. The design is settled; the agent prompts are a first draft.

- Role and workflow prompts haven't been tuned on real projects yet.
- Brand-new projects only: there is no supported path yet for existing codebases.
- Stack-specific gates are empty until the bootstrap workflow fills them, and mutation/CRAP tooling quality varies by language.
- Scripts avoid bash 4 and GNU-only features but have only been tested on Linux, not macOS.
- Orchestration follows the workflow instructions rather than a programmed state machine; the round limit, spec state and gates catch deviations. The same roles can later be driven by a script or SDK if fully deterministic control flow is needed.
- Per-tool settings differ: Claude Code takes model, effort and turn limits per agent; Codex takes model and effort per agent (the orchestrator uses the session's model); Antigravity takes model tiers only, and its adapter is opt-in and experimental.
- Read guards for the full design are best-effort. Only Claude Code and Cursor have tool-level guards, and terminal commands can bypass them.
- The observability gate checks structure (module exists, vendor imports confined, specs filled in). Full instrumentation relies on telemetry tests and the reviewer.

The full list, with trade-offs and open questions, is in [FRAMEWORK.md](FRAMEWORK.md) §18–20.

---

## Repository contents

| Path | Purpose |
|---|---|
| [ai-framework-template](https://github.com/phlogan/ai-framework-template) (separate repository) | The template: copy it to start a new project |
| [`FRAMEWORK.md`](FRAMEWORK.md) | Full design: every principle, decision (with rationale), trade-off and limitation |
| `README.md` | This file |

### Maintainer notes

- The template is maintained in [ai-framework-template](https://github.com/phlogan/ai-framework-template). After changing `AGENTS.md` or `.agents/` there, run `scripts/agents/sync` from a standalone copy of the template (inside a parent repository, `git rev-parse` would point the scripts at that repository's root).
- The template's `docs/framework/FRAMEWORK.md` must stay identical to `FRAMEWORK.md` here: copy it over after every edit.
- On each release, bump the version in `FRAMEWORK.md` (Status) and this README together.

---

## Influences

Robert C. Martin (*Clean Code*, acceptance pipelines, mutation, CRAP, SwarmForge) · Fabio Akita (*Clean Code for AI Agents*) · BigPowers (Pi package) · Matt Pocock (Grill Me) · Lucas Montano (RFCs, quality gates) · architecture.md · John Ousterhout (*A Philosophy of Software Design*) · DDD, BDD, TDD · OpenTelemetry and the RED method · the walking skeleton (Cockburn; Freeman & Pryce) · Cloudflare (`security-audit-skill`).

What was taken from each and what was rejected: [FRAMEWORK.md](FRAMEWORK.md) §21.

---

## License

*To be defined.*
