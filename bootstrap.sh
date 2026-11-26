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

VERSION="1.4.0"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FRAMEWORK_URL="https://github.com/<owner>/<framework-repo>"
UPDATE_DOCS=0
PROJECT_NAME=""
TARGET_DIR="."
AREAS="frontend backend"
CI="none"
FORCE=0

usage() {
  awk 'NR > 2 && /^# =+$/ { exit } NR > 2 { sub(/^# ?/, ""); print }' "${BASH_SOURCE[0]}"
  exit "${1:-0}"
}

need() { [ "$2" -ge 2 ] || { echo "Missing value for $1" >&2; exit 1; }; }
URL_SET=0
while [ $# -gt 0 ]; do
  case "$1" in
    --name)   need "$1" $#; PROJECT_NAME="$2"; shift 2 ;;
    --dir)    need "$1" $#; TARGET_DIR="$2"; shift 2 ;;
    --areas)  need "$1" $#; AREAS="$2"; shift 2 ;;
    --ci)     need "$1" $#; CI="$2"; shift 2 ;;
    --force)  FORCE=1; shift ;;
    --framework-url) need "$1" $#; FRAMEWORK_URL="$2"; URL_SET=1; shift 2 ;;
    --update-framework-docs) UPDATE_DOCS=1; shift ;;
    -h|--help) usage 0 ;;
    --version) echo "$VERSION"; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage 1 ;;
  esac
done

case "$CI" in github|none) ;; *) echo "--ci must be 'github' or 'none'" >&2; exit 1 ;; esac
[ -n "$(printf '%s' "$AREAS" | tr -d '[:space:]')" ] || { echo "--areas needs at least one area name" >&2; exit 1; }
for a in $AREAS; do
  case "$a" in *[!a-z0-9_-]*|"") echo "Invalid area name: '$a' (use lowercase letters, digits, - or _)" >&2; exit 1 ;; esac
done

mkdir -p "$TARGET_DIR"
cd "$TARGET_DIR"
[ -n "$PROJECT_NAME" ] || PROJECT_NAME="$(sed -n '1s/^# \(.*\) — agent rules$/\1/p' AGENTS.md 2>/dev/null || true)"
[ -n "$PROJECT_NAME" ] || PROJECT_NAME="$(basename "$(pwd)")"
# Keep the framework link from an earlier run unless --framework-url is given
if [ "$URL_SET" -eq 0 ] && [ -f README.md ]; then
  prev_url="$(grep -m1 '^- Framework:' README.md | grep -oE 'https?://[^ )`]+' | head -n1 || true)"
  [ -n "$prev_url" ] && FRAMEWORK_URL="$prev_url"
fi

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

# append_line FILE LINE — add LINE once, keeping the file newline-terminated
append_line() {
  if [ -f "$1" ] && grep -qxF "$2" "$1"; then return 0; fi
  if [ -s "$1" ] && [ -n "$(tail -c 1 "$1")" ]; then printf '\n' >> "$1"; fi
  printf '%s\n' "$2" >> "$1"
  printf '  update  %s (%s)\n' "$1" "$2"
}

# write_framework_docs — copy the full design to docs/framework/FRAMEWORK.md (for humans; agents are kept out)
write_framework_docs() {
if [ -f "$SCRIPT_DIR/FRAMEWORK.md" ] && [ "$SCRIPT_DIR" != "$(pwd)/docs/framework" ]; then
  write_file docs/framework/FRAMEWORK.md < "$SCRIPT_DIR/FRAMEWORK.md"
else
  write_file docs/framework/FRAMEWORK.md <<'__FILE__'
# Framework design

The full design document was not found next to bootstrap.sh. Get it from {{FRAMEWORK_URL}}
and place it here.
__FILE__
fi
}

if [ "$UPDATE_DOCS" -eq 1 ]; then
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
> Everything you need is in this file, .agents/ and the project docs.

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
- Never open docs/framework/FRAMEWORK.md (~1,100 lines of design rationale) unless a human asks.
  If asked for one detail, read only that section.
- Never invent a business rule. No evidence → pending item in the PR (blocks merge).
- Never decide alone when code and docs disagree. Record both sides with evidence as a pending item.
- Never change, rename or delete existing tests without a decision: list its DEC- ID under
  "## Tests changed" in the PR (or a `Tests-changed: DEC-<n>` commit trailer). Adding tests is fine.
- Never skip or disable a test without `skip-reason: …` (or a DEC-/EX- ID) on the same line.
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
- Builder: do not refactor. Structure is the Refactorer's job, within its mandate
  (.agents/roles/refactorer.md). Nobody refactors for taste.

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
- Framework: [design](docs/framework/FRAMEWORK.md) · {{FRAMEWORK_URL}}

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
- Uses: <rule IDs from docs/domain/>
- New: <one per line as "PREFIX-R<n>: rule in full"; promoted to docs/domain/ after implementation>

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
| No secrets/PII in errors, logs, metric labels or span attributes | P0 | Reviewer |
| Existing tests changed, renamed or deleted only with a decision listed under "Tests changed" | P0 | test-edits gate + reviewer |
| No open pending items at merge | P0 | pending-items gate |
| No skipped tests without `skip-reason:` (or a DEC-/EX- ID) on the same line | P0 | skipped-tests gate |
| Module dependency rules | P1 | architecture gate |
| Reuse search recorded (`Reuse:`) | P1 | pr-lines gate + reviewer |
| New dependency justified (`Dependency:`) | P1 | pr-lines gate |
| No pattern/abstraction without concrete need | P1 | Reviewer |
| Inject/wrap only at I/O or volatile boundaries | P2 | Reviewer |
| No dead or commented-out code | P1 | Linter |
| Diff size reported | P3 | Gate report |
| File size warn/max (config) | P2/P1 | file-size gate |
| Function size warn/max (config) | P2/P1 | Linter |
| Max nesting (config) | P1 | Linter |
| CRAP below threshold | P1 | crap gate |
| Max parameters (config) | P2 | Linter |
| Small functions inside, narrow interfaces at module boundaries | P2 | Reviewer |
| Strict types, no `any`, typed public API | P1 | Type checker |
| No banned generic names | P1 | Linter |
| Names reveal side effects; glossary terms | P2 | Reviewer |
| Grep-unique names | P3 | Reviewer |
| No duplicated knowledge | P1 | Reviewer |
| Duplicated blocks above threshold | P1 | duplication gate |
| Two similar blocks are fine; extract on the third | P3 | Reviewer |
| Rule/decision/story references resolve | P1 | doc-refs gate |
| Comments: WHY not WHAT; provenance; keep existing | P2 | Reviewer |
| Public docstring: intent + one example | P2 | Linter + reviewer |
| Errors: value, expected shape, fix hint | P2 | Reviewer |
| Throw errors; no sentinel returns | P2 | Reviewer |
| Structured logs; no raw prints in server code | P2 | Linter |
| Defensive code only where the spec asks | P2 | Reviewer |
| Tests through public interfaces, observable outcomes | P1 | mutation gate + reviewer |
| Bug fix has a regression test | P1 | regression-test gate + reviewer |
| Named fakes for external I/O | P3 | Reviewer |
| Default formatter | P1 | format gate |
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
manifest_regex: (^|/)(package\.json|pyproject\.toml|requirements[^/]*\.txt|go\.mod|Cargo\.toml|pom\.xml|build\.gradle|build\.gradle\.kts|Gemfile|composer\.json|[^/]*\.csproj|pubspec\.yaml|mix\.exs|Package\.swift|deps\.edn|project\.clj|build\.sbt)$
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
- Sub-agents cannot talk to the human. A role that cannot continue returns `status: blocked` and names
  who can unblock it in `blocked_on`:
  - `planner` — a gap in the spec or a business-rule question. Spawn the Planner in decide mode. If it
    finds no evidence, record a pending item and continue with the safest reversible option; do not
    interrupt the human after the spec was approved.
  - `human` — only a human can answer (access, credentials, an external fact). Ask, then run the role
    again with the answer.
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
blocked_on: <planner | human>   (only when status is blocked)
```

## Routing
- `send-back` → restart the flow at the named role; increment `loop_round`; pass the full handoff log.
- Gate findings: surviving mutants or coverage gaps → Tester; behavior, lint, security → Builder;
  CRAP, duplication, size → Refactorer.
- Reviewer P0/P1 findings are routed the same way (tests → Tester; behavior → Builder; structure →
  Refactorer; docs or rules → Planner), count as a new round, and end with a fresh Reviewer.
- `loop_max_rounds` (.agents/config.md) counts send-backs, gate rounds and review rounds together. At
  the limit, stop and turn everything open into pending items.
- No story spec (e.g. a bug fix without one): keep `round: <n>` as the first line of
  `.agents/runs/<task-id>.md` instead of the spec's `state`.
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
orchestrated: false
description: One-time setup after bootstrap.sh — brand-new or existing project, stack and observability choices, docs, deterministic tools, strict gates.
roles: []
gates: scripts/gates/run --scope all
---
# Bootstrap (one time)

`bootstrap.sh` created the skeleton. This workflow does the parts that need judgment.
It runs in this session and is **not orchestrated**: the orchestrator and role restrictions do not apply.
It may change docs, `.agents/config.md`, `scripts/gates/stack.conf`, CI files, and create the walking
skeleton code and the observability module. Ask one question at a time. Do not write business features.
Do not invent business rules.
Read only the sections of docs/framework/FRAMEWORK.md you need for a step (grep the heading, then read
that range); never load the whole file.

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
Need an answer only a human can give → `status: blocked`, `blocked_on: human`, with the question.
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
Production code. Existing test assertions without a decision listed under "## Tests changed" in the PR.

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
- A gap in the spec → `status: blocked`, `blocked_on: planner`. Never invent the rule.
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
6. Never load docs/framework/FRAMEWORK.md: AGENTS.md and .agents/ hold the rules and procedures.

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
# Portable: bash 3.2+, GNU or BSD tools. File lists are newline-separated; loop over them with
# `while IFS= read -r f; do …; done < <(…)` so paths with spaces work and counters survive.

ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
CONFIG="$ROOT/.agents/config.md"

if git -C "$ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then IS_GIT=1; else IS_GIT=0; fi

# Check exit codes: 0 pass · 1 fail · 2 warn · 3 skip

# fm_get FILE KEY — top-level key from a file's YAML frontmatter (exact key match; empty if absent)
fm_get() {
  [ -f "$1" ] || return 0
  awk -v k="$2" '
    NR == 1 { if ($0 != "---") exit; next }
    $0 == "---" { exit }
    index($0, k ":") == 1 {
      v = substr($0, length(k) + 2); sub(/^[[:space:]]+/, "", v); sub(/[[:space:]]+$/, "", v)
      if (v ~ /^".*"$/) v = substr(v, 2, length(v) - 2)
      print v; exit
    }' "$1"
}

# cfg KEY [DEFAULT] — value from .agents/config.md frontmatter
cfg() {
  local v
  v="$(fm_get "$CONFIG" "$1")"
  if [ -n "$v" ]; then printf '%s' "$v"; else printf '%s' "${2:-}"; fi
}

say()  { printf '%s\n' "$*"; }

# list_files [PATH...] — tracked + untracked, not ignored; relative to ROOT; one per line
list_files() {
  if [ "$IS_GIT" -eq 1 ]; then
    { git -C "$ROOT" ls-files -- "$@"; git -C "$ROOT" ls-files --others --exclude-standard -- "$@"; } | sort -u
  else
    ( cd "$ROOT" && find "${@:-.}" \( -name .git -o -name node_modules -o -name dist -o -name build \
        -o -name target -o -name vendor -o -name .venv -o -name __pycache__ \) -prune -o -type f -print 2>/dev/null \
      | sed 's|^\./||' | sort -u )
  fi
}

# merge_base — commit to diff against: GATES_BASE if set; else origin/<base_branch>, then <base_branch>;
# else the empty tree (first commit, no base)
merge_base() {
  local ref mb base refs
  base="$(cfg base_branch main)"
  if [ -n "${GATES_BASE:-}" ]; then refs="$GATES_BASE"; else refs="origin/$base $base"; fi
  for ref in $refs; do
    if git -C "$ROOT" rev-parse --verify -q "$ref" >/dev/null 2>&1; then
      mb="$(git -C "$ROOT" merge-base HEAD "$ref" 2>/dev/null)" && { printf '%s' "$mb"; return; }
    fi
  done
  git -C "$ROOT" hash-object -t tree /dev/null
}

# changed_files — added/copied/modified since merge base (renames count as added), plus untracked
changed_files() {
  [ "$IS_GIT" -eq 1 ] || return 0
  local mb; mb="$(merge_base)"
  { git -C "$ROOT" diff --no-renames --name-only --diff-filter=ACM "$mb" 2>/dev/null
    git -C "$ROOT" ls-files --others --exclude-standard; } | sort -u
}

# scope_files — CHANGED_FILES or all files, depending on GATE_SCOPE
scope_files() {
  if [ "${GATE_SCOPE:-changed}" = "all" ] || [ "$IS_GIT" -eq 0 ]; then list_files
  else printf '%s\n' "${CHANGED_FILES:-}" | grep -v '^$' || true; fi
}

# in_areas PATH — true if PATH is inside one of the configured areas
in_areas() {
  local a
  for a in $(cfg areas); do case "$1" in "$a"/*) return 0 ;; esac; done
  return 1
}

# area_files — area files in scope, one per line
area_files() { scope_files | while IFS= read -r f; do in_areas "$f" && printf '%s\n' "$f"; done; return 0; }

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

# excepted RULE PATH — true if docs/engineering/exceptions.md waives RULE for PATH
# (cells are trimmed; surrounding backticks are ignored)
excepted() {
  [ -f "$ROOT/docs/engineering/exceptions.md" ] || return 1
  awk -F'|' -v r="$1" -v p="$2" '
    function clean(s) { gsub(/^[[:space:]`]+|[[:space:]`]+$/, "", s); return s }
    /^\|[[:space:]]*`?EX-[0-9]+/ { if (clean($3) == r && clean($4) == p) { found = 1; exit } }
    END { exit found ? 0 : 1 }' "$ROOT/docs/engineering/exceptions.md"
}

# pr_body — contents of PR_BODY_FILE (may be empty)
pr_body() { [ -n "${PR_BODY_FILE:-}" ] && [ -s "$PR_BODY_FILE" ] && cat "$PR_BODY_FILE"; return 0; }

# commit_messages — messages since merge base
commit_messages() {
  [ "$IS_GIT" -eq 1 ] || return 0
  local mb; mb="$(merge_base)"
  git -C "$ROOT" log --format=%B "$mb..HEAD" 2>/dev/null || true
}

# living_docs — docs subject to TL;DR/Detail structure and budgets, one per line
living_docs() {
  list_files ARCHITECTURE.md docs/domain docs/decisions docs/stories \
    | grep -E '\.md$' | grep -vE '(^|/)_template\.md$|^docs/stories/archive/|^docs/stories/(.*/)?README\.md$' || true
}

# tldr_lines FILE — non-empty lines of the TL;DR section
tldr_lines() {
  awk '/^## TL;DR/ { s=1; next } /^## / { if (s) exit } s && NF { n++ } END { print n+0 }' "$1"
}

# line_count FILE — number of lines (portable)
line_count() { awk 'END { print NR }' "$1"; }
__FILE__

write_exec scripts/gates/run <<'__FILE__'
#!/usr/bin/env bash
# Single entry point for all gates. Same command locally, in agent sessions and in CI.
#
#   scripts/gates/run [--workflow plan|implement|bug-fix|auto]
#                     [--scope changed|all] [--pr-body FILE] [--only "GATE [GATE…]"] [--list]
#
# --workflow auto reads "Workflow: <name>" from the PR body (default: implement).
# A plan run that changes files outside docs/ is checked with the implement gate set.
# Exit 0 when no gate fails. Report: .gates/report.md
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
. "$HERE/lib.sh"
cd "$ROOT" || exit 1

WORKFLOW="implement"; GATE_SCOPE="changed"; ONLY=""; LIST=0
PR_BODY_FILE="${PR_BODY_FILE:-}"
need() { [ "$2" -ge 2 ] || { echo "Missing value for $1" >&2; exit 2; }; }
while [ $# -gt 0 ]; do
  case "$1" in
    --workflow) need "$1" $#; WORKFLOW="$2"; shift 2 ;;
    --scope)    need "$1" $#; GATE_SCOPE="$2"; shift 2 ;;
    --pr-body)  need "$1" $#; PR_BODY_FILE="$2"; shift 2 ;;
    --only)     need "$1" $#; ONLY="$2"; shift 2 ;;
    --list)     LIST=1; shift ;;
    -h|--help)  sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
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

# /plan only changes docs. Anything else in the diff gets the implement gate set.
if [ "$WORKFLOW" = "plan" ] && [ "$IS_GIT" -eq 1 ]; then
  non_docs="$(printf '%s\n' "$CHANGED_FILES" | grep -v '^$' | grep -vE '^docs/|^ARCHITECTURE\.md$|^README\.md$' || true)"
  if [ -n "$non_docs" ]; then
    echo "note: plan changes only docs, but other files changed — using the implement gate set:"
    printf '%s\n' "$non_docs" | head -n 5 | sed 's/^/  /'
    WORKFLOW="implement"
  fi
fi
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
  plan)      GATES="$DOCS observability pending-items" ;;
  implement) GATES="$BASICS $BEHAVIOR $QUALITY $SECURITY perf $DIFF observability $DOCS pending-items" ;;
  bug-fix)   GATES="$BASICS $BEHAVIOR $QUALITY $SECURITY perf $DIFF regression-test observability $DOCS pending-items" ;;
esac
[ -n "$ONLY" ] && GATES="$ONLY"
for g in $GATES; do
  case "$g" in *[!a-z0-9-]*|-*) echo "Invalid gate name: $g" >&2; exit 2 ;; esac
done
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
    if [ "$rc" -eq 0 ]; then record "$g" PASS ""; else record "$g" FAIL "exit $rc — see $log"; FAILS=$((FAILS+1)); fi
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
    [ -s "$LOGDIR/$g.log" ] || continue
    if printf '%s' "$RESULTS" | grep -qE "^$g\|(FAIL|WARN)\|"; then
      echo "<details><summary>$g</summary>"; echo; echo '```'; tail -n 40 "$LOGDIR/$g.log"; echo '```'; echo "</details>"
    fi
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
# Every living doc has "## TL;DR" (1..doc_tldr_max non-empty lines) and "## Detail";
# story specs sit in the folder that matches their status.
. "$(cd "$(dirname "$0")/.." && pwd)/lib.sh"; cd "$ROOT" || exit 1
max="$(cfg doc_tldr_max 5)"; fails=0; warns=0; n=0
while IFS= read -r f; do
  [ -f "$f" ] || continue
  n=$((n+1))
  if ! grep -qE '^## TL;DR' "$f"; then say "FAIL $f: missing '## TL;DR'"; fails=$((fails+1)); continue; fi
  grep -qE '^## Detail' "$f" || { say "FAIL $f: missing '## Detail'"; fails=$((fails+1)); }
  l="$(tldr_lines "$f")"
  if [ "$l" -eq 0 ]; then say "FAIL $f: TL;DR is empty"; fails=$((fails+1))
  elif [ "$l" -gt "$max" ]; then say "FAIL $f: TL;DR has $l lines (max $max)"; fails=$((fails+1)); fi
  if awk '/^## TL;DR/{s=1;next} /^## /{if(s)exit} s' "$f" | grep -qE '^<.*>$'; then
    say "WARN $f: TL;DR still holds a template placeholder"; warns=$((warns+1))
  fi
  case "$f" in
    docs/stories/*)
      st="$(fm_get "$f" status)"
      case "$f" in
        docs/stories/backlog/*/*|docs/stories/*/*/*) say "FAIL $f: unexpected folder (use docs/stories/, backlog/ or archive/)"; fails=$((fails+1)) ;;
        docs/stories/backlog/*)
          [ "$st" = "approved" ] || { say "FAIL $f: status '$st' in backlog/ (only 'approved' belongs there)"; fails=$((fails+1)); } ;;
        docs/stories/*/*) say "FAIL $f: unexpected folder (use docs/stories/, backlog/ or archive/)"; fails=$((fails+1)) ;;
        *)
          case "$st" in
            proposed|in_progress|pending|implemented) ;;
            approved) say "FAIL $f: approved specs belong in docs/stories/backlog/"; fails=$((fails+1)) ;;
            *) say "FAIL $f: unknown status '$st'"; fails=$((fails+1)) ;;
          esac ;;
      esac ;;
  esac
done < <(living_docs)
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
    AGENTS.md) cfg agents_md_max 200 ;;
    ARCHITECTURE.md) cfg architecture_max 300 ;;
    docs/stories/*) cfg story_spec_max 150 ;;
    docs/decisions/*) cfg decision_max 80 ;;
    docs/domain/*) cfg domain_doc_max 200 ;;
  esac
}
while IFS= read -r f; do
  [ -f "$f" ] || continue
  n=$((n+1)); b="$(budget_for "$f")"; [ -n "$b" ] || continue
  l="$(line_count "$f")"; hard=$(( b + b * tol / 100 ))
  if [ "$l" -gt "$hard" ]; then say "FAIL $f: $l lines (budget $b, hard limit $hard with ${tol}% tolerance) — split it"; fails=$((fails+1))
  elif [ "$l" -gt "$b" ]; then say "WARN $f: $l lines (budget $b; within ${tol}% tolerance)"; warns=$((warns+1)); fi
done < <({ echo AGENTS.md; living_docs; })
[ "$fails" -gt 0 ] && { say "$fails doc(s) over the hard limit"; exit 1; }
[ "$warns" -gt 0 ] && { say "$n docs checked, $warns within tolerance"; exit 2; }
say "$n docs within budget"
__FILE__

write_file scripts/gates/checks/doc-refs.sh <<'__FILE__'
#!/usr/bin/env bash
# Decision, story, rule and exception IDs referenced in code and living docs exist;
# repo paths mentioned in living docs exist.
# A rule ID is *defined* only in a domain doc's Rules table (first cell) or as "<ID>: <rule>" in a story
# spec; every other mention is a reference that must resolve to a definition.
. "$(cd "$(dirname "$0")/.." && pwd)/lib.sh"; cd "$ROOT" || exit 1
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
RID='[A-Z]{2,6}-R[0-9]+'

list_files docs/decisions | grep -oE 'DEC-[0-9]+' | sort -u > "$tmp/dec"
list_files docs/stories   | grep -oE 'ST-[0-9]+'  | sort -u > "$tmp/st"
while IFS= read -r f; do
  [ -f "$f" ] || continue
  grep -oE "^\|[[:space:]]*\`?$RID" "$f" | grep -oE "$RID"
  grep -oE "$RID\`?:" "$f" | grep -oE "$RID"
done < <(list_files docs/domain docs/stories | grep -E '\.md$' | grep -vE '_template\.md$|^docs/stories/archive/') \
  | sort -u > "$tmp/rules"
grep -oE '^\|[[:space:]]*`?EX-[0-9]+' docs/engineering/exceptions.md 2>/dev/null | grep -oE 'EX-[0-9]+' | sort -u > "$tmp/ex"

{ while IFS= read -r a; do list_files "$a"; done < <(cfg areas | tr ' ' '\n'); living_docs; } \
  | grep -v '_template\.md$' | sort -u > "$tmp/scan"

: > "$tmp/out"
check() { # pattern id-list label
  while IFS= read -r f; do
    [ -f "$f" ] || continue
    grep -InoE "$1" "$f" 2>/dev/null | while IFS= read -r h; do
      id="${h#*:}"; line="${h%%:*}"
      grep -qxF "$id" "$2" || echo "FAIL $f:$line: $3 $id does not exist"
    done
  done < "$tmp/scan" >> "$tmp/out"
}
check 'DEC-[0-9]+' "$tmp/dec" decision
check 'ST-[0-9]+' "$tmp/st" story
check "$RID" "$tmp/rules" rule
check 'EX-[0-9]+' "$tmp/ex" exception

# Paths in backticks inside living docs
roots="docs scripts .agents $(cfg areas)"
while IFS= read -r f; do
  [ -f "$f" ] || continue
  grep -noE '`[^` ]+`' "$f" 2>/dev/null | while IFS= read -r m; do
    line="${m%%:*}"; p="${m#*:}"; p="${p#\`}"; p="${p%\`}"
    case "$p" in *'<'*|*'*'*|*'{'*|*'$'*|*'('*|http*) continue ;; esac
    first="${p%%/*}"; [ "$first" != "$p" ] || continue
    for r in $roots; do
      if [ "$first" = "$r" ] && [ ! -e "$p" ]; then echo "FAIL $f:$line: path $p does not exist"; fi
    done
  done
done < <(living_docs) >> "$tmp/out"

if [ -s "$tmp/out" ]; then cat "$tmp/out"; say "$(grep -c . "$tmp/out") broken reference(s)"; exit 1; fi

# Expired exceptions
today="$(date +%Y-%m-%d)"
exp="$(awk -F'|' -v t="$today" '
  function clean(s) { gsub(/^[[:space:]`]+|[[:space:]`]+$/, "", s); return s }
  /^\|[[:space:]]*`?EX-[0-9]+/ { d = clean($6); if (d != "" && d < t) print clean($2) " (review by " d ")" }' \
  docs/engineering/exceptions.md 2>/dev/null)"
if [ -n "$exp" ]; then
  printf '%s\n' "$exp" | sed 's/^/WARN expired exception: /'
  say "references ok; expired exception(s) need review"; exit 2
fi
say "all references resolve"
__FILE__

write_file scripts/gates/checks/mermaid.sh <<'__FILE__'
#!/usr/bin/env bash
# Mermaid blocks in living docs and docs/framework parse (requires mmdc).
. "$(cd "$(dirname "$0")/.." && pwd)/lib.sh"; cd "$ROOT" || exit 1
command -v mmdc >/dev/null 2>&1 || { say "mmdc not installed (npm i -g @mermaid-js/mermaid-cli) — skipped"; exit 3; }
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
fails=0; n=0
while IFS= read -r f; do
  [ -f "$f" ] || continue
  rm -f "$tmp"/b-*.mmd
  awk -v out="$tmp/b" '
    /^```mermaid/ { i++; fn = out "-" i ".mmd"; inb = 1; next }
    /^```/ && inb { inb = 0; close(fn); next }
    inb { print > fn }' "$f"
  for b in "$tmp"/b-*.mmd; do
    [ -f "$b" ] || continue
    n=$((n+1))
    if ! mmdc -q -i "$b" -o "$tmp/out.svg" >/dev/null 2>"$tmp/err"; then
      say "FAIL $f: invalid mermaid block"; sed 's/^/    /' "$tmp/err" | head -n 5; fails=$((fails+1))
    fi
  done
done < <({ living_docs; list_files docs/framework | grep -E '\.md$'; })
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
fails=0; warns=0; n=0
while IFS= read -r f; do
  [ -f "$f" ] || continue
  n=$((n+1)); l="$(line_count "$f")"
  if [ "$l" -gt "$max" ]; then
    if excepted file-size "$f"; then say "WARN $f: $l lines (excepted)"; warns=$((warns+1))
    else say "FAIL $f: $l lines (max $max) — split by responsibility"; fails=$((fails+1)); fi
  elif [ "$l" -gt "$warn" ]; then say "WARN $f: $l lines (warn at $warn)"; warns=$((warns+1)); fi
done < <(area_files | grep -E "$ext" || true)
[ "$fails" -gt 0 ] && { say "$fails file(s) over the limit"; exit 1; }
[ "$warns" -gt 0 ] && { say "$n file(s) checked, $warns warning(s)"; exit 2; }
say "$n file(s) checked"
__FILE__

write_file scripts/gates/checks/test-edits.sh <<'__FILE__'
#!/usr/bin/env bash
# Existing tests are behavior guardians: removed or changed lines in existing test files, deleted test
# files and renamed test files need a decision. Accepted only from the PR body's "## Tests changed"
# section or a "Tests-changed: DEC-<n>" commit trailer, and every referenced decision must exist.
. "$(cd "$(dirname "$0")/.." && pwd)/lib.sh"; cd "$ROOT" || exit 1
[ "$IS_GIT" -eq 1 ] || { say "not a git repository — skipped"; exit 3; }
[ "${GATE_SCOPE:-changed}" = "changed" ] || { say "only meaningful on changed scope — skipped"; exit 3; }
tre="$(cfg test_regex)"; mb="$(merge_base)"
touched="$( { git diff --no-renames --numstat --diff-filter=M "$mb" 2>/dev/null | awk -F'\t' '$2 > 0 { print $3 }'
              git diff --no-renames --name-only --diff-filter=D "$mb" 2>/dev/null; } | grep -E "$tre" | sort -u || true)"
[ -n "$touched" ] || { say "no existing test assertions changed"; exit 0; }

refs="$( { pr_body | awk '/^## Tests changed/ { s=1; next } /^## / { s=0 } s'
           commit_messages | grep -E '^Tests-changed:'; } | grep -oE 'DEC-[0-9]+' | sort -u || true)"
if [ -z "$refs" ]; then
  printf '%s\n' "$touched" | sed 's/^/FAIL changed, renamed or deleted existing test: /'
  say "existing tests changed without a decision: list DEC-<n> under '## Tests changed' in the PR body, or add a 'Tests-changed: DEC-<n>' commit trailer"
  exit 1
fi
missing=""
for d in $refs; do list_files docs/decisions | grep -qE "(^|/)$d([^0-9]|$)" || missing="$missing $d"; done
if [ -n "$missing" ]; then
  say "FAIL referenced decision(s) not found in docs/decisions/:$missing"
  say "existing tests changed with a decision that does not exist"; exit 1
fi
printf '%s\n' "$touched" | sed 's/^/changed: /'
say "existing tests changed under $(echo $refs) — reviewer must confirm the decision covers them"
__FILE__

write_file scripts/gates/checks/skipped-tests.sh <<'__FILE__'
#!/usr/bin/env bash
# No skipped or disabled tests without a reason on the same line:
# "skip-reason:" or a decision/exception ID (DEC-<n>, EX-<n>), in a comment or the skip argument.
. "$(cd "$(dirname "$0")/.." && pwd)/lib.sh"; cd "$ROOT" || exit 1
tre="$(cfg test_regex)"; sre="$(cfg skip_regex)"
[ -n "$sre" ] || { say "skip_regex not configured — skipped"; exit 3; }
ok='skip-reason:|DEC-[0-9]+|EX-[0-9]+'
tmp="$(mktemp)"; trap 'rm -f "$tmp"' EXIT
if [ "${GATE_SCOPE:-changed}" = "all" ] || [ "$IS_GIT" -eq 0 ]; then
  while IFS= read -r f; do
    [ -f "$f" ] || continue
    grep -nE "$sre" "$f" 2>/dev/null | grep -vE "$ok" | awk -v f="$f" '{ print f ":" $0 }' >> "$tmp"
  done < <(list_files | grep -E "$tre" || true)
else
  mb="$(merge_base)"
  while IFS= read -r f; do
    [ -f "$f" ] || continue
    if git ls-files --error-unmatch -- "$f" >/dev/null 2>&1; then
      git diff --no-renames -U0 "$mb" -- "$f" | grep -E '^\+[^+]' | sed 's/^+//'
    else cat "$f"; fi | grep -E "$sre" | grep -vE "$ok" | while IFS= read -r l; do printf '%s: %s\n' "$f" "$l"; done >> "$tmp"
  done < <(printf '%s\n' "${CHANGED_FILES:-}" | grep -E "$tre" || true)
fi
[ -s "$tmp" ] || { say "no unexplained skips"; exit 0; }
sed 's/^/FAIL /' "$tmp"
say "skipped tests need 'skip-reason:' (or a DEC-/EX- ID) on the same line"; exit 1
__FILE__

write_file scripts/gates/checks/pr-lines.sh <<'__FILE__'
#!/usr/bin/env bash
# PR body has a filled "Reuse:" line, and a filled "Dependency:" line when a manifest changed.
. "$(cd "$(dirname "$0")/.." && pwd)/lib.sh"; cd "$ROOT" || exit 1
body="$(pr_body)"
[ -n "$body" ] || { say "no PR body (--pr-body FILE or PR_BODY_FILE) — skipped"; exit 3; }
fails=0
printf '%s\n' "$body" | grep -qE '^Reuse:[[:space:]]*[^[:space:]<]' || { say "FAIL missing or unfilled 'Reuse:' line"; fails=$((fails+1)); }
mre="$(cfg manifest_regex)"
manifests="$(printf '%s\n' "${CHANGED_FILES:-}" | grep -E "$mre" | tr '\n' ' ' || true)"
if [ -n "$manifests" ]; then
  printf '%s\n' "$body" | grep -qE '^Dependency:[[:space:]]*[^[:space:]<]' \
    || { say "FAIL manifest changed ($manifests) but 'Dependency:' line is missing or unfilled"; fails=$((fails+1)); }
fi
[ "$fails" -gt 0 ] && exit 1
say "PR lines present"
__FILE__

write_file scripts/gates/checks/traceability.sh <<'__FILE__'
#!/usr/bin/env bash
# Every criterion of a story spec in in_progress/implemented appears in at least one test file.
. "$(cd "$(dirname "$0")/.." && pwd)/lib.sh"; cd "$ROOT" || exit 1
tre="$(cfg test_regex)"
tests="$(mktemp)"; trap 'rm -f "$tests"' EXIT
while IFS= read -r a; do list_files "$a"; done < <(cfg areas | tr ' ' '\n') | grep -E "$tre" > "$tests" || true
fails=0; n=0
while IFS= read -r spec; do
  case "$(fm_get "$spec" status)" in in_progress|implemented) ;; *) continue ;; esac
  while IFS= read -r ac; do
    [ -n "$ac" ] || continue
    n=$((n+1)); found=0
    while IFS= read -r t; do
      [ -f "$t" ] && grep -qF -- "$ac" "$t" && { found=1; break; }
    done < "$tests"
    [ "$found" -eq 1 ] || { say "FAIL $spec: $ac has no test"; fails=$((fails+1)); }
  done < <(grep -oE '^#+[[:space:]]+ST-[0-9]+-AC[0-9]+' "$spec" | grep -oE 'ST-[0-9]+-AC[0-9]+' | sort -u)
done < <(list_files docs/stories | grep -E '^docs/stories/ST-[0-9]+[^/]*\.md$' || true)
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
  ext="$(cfg source_ext_regex '\.[a-z]+$')"
  while IFS= read -r f; do
    [ -f "$f" ] || continue
    inside=0; for m in $mods; do case "$f" in "$m"/*|"$m") inside=1 ;; esac; done
    [ "$inside" -eq 1 ] && continue
    hits="$(grep -nE "$vre" "$f" 2>/dev/null || true)"
    if [ -n "$hits" ]; then
      printf '%s\n' "$hits" | awk -v f="$f" '{ print "FAIL " f ":" $0 " (vendor SDK outside the observability module)" }'
      fails=$((fails+1))
    fi
  done < <(area_files | grep -E "$ext" || true)
fi

# 3. Story specs (approved and later) have a filled Observability section
while IFS= read -r spec; do
  case "$(fm_get "$spec" status)" in approved|in_progress|pending|implemented) ;; *) continue ;; esac
  if ! grep -qE '^### Observability' "$spec"; then say "FAIL $spec: missing '### Observability' section"; fails=$((fails+1)); continue; fi
  sec="$(awk '/^### Observability/ { s=1; next } /^# |^## |^### / { if (s) exit } s' "$spec")"
  if [ -z "$(printf '%s' "$sec" | tr -d '[:space:]')" ]; then say "FAIL $spec: Observability section is empty"; fails=$((fails+1))
  elif printf '%s\n' "$sec" | grep -qE '<[A-Za-z][^>]*>'; then say "FAIL $spec: Observability section has unfilled placeholders"; fails=$((fails+1)); fi
done < <(living_docs | grep -E '^docs/stories/(backlog/)?ST-[0-9]+[^/]*\.md$' || true)

[ "$fails" -gt 0 ] && { say "$fails observability problem(s)"; exit 1; }
[ "$warns" -gt 0 ] && { say "observability not configured yet ($warns setting(s))"; exit 2; }
say "observability checks pass"
__FILE__

write_file scripts/gates/checks/pending-items.sh <<'__FILE__'
#!/usr/bin/env bash
# Pending items block merge: the PR body's "## Pending items" section must say "none".
. "$(cd "$(dirname "$0")/.." && pwd)/lib.sh"; cd "$ROOT" || exit 1
body="$(pr_body)"
[ -n "$body" ] || { say "no PR body (--pr-body FILE or PR_BODY_FILE) — skipped"; exit 3; }
printf '%s\n' "$body" | grep -qE '^## Pending items' || { say "FAIL PR body has no '## Pending items' section"; exit 1; }
items="$(printf '%s\n' "$body" | awk '/^## Pending items/ { s=1; next } /^## / { s=0 } s' \
  | sed -e 's/<!--.*-->//g' | grep -vE '^[[:space:]]*$' | grep -viE '^[[:space:]]*[-*]?[[:space:]]*none[[:space:]]*\.?[[:space:]]*$' || true)"
[ -z "$items" ] && { say "no pending items"; exit 0; }
printf '%s\n' "$items" | sed 's/^/FAIL pending: /'
say "$(printf '%s\n' "$items" | grep -c .) pending item(s) — resolve them or get a human decision before merge"; exit 1
__FILE__

write_file scripts/gates/checks/regression-test.sh <<'__FILE__'
#!/usr/bin/env bash
# /bug-fix must add a test (new test file or added lines in a test file).
. "$(cd "$(dirname "$0")/.." && pwd)/lib.sh"; cd "$ROOT" || exit 1
[ "$IS_GIT" -eq 1 ] || { say "not a git repository — skipped"; exit 3; }
[ "${GATE_SCOPE:-changed}" = "changed" ] || { say "only meaningful on changed scope — skipped"; exit 3; }
tre="$(cfg test_regex)"; mb="$(merge_base)"
added="$( { git diff --no-renames --name-only --diff-filter=A "$mb" 2>/dev/null
            git ls-files --others --exclude-standard
            git diff --no-renames --numstat --diff-filter=M "$mb" 2>/dev/null | awk -F'\t' '$1 > 0 { print $3 }'; } \
          | grep -E "$tre" | sort -u || true)"
if [ -n "$added" ]; then printf '%s\n' "$added" | sed 's/^/test: /'; say "regression test present"; exit 0; fi
say "FAIL bug fix without a new or extended test"; exit 1
__FILE__

# =============================================================================
# Adapter generator
# =============================================================================

write_exec scripts/agents/sync <<'__FILE__'
#!/usr/bin/env bash
# Generates tool-specific agent files from AGENTS.md and .agents/.
#   scripts/agents/sync           write generated files (never overwrites hand-written files)
#   scripts/agents/sync --force   also overwrite hand-written files at generated paths
#   scripts/agents/sync --check   fail if generated files are stale, orphaned or blocked by hand-written files
# Adapters are listed in .agents/config.md (adapters: claude codex cursor copilot [antigravity]).
# Model settings: a file's model_<tool> → <tool>_<tier> in config; effort: file → effort_<tier>.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../gates/lib.sh
. "$HERE/../gates/lib.sh"
cd "$ROOT"

MODE="write"
case "${1:-}" in --check) MODE="check" ;; --force) MODE="force" ;; "") ;; *) echo "Unknown option: $1" >&2; exit 2 ;; esac
OUT="$(mktemp -d)"; trap 'rm -rf "$OUT"' EXIT
MARK="GENERATED by scripts/agents/sync"
GEN_MD="<!-- $MARK from AGENTS.md and .agents/ — do not edit. -->"
GEN_HASH="# $MARK from .agents/ — do not edit."
GENERATED=""
ORCH=".agents/orchestrator.md"
TQ="'''"
ADAPTER_PATHS="CLAUDE.md .claude/commands .claude/agents .codex/agents .agents/agents .cursor/rules .github/copilot-instructions.md"

body()  { awk 'NR==1 && $0=="---" { s=1; next } s==1 && $0=="---" { s=2; next } s!=1 { print }' "$1"; }
# track PATH — register a generated file and create its folder in the staging dir
track() { mkdir -p "$(dirname "$OUT/$1")"; GENERATED="$GENERATED $1"; }
model_for() {
  local m t
  m="$(fm_get "$2" "model_$1")"; [ -n "$m" ] && { printf '%s' "$m"; return; }
  t="$(fm_get "$2" tier)"; [ -n "$t" ] && cfg "$1_$t"; return 0
}
effort_for() {
  local e t
  e="$(fm_get "$1" effort)"; [ -n "$e" ] && { printf '%s' "$e"; return; }
  t="$(fm_get "$1" tier)"; [ -n "$t" ] && cfg "effort_$t"; return 0
}
toml_str() { printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'; }
yaml_str() { printf '"%s"' "$(printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g')"; }
agent_files() { for f in .agents/roles/*.md .agents/subtasks/*.md; do [ -f "$f" ] && echo "$f"; done; return 0; }
workflow_files() { for f in .agents/workflows/*.md; do [ -f "$f" ] && echo "$f"; done; return 0; }

for adapter in $(cfg adapters "claude codex cursor copilot"); do
  case "$adapter" in
    claude)
      track CLAUDE.md
      { echo "$GEN_MD"; echo; cat AGENTS.md; } > "$OUT/CLAUDE.md"
      om="$(model_for claude "$ORCH")"; oe="$(effort_for "$ORCH")"
      for wf in $(workflow_files); do
        name="$(fm_get "$wf" name)"; dest=".claude/commands/$name.md"; track "$dest"
        { echo "---"; echo "description: $(yaml_str "$(fm_get "$wf" description)")"
          if [ -n "$om" ]; then echo "model: $om"; fi
          if [ -n "$oe" ]; then echo "effort: $oe"; fi
          echo "---"; echo "$GEN_MD"; echo
          if [ "$(fm_get "$wf" orchestrated)" = "false" ]; then
            echo "Run \`$wf\` in this session. It is a one-time setup, not an orchestrated workflow."
          else
            echo "You are the orchestrator: follow \`$ORCH\`. Run the workflow in \`$wf\` exactly."
          fi
          echo; echo "Request: \$ARGUMENTS"; } > "$OUT/$dest"
      done
      for f in $(agent_files); do
        name="$(fm_get "$f" name)"; model="$(model_for claude "$f")"; effort="$(effort_for "$f")"
        turns="$(fm_get "$f" max_turns)"; dest=".claude/agents/$name.md"; track "$dest"
        { echo "---"; echo "name: $name"; echo "description: $(yaml_str "$(fm_get "$f" description)")"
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
        { echo "---"; echo "name: $name"; echo "description: $(yaml_str "$(fm_get "$f" description)")"
          if [ -n "$model" ]; then echo "model: $model"; fi
          echo "mainAgent: $main"; echo "subagent: $sub"; echo "---"; echo "$GEN_MD"; body "$f"; } > "$OUT/$dest"
      done
      ;;
    cursor)
      track .cursor/rules/agents.mdc
      { echo "---"; echo "description: \"Project agent rules\""; echo "alwaysApply: true"; echo "---"
        echo "$GEN_MD"; echo; cat AGENTS.md; } > "$OUT/.cursor/rules/agents.mdc"
      for wf in $(workflow_files); do
        name="$(fm_get "$wf" name)"; dest=".cursor/rules/workflow-$name.mdc"; track "$dest"
        { echo "---"; echo "description: $(yaml_str "Workflow /$name — $(fm_get "$wf" description) Apply when the user asks for /$name.")"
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

is_generated() { grep -qF "$MARK" "$1" 2>/dev/null; }
in_list() { case " $GENERATED " in *" $1 "*) return 0 ;; esac; return 1; }

stale=""; blocked=""; orphans=""; written=""
for f in $GENERATED; do
  if [ -e "$f" ] && ! is_generated "$f" && [ "$MODE" != "force" ]; then blocked="$blocked $f"; continue; fi
  cmp -s "$OUT/$f" "$f" && continue
  if [ "$MODE" = "check" ]; then stale="$stale $f"
  else mkdir -p "$(dirname "$f")"; cp "$OUT/$f" "$f"; written="$written $f"; fi
done
# Orphans: generated files no longer produced (a removed role, workflow or adapter)
for p in $ADAPTER_PATHS; do
  [ -e "$p" ] || continue
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    in_list "$f" && continue
    is_generated "$f" || continue
    if [ "$MODE" = "check" ]; then orphans="$orphans $f"; else rm -f "$f"; orphans="$orphans $f"; fi
  done < <(find "$p" -type f 2>/dev/null)
done

if [ -n "$blocked" ]; then
  echo "hand-written files at generated paths (not overwritten):"; for f in $blocked; do echo "  $f"; done
  echo "  merge their content into AGENTS.md or .agents/, delete them, then run scripts/agents/sync (or use --force)"
fi
if [ "$MODE" = "check" ]; then
  if [ -n "$stale$orphans$blocked" ]; then
    [ -n "$stale" ] && { echo "stale or hand-edited:"; for f in $stale; do echo "  $f"; done; }
    [ -n "$orphans" ] && { echo "orphaned (no longer generated):"; for f in $orphans; do echo "  $f"; done; }
    echo "run scripts/agents/sync"; exit 1
  fi
  echo "adapters up to date ($(echo $GENERATED | wc -w | tr -d ' ') files)"
else
  echo "generated: $(echo $GENERATED | wc -w | tr -d ' ') files, updated:${written:- none}"
  [ -n "$orphans" ] && echo "removed orphaned:$orphans"
  exit 0
fi
__FILE__

# =============================================================================
# PR template and CI
# =============================================================================

write_file .github/pull_request_template.md <<'__FILE__'
## TL;DR
<!-- ≤5 lines a nontechnical reader can follow -->

## Pending items
<!-- Anything needing a human decision. The pending-items gate fails unless this section says "none". -->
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
<!-- Existing tests changed, renamed or removed, each with its decision ID (DEC-<n>). The test-edits gate
     reads decision IDs only from this section (or a "Tests-changed: DEC-<n>" commit trailer). "none" if only additions. -->
- none

## Less code
Reuse: <!-- where you searched; what you reused, or why nothing fit -->
Dependency: <!-- "name — reason", or "none" -->

## Observability
<!-- Logs, metrics, spans and alerts added, or "none — reason". -->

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

# Read guards: keep agents out of the full framework document (design rationale for humans)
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
  append_line .cursorignore '# Keeps the framework design out of agent context; remove the next line to let Cursor read it'
  append_line .cursorignore 'docs/framework/FRAMEWORK.md'
fi

for ig in .gates/ .agents/runs/; do append_line .gitignore "$ig"; done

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
