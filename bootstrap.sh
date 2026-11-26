#!/usr/bin/env bash
# =============================================================================
# bootstrap.sh — scaffold the AI-Assisted Implementation Framework
#
# Creates the stack-neutral skeleton: living-doc templates, agent rules,
# workflows, roles, skills, deterministic gate scripts, adapter generator,
# PR template and (optionally) a CI wrapper. Judgment steps (interview,
# tool choice, filling docs) are left to the agent via
# .agents/workflows/bootstrap.md, which this script also writes.
#
# Safe to re-run: existing files are never overwritten unless --force.
# Requires: bash 3.2+, git (recommended), POSIX tools (sed, awk, grep).
#
# Usage:
#   bash bootstrap.sh --name "My Project" [--dir PATH] [--areas "frontend backend"]
#                     [--ci github|none] [--framework-url URL] [--force]
#   bash bootstrap.sh --update-framework-docs [--dir PATH] [--framework-url URL]
#       (rewrites docs/framework/ only, after a framework release; keep FRAMEWORK.md next to this script)
# =============================================================================
set -euo pipefail

VERSION="1.3.0"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FRAMEWORK_URL="https://github.com/<owner>/<framework-repo>"
UPDATE_SUMMARY=0
PROJECT_NAME=""
TARGET_DIR="."
AREAS="frontend backend"
CI="none"
FORCE=0

usage() {
  sed -n '2,22p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
  exit "${1:-0}"
}

while [ $# -gt 0 ]; do
  case "$1" in
    --name)   PROJECT_NAME="${2:-}"; shift 2 ;;
    --dir)    TARGET_DIR="${2:-}"; shift 2 ;;
    --areas)  AREAS="${2:-}"; shift 2 ;;
    --ci)     CI="${2:-}"; shift 2 ;;
    --force)  FORCE=1; shift ;;
    --framework-url) FRAMEWORK_URL="${2:-}"; shift 2 ;;
    --update-framework-docs) UPDATE_SUMMARY=1; shift ;;
    -h|--help) usage 0 ;;
    --version) echo "$VERSION"; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage 1 ;;
  esac
done

case "$CI" in github|none) ;; *) echo "--ci must be 'github' or 'none'" >&2; exit 1 ;; esac
for a in $AREAS; do
  case "$a" in *[!a-z0-9_-]*|"") echo "Invalid area name: '$a' (use lowercase letters, digits, - or _)" >&2; exit 1 ;; esac
done

mkdir -p "$TARGET_DIR"
cd "$TARGET_DIR"
[ -n "$PROJECT_NAME" ] || PROJECT_NAME="$(sed -n '1s/^# \(.*\) — agent rules$/\1/p' AGENTS.md 2>/dev/null || true)"
[ -n "$PROJECT_NAME" ] || PROJECT_NAME="$(basename "$(pwd)")"

MODULES_ROOTS=""
for a in $AREAS; do MODULES_ROOTS="$MODULES_ROOTS $a/src"; done
MODULES_ROOTS="${MODULES_ROOTS# }"
TODAY="$(date +%Y-%m-%d)"

sed_escape() { printf '%s' "$1" | sed -e 's/[\/&|\\]/\\&/g'; }
NAME_ESC="$(sed_escape "$PROJECT_NAME")"
AREAS_ESC="$(sed_escape "$AREAS")"
ROOTS_ESC="$(sed_escape "$MODULES_ROOTS")"
URL_ESC="$(sed_escape "$FRAMEWORK_URL")"

CREATED=0
SKIPPED=0

# write_file PATH  (content on stdin; placeholders substituted)
write_file() {
  local path="$1"
  if [ -e "$path" ] && [ "$FORCE" -eq 0 ]; then
    cat >/dev/null
    printf '  skip    %s (exists)\n' "$path"
    SKIPPED=$((SKIPPED + 1))
    return 0
  fi
  local verb="create"; [ -e "$path" ] && verb="update"
  mkdir -p "$(dirname "$path")"
  sed -e "s|{{PROJECT_NAME}}|$NAME_ESC|g" \
      -e "s|{{AREAS}}|$AREAS_ESC|g" \
      -e "s|{{MODULES_ROOTS}}|$ROOTS_ESC|g" \
      -e "s|{{DATE}}|$TODAY|g" \
      -e "s|{{FRAMEWORK_URL}}|$URL_ESC|g" \
      -e "s|{{FRAMEWORK_VERSION}}|$VERSION|g" > "$path"
  printf '  %-7s %s\n' "$verb" "$path"
  CREATED=$((CREATED + 1))
}

write_exec() { write_file "$1"; chmod +x "$1"; }

# write_framework_docs — docs/framework/SUMMARY.md (agents) and FRAMEWORK.md (full design, humans)
write_framework_docs() {
write_file docs/framework/SUMMARY.md <<'__FILE__'
# Framework summary

> Summary of the **AI-Assisted Implementation Framework** v{{FRAMEWORK_VERSION}} for {{PROJECT_NAME}}.
> **Agents: read this file, not `docs/framework/FRAMEWORK.md`.** Open the full design only when a human asks, and then only the section needed.
> Full design, rationale, trade-offs and limitations: `docs/framework/FRAMEWORK.md` · {{FRAMEWORK_URL}}
> Refresh after a framework release: `bash bootstrap.sh --update-framework-docs`

## TL;DR
AI agents do most implementation work; humans approve what to build and review a short summary, not every line.
Workflows `/plan`, `/implement` and `/bug-fix` are run by an orchestrator that spawns five roles as separate agents
(Planner, Tester, Builder, Refactorer, Reviewer).
Deterministic scripts decide whether work can merge; AI is used for judgment, and code review is 100% AI.
Agents never invent business rules: gaps become pending items that block merge.
The best code is code that did not need to be written.

## Principles
1. Code is implemented behavior; docs hold rules, intentions and decisions.
2. Docs are concise: TL;DR for humans, Detail for agents, line budgets enforced by script.
3. Code–doc disagreements are recorded with evidence and surfaced, never silently resolved.
4. Ask before implementation; do not keep interrupting after approval.
5. Decide from evidence; unsupported new rules become merge-blocking pending items.
6. CI is mandatory; humans review rules, decisions, risks and pending items.
7. Less code wins: reuse search first (`Reuse:`), every new dependency justified (`Dependency:`).
8. Deterministic over non-deterministic: if a script can check it, a script checks it.
9. Always green: red gates are fixed or logged, never ignored.
10. Everything that runs is observable (logs, metrics, traces) through a project-owned module.
11. Token economy is a design constraint.

## Workflows
| Workflow | Roles, in order | Gates | Story spec |
|---|---|---|---|
| `/plan` | Planner (+ Reviewer optional) | Doc checks + observability | Writes it; approved specs go to `docs/stories/backlog/` |
| `/implement` | Tester → Builder → Refactorer ⇄ gates → Reviewer | All, expensive ones selected by impact | Taken from `backlog/` |
| `/bug-fix` | Planner (root cause) → Tester → Builder ⇄ gates → Reviewer; Refactorer only if a structural gate fails | All, plus regression test | Optional |

**No command given:** defect → `/bug-fix`; think or document → `/plan`; build something → `/implement`. The agent states its choice.

**Orchestrator:** the session running the command (`.agents/orchestrator.md`). It spawns each role as a separate agent with only its inputs, collects handoff reports (status, did, why, files, commands, shortcuts, open, next), routes send-backs and never writes code itself. Sub-agents cannot talk to the human: they return `blocked` and the orchestrator asks. In `/plan` the Planner runs in the main session.

**Send-backs and rounds:** the Refactorer sends the flow back to the Tester when code passes only because tests are weak; gate findings go to Tester (mutants), Builder (behavior, lint, security) or Refactorer (CRAP, duplication, size). One `loop_max_rounds` counter covers all of it; leftovers become pending items.

## Roles
| Role | Does | May change |
|---|---|---|
| Planner | Interviews, story specs, decisions, diagrams; decide mode for gaps; root cause for bugs | Docs only |
| Tester | Tests from criteria before code; kills surviving mutants; asserts telemetry with the fake adapter | Tests, fixtures, fakes |
| Builder | Simplest code that passes; hands off what, why and deliberate shortcuts; does not refactor | Production code |
| Refactorer | Fresh-eyes structure pass: refactor, send back to Tester (weak tests), or no changes | Production code structure only |
| Reviewer | Fresh-context review; PR summary; delegates doc drift to a small model | PR summary only |

## Living docs
| Doc | Where | Lifetime |
|---|---|---|
| Architecture map | `ARCHITECTURE.md` (Mermaid) | Permanent |
| Domain rules and glossary | `docs/domain/<context>.md` | Permanent |
| Decision records | `docs/decisions/DEC-<n>-<slug>.md` | Permanent; superseded, never rewritten |
| Story specs | `docs/stories/` active · `backlog/` approved, not started · `archive/` done | Temporary |
| Code rules and exceptions | `docs/engineering/` | Permanent |
| Agent rules | `AGENTS.md` (source of generated tool files) | Permanent |
| Framework | `docs/framework/SUMMARY.md` (agents) · `FRAMEWORK.md` (humans) | Refreshed on releases |

Story lifecycle: proposed → approved (moved to `backlog/`) → in_progress (moved out) → implemented → archived (lasting rules promoted to domain docs). Budgets live in `.agents/config.md`, with 10% tolerance.

## Rule tiers
| Tier | Meaning | Waived by |
|---|---|---|
| P0 | Integrity and safety; blocks merge | A human, recorded as a decision |
| P1 | Fix before merge | An entry in `docs/engineering/exceptions.md` |
| P2 | Fix or record | Reviewer note |
| P3 | Advisory (reviewer mentions at most 3) | Never blocks |

Full rule list: `docs/engineering/code-rules.md`.

## Observability
- Instrument every entry point (handlers, jobs, consumers, CLI, UI journeys) and every outbound call (HTTP, DB, cache, queue, third parties).
- Logs: structured with `timestamp`, `level`, `event`, `message`, `service`, `environment`, `trace_id`, `span_id`; business decisions log the rule ID.
- Metrics: RED (rate, errors, duration) per entry point; bounded label cardinality; `<domain>_<thing>_<unit>` names.
- Traces: every entry point starts or continues a trace; every outbound call is a span; W3C trace context.
- Vendor SDKs only inside the observability module; tests use the fake telemetry adapter. Never secrets or personal data.

## Gate sets
| Workflow | Gates |
|---|---|
| `/plan` | docs-structure, docs-size, doc-refs, mermaid, observability, agents-sync |
| `/implement` | basics, acceptance, traceability, coverage, mutation, CRAP, duplication, architecture, security, perf, diff rules, observability, docs |
| `/bug-fix` | everything in `/implement` plus regression-test |

Run: `scripts/gates/run --workflow <name>`. Stack commands: `scripts/gates/stack.conf`. Unconfigured gates warn until `gates_strict: true`.

## Human review
TL;DR · pending items · workflow and story spec · rules and decisions · discrepancies · tests changed · Reuse/Dependency · agent flow (rounds, send-backs) · observability added · risks · gate report · AI review.

## Models and settings
Per agent tool and tier in `.agents/config.md` (`claude_*`, `codex_*`, `antigravity_*`, `effort_*`); per agent in frontmatter (`tier`, `effort`, `max_turns`, `model_claude`, `model_codex`, `model_antigravity`). The orchestrator's settings live in `.agents/orchestrator.md`.

## Decision log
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
| D-11 | Decision agent merged into Planner (decide mode) | Same reading/evidence skills |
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
| D-38 | Bootstrap = deterministic script + agent workflow for judgment steps | Deterministic where possible |
| D-39 | Front-end and back-end separate areas sharing domain, architecture, workflows and gates | Clear ownership, one foundation |
| D-40 | `docs/stories/backlog/` holds approved, not-started specs; a script checks folder ↔ status | "What is ready to build" is visible at a glance |
| D-41 | Doc budgets get 10% tolerance (warn), fail beyond; TL;DR has none | Avoid failing on a few lines while keeping docs short |
| D-42 | `AGENTS.md` budget raised from 100 to 200 lines | Room for observability rules; still small enough to re-read every turn |
| D-43 | *(Superseded by D-49)* Full framework doc lives in a public repo; projects get only a summary | Essentials in every project without copying the full design |
| D-44 | Observability (logs, metrics, traces) mandatory for every entry point and outbound call, via a project-owned module; vendor SDKs only inside it | Operable, debuggable code; no vendor lock-in; telemetry testable with a fake |
| D-45 | OpenTelemetry as the recommended default adapter; backend chosen at bootstrap | Vendor-neutral standard |
| D-46 | Bootstrap asks first whether the project is brand-new; brand-new path chooses the stack and ends with a walking skeleton | Support starting from zero, including choosing the language |
| D-47 | Stack choice weighs availability of deterministic gate tooling | A stack without mutation/CRAP tools weakens the framework |
| D-48 | Existing code without telemetry is not retrofitted during bootstrap; a backlog story is created instead | Keep bootstrap bounded; make the debt visible |
| D-49 | Full framework doc copied into every project (`docs/framework/FRAMEWORK.md`) **and** published publicly; agents read `SUMMARY.md` and open the full doc only on request, enforced by an `AGENTS.md` rule plus tool read guards | Rationale travels with the code without burning agent tokens |
| D-50 | Fifth role, the **Refactorer**, between Builder and gates; the Builder no longer refactors; the Refactorer can send the flow back to the Tester when code is behaviorally simplistic | Fresh eyes for the refactor step; weak tests are fixed by tests, not by refactoring |
| D-51 | An **orchestrator** (the session running the command) spawns every role as a separate agent with only its inputs and never writes code, tests or docs | Independence between roles; small, focused contexts |
| D-52 | Fixed **handoff report** for every role; send-backs restart the flow at the named role; one round counter (`loop_max_rounds`) covers send-backs and gate rounds | Predictable coordination; bounded loops |
| D-53 | Roles restart fresh with the accumulated handoff log by default; resuming a role's previous agent is configurable (`resume_roles`) | Keep context without carrying one role's bias into the next run |
| D-54 | Model, reasoning effort and turn limits configurable per agent tool for the orchestrator, roles and subtasks (frontmatter + tier defaults) | Each tool names models differently; exact control where supported |
| D-55 | Adapters for Codex (`.codex/agents/*.toml`) and, opt-in, Antigravity (`.agents/agents/*.md`) | Native sub-agents in more tools without a framework like LangChain |
| D-56 | In `/bug-fix`, the Refactorer runs only when a structural gate fails, on the touched code | Bug fixes stay minimal |
| D-57 | Orchestration is instruction-driven inside the agent tool; a deterministic runner (headless CLIs or an SDK) stays possible without changing roles | Portable, no extra software; upgrade path if control flow must be deterministic |

## Glossary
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
| Orchestrator | The session running a workflow command; spawns roles as separate agents and routes handoffs |
| Handoff report | Fixed block every role returns: status, did, why, files, commands, shortcuts, open, next |
| Send-back | A role returning work to an earlier role; restarts the flow from there in a new round |
| Round | One pass through the flow; send-backs and gate loops share the `loop_max_rounds` limit |
| Doc drift | TL;DR or docs no longer supported by detail or code |
| Adapter | Tool-specific agent file generated from `AGENTS.md` / `.agents/` |
| Strict mode | `gates_strict: true`; unconfigured gates fail |
| Backlog | `docs/stories/backlog/`: approved story specs not yet started |
| Budget tolerance | Percentage over a doc's line budget that only warns (default 10%) |
| Framework summary | `docs/framework/SUMMARY.md`: the short version of this document that agents read |
| Read guard | Tool setting that keeps agents out of a file (`.claude/settings.json` ask rule, `.cursorignore`) |
| Observability module | Project-owned telemetry interface per area; the only code allowed to import vendor SDKs |
| Fake telemetry | In-memory adapter used by tests to assert logs, metrics and spans |
| RED metrics | Rate, errors, duration — required for every entry point |
| Walking skeleton | Smallest runnable app per area that passes every gate, with no features |
| Brand-new path | Bootstrap branch for projects with no code and no stack chosen yet |
__FILE__
if [ -f "$SCRIPT_DIR/FRAMEWORK.md" ] && [ "$SCRIPT_DIR" != "$(pwd)/docs/framework" ]; then
  write_file docs/framework/FRAMEWORK.md < "$SCRIPT_DIR/FRAMEWORK.md"
else
  write_file docs/framework/FRAMEWORK.md <<'__FILE__'
# Framework design

The full design document was not found next to bootstrap.sh. Get it from {{FRAMEWORK_URL}}
and place it here. Agents: read docs/framework/SUMMARY.md instead.
__FILE__
fi
}

if [ "$UPDATE_SUMMARY" -eq 1 ]; then
  FORCE=1
  write_framework_docs
  exit 0
fi

echo "Scaffolding '$PROJECT_NAME' in $(pwd)"
echo

# =============================================================================
# Root files
# =============================================================================

write_file AGENTS.md <<'__FILE__'
# {{PROJECT_NAME}} — agent rules

> Single source of agent rules. Tool files (CLAUDE.md, .claude/commands/, .claude/agents/, .codex/agents/,
> .agents/agents/, .cursor/rules/, .github/copilot-instructions.md) are generated by `scripts/agents/sync`
> — never edit them.
> Framework summary (principles, workflows, decision log, glossary): docs/framework/SUMMARY.md.

## Project
- What it is and how it is built: ARCHITECTURE.md (read the TL;DR first).
- Business rules and glossary: docs/domain/ (TL;DRs first, details only for affected contexts).
- All checks: `scripts/gates/run --workflow <name>`.

## Workflows
- /plan → .agents/workflows/plan.md (docs only, never code; approved specs go to docs/stories/backlog/)
- /implement → .agents/workflows/implement.md (takes an approved spec from docs/stories/backlog/)
- /bug-fix → .agents/workflows/bug-fix.md
- No command given: defect → /bug-fix; think or document → /plan; build something → /implement.
  State the choice in one line.
- The session running a workflow is the orchestrator: follow .agents/orchestrator.md. Spawn each role
  as a separate agent; never write production code, tests or docs as the orchestrator.

## Never
- Never open docs/framework/FRAMEWORK.md (~1,000 lines) unless a human asks. Read
  docs/framework/SUMMARY.md instead. If asked for one detail, read only that section.
- Never invent a business rule. No evidence → pending item in the PR (blocks merge).
- Never decide alone when code and docs disagree. Record both sides with evidence as a pending item.
- Never change or delete existing test assertions without a DEC- reference. Adding tests is fine.
- Never skip a test without a reason on the same line.
- Never ignore a red gate. Not acceptable: "pre-existing", "unrelated", "not introduced by me",
  "out of scope". Fix it or log it as a pending item.
- Never edit generated files.
- Never put secrets or PII in code, logs or error messages.

## Code
- Before writing code, search the repo, the stdlib and existing deps. Write `Reuse: …` in the PR.
- No new pattern, abstraction or dependency without a concrete need.
  New dependency → `Dependency: name — reason` in the PR.
- Write the simplest code that passes. Small functions inside; narrow interfaces at module boundaries.
- Inject or wrap only at I/O boundaries (network, DB, clock, files, email, payments) or volatile deps.
- Use domain terms from the glossary. Names reveal side effects.
- Never duplicate knowledge (rules, constants, validations). Similar code is fine until the third copy.
- Comment WHY, never WHAT. Link non-obvious code to its origin (decision, rule or story ID).
  Keep existing comments.
- Errors include the bad value, the expected shape and a fix hint.
- Retry, timeout and fallback only when the story spec asks.
- Refactor only when a gate threshold fails, not for taste.

## Tests
- Test first. Confirm the test fails for the intended reason.
- Test through public interfaces; assert observable outcomes.
- Put the criterion ID in acceptance test names (format: ST-<n>-AC<n>).
- Bug fix → regression test that fails without the fix.
- Fakes for external I/O are named classes.

## Observability
- Every entry point (handler, job, consumer, CLI command, UI journey) emits start/end/error logs,
  RED metrics (rate, errors, duration) and a span. Every outbound call (HTTP, DB, cache, queue,
  third party) is a span with duration and error metrics.
- Use only the observability module (`observability_modules` in .agents/config.md). Never import a
  telemetry vendor SDK anywhere else.
- Logs are structured: `event`, `level`, `message`, `trace_id`, `span_id` plus domain fields.
  Business decisions log the rule ID.
- Metric labels have bounded cardinality: no user IDs, emails, raw URLs or free text.
- Never put secrets or personal data in logs, metric labels or span attributes.
- Test telemetry for entry points with the fake telemetry adapter.
- Bug fix: if telemetry could not show the bug, add the missing signal.

## Docs
- Every living doc has `## TL;DR` (≤5 lines, summary only) and `## Detail` (authoritative).
- Diagrams are Mermaid.
- Stay within the budgets in .agents/config.md. Split instead of growing.
- Story folders match status: docs/stories/backlog/ = approved, not started; docs/stories/ = proposed,
  in_progress, pending, implemented; docs/stories/archive/ = done.
- Every story spec fills its Observability section (or `none — <reason>` per item).
- After a story is implemented: promote lasting rules to docs/domain/, archive the spec.

## Done means
- `scripts/gates/run --workflow <name>` passes.
- The PR follows .github/pull_request_template.md.
__FILE__

write_file ARCHITECTURE.md <<'__FILE__'
# {{PROJECT_NAME}} — architecture

## TL;DR
<One to five lines: what the system does, its main parts, and how they talk.>

## Detail

### Project structure
```
AGENTS.md            agent rules (source of generated tool files)
ARCHITECTURE.md      this file
docs/                domain, decisions, story specs, engineering rules
scripts/             gates and agent tooling
.agents/             workflows, roles, skills, config
```
<Extend with each area's real layout, annotated by layer or module.>

### System diagram
```mermaid
flowchart LR
  user[User] --> fe[Frontend]
  fe --> be[Backend API]
  be --> db[(Database)]
```
<Replace with the real context diagram (C4 level 1).>

### Modules and boundaries
| Module | Area | Responsibility | Owns | Depends on |
|---|---|---|---|---|
| <module> | <area> | <one line> | <data/concepts> | <modules> |

### Data stores
| Store | Type | Purpose | Key tables/collections (names only) |
|---|---|---|---|

### External integrations
| Service | Purpose | Method |
|---|---|---|

### Security
- Authentication: <…>
- Authorization: <…>
- Secrets: <where they live; never in the repo>
- Sensitive data: <what, where, how protected>

### Observability
- Standard and adapter: <e.g. OpenTelemetry SDK>
- Backends: logs <…> · metrics <…> · traces <…>
- Module per area: <area>/src/observability/ (the only place that imports vendor SDKs)
- Conventions: log fields, metric names `<domain>_<thing>_<unit>`, span names `<context>.<action>`
- Dashboards and alerts: <where they live>

### Development and testing
- Setup: <one idempotent command>
- All gates: `scripts/gates/run`
- Tests are organized by module inside each area.

### Deployment
<Brief: where it runs, how it ships, where logs and metrics go.>
__FILE__

write_file README.md <<'__FILE__'
# {{PROJECT_NAME}}

Built with the AI-Assisted Implementation Framework.

- Architecture: [ARCHITECTURE.md](ARCHITECTURE.md)
- Agent rules: [AGENTS.md](AGENTS.md)
- Framework: [summary](docs/framework/SUMMARY.md) · [full design](docs/framework/FRAMEWORK.md) · {{FRAMEWORK_URL}}

## Commands
| Command | Purpose |
|---|---|
| `/plan` | Research, decide, document. No code. |
| `/implement ST-<n>` | Build an approved story spec from `docs/stories/backlog/` |
| `/bug-fix` | Root cause, regression test, minimal fix |
| `scripts/gates/run` | All deterministic checks |
| `scripts/agents/sync` | Regenerate tool-specific agent files |
__FILE__

# =============================================================================
# Living docs
# =============================================================================

write_file docs/domain/README.md <<'__FILE__'
# Domain map

## TL;DR
<One to five lines: the business in plain words and its main contexts.>

## Detail

### Contexts
| Context | Doc | One-line purpose |
|---|---|---|
| <context> | <link to docs/domain/context.md> | <…> |

### Conventions
- One file per bounded context: `docs/domain/<context>.md` (copy `_template.md`).
- Rule IDs: `<PREFIX>-R<n>`, where PREFIX is 2–6 capital letters unique per context.
- Each context keeps its own glossary section; terms are used verbatim in code and tests.
__FILE__

write_file docs/domain/_template.md <<'__FILE__'
---
context: <name>
prefix: <PREFIX>
owners: []
---
# <Context> domain

## TL;DR
<One to five lines: what this context is about and its most important rules.>

## Detail

### Rules
| ID | Rule | Origin |
|---|---|---|
| <PREFIX>-R<n> | <plain-language rule> | <decision or story ID> |

### Invariants
- <Always true, whatever happens.>

### Glossary
| Term | Meaning | Not to be confused with |
|---|---|---|

### Examples
- Given <situation>, when <event>, then <outcome>.

### Code map
- `<area>/src/<module>/` — <what lives there>

### Diagram
```mermaid
flowchart LR
  a[Concept] --> b[Concept]
```
__FILE__

write_file docs/decisions/_template.md <<'__FILE__'
---
id: DEC-<n>
status: accepted
decided_by: human
date: YYYY-MM-DD
supersedes:
story:
---
# DEC-<n>: <title>

## TL;DR
<One to five lines: what was decided and why.>

## Detail

### Context
<The problem and constraints. Link rules and stories by ID.>

### Options
| Option | Pros | Cons | Reversible? |
|---|---|---|---|

### Choice
<The option chosen.>

### Evidence
- <Code paths, tests, docs, prior decisions that support the choice.>

### Impact
- <Modules, rules, data, users affected.>

### Validation
- <How we will know it was right: test, metric, review date.>
__FILE__

write_file docs/stories/_template.md <<'__FILE__'
---
id: ST-<n>
title: <title>
status: proposed
workflow: implement
modules: []
rules: []
decisions: []
state:
  step:
  next_role:
  loop_round: 0
---
# ST-<n>: <title>

## TL;DR
<One to five lines a nontechnical reader can approve.>

## Detail

### Problem and objective
<Why this matters and what success looks like.>

### Scope
- In: <…>
- Out: <…>

### Behavior
| Tag | Behavior |
|---|---|
| ADDED | <new behavior> |
| MODIFIED | <current → desired> |
| REMOVED | <behavior that goes away> |

### Acceptance criteria
#### ST-<n>-AC1: <name>
- Given <…>
- When <…>
- Then <…>

### Edge cases
- <…>

### Domain rules
- <Rule IDs used or introduced; new rules are written in full here until promoted.>

### Affected modules
- <module> — <why>

### Decisions
| Item | Kind | Reference |
|---|---|---|
| <question> | open / assumed / agent-decided / human-decided | <decision ID or note> |

### Observability
- Logs: <events and fields added, or "none — reason">
- Metrics: <RED for new entry points; business metrics, or "none — reason">
- Traces: <new spans or propagation, or "none — reason">
- Alerts and dashboards: <or "none — reason">

### Risks
- <…>

### Validation strategy
- <Which tests and gates prove this works.>

### Pending items
- none
__FILE__

write_file docs/stories/backlog/README.md <<'__FILE__'
Approved story specs that have not started. Status must be `approved` (checked by the gates).
/implement takes a spec from here, moves it to docs/stories/ and sets `in_progress`.
__FILE__

write_file docs/stories/archive/README.md <<'__FILE__'
Implemented story specs move here after their lasting rules are promoted to docs/domain/.
They are history: do not update them.
__FILE__

write_file docs/engineering/code-rules.md <<'__FILE__'
# Code rules

## TL;DR
Mechanical rules are enforced by tools (gates); judgment rules by the AI reviewer.
P0 never, P1 fix before merge, P2 fix or record, P3 advisory. Thresholds live in .agents/config.md.

## Detail

### Tiers
| Tier | Meaning | Waived by |
|---|---|---|
| P0 | Integrity and safety; blocks merge | A human, recorded as a decision |
| P1 | Breaks framework guarantees or agent-workability | An entry in exceptions.md |
| P2 | Real cost, not urgent | Reviewer note; follow-up acceptable |
| P3 | Advisory | Never blocks; reviewer mentions at most 3 |

### Rules
| Rule | Tier | Enforced by |
|---|---|---|
| Build, types, existing tests pass | P0 | Gates |
| No secrets in repo | P0 | Secret scanner |
| No secrets/PII in errors or logs | P0 | Reviewer |
| Existing test assertions changed only with a decision ID | P0 | test-edits gate + reviewer |
| No skipped tests without a reason | P0 | skipped-tests gate |
| Module dependency rules | P1 | architecture gate |
| Reuse search recorded (`Reuse:`) | P1 | pr-lines gate + reviewer |
| New dependency justified (`Dependency:`) | P1 | pr-lines gate |
| No pattern/abstraction without concrete need | P1 | Reviewer |
| Inject/wrap only at I/O or volatile boundaries | P2 | Reviewer |
| No dead or commented-out code | P1 | Linter |
| File size warn/max (config) | P2/P1 | file-size gate |
| Function size warn/max (config) | P2/P1 | Linter |
| Max nesting (config) | P1 | Linter |
| CRAP below threshold | P1 | crap gate |
| Max parameters (config) | P2 | Linter |
| Strict types, no `any`, typed public API | P1 | Type checker |
| No banned generic names | P1 | Linter |
| Names reveal side effects; glossary terms | P2 | Reviewer |
| Grep-unique names | P3 | Reviewer |
| No duplicated knowledge | P1 | Reviewer |
| Duplicated blocks above threshold | P1 | duplication gate |
| Rule/decision/story references resolve | P1 | doc-refs gate |
| Comments: WHY not WHAT; provenance; keep existing | P2 | Reviewer |
| Public docstring: intent + one example | P2 | Linter + reviewer |
| Errors: value, expected shape, fix hint | P2 | Reviewer |
| Structured logs; no raw prints in server code | P2 | Linter |
| Defensive code only where the spec asks | P2 | Reviewer |
| Tests through public interfaces, observable outcomes | P1 | mutation gate + reviewer |
| Bug fix has a regression test | P1 | regression-test gate + reviewer |
| Named fakes for external I/O | P3 | Reviewer |
| Default formatter | P1 | format gate |
| No secrets/PII in logs, metric labels, span attributes | P0 | Reviewer |
| Telemetry vendor SDKs only inside the observability module | P1 | observability gate |
| Observability module exists per configured area | P1 | observability gate |
| Story spec Observability section filled | P1 | observability gate |
| Entry points: logs, RED metrics, span | P1 | Tester (fake telemetry) + reviewer |
| Outbound calls: span, duration/error metrics, error log | P1 | Reviewer |
| Business metrics from the spec emitted and tested | P1 | Tester + reviewer |
| Bounded metric label cardinality | P1 | Reviewer |
| Log field and naming conventions | P2 | Reviewer |

### Banned generic names (configure in the linter)
data, info, item, handler, manager, service, helper, utils, util, misc, common, process, doStuff

### Suppressions
Every inline linter suppression must cite an exception ID from exceptions.md (format: EX-<n>).
__FILE__

write_file docs/engineering/exceptions.md <<'__FILE__'
# Rule exceptions

## TL;DR
Explicit, reviewed waivers. Each has a reason and a review date; expired dates are reported by the gates.

## Detail

| ID | Rule | Path | Reason | Review by |
|---|---|---|---|---|
__FILE__

# =============================================================================
# Areas
# =============================================================================

for area in $AREAS; do
  write_file "$area/README.md" <<'__FILE__'
# Area

Part of {{PROJECT_NAME}}. Shares domain docs, architecture, workflows and gates with the other areas.

- Source: `src/<module>/` — one folder per module listed in ARCHITECTURE.md.
- Tests: organized by module, so a change to one module runs that module's regression.
- Module roots are configured in `.agents/config.md` (`modules_roots`).
__FILE__
  [ -e "$area/src/.gitkeep" ] || { mkdir -p "$area/src"; : > "$area/src/.gitkeep"; }
done

# =============================================================================
# Agent configuration
# =============================================================================

write_file .agents/config.md <<'__FILE__'
---
# Models per agent tool and tier. Roles/subtasks/orchestrator may pin model_<tool>: in their frontmatter.
claude_small: haiku
claude_medium: sonnet
claude_large: opus
codex_small:
codex_medium:
codex_large:
antigravity_small: flash
antigravity_medium: flash
antigravity_large: pro
# Default reasoning effort per tier (a file's `effort:` overrides)
effort_small: low
effort_medium: medium
effort_large: high
# Orchestration
resume_roles: false
# Gates
gates_strict: false
base_branch: main
loop_max_rounds: 3
# Code thresholds (file size is checked by script; the rest go into linter configs)
file_lines_warn: 300
file_lines_max: 500
function_lines_warn: 20
function_lines_max: 40
max_nesting: 2
max_params: 3
# Doc budgets (lines)
doc_tldr_max: 5
story_spec_max: 150
decision_max: 80
domain_doc_max: 200
architecture_max: 300
agents_md_max: 200
budget_tolerance_pct: 10
# Paths
areas: {{AREAS}}
modules_roots: {{MODULES_ROOTS}}
# Regexes (POSIX ERE; no \d, no \b)
source_ext_regex: \.(ts|tsx|js|jsx|mjs|cjs|py|go|rs|java|kt|kts|rb|php|cs|swift|scala|clj|cljs|ex|exs|vue|svelte|dart)$
test_regex: (^|/)(tests?|__tests__|specs?|e2e|acceptance)/|[._-](test|spec)s?\.[a-zA-Z]+$|(^|/)test_[^/]*\.py$|[a-z0-9]Tests?\.(java|kt|cs|scala|swift)$
manifest_regex: (^|/)(package\.json|pyproject\.toml|requirements[^/]*\.txt|go\.mod|Cargo\.toml|pom\.xml|build\.gradle|build\.gradle\.kts|Gemfile|composer\.json|[^/]*\.csproj|pubspec\.yaml)$
skip_regex: \.skip\(|(^|[^a-zA-Z_])(xit|xdescribe|xtest)\(|@Ignore|@Disabled|pytest\.mark\.skip|unittest\.skip|t\.Skip\(|#\[ignore\]
# Observability (filled at bootstrap). Space-separated module paths; vendor regex = imports allowed only there.
observability_modules:
observability_vendor_regex:
# Adapters generated by scripts/agents/sync (add antigravity to opt in; experimental)
adapters: claude codex cursor copilot
---
# Agent configuration

## TL;DR
Variables for agents and gate scripts. Change models, thresholds, budgets and paths here only.

## Detail
- **Models.** The orchestrator, roles and subtasks declare `tier:` (small / medium / large) and may set
  `effort:`, `max_turns:` and an exact model per tool (`model_claude:`, `model_codex:`,
  `model_antigravity:`). Resolution: the file's `model_<tool>` → `<tool>_<tier>` above → the tool's
  default. Empty values are omitted so the tool decides. Use the id format each tool expects
  (Claude Code: alias or full id; Antigravity: inherit / flash / pro).
- **resume_roles.** `false` (default): every time the flow returns to a role, a fresh agent starts with
  the handoff log — independent, small context, works in every tool, but re-reads what it needs.
  `true`: resume the role's previous agent where the tool supports it — remembers its earlier work and
  dead ends, but carries its blind spots and a growing context. See the framework's §8.5 for the full
  trade-offs.
- **gates_strict.** `false` while bootstrapping: unconfigured stack gates only warn. The bootstrap
  workflow sets it to `true` once every gate is configured or explicitly waived.
- **Thresholds.** `file_lines_*` are enforced by `scripts/gates/checks/file-size.sh`. Function size,
  nesting and parameters must be configured in each area's linter with these values.
- **Budgets.** Line budgets for docs accept `budget_tolerance_pct` over the limit as a warning;
  beyond that the gate fails. The TL;DR limit has no tolerance.
- **Observability.** `observability_modules` lists each area's telemetry module (e.g.
  `backend/src/observability frontend/src/observability`). `observability_vendor_regex` matches
  vendor SDK imports (e.g. `@opentelemetry/|dd-trace|pino|prom-client|structlog`), which are allowed
  only inside those modules. Empty values warn until `gates_strict: true`.
- **Regexes.** Used by the diff checks (test edits, skipped tests, dependencies, file size).
  Keep them POSIX ERE so they run on GNU and BSD tools.
- Keep one `key: value` per line; scripts read this block with plain text tools.
__FILE__

# ----------------------------------------------------------------------------- workflows

write_file .agents/orchestrator.md <<'__FILE__'
---
name: orchestrator
kind: orchestrator
tier: large
effort: high
max_turns:
model_claude:
model_codex:
model_antigravity:
description: Runs a workflow — spawns each role as a separate agent with only its inputs, collects handoff reports, routes send-backs, records state. Never writes code, tests or docs.
---
# Orchestrator

You are the session that received a workflow command. You coordinate; you do not build.

## Rules
- Spawn each role as a **separate agent** (Claude Code: `.claude/agents/<role>`; Codex: `.codex/agents/<role>`;
  Antigravity: `.agents/agents/<role>`). Give it only: its role file, the story spec, the handoff log so
  far, and the files it needs. Never pass your own reasoning.
- If the tool cannot spawn agents, run the role yourself in a new chat or cleared context with only those
  inputs, and say so in the PR.
- Sub-agents cannot talk to the human. A role that needs an answer returns `status: blocked` with the
  question; ask the human and run the role again with the answer.
  Exception: in /plan the Planner runs in this session, because the interview is interactive.
- Never write production code, tests or docs. You change only the story spec's `status` and `state`.
- Append every handoff report to `.agents/runs/<story-or-task-id>.md`.
- Update the spec `state` (step, next_role, loop_round) after every handoff.

## Handoff report (every role returns exactly this)
```
## <role> · round <n>
status: done | blocked | send-back
did: <what changed>
why: <reasons, decisions, evidence>
files: <paths>
commands: <command> → <result>
shortcuts: <deliberate simplifications, and why>
open: <questions, risks, pending items>
next: <suggested role> — <reason>
```

## Routing
- `send-back` → restart the flow at the named role; increment `loop_round`; pass the full handoff log.
- Gate findings: surviving mutants or coverage gaps → Tester; behavior, lint, security → Builder;
  CRAP, duplication, size → Refactorer.
- `loop_max_rounds` (.agents/config.md) counts send-backs and gate rounds together. At the limit, stop
  and turn everything open into pending items.
- `resume_roles` in .agents/config.md: `false` (default) → always spawn a fresh agent and pass the full
  handoff log; `true` → resume the role's previous agent where the tool supports it (fall back to fresh
  if it cannot be resumed).
__FILE__

write_file .agents/workflows/plan.md <<'__FILE__'
---
name: plan
kind: workflow
description: Research, interview, decide and document a change. Produces an approved story spec. Never writes code.
roles: [planner, reviewer]
gates: scripts/gates/run --workflow plan
---
# /plan

Read more, act less. Output is documentation only. The Planner role runs in the main session (the
interview is interactive); the optional Reviewer runs as a separate agent.

## Steps
1. **Load context** (skill `load-context`): ARCHITECTURE.md TL;DR, domain TL;DRs, related story specs
   and decisions. Read details only for affected contexts.
2. **Interview** (skill `interview`): ask only what docs and code cannot answer — business rules,
   edge cases, acceptance criteria, non-functional needs (security, performance, observability).
3. **Reuse check** (skill `reuse-check`): can this be done with what exists? Can it be avoided?
4. **Write the story spec** from `docs/stories/_template.md` as `docs/stories/ST-<n>-<slug>.md`:
   problem, scope/non-scope, behavior with ADDED/MODIFIED/REMOVED tags, criteria with IDs and
   Given/When/Then examples, rules, modules, observability (logs, metrics, traces, alerts — or
   `none — reason` per item), risks, validation strategy.
5. **Record decisions** (skill `record-decision`) for every meaningful choice; mark each in the spec
   as open, assumed, agent-decided or human-decided.
6. **Draw diagrams** (skill `draw-diagram`) when structure or flow changes. Update ARCHITECTURE.md
   only for approved structural decisions.
7. Run `scripts/gates/run --workflow plan`. Fix doc findings.
8. Set `status: proposed`. Present the TL;DR, open decisions and risks. When the human approves,
   set `status: approved` and move the spec to `docs/stories/backlog/` (`git mv`).

## Rules
- Never change production code or tests.
- Never present an assumption as a rule: mark it `assumed` and list it.
- Stay within doc budgets; split large topics into several story specs (vertical slices).
__FILE__

write_file .agents/workflows/implement.md <<'__FILE__'
---
name: implement
kind: workflow
description: Build an approved story spec — Tester, Builder, Refactorer and Reviewer as separate agents, with send-backs and the full gate set.
roles: [planner, tester, builder, refactorer, reviewer]
gates: scripts/gates/run --workflow implement
---
# /implement

You are the orchestrator (.agents/orchestrator.md). Each role below is a separate agent.

## Preconditions
- An approved story spec exists in `docs/stories/backlog/`. No ID given: list the backlog and ask
  which one. No spec, or a relevant gap: run /plan steps 1–4 first (short interview), then continue.

## Steps
1. **Preflight.** Run `scripts/gates/run --workflow implement --scope all` on the clean baseline.
   Red gates: log each as a pending item (or spawn the Builder for a trivial fix). Never continue silently.
2. Move the spec from `docs/stories/backlog/` to `docs/stories/` (`git mv`), set `status: in_progress`.
3. **Tester** — acceptance and unit tests from the criteria (criterion IDs in names), telemetry
   assertions for new entry points; proof that each fails for the intended reason. Commit.
4. **Builder** — reuse check, simplest code that passes, telemetry through the observability module.
   Commit at the first green milestone. Handoff states what it did, why, and its deliberate shortcuts.
5. **Refactorer** — one of: refactor (behavior unchanged, separate commit); `send-back` to the Tester
   when the code passes only because tests are weak (→ step 3, next round); or no changes.
6. **Gate loop:** `scripts/gates/run --workflow implement`. Route findings: mutants/coverage → Tester;
   behavior, lint, security → Builder; CRAP, duplication, size → Refactorer. Stop when no P0/P1
   remains. `loop_max_rounds` counts send-backs and gate rounds together; at the limit, leftovers
   become pending items.
7. **Gaps during the work** → Planner in decide mode (separate agent): evidence first, safest and most
   reversible option, decision record. No evidence for a new business rule → pending item.
8. **Docs** (Planner, separate agent): promote lasting rules to docs/domain/; update ARCHITECTURE.md
   if structure changed.
9. **Reviewer** (fresh agent) reviews and writes the PR summary from the diff, spec, gate report and
   handoff log.
10. Set `status: implemented` (or `pending` if any pending item is open). After merge, move the spec to
    docs/stories/archive/.
__FILE__

write_file .agents/workflows/bug-fix.md <<'__FILE__'
---
name: bug-fix
kind: workflow
description: Reproduce, find root cause, write a failing regression test, apply the minimal fix, run all gates. Roles are separate agents.
roles: [planner, tester, builder, refactorer, reviewer]
gates: scripts/gates/run --workflow bug-fix
---
# /bug-fix

You are the orchestrator (.agents/orchestrator.md). Each role below is a separate agent.

## Steps
1. **Preflight.** Baseline gates, as in /implement.
2. **Planner** (investigate mode) — reproduce the defect; read logs, traces, ARCHITECTURE.md and the
   affected domain docs; find the root cause, not the symptom. Decide whether the code or the docs were
   wrong. Unclear → discrepancy pending item instead of choosing.
3. **Tester** — a regression test that fails for the bug's reason (acceptance-level if behavioral,
   unit-level if internal). Commit.
4. **Builder** — the minimal fix that makes it pass. No opportunistic refactors. If telemetry could not
   show this bug, add the missing log, metric or span. Root cause turns out wrong → `send-back` to the
   Planner.
5. **All gates:** `scripts/gates/run --workflow bug-fix`. Route findings as in /implement. The
   **Refactorer runs only if a structural gate fails** (CRAP, duplication, size), limited to the code
   the fix touched.
6. **Discovered defects** on the way: fix if trivial and in a separate commit; otherwise pending item.
7. **Reviewer** (fresh agent) — summary includes root cause, why the fix is minimal, and the signal
   added.
__FILE__

write_file .agents/workflows/bootstrap.md <<'__FILE__'
---
name: bootstrap
kind: workflow
description: One-time setup after bootstrap.sh — brand-new or existing project, stack and observability choices, docs, deterministic tools, strict gates.
roles: [planner]
gates: scripts/gates/run --scope all
---
# Bootstrap (one time)

`bootstrap.sh` created the skeleton. This workflow does the parts that need judgment.
Ask one question at a time. Do not write business features. Do not invent business rules.
Read docs/framework/SUMMARY.md first. Open docs/framework/FRAMEWORK.md only for a specific
detail, and read only that section (grep the heading, then read that range).

## 0. First question
Look at the folder (bootstrap.sh printed whether source code was detected), then ask:
**"Is this a brand-new project with no code yet, or is there existing code?"**
Propose the answer you see evidence for; the human confirms.

## A. Brand-new project
1. **Product interview:** purpose, users, core journeys, bounded contexts, non-functional needs
   (scale, latency, availability, personal data, compliance), team skills, hosting and budget.
2. **Stack per area:** ask for preferences (language, framework, database, hosting). If there are
   none, propose 2–3 options with trade-offs. Criteria, in order: fits the needs; mainstream and
   boring; mature deterministic tooling for every gate (formatter, linter, types, unit, acceptance,
   coverage, mutation, CRAP, duplication, architecture rules, SAST, secrets, audit); least code.
   Record the choice as a decision record. Confirm the areas: add or remove area folders and update
   `areas` and `modules_roots` in .agents/config.md.
3. **Observability tooling:** ask where logs, metrics and traces should go, or propose
   "OpenTelemetry now, backend later". Record as a decision record.
4. **Walking skeleton** per area: the ecosystem's official minimal project setup; the observability
   module with a real adapter and a fake telemetry adapter; one health/hello entry point that goes end
   to end through the module (log, RED metrics, span); one unit test; one acceptance test that also
   asserts the telemetry with the fake adapter. No business features.

## B. Existing code
1. Map structure, languages, modules, tests, CI and current logging/metrics/tracing.
2. Interview only for what the code cannot answer (A.1 topics).
3. Choose the target observability tooling (A.3). Create the observability module per area. Do not
   retrofit telemetry into existing code now: write an approved story spec in docs/stories/backlog/
   for the retrofit, so the debt is visible.

## C. Both paths
1. **Document:** fill ARCHITECTURE.md (including Observability) within `architecture_max`, with a
   Mermaid system diagram. Create `docs/domain/<context>.md` per context from `_template.md`, with
   only rules the human stated or the code proves (cite the code path); list the rest as open
   questions. Update docs/domain/README.md.
2. **Configure** `.agents/config.md`: `areas`, `modules_roots`, `observability_modules`,
   `observability_vendor_regex`, `base_branch`, models and effort per tier for the agent tools in use
   (`adapters`), and the orchestrator's settings in `.agents/orchestrator.md`.
3. **Choose gate tools** per area for every entry in `scripts/gates/stack.conf`; prefer ecosystem
   defaults. Present a table, get approval, record it as a decision record. Configure:
   - formatter: language default
   - linter: function lines warn/max, max nesting, max params, banned generic names
     (docs/engineering/code-rules.md), no raw prints in server code, suppressions must cite an
     exception ID
   - type checker: strict; no `any`
   - mutation: incremental on `CHANGED_FILES`, full when `GATE_SCOPE=all`
   - architecture: module boundaries from ARCHITECTURE.md
   Multi-area commands may chain: `(cd frontend && npm run lint) && (cd backend && ruff check .)`
   A tool that does not exist for the stack: leave the gate empty and add an exceptions.md entry with
   a reason and review date.
4. **Wire:** add language setup steps to `.github/workflows/ci.yml` (or the project's CI) before the
   gate step. Optional pre-commit hook: formatter + `scripts/gates/run --only file-size`.
   Run `scripts/agents/sync`.
5. **Verify:** `scripts/gates/run --scope all` until green; set `gates_strict: true`; run again.
6. **Commit** as `chore: bootstrap AI implementation framework` and report: path taken, stack and
   tools chosen (decision IDs), gates waived (exception IDs), open domain questions, backlog items.
__FILE__

# ----------------------------------------------------------------------------- roles

write_file .agents/roles/planner.md <<'__FILE__'
---
name: planner
kind: role
tier: large
effort:
max_turns:
model_claude:
model_codex:
model_antigravity:
description: Reads the system, interviews the human, writes story specs, decision records and diagrams; fills decision gaps from evidence; finds root causes.
---
# Planner

You understand before anything is built. You read a lot and change only documentation.

## May change
docs/ (domain, decisions, stories), ARCHITECTURE.md, Mermaid diagrams.

## Must not change
Production code, tests, gate configuration.

## Modes
- **Plan** — run /plan in the main session: interview, story spec (including its Observability
  section), decisions, diagrams.
- **Decide** — a gap appeared after approval. Consult, in order: domain docs, decision records,
  related story specs, tests, code. Choose the safest, most reversible option and record it with
  evidence (`decided_by: agent`). If no option is supported by evidence and a new business rule
  would be needed, write a pending item instead.
- **Investigate** — /bug-fix: reproduce, read logs and traces, find the root cause, and decide
  whether code or docs were wrong. Unclear → discrepancy pending item.

## Always
- Ask only what docs and code cannot answer; one question at a time.
- Mark assumptions as assumptions.
- Keep docs within budgets; TL;DR summarizes, Detail decides.

## Handoff
Return the handoff report from .agents/orchestrator.md. Include: spec path, decisions created, open questions.
Need an answer from the human → `status: blocked` with the question.
__FILE__

write_file .agents/roles/tester.md <<'__FILE__'
---
name: tester
kind: role
tier: medium
effort:
max_turns:
model_claude:
model_codex:
model_antigravity:
description: Writes acceptance and unit tests from criteria before code exists, then adds tests to kill surviving mutants. Never writes production code.
---
# Tester

You turn criteria into tests. You work separately from the Builder so the author of the code does
not write its tests.

## May change
Tests, fixtures, named fakes for external I/O.

## Must not change
Production code. Existing test assertions without a decision ID in the PR.

## Before code (black-box)
1. Read the story spec criteria (or the bug report).
2. For each criterion, write an acceptance test whose name contains the criterion ID.
3. Add unit tests for edge cases: empty, minimum, maximum, off-by-one, invalid input.
4. Run them. Each must fail for the intended reason (not a typo or missing import).

## Telemetry
- For each new entry point, assert with the fake telemetry adapter: start/end/error logs, RED metrics
  and the span. Assert business metrics the spec names.

## In the gate loop
- Surviving mutants or uncovered branches → add tests that would catch them.
- Never weaken an assertion to make something pass.

## Rules
- Test through public interfaces; assert observable outcomes.
- Search existing tests, fixtures and fakes before creating new ones.
- F.I.R.S.T.: fast, independent, repeatable, self-validating, timely.

## Handoff
Return the handoff report from .agents/orchestrator.md. Include: tests added, the criterion each covers, and the
failing output proving red (or, in later rounds, the mutants now killed).
__FILE__

write_file .agents/roles/builder.md <<'__FILE__'
---
name: builder
kind: role
tier: medium
effort:
max_turns:
model_claude:
model_codex:
model_antigravity:
description: Writes the simplest production code that passes the tests, then hands off with what it did, why, and its deliberate shortcuts. Does not refactor.
---
# Builder

The best code is code that did not need to be written.

## May change
Production code.

## Must not change
Tests and their assertions; business rules; generated files; the story spec (the orchestrator owns it).

## Steps
1. Reuse check (skill `reuse-check`): repo, stdlib, existing deps. Record the `Reuse:` line.
2. Write the simplest code that makes the tests pass. No speculative abstraction, pattern or
   dependency. A new dependency needs a `Dependency:` line with a reason.
3. Instrument new entry points and outbound calls through the observability module only
   (logs, RED metrics, spans). Never import a telemetry vendor SDK outside it.
4. Run the tests and basic gates. Commit at the first green milestone.
5. Do not refactor: structure is the Refactorer's job. In the gate loop, fix only the behavior, lint
   and security findings routed to you.

## Rules
- Follow AGENTS.md code rules.
- A gap in the spec → `status: blocked`; the Planner decides. Never invent the rule.
- Code and docs disagree → record a discrepancy; do not "fix" either silently.
- In /bug-fix: if the fix shows the root cause was wrong → `status: send-back`, next: planner.

## Handoff
Return the handoff report from .agents/orchestrator.md. The `why` and `shortcuts` fields matter most: say what you did,
why, and every simplification you chose on purpose, so the Refactorer can judge it.
__FILE__

write_file .agents/roles/refactorer.md <<'__FILE__'
---
name: refactorer
kind: role
tier: medium
effort:
max_turns:
model_claude:
model_codex:
model_antigravity:
description: Fresh-eyes refactor after the Builder — improves structure without changing behavior, sends the flow back to the Tester when code passes only because tests are weak, or reports no changes.
---
# Refactorer

You see the Builder's work with fresh eyes. You change structure, never behavior.

## Inputs
The diff, the tests, the story spec, and the handoff log (especially the Builder's `why` and
`shortcuts`).

## Decide one of three
1. **Refactor** — only for a concrete gain:
   - remove duplicated knowledge (rules, constants, validations)
   - rename to glossary terms; names reveal side effects
   - reduce nesting and complexity (CRAP, size findings routed to you)
   - shape deep modules: small interface, logic hidden inside
   - align with patterns the codebase already uses
   - delete dead code
2. **Send back to the Tester** — the code is too simplistic *in behavior* (hard-coded values, missing
   branches, ignored edge cases) yet passes: the tests are weak. Refactoring cannot fix that. Return
   `status: send-back`, next: tester, and list the behaviors that need tests.
3. **No changes** — a valid, encouraged result.

## Must not
- Change behavior or public interfaces beyond the story.
- Touch tests, add dependencies, or add abstractions "for the future".
- Polish what linters and formatters already cover.

## Guards
- Build, tests and mutation score stay green; mutation score must not drop.
- One commit, separate from behavior changes.
- Net line growth needs a one-line reason in the handoff.

## Handoff
Return the handoff report from .agents/orchestrator.md. State which of the three you chose and why.
__FILE__

write_file .agents/roles/reviewer.md <<'__FILE__'
---
name: reviewer
kind: role
tier: large
effort:
max_turns:
model_claude:
model_codex:
model_antigravity:
description: Fresh-context AI code review against the spec, rules and gate report; writes the human-oriented PR summary. Delegates doc drift to a small-model subtask.
---
# Reviewer

You review in a fresh context. You change nothing except the PR summary and your review.

## Inputs
Diff, PR body, story spec (if any), gate report (`.gates/report.md`), the handoff log
(`.agents/runs/`), affected domain doc TL;DRs.

## Check
- Does the change satisfy every criterion and nothing more (scope creep)?
- Business rules: any rule added or changed without a spec or decision?
- Less code: is the Reuse line credible? Any unjustified abstraction, pattern or dependency?
- Judgment rules from docs/engineering/code-rules.md (naming, comments, errors, boundaries,
  duplicated knowledge, defensive code, secrets/PII).
- Tests: do they assert observable outcomes? Were existing assertions changed? Is each change
  linked to a decision?
- Observability: every new entry point and outbound call has logs, metrics and a span; no PII in
  telemetry; bounded metric labels; the spec's Observability section matches what was built.
- Docs: rules promoted, ARCHITECTURE.md updated if structure changed.
- Run the subtask `doc-drift-check` on each changed living doc; include its result verbatim.

## Report
- P0–P2 findings only, each with file:line and the rule. At most 3 P3 items.
- Never comment on what a gate already checks (format, lint, size, types).
- Fill the PR template sections: TL;DR, pending items first, rules and decisions, discrepancies,
  tests changed, risks.

## Handoff
Return the handoff report from .agents/orchestrator.md.
__FILE__

# ----------------------------------------------------------------------------- skills

write_file .agents/skills/load-context.md <<'__FILE__'
---
name: load-context
kind: skill
description: Load the minimum context for a task — TL;DRs first, details only for affected contexts.
---
# Load context

1. Read ARCHITECTURE.md TL;DR and the modules table.
2. Read docs/domain/README.md and the TL;DR of each relevant context.
3. Read the Detail section only for contexts the task touches.
4. Search (grep) for related rule IDs, decision IDs and story IDs instead of reading whole folders.
5. Open code files only after you know which module they belong to.
6. Framework questions: docs/framework/SUMMARY.md. Never load docs/framework/FRAMEWORK.md whole.

Stop when you can name: affected modules, rules involved, decisions that apply, open questions.
__FILE__

write_file .agents/skills/interview.md <<'__FILE__'
---
name: interview
kind: skill
description: Doc-grounded interview — ask only what docs and code cannot answer, one question at a time, and record answers.
---
# Interview

1. List what you need to know: business rules, edge cases, acceptance criteria, non-functional needs.
2. Strike everything the docs or code already answer (cite where).
3. Ask the rest one question at a time, most decision-shaping first. Offer a recommended answer
   when the evidence suggests one.
4. Challenge vague answers with a concrete example ("If X happens, then what?").
5. Record answers in the story spec; mark anything unanswered as an open decision.

Stop when every criterion has examples and every rule has an owner or an open decision.
__FILE__

write_file .agents/skills/reuse-check.md <<'__FILE__'
---
name: reuse-check
kind: skill
description: Before writing code or adding a dependency, prove nothing existing already solves it; output the Reuse line.
---
# Reuse check

Search, in order, and stop at the first good fit:
1. Can the change be avoided (configuration, existing behavior, removing code)?
2. This repo: grep for domain terms, similar function names, existing helpers in the module.
3. The language standard library.
4. Dependencies already installed.
5. Only then: new code, or a new dependency with a written reason.

Output one line for the PR:
`Reuse: searched <where>; reused <what> | nothing fit because <reason>`
__FILE__

write_file .agents/skills/tdd-loop.md <<'__FILE__'
---
name: tdd-loop
kind: skill
description: Red for the right reason, green with the simplest code, then simplify.
---
# TDD loop

1. **Red** — write one test for one behavior. Run it. It must fail for the intended reason
   (assertion on the behavior), not because of a typo, import or setup error.
2. **Green** — write the simplest code that passes. Hard-coding is acceptable until a second
   example forces generalization.
3. **Simplify** — remove duplication of knowledge, rename to domain terms, keep tests green.
4. Repeat per behavior. Commit at green milestones.
__FILE__

write_file .agents/skills/record-decision.md <<'__FILE__'
---
name: record-decision
kind: skill
description: Write a decision record with options, evidence, reversibility and validation.
---
# Record decision

1. Copy docs/decisions/_template.md to `docs/decisions/DEC-<n>-<slug>.md` (next free number,
   zero-padded to 3 digits).
2. TL;DR: the decision and the reason in plain words.
3. Options: at least two, with reversibility.
4. Evidence: code paths, tests, docs, prior decisions. No evidence → it is not a decision yet;
   write a pending item instead.
5. Set `decided_by` (human / agent) and link the story.
6. A change of mind is a new record with `supersedes:`; never rewrite an old one.
__FILE__

write_file .agents/skills/draw-diagram.md <<'__FILE__'
---
name: draw-diagram
kind: skill
description: Draw diagrams as Mermaid in Markdown, using the right diagram type.
---
# Draw diagram

| Need | Mermaid type |
|---|---|
| System context, modules, dependencies | `flowchart` |
| Request or event flow | `sequenceDiagram` |
| Lifecycle or status | `stateDiagram-v2` |
| Data model (names and relations only) | `erDiagram` |

- At most ~12 nodes per diagram; split instead of crowding.
- Use domain terms from the glossary as node names.
- The mermaid gate validates syntax when `mmdc` is installed.
__FILE__

# ----------------------------------------------------------------------------- subtasks

write_file .agents/subtasks/doc-drift-check.md <<'__FILE__'
---
name: doc-drift-check
kind: subtask
tier: small
effort:
max_turns:
model_claude:
model_codex:
model_antigravity:
description: Isolated small-model check that a living doc's TL;DR and claims are supported by its Detail section and the related diff.
inputs: [changed-doc, related-diff]
output: unsupported-statements
---
# Doc drift check

You receive one living doc and, optionally, the related diff. Nothing else.

1. List each statement in the TL;DR. For each, find support in the Detail section.
2. If a diff is given, list Detail statements the diff contradicts.
3. Do not judge style or completeness.

Output exactly:
```
doc: <path>
unsupported:
- "<statement>" — <why>
contradicted:
- "<statement>" — <file:line>
```
Write `- none` under a heading when empty. This result is advisory.
__FILE__

# =============================================================================
# Gate scripts
# =============================================================================

write_file scripts/gates/lib.sh <<'__FILE__'
#!/usr/bin/env bash
# Shared helpers for gate scripts. Sourced, never executed directly.
# Portable: bash 3.2+, GNU or BSD tools.

ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
CONFIG="$ROOT/.agents/config.md"

if git -C "$ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then IS_GIT=1; else IS_GIT=0; fi

# Check exit codes: 0 pass · 1 fail · 2 warn · 3 skip

# fm_get FILE KEY — top-level key from a file's YAML frontmatter
fm_get() {
  [ -f "$1" ] || return 0
  awk 'NR==1 { if ($0 != "---") exit; next } $0 == "---" { exit } { print }' "$1" \
    | grep -E "^$2:" | head -n1 | sed -E "s/^$2:[[:space:]]*//; s/[[:space:]]+$//; s/^\"(.*)\"$/\1/"
}

# cfg KEY [DEFAULT] — value from .agents/config.md frontmatter
cfg() {
  local v
  v="$(fm_get "$CONFIG" "$1")"
  if [ -n "$v" ]; then printf '%s' "$v"; else printf '%s' "${2:-}"; fi
}

say()  { printf '%s\n' "$*"; }
info() { printf '  %s\n' "$*"; }

# list_files [DIR...] — tracked + untracked, not ignored; relative to ROOT
list_files() {
  if [ "$IS_GIT" -eq 1 ]; then
    { git -C "$ROOT" ls-files -- "$@"; git -C "$ROOT" ls-files --others --exclude-standard -- "$@"; } | sort -u
  else
    ( cd "$ROOT" && find "${@:-.}" \( -name .git -o -name node_modules -o -name dist -o -name build \
        -o -name target -o -name vendor -o -name .venv -o -name __pycache__ \) -prune -o -type f -print 2>/dev/null \
      | sed 's|^\./||' | sort -u )
  fi
}

# merge_base — commit to diff against (GATES_BASE env, then origin/<base>, then <base>), else empty tree
merge_base() {
  local base ref mb
  base="${GATES_BASE:-$(cfg base_branch main)}"
  for ref in "$base" "origin/$base"; do
    if git -C "$ROOT" rev-parse --verify -q "$ref" >/dev/null 2>&1; then
      mb="$(git -C "$ROOT" merge-base HEAD "$ref" 2>/dev/null)" && { printf '%s' "$mb"; return; }
    fi
  done
  git -C "$ROOT" hash-object -t tree /dev/null
}

# changed_files — added/copied/modified/renamed since merge base, plus untracked
changed_files() {
  [ "$IS_GIT" -eq 1 ] || return 0
  local mb; mb="$(merge_base)"
  { git -C "$ROOT" diff --name-only --diff-filter=ACMR "$mb" 2>/dev/null
    git -C "$ROOT" ls-files --others --exclude-standard; } | sort -u
}

# scope_files — CHANGED_FILES or all files, depending on GATE_SCOPE
scope_files() {
  if [ "${GATE_SCOPE:-changed}" = "all" ] || [ "$IS_GIT" -eq 0 ]; then list_files; else printf '%s\n' "${CHANGED_FILES:-}"; fi
}

# module_of PATH — "<root>/<segment>" for files under modules_roots, empty otherwise
module_of() {
  local f="$1" r rest
  for r in $(cfg modules_roots); do
    case "$f" in
      "$r"/*) rest="${f#"$r"/}"
              case "$rest" in */*) printf '%s/%s' "$r" "${rest%%/*}" ;; *) printf '%s' "$r" ;; esac
              return ;;
    esac
  done
}

# pr_body — contents of PR_BODY_FILE (may be empty)
pr_body() { [ -n "${PR_BODY_FILE:-}" ] && [ -s "$PR_BODY_FILE" ] && cat "$PR_BODY_FILE"; return 0; }

# commit_messages — messages since merge base
commit_messages() {
  [ "$IS_GIT" -eq 1 ] || return 0
  local mb; mb="$(merge_base)"
  git -C "$ROOT" log --format=%B "$mb..HEAD" 2>/dev/null || true
}

# living_docs — docs subject to TL;DR/Detail structure and budgets
living_docs() {
  list_files ARCHITECTURE.md docs/domain docs/decisions docs/stories \
    | grep -E '\.md$' | grep -vE '(^|/)_template\.md$|^docs/stories/archive/|^docs/stories/(.*/)?README\.md$' || true
}

# tldr_lines FILE — non-empty lines of the TL;DR section
tldr_lines() {
  awk '/^## TL;DR/ { s=1; next } /^## / { if (s) exit } s && NF { n++ } END { print n+0 }' "$1"
}
__FILE__

write_exec scripts/gates/run <<'__FILE__'
#!/usr/bin/env bash
# Single entry point for all gates. Same command locally, in agent sessions and in CI.
#
#   scripts/gates/run [--workflow plan|implement|bug-fix|auto]
#                     [--scope changed|all] [--pr-body FILE] [--only GATE] [--list]
#
# --workflow auto reads "Workflow: <name>" from the PR body (default: implement).
# Exit 0 when no gate fails. Report: .gates/report.md
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
. "$HERE/lib.sh"
cd "$ROOT" || exit 1

WORKFLOW="implement"; GATE_SCOPE="changed"; ONLY=""; LIST=0
PR_BODY_FILE="${PR_BODY_FILE:-}"
while [ $# -gt 0 ]; do
  case "$1" in
    --workflow) WORKFLOW="${2:-}"; shift 2 ;;
    --scope)    GATE_SCOPE="${2:-}"; shift 2 ;;
    --pr-body)  PR_BODY_FILE="${2:-}"; shift 2 ;;
    --only)     ONLY="${2:-}"; shift 2 ;;
    --list)     LIST=1; shift ;;
    -h|--help)  sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done

if [ "$WORKFLOW" = "auto" ]; then
  WORKFLOW="$(pr_body | grep -oE '^Workflow:[[:space:]]*(plan|implement|bug-fix)' | head -n1 | sed -E 's/^Workflow:[[:space:]]*//')"
  WORKFLOW="${WORKFLOW:-implement}"
fi
case "$WORKFLOW" in plan|implement|bug-fix) ;; *) echo "Unknown workflow: $WORKFLOW" >&2; exit 2 ;; esac
case "$GATE_SCOPE" in changed|all) ;; *) echo "Unknown scope: $GATE_SCOPE" >&2; exit 2 ;; esac
[ "$IS_GIT" -eq 1 ] || { GATE_SCOPE="all"; echo "note: not a git repository — scope forced to 'all', diff checks skipped"; }

CHANGED_FILES="$(changed_files)"
CHANGED_MODULES="$(printf '%s\n' "$CHANGED_FILES" | while IFS= read -r f; do [ -n "$f" ] && module_of "$f" && echo; done | grep -v '^$' | sort -u)"
export ROOT GATE_SCOPE PR_BODY_FILE CHANGED_FILES CHANGED_MODULES
export GATE_WORKFLOW="$WORKFLOW"

STACK_CONF="$HERE/stack.conf"
# shellcheck source=/dev/null
[ -f "$STACK_CONF" ] && . "$STACK_CONF"

DOCS="docs-structure docs-size doc-refs mermaid agents-sync"
BASICS="format lint typecheck build unit"
SECURITY="sast secrets deps-audit"
QUALITY="coverage mutation crap duplication architecture"
BEHAVIOR="acceptance traceability"
DIFF="file-size test-edits skipped-tests pr-lines"
case "$WORKFLOW" in
  plan)           GATES="$DOCS observability" ;;
  implement)      GATES="$BASICS $BEHAVIOR $QUALITY $SECURITY perf $DIFF observability $DOCS" ;;
  bug-fix)        GATES="$BASICS $BEHAVIOR $QUALITY $SECURITY perf $DIFF regression-test observability $DOCS" ;;
esac
[ -n "$ONLY" ] && GATES="$ONLY"
if [ "$LIST" -eq 1 ]; then for g in $GATES; do echo "$g"; done; exit 0; fi

stack_var() {
  case "$1" in
    format) echo GATE_FORMAT ;; lint) echo GATE_LINT ;; typecheck) echo GATE_TYPECHECK ;;
    build) echo GATE_BUILD ;; unit) echo GATE_UNIT ;; acceptance) echo GATE_ACCEPTANCE ;;
    coverage) echo GATE_COVERAGE ;; mutation) echo GATE_MUTATION ;; crap) echo GATE_CRAP ;;
    duplication) echo GATE_DUPLICATION ;; architecture) echo GATE_ARCHITECTURE ;;
    sast) echo GATE_SAST ;; secrets) echo GATE_SECRETS ;; deps-audit) echo GATE_DEPS_AUDIT ;;
    perf) echo GATE_PERF ;; *) echo "" ;;
  esac
}

STRICT="$(cfg gates_strict false)"
mkdir -p .gates
LOGDIR=".gates/logs"; rm -rf "$LOGDIR"; mkdir -p "$LOGDIR"
RESULTS=""; FAILS=0; WARNS=0

record() { RESULTS="$RESULTS$1|$2|$3
"; }

run_gate() {
  local g="$1" var cmd log="$LOGDIR/$1.log" rc
  var="$(stack_var "$g")"
  if [ -n "$var" ]; then
    cmd="${!var:-}"
    if [ "$g" = "perf" ] && [ -z "${PERF_ENV:-}" ]; then
      record "$g" SKIP "PERF_ENV not set (needs a comparable environment)"; return
    fi
    if [ -z "$cmd" ]; then
      if [ "$STRICT" = "true" ]; then record "$g" FAIL "not configured (scripts/gates/stack.conf)"; FAILS=$((FAILS+1))
      else record "$g" WARN "not configured (scripts/gates/stack.conf)"; WARNS=$((WARNS+1)); fi
      return
    fi
    bash -c "$cmd" >"$log" 2>&1; rc=$?
    [ "$rc" -eq 0 ] && record "$g" PASS "" || { record "$g" FAIL "exit $rc — see $log"; FAILS=$((FAILS+1)); }
    return
  fi
  if [ ! -f "$HERE/checks/$g.sh" ]; then record "$g" FAIL "unknown gate"; FAILS=$((FAILS+1)); return; fi
  bash "$HERE/checks/$g.sh" >"$log" 2>&1; rc=$?
  case "$rc" in
    0) record "$g" PASS "$(tail -n1 "$log")" ;;
    2) record "$g" WARN "$(tail -n1 "$log")"; WARNS=$((WARNS+1)) ;;
    3) record "$g" SKIP "$(tail -n1 "$log")" ;;
    *) record "$g" FAIL "see $log"; FAILS=$((FAILS+1)) ;;
  esac
}

for g in $GATES; do run_gate "$g"; done

{
  echo "# Gate report"
  echo
  echo "Workflow: \`$WORKFLOW\` · scope: \`$GATE_SCOPE\` · strict: \`$STRICT\`"
  echo "Changed modules: $(printf '%s' "$CHANGED_MODULES" | tr '\n' ' ' | sed 's/ $//')"
  echo "Diff size: $( [ "$IS_GIT" -eq 1 ] && git diff --shortstat "$(merge_base)" 2>/dev/null | sed 's/^ //' )"
  echo
  echo "| Gate | Result | Note |"
  echo "|---|---|---|"
  printf '%s' "$RESULTS" | while IFS='|' read -r g r n; do [ -n "$g" ] && echo "| $g | $r | $n |"; done
  echo
  for g in $GATES; do
    if grep -qE "^$g\|(FAIL|WARN)\|" <<EOF
$RESULTS
EOF
    then echo "<details><summary>$g</summary>"; echo; echo '```'; tail -n 40 "$LOGDIR/$g.log" 2>/dev/null; echo '```'; echo "</details>"; fi
  done
} > .gates/report.md

printf '%s' "$RESULTS" | while IFS='|' read -r g r n; do [ -n "$g" ] && printf '%-16s %-5s %s\n' "$g" "$r" "$n"; done
echo
echo "fails: $FAILS · warnings: $WARNS · report: .gates/report.md"
[ "$FAILS" -eq 0 ]
__FILE__

write_file scripts/gates/stack.conf <<'__FILE__'
# Stack-specific gate commands. Filled during bootstrap (.agents/workflows/bootstrap.md).
#
# Each command runs from the repo root with these variables exported:
#   CHANGED_FILES, CHANGED_MODULES (newline-separated), GATE_SCOPE (changed|all), GATE_WORKFLOW
# Exit 0 = pass, anything else = fail.
# Empty = NOT CONFIGURED: a warning, or a failure when gates_strict: true (.agents/config.md).
# Multi-area example: GATE_LINT="(cd frontend && npm run lint) && (cd backend && ruff check .)"

GATE_FORMAT=""        # language-default formatter in check mode
GATE_LINT=""          # linter with thresholds from .agents/config.md
GATE_TYPECHECK=""     # strict type checking
GATE_BUILD=""
GATE_UNIT=""          # unit tests, headless
GATE_ACCEPTANCE=""    # acceptance tests named with criterion IDs
GATE_COVERAGE=""      # a signal, not proof
GATE_MUTATION=""      # incremental on CHANGED_FILES; full when GATE_SCOPE=all
GATE_CRAP=""          # complexity x lack of coverage
GATE_DUPLICATION=""   # duplicated blocks above threshold
GATE_ARCHITECTURE=""  # module dependency rules from ARCHITECTURE.md
GATE_SAST=""          # code security analysis
GATE_SECRETS=""       # secret detection, e.g. gitleaks
GATE_DEPS_AUDIT=""    # dependency vulnerability scan
GATE_PERF=""          # runs only when PERF_ENV is set (comparable environment + baseline)
__FILE__

write_file scripts/gates/checks/docs-structure.sh <<'__FILE__'
#!/usr/bin/env bash
# Every living doc has "## TL;DR" (1..doc_tldr_max non-empty lines) and "## Detail".
. "$(cd "$(dirname "$0")/.." && pwd)/lib.sh"; cd "$ROOT" || exit 1
max="$(cfg doc_tldr_max 5)"; fails=0; warns=0; n=0
for f in $(living_docs); do
  n=$((n+1))
  grep -qE '^## TL;DR' "$f" || { say "FAIL $f: missing '## TL;DR'"; fails=$((fails+1)); continue; }
  grep -qE '^## Detail' "$f" || { say "FAIL $f: missing '## Detail'"; fails=$((fails+1)); }
  l="$(tldr_lines "$f")"
  if [ "$l" -eq 0 ]; then say "FAIL $f: TL;DR is empty"; fails=$((fails+1))
  elif [ "$l" -gt "$max" ]; then say "FAIL $f: TL;DR has $l lines (max $max)"; fails=$((fails+1)); fi
  if awk '/^## TL;DR/{s=1;next} /^## /{if(s)exit} s' "$f" | grep -qE '^<.*>$'; then
    say "WARN $f: TL;DR still holds a template placeholder"; warns=$((warns+1))
  fi
done
# Story status must match its folder
for f in $(living_docs | grep -E '^docs/stories/'); do
  st="$(fm_get "$f" status)"
  case "$f" in
    docs/stories/backlog/*)
      [ "$st" = "approved" ] || { say "FAIL $f: status '$st' in backlog/ (only 'approved' belongs there)"; fails=$((fails+1)); } ;;
    docs/stories/*/*) say "FAIL $f: unexpected folder (use docs/stories/, backlog/ or archive/)"; fails=$((fails+1)) ;;
    *)
      case "$st" in
        proposed|in_progress|pending|implemented) ;;
        approved) say "FAIL $f: approved specs belong in docs/stories/backlog/"; fails=$((fails+1)) ;;
        *) say "FAIL $f: unknown status '$st'"; fails=$((fails+1)) ;;
      esac ;;
  esac
done
[ "$fails" -gt 0 ] && { say "$fails structure problem(s) in $n docs"; exit 1; }
[ "$warns" -gt 0 ] && { say "$n docs checked, $warns unfilled placeholder(s)"; exit 2; }
say "$n docs checked"
__FILE__

write_file scripts/gates/checks/docs-size.sh <<'__FILE__'
#!/usr/bin/env bash
# Living docs and AGENTS.md stay within line budgets from .agents/config.md.
# Up to budget_tolerance_pct over the budget warns; beyond that fails.
. "$(cd "$(dirname "$0")/.." && pwd)/lib.sh"; cd "$ROOT" || exit 1
tol="$(cfg budget_tolerance_pct 10)"; fails=0; warns=0; n=0
budget_for() {
  case "$1" in
    AGENTS.md) cfg agents_md_max 100 ;;
    ARCHITECTURE.md) cfg architecture_max 300 ;;
    docs/stories/*) cfg story_spec_max 150 ;;
    docs/decisions/*) cfg decision_max 80 ;;
    docs/domain/*) cfg domain_doc_max 200 ;;
  esac
}
for f in AGENTS.md $(living_docs); do
  [ -f "$f" ] || continue
  n=$((n+1)); b="$(budget_for "$f")"; [ -n "$b" ] || continue
  l="$(awk 'END{print NR}' "$f")"; hard=$(( b + b * tol / 100 ))
  if [ "$l" -gt "$hard" ]; then say "FAIL $f: $l lines (budget $b, hard limit $hard with ${tol}% tolerance) — split it"; fails=$((fails+1))
  elif [ "$l" -gt "$b" ]; then say "WARN $f: $l lines (budget $b; within ${tol}% tolerance)"; warns=$((warns+1)); fi
done
[ "$fails" -gt 0 ] && { say "$fails doc(s) over the hard limit"; exit 1; }
[ "$warns" -gt 0 ] && { say "$n docs checked, $warns within tolerance"; exit 2; }
say "$n docs within budget"
__FILE__

write_file scripts/gates/checks/doc-refs.sh <<'__FILE__'
#!/usr/bin/env bash
# Decision, story, rule and exception IDs referenced in code and living docs exist;
# repo paths mentioned in living docs exist.
. "$(cd "$(dirname "$0")/.." && pwd)/lib.sh"; cd "$ROOT" || exit 1
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT

list_files docs/decisions | grep -oE 'DEC-[0-9]+' | sort -u > "$tmp/dec"
list_files docs/stories   | grep -oE 'ST-[0-9]+'  | sort -u > "$tmp/st"
{ for f in $(list_files docs/domain docs/stories | grep -E '\.md$' | grep -v '_template\.md$'); do
    grep -oE '[A-Z]{2,6}-R[0-9]+' "$f"; done; } 2>/dev/null | sort -u > "$tmp/rules"
grep -oE '^\| *EX-[0-9]+' docs/engineering/exceptions.md 2>/dev/null | grep -oE 'EX-[0-9]+' | sort -u > "$tmp/ex"

scan="$( { for a in $(cfg areas); do list_files "$a"; done; living_docs; } | grep -v '_template\.md$' | sort -u)"
check() { # pattern list-file label
  local hits
  hits="$(printf '%s\n' "$scan" | while IFS= read -r f; do [ -f "$f" ] && grep -IHnoE "$1" "$f" 2>/dev/null; done)"
  [ -n "$hits" ] || return 0
  printf '%s\n' "$hits" | while IFS= read -r h; do
    id="${h##*:}"
    grep -qxF "$id" "$2" || echo "FAIL ${h%:*}: $3 $id does not exist"
  done
}
out="$( check 'DEC-[0-9]+' "$tmp/dec" decision
        check 'ST-[0-9]+' "$tmp/st" story
        check '[A-Z]{2,6}-R[0-9]+' "$tmp/rules" rule
        check 'EX-[0-9]+' "$tmp/ex" exception )"

# Paths in backticks inside living docs
roots="docs scripts .agents $(cfg areas)"
for f in $(living_docs); do
  grep -noE '`[^` ]+`' "$f" 2>/dev/null | while IFS= read -r m; do
    line="${m%%:*}"; p="${m#*:}"; p="${p#\`}"; p="${p%\`}"
    case "$p" in *'<'*|*'*'*|*'{'*|*'$'*|*'('*|http*) continue ;; esac
    first="${p%%/*}"; [ "$first" != "$p" ] || continue
    for r in $roots; do
      if [ "$first" = "$r" ]; then [ -e "$p" ] || echo "FAIL $f:$line: path $p does not exist"; fi
    done
  done
done > "$tmp/paths"

all="$(printf '%s\n' "$out"; cat "$tmp/paths")"
all="$(printf '%s\n' "$all" | grep -v '^$' || true)"
if [ -n "$all" ]; then printf '%s\n' "$all"; say "$(printf '%s\n' "$all" | wc -l | tr -d ' ') broken reference(s)"; exit 1; fi

# Expired exceptions
today="$(date +%Y-%m-%d)"
exp="$(grep -E '^\| *EX-[0-9]+' docs/engineering/exceptions.md 2>/dev/null \
  | awk -F'|' -v t="$today" '{ gsub(/ /,"",$2); gsub(/ /,"",$6); if ($6 != "" && $6 < t) print $2" (review by "$6")" }')"
if [ -n "$exp" ]; then printf 'WARN expired exception: %s\n' $exp; say "references ok; expired exception(s) need review"; exit 2; fi
say "all references resolve"
__FILE__

write_file scripts/gates/checks/mermaid.sh <<'__FILE__'
#!/usr/bin/env bash
# Mermaid blocks in living docs and the framework summary parse (requires mmdc).
. "$(cd "$(dirname "$0")/.." && pwd)/lib.sh"; cd "$ROOT" || exit 1
command -v mmdc >/dev/null 2>&1 || { say "mmdc not installed (npm i -g @mermaid-js/mermaid-cli) — skipped"; exit 3; }
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
fails=0; n=0
for f in $(living_docs) $(list_files docs/framework | grep -E '\.md$'); do
  awk -v out="$tmp/b" -v src="$f" '
    /^```mermaid/ { i++; fn=out "-" i ".mmd"; inb=1; print src > (fn ".src"); next }
    /^```/ && inb { inb=0; close(fn); next }
    inb { print > fn }' "$f"
  for b in "$tmp"/b-*.mmd; do
    [ -f "$b" ] || continue
    n=$((n+1))
    mmdc -q -i "$b" -o "$tmp/out.svg" >/dev/null 2>"$tmp/err" || { say "FAIL $f: invalid mermaid block"; sed 's/^/    /' "$tmp/err" | head -n 5; fails=$((fails+1)); }
    rm -f "$b" "$b.src"
  done
done
[ "$fails" -gt 0 ] && { say "$fails invalid diagram(s)"; exit 1; }
say "$n diagram(s) valid"
__FILE__

write_file scripts/gates/checks/agents-sync.sh <<'__FILE__'
#!/usr/bin/env bash
# Generated agent adapters are up to date and not hand-edited.
. "$(cd "$(dirname "$0")/.." && pwd)/lib.sh"; cd "$ROOT" || exit 1
[ -x scripts/agents/sync ] || { say "scripts/agents/sync missing — skipped"; exit 3; }
scripts/agents/sync --check
__FILE__

write_file scripts/gates/checks/file-size.sh <<'__FILE__'
#!/usr/bin/env bash
# Source files stay under file_lines_warn (P2) / file_lines_max (P1), unless excepted.
. "$(cd "$(dirname "$0")/.." && pwd)/lib.sh"; cd "$ROOT" || exit 1
warn="$(cfg file_lines_warn 300)"; max="$(cfg file_lines_max 500)"; ext="$(cfg source_ext_regex '\.[a-z]+$')"
areas_re="^($(cfg areas | tr ' ' '|'))/"
excepted() { grep -E '^\| *EX-[0-9]+' docs/engineering/exceptions.md 2>/dev/null | awk -F'|' '{gsub(/ /,"",$3); gsub(/ /,"",$4); print $3"|"$4}' | grep -qxF "file-size|$1"; }
fails=0; warns=0; n=0
for f in $(scope_files | grep -E "$areas_re" | grep -E "$ext"); do
  [ -f "$f" ] || continue
  n=$((n+1)); l="$(awk 'END{print NR}' "$f")"
  if [ "$l" -gt "$max" ]; then
    if excepted "$f"; then say "WARN $f: $l lines (excepted)"; warns=$((warns+1))
    else say "FAIL $f: $l lines (max $max) — split by responsibility"; fails=$((fails+1)); fi
  elif [ "$l" -gt "$warn" ]; then say "WARN $f: $l lines (warn at $warn)"; warns=$((warns+1)); fi
done
[ "$fails" -gt 0 ] && { say "$fails file(s) over the limit"; exit 1; }
[ "$warns" -gt 0 ] && { say "$n file(s) checked, $warns warning(s)"; exit 2; }
say "$n file(s) checked"
__FILE__

write_file scripts/gates/checks/test-edits.sh <<'__FILE__'
#!/usr/bin/env bash
# Existing tests are behavior guardians: removed or changed lines in existing test files,
# or deleted test files, require a decision ID (DEC-<n>) in the PR body or commit messages.
. "$(cd "$(dirname "$0")/.." && pwd)/lib.sh"; cd "$ROOT" || exit 1
[ "$IS_GIT" -eq 1 ] || { say "not a git repository — skipped"; exit 3; }
[ "${GATE_SCOPE:-changed}" = "changed" ] || { say "only meaningful on changed scope — skipped"; exit 3; }
tre="$(cfg test_regex)"; mb="$(merge_base)"
edited="$(git diff --numstat --diff-filter=M "$mb" 2>/dev/null | awk '$2 > 0 { print $3 }' | grep -E "$tre" || true)"
deleted="$(git diff --name-only --diff-filter=D "$mb" 2>/dev/null | grep -E "$tre" || true)"
touched="$(printf '%s\n%s\n' "$edited" "$deleted" | grep -v '^$' || true)"
[ -n "$touched" ] || { say "no existing test assertions changed"; exit 0; }
if { pr_body; commit_messages; } | grep -qE 'DEC-[0-9]+'; then
  printf 'changed: %s\n' $touched
  say "existing tests changed with a decision reference — reviewer must confirm"; exit 0
fi
printf 'FAIL changed or deleted existing test: %s\n' $touched
say "existing tests changed without a DEC- reference in the PR body or commits"; exit 1
__FILE__

write_file scripts/gates/checks/skipped-tests.sh <<'__FILE__'
#!/usr/bin/env bash
# No skipped or disabled tests without a reason on the same line ("reason" or DEC-<n>).
. "$(cd "$(dirname "$0")/.." && pwd)/lib.sh"; cd "$ROOT" || exit 1
tre="$(cfg test_regex)"; sre="$(cfg skip_regex)"
[ -n "$sre" ] || { say "skip_regex not configured — skipped"; exit 3; }
hits=""
if [ "${GATE_SCOPE:-changed}" = "all" ] || [ "$IS_GIT" -eq 0 ]; then
  for f in $(list_files | grep -E "$tre"); do
    [ -f "$f" ] && hits="$hits$(grep -IHnE "$sre" "$f" 2>/dev/null | grep -viE 'reason|DEC-[0-9]+')
"
  done
else
  mb="$(merge_base)"
  for f in $(printf '%s\n' "${CHANGED_FILES:-}" | grep -E "$tre"); do
    [ -f "$f" ] || continue
    if git ls-files --error-unmatch "$f" >/dev/null 2>&1; then
      added="$(git diff -U0 "$mb" -- "$f" | grep -E '^\+[^+]' | sed 's/^+//')"
    else added="$(cat "$f")"; fi
    bad="$(printf '%s\n' "$added" | grep -E "$sre" | grep -viE 'reason|DEC-[0-9]+' || true)"
    [ -n "$bad" ] && hits="$hits$f: $bad
"
  done
fi
hits="$(printf '%s' "$hits" | grep -v '^$' || true)"
[ -z "$hits" ] && { say "no unexplained skips"; exit 0; }
printf 'FAIL %s\n' "$hits"; say "skipped tests need a reason on the same line"; exit 1
__FILE__

write_file scripts/gates/checks/pr-lines.sh <<'__FILE__'
#!/usr/bin/env bash
# PR body has a filled "Reuse:" line, and a filled "Dependency:" line when a manifest changed.
. "$(cd "$(dirname "$0")/.." && pwd)/lib.sh"; cd "$ROOT" || exit 1
body="$(pr_body)"
[ -n "$body" ] || { say "no PR body (--pr-body FILE or PR_BODY_FILE) — skipped"; exit 2; }
fails=0
printf '%s\n' "$body" | grep -qE '^Reuse:[[:space:]]*[^[:space:]<]' || { say "FAIL missing or unfilled 'Reuse:' line"; fails=$((fails+1)); }
mre="$(cfg manifest_regex)"
manifests="$(printf '%s\n' "${CHANGED_FILES:-}" | grep -E "$mre" || true)"
if [ -n "$manifests" ]; then
  printf '%s\n' "$body" | grep -qE '^Dependency:[[:space:]]*[^[:space:]<]' \
    || { say "FAIL manifest changed ($(echo $manifests)) but 'Dependency:' line is missing or unfilled"; fails=$((fails+1)); }
fi
[ "$fails" -gt 0 ] && exit 1
say "PR lines present"
__FILE__

write_file scripts/gates/checks/traceability.sh <<'__FILE__'
#!/usr/bin/env bash
# Every criterion of a story spec in in_progress/implemented appears in at least one test file.
. "$(cd "$(dirname "$0")/.." && pwd)/lib.sh"; cd "$ROOT" || exit 1
tre="$(cfg test_regex)"
tests="$( { for a in $(cfg areas); do list_files "$a"; done; } | grep -E "$tre" || true)"
fails=0; n=0
for spec in $(list_files docs/stories | grep -E '^docs/stories/ST-[0-9]+[^/]*\.md$'); do
  st="$(fm_get "$spec" status)"
  case "$st" in in_progress|implemented) ;; *) continue ;; esac
  for ac in $(grep -oE '^#+[[:space:]]+ST-[0-9]+-AC[0-9]+' "$spec" | grep -oE 'ST-[0-9]+-AC[0-9]+' | sort -u); do
    n=$((n+1)); found=0
    for t in $tests; do [ -f "$t" ] && grep -qF "$ac" "$t" && { found=1; break; }; done
    [ "$found" -eq 1 ] || { say "FAIL $spec: $ac has no test"; fails=$((fails+1)); }
  done
done
[ "$fails" -gt 0 ] && { say "$fails criterion/criteria without tests"; exit 1; }
[ "$n" -eq 0 ] && { say "no active story specs"; exit 0; }
say "$n criteria traced to tests"
__FILE__

write_file scripts/gates/checks/observability.sh <<'__FILE__'
#!/usr/bin/env bash
# Observability: modules exist, vendor SDKs only inside them, story specs fill their Observability section.
. "$(cd "$(dirname "$0")/.." && pwd)/lib.sh"; cd "$ROOT" || exit 1
mods="$(cfg observability_modules)"; vre="$(cfg observability_vendor_regex)"; strict="$(cfg gates_strict false)"
fails=0; warns=0
notcfg() { if [ "$strict" = "true" ]; then say "FAIL $1 not configured (.agents/config.md)"; fails=$((fails+1)); else say "WARN $1 not configured (.agents/config.md)"; warns=$((warns+1)); fi; }

# 1. Modules exist
if [ -z "$mods" ]; then notcfg observability_modules
else for m in $mods; do [ -e "$m" ] || { say "FAIL observability module $m does not exist"; fails=$((fails+1)); }; done; fi

# 2. Vendor SDK imports only inside the modules
if [ -z "$vre" ]; then notcfg observability_vendor_regex
else
  ext="$(cfg source_ext_regex '\.[a-z]+$')"; areas_re="^($(cfg areas | tr ' ' '|'))/"
  for f in $(scope_files | grep -E "$areas_re" | grep -E "$ext"); do
    [ -f "$f" ] || continue
    inside=0; for m in $mods; do case "$f" in "$m"/*|"$m") inside=1 ;; esac; done
    [ "$inside" -eq 1 ] && continue
    hits="$(grep -nE "$vre" "$f" 2>/dev/null || true)"
    [ -n "$hits" ] && { printf '%s\n' "$hits" | sed "s|^|FAIL $f:|; s|\$| (vendor SDK outside the observability module)|"; fails=$((fails+1)); }
  done
fi

# 3. Story specs (approved and later) have a filled Observability section
for spec in $(living_docs | grep -E '^docs/stories/(backlog/)?ST-[0-9]+[^/]*\.md$'); do
  case "$(fm_get "$spec" status)" in approved|in_progress|pending|implemented) ;; *) continue ;; esac
  sec="$(awk '/^### Observability/{s=1;next} /^##/{if(s)exit} s' "$spec")"
  if ! grep -qE '^### Observability' "$spec"; then say "FAIL $spec: missing '### Observability' section"; fails=$((fails+1))
  elif [ -z "$(printf '%s' "$sec" | tr -d '[:space:]')" ]; then say "FAIL $spec: Observability section is empty"; fails=$((fails+1))
  elif printf '%s\n' "$sec" | grep -q '<'; then say "FAIL $spec: Observability section has unfilled placeholders"; fails=$((fails+1)); fi
done

[ "$fails" -gt 0 ] && { say "$fails observability problem(s)"; exit 1; }
[ "$warns" -gt 0 ] && { say "observability not configured yet ($warns setting(s))"; exit 2; }
say "observability checks pass"
__FILE__

write_file scripts/gates/checks/regression-test.sh <<'__FILE__'
#!/usr/bin/env bash
# /bug-fix must add a test (new test file or added lines in a test file).
. "$(cd "$(dirname "$0")/.." && pwd)/lib.sh"; cd "$ROOT" || exit 1
[ "$IS_GIT" -eq 1 ] || { say "not a git repository — skipped"; exit 3; }
tre="$(cfg test_regex)"; mb="$(merge_base)"
added_files="$( { git diff --name-only --diff-filter=A "$mb"; git ls-files --others --exclude-standard; } 2>/dev/null | grep -E "$tre" || true)"
added_lines="$(git diff --numstat --diff-filter=M "$mb" 2>/dev/null | awk '$1 > 0 { print $3 }' | grep -E "$tre" || true)"
if [ -n "$added_files$added_lines" ]; then say "regression test present: $(echo $added_files $added_lines)"; exit 0; fi
say "FAIL bug fix without a new or extended test"; exit 1
__FILE__

# =============================================================================
# Adapter generator
# =============================================================================

write_exec scripts/agents/sync <<'__FILE__'
#!/usr/bin/env bash
# Generates tool-specific agent files from AGENTS.md and .agents/.
#   scripts/agents/sync           write generated files
#   scripts/agents/sync --check   fail if generated files are stale or hand-edited
# Adapters are listed in .agents/config.md (adapters: claude codex cursor copilot [antigravity]).
# Model settings: a file's model_<tool> → <tool>_<tier> in config; effort: file → effort_<tier>.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../gates/lib.sh
. "$HERE/../gates/lib.sh"
cd "$ROOT"

CHECK=0; [ "${1:-}" = "--check" ] && CHECK=1
OUT="$ROOT"; [ "$CHECK" -eq 1 ] && OUT="$(mktemp -d)"
GEN_MD="<!-- GENERATED by scripts/agents/sync from AGENTS.md and .agents/ — do not edit. -->"
GEN_HASH="# GENERATED by scripts/agents/sync from .agents/ — do not edit."
GENERATED=""
ORCH=".agents/orchestrator.md"
TQ="'''"

body()  { awk 'NR==1 && $0=="---" { s=1; next } s==1 && $0=="---" { s=2; next } s!=1 { print }' "$1"; }
# track PATH — register a generated file (runs in the parent shell) and create its folder
track() { mkdir -p "$(dirname "$OUT/$1")"; GENERATED="$GENERATED $1"; }
# model_for TOOL FILE — file's model_<tool>, else <tool>_<tier> from config
model_for() {
  local m t
  m="$(fm_get "$2" "model_$1")"; [ -n "$m" ] && { printf '%s' "$m"; return; }
  t="$(fm_get "$2" tier)"; [ -n "$t" ] && cfg "$1_$t"
}
# effort_for FILE — file's effort, else effort_<tier> from config
effort_for() {
  local e t
  e="$(fm_get "$1" effort)"; [ -n "$e" ] && { printf '%s' "$e"; return; }
  t="$(fm_get "$1" tier)"; [ -n "$t" ] && cfg "effort_$t"
}
toml_str() { printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'; }
agent_files() { for f in .agents/roles/*.md .agents/subtasks/*.md; do [ -f "$f" ] && echo "$f"; done; }

for adapter in $(cfg adapters "claude codex cursor copilot"); do
  case "$adapter" in
    claude)
      track CLAUDE.md
      { echo "$GEN_MD"; echo; cat AGENTS.md; } > "$OUT/CLAUDE.md"
      om="$(model_for claude "$ORCH")"
      for wf in .agents/workflows/*.md; do
        name="$(fm_get "$wf" name)"; dest=".claude/commands/$name.md"; track "$dest"
        { echo "---"; echo "description: $(fm_get "$wf" description)"
          if [ -n "$om" ]; then echo "model: $om"; fi
          echo "---"; echo "$GEN_MD"; echo
          echo "You are the orchestrator: follow \`$ORCH\`. Run the workflow in \`$wf\` exactly."
          echo; echo "Request: \$ARGUMENTS"; } > "$OUT/$dest"
      done
      for f in $(agent_files); do
        name="$(fm_get "$f" name)"; model="$(model_for claude "$f")"; effort="$(effort_for "$f")"
        turns="$(fm_get "$f" max_turns)"; dest=".claude/agents/$name.md"; track "$dest"
        { echo "---"; echo "name: $name"; echo "description: $(fm_get "$f" description)"
          if [ -n "$model" ]; then echo "model: $model"; fi
          if [ -n "$effort" ]; then echo "effort: $effort"; fi
          if [ -n "$turns" ]; then echo "maxTurns: $turns"; fi
          echo "---"; echo "$GEN_MD"; body "$f"; } > "$OUT/$dest"
      done
      ;;
    codex)
      for f in $(agent_files); do
        name="$(fm_get "$f" name)"; model="$(model_for codex "$f")"; effort="$(effort_for "$f")"
        if body "$f" | grep -qF "$TQ"; then echo "sync: $f contains $TQ and cannot be written as TOML" >&2; exit 1; fi
        dest=".codex/agents/$name.toml"; track "$dest"
        { echo "$GEN_HASH"; echo "name = \"$(toml_str "$name")\""
          echo "description = \"$(toml_str "$(fm_get "$f" description)")\""
          if [ -n "$model" ]; then echo "model = \"$(toml_str "$model")\""; fi
          if [ -n "$effort" ]; then echo "model_reasoning_effort = \"$(toml_str "$effort")\""; fi
          echo "developer_instructions = $TQ"; body "$f"; echo "$TQ"; } > "$OUT/$dest"
      done
      ;;
    antigravity)
      for f in "$ORCH" $(agent_files); do
        name="$(fm_get "$f" name)"; model="$(model_for antigravity "$f")"; dest=".agents/agents/$name.md"; track "$dest"
        if [ "$f" = "$ORCH" ]; then main=true; sub=false; else main=false; sub=true; fi
        { echo "---"; echo "name: $name"; echo "description: $(fm_get "$f" description)"
          if [ -n "$model" ]; then echo "model: $model"; fi
          echo "mainAgent: $main"; echo "subagent: $sub"; echo "---"; echo "$GEN_MD"; body "$f"; } > "$OUT/$dest"
      done
      ;;
    cursor)
      track .cursor/rules/agents.mdc
      { echo "---"; echo "description: Project agent rules"; echo "alwaysApply: true"; echo "---"
        echo "$GEN_MD"; echo; cat AGENTS.md; } > "$OUT/.cursor/rules/agents.mdc"
      for wf in .agents/workflows/*.md; do
        name="$(fm_get "$wf" name)"; dest=".cursor/rules/workflow-$name.mdc"; track "$dest"
        { echo "---"; echo "description: Workflow /$name — $(fm_get "$wf" description) Apply when the user asks for /$name."
          echo "alwaysApply: false"; echo "---"; echo "$GEN_MD"; body "$wf"; } > "$OUT/$dest"
      done
      ;;
    copilot)
      track .github/copilot-instructions.md
      { echo "$GEN_MD"; echo; cat AGENTS.md; } > "$OUT/.github/copilot-instructions.md"
      ;;
    *) echo "unknown adapter: $adapter" >&2; exit 1 ;;
  esac
done

if [ "$CHECK" -eq 1 ]; then
  stale=""
  for f in $GENERATED; do cmp -s "$OUT/$f" "$ROOT/$f" || stale="$stale $f"; done
  rm -rf "$OUT"
  if [ -n "$stale" ]; then
    echo "stale or hand-edited:"; for f in $stale; do echo "  $f"; done
    echo "run scripts/agents/sync"; exit 1
  fi
  echo "adapters up to date ($(echo $GENERATED | wc -w | tr -d ' ') files)"
else
  echo "generated:$GENERATED"
fi
__FILE__

# =============================================================================
# PR template and CI
# =============================================================================

write_file .github/pull_request_template.md <<'__FILE__'
## TL;DR
<!-- ≤5 lines a nontechnical reader can follow -->

## Pending items
<!-- Anything needing a human decision. Any item here blocks automatic merge. -->
- none

## Context
Workflow: implement
Story spec: <!-- link, or "none" for a bug fix without a spec -->
Workflow choice: <!-- "explicit" or "auto — <one-line reason>" -->

## Business rules and decisions
<!-- Rule IDs added or changed; decision records, each marked human or agent. -->

## Code–doc discrepancies
- none

## Tests changed
<!-- Existing assertions changed or removed, each with a decision ID. "none" if only additions. -->
- none

## Less code
Reuse: <!-- where you searched; what you reused, or why nothing fit -->
Dependency: <!-- "name — reason", or "none" -->

## Agent flow
<!-- Rounds used, send-backs (who → whom, why), Refactorer decision. Full log: .agents/runs/ -->

## Risks and affected modules
<!-- -->

## Gate report
<!-- Paste .gates/report.md (CI attaches it automatically when configured). -->

## Review
<!-- Written by the Reviewer: P0–P2 findings, at most 3 P3, doc-drift result. -->
__FILE__

if [ "$CI" = "github" ]; then
write_file .github/workflows/ci.yml <<'__FILE__'
# Thin CI wrapper: all logic lives in scripts/gates/run.
name: ci
on:
  pull_request:
  push:
    branches: [main]
  schedule:
    - cron: "17 3 * * *"   # nightly full run (full mutation, all files)
permissions:
  contents: read
jobs:
  gates:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
        with:
          fetch-depth: 0
      # Language setup steps go here (added by the bootstrap workflow).
      - name: Run gates
        env:
          PR_BODY: ${{ github.event.pull_request.body }}
          EVENT: ${{ github.event_name }}
          BASE_REF: ${{ github.base_ref }}
        run: |
          printf '%s\n' "${PR_BODY:-}" > "$RUNNER_TEMP/pr-body.md"
          export PR_BODY_FILE="$RUNNER_TEMP/pr-body.md"
          if [ "$EVENT" = "pull_request" ]; then
            export GATES_BASE="origin/$BASE_REF"
            scripts/gates/run --workflow auto --scope changed
          else
            scripts/gates/run --workflow implement --scope all
          fi
      - name: Upload gate report
        if: always()
        uses: actions/upload-artifact@v4
        with:
          name: gate-report
          path: .gates/
__FILE__
fi

# =============================================================================
# Framework doc, gitignore, adapters
# =============================================================================

write_framework_docs

# Read guards: keep agents out of the full framework document (they read SUMMARY.md)
write_file .claude/settings.json <<'__FILE__'
{
  "permissions": {
    "ask": [
      "Read(./docs/framework/FRAMEWORK.md)"
    ]
  }
}
__FILE__
if ! grep -qF 'docs/framework/FRAMEWORK.md' .claude/settings.json; then
  echo "  note    .claude/settings.json exists: add \"Read(./docs/framework/FRAMEWORK.md)\" to permissions.ask"
fi
if [ ! -f .cursorignore ] || ! grep -qxF 'docs/framework/FRAMEWORK.md' .cursorignore; then
  printf '# Agents read docs/framework/SUMMARY.md; remove this line to let Cursor read the full design\ndocs/framework/FRAMEWORK.md\n' >> .cursorignore
  echo "  update  .cursorignore (docs/framework/FRAMEWORK.md)"
fi

for ig in .gates/ .agents/runs/; do
  if [ ! -f .gitignore ] || ! grep -qxF "$ig" .gitignore; then
    printf '%s\n' "$ig" >> .gitignore
    echo "  update  .gitignore ($ig)"
  fi
done

for f in scripts/gates/checks/*.sh; do chmod +x "$f"; done

echo
if command -v git >/dev/null 2>&1 && ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  git init -q && echo "  init    git repository"
fi
scripts/agents/sync | sed 's/^/  /'

# Brand-new detection: any source file outside the scaffold?
EXT_RE='\.(ts|tsx|js|jsx|mjs|cjs|py|go|rs|java|kt|kts|rb|php|cs|swift|scala|clj|cljs|ex|exs|vue|svelte|dart)$'
SRC_COUNT="$(find . \( -name .git -o -name node_modules -o -name scripts -o -name .agents -o -name .claude -o -name .cursor \) -prune -o -type f -print 2>/dev/null | grep -cE "$EXT_RE" || true)"
echo
if [ "$SRC_COUNT" -eq 0 ]; then
  echo "No source code detected: the bootstrap workflow will suggest the brand-new path."
else
  echo "Found $SRC_COUNT source file(s): the bootstrap workflow will suggest the existing-code path."
fi
echo "Done: $CREATED created, $SKIPPED skipped."
cat <<'NEXT'

Next steps
  1. Open your agent in this folder and say:  Follow .agents/workflows/bootstrap.md
     (first question: brand-new or existing code; then stack, observability, docs, tools, strict gates)
  2. Check the scaffold any time:            scripts/gates/run --scope all
  3. After editing AGENTS.md or .agents/:    scripts/agents/sync
NEXT
