# [DNA_TAG]
# ORIGIN: Moto4_A9
# PILLAR: valet_concierge
# PATH: meatwatch_v2.py
# LAST_SYNC: 2026-08-02T01:12:54Z
# [/DNA_TAG]
"""
MEATWATCH -- constraint parser and agent selector for Pancho Villa.

MEATWATCH is the bullet: it reads the prompt and emits a plan. It never launches
anything. Pancho aims and fires. This separation keeps MEATWATCH pure logic with
zero side effects -- trivially testable, no tmux, no eval, no process spawning.

Agent selection uses weighted scoring with a floor (the same approach as Syntax's
domain detection): each signal contributes weight to one or more agents, and an
agent is only included if its score clears AGENT_FLOOR. This avoids the brittle
"any keyword match fires the agent" problem where overlapping words (a security
"review" accidentally triggering the analysis agent) pull in surprise agents.

Contract: stdout is JSON by default. That is the interface Pancho consumes.
--pretty switches to a human-readable plan for eyeballing.
"""

from __future__ import annotations

import re
import sys
import json
from dataclasses import dataclass, field, asdict
from enum import Enum
from typing import Optional, Callable


class Agent(str, Enum):
    GEMINI = "gemini"           # backend / script generation
    FREEBUFF = "freebuff"       # security review
    VIBE = "vibe"               # frontend (React Native)
    PYTCH = "pytch"             # documentation
    VERTICAL_AI = "vertical-ai" # cross-project analysis & consistency
    DNA = "dna"                 # timeline & roadmap
    MOLT = "molt"               # supervision & polish
    FRONT_DESK = "front-desk"   # pricing & tiers
    ZEROCLAW = "zeroclaw"       # deployment


# Deploy targets we recognize by name. A frozenset, not an Enum -- the value is
# just a string passed through to the deploy agent; an Enum bought nothing but
# an .upper()/KeyError dance.
DEPLOY_TARGETS = frozenset({
    "render", "railway", "heroku", "vercel", "netlify",
    "docker", "termux", "local", "fly", "cloudflare",
})

DATABASES = frozenset({"sqlite", "postgres", "postgresql", "mongodb", "mysql"})


@dataclass
class Signal:
    """
    One detection rule. A match adds `weight` to each agent in `agents` and,
    if `key` is set, records a constraint whose value comes from `extract`.
    """
    pattern: re.Pattern
    agents: tuple[Agent, ...]
    weight: float
    key: Optional[str] = None
    extract: Optional[Callable[[re.Match], str]] = None


def _kw(*words: str) -> re.Pattern:
    """Word-boundary, case-insensitive alternation over literal phrases."""
    alt = "|".join(re.escape(w) for w in words)
    return re.compile(rf"(?<!\w)(?:{alt})(?!\w)", re.I)


# Signal table. Weights are deliberate: a phrase that almost certainly implies an
# agent ("react native" -> VIBE) is heavy; an overloaded word that only weakly
# implies it ("review" -> analysis) is light, so it can't fire an agent alone.
# An agent must clear AGENT_FLOOR across all matched signals to be included.
_SIGNALS: list[Signal] = [
    Signal(_kw("pitch", "pitches", "sales pitch", "cold outreach", "local business",
               "plumber", "electrician", "contractor", "dentist", "restaurant",
               "broken website", "no website", "lead gen", "outreach"),
           (Agent.PYTCH,), 3.0, "pitch", lambda m: "enabled"),

    Signal(_kw("osint", "recon", "research the", "look up", "find info",
               "investigate", "background check", "company info"),
           (Agent.VERTICAL_AI,), 2.5, "osint", lambda m: "enabled"),

    Signal(_kw("lead", "leads", "prospect", "prospects", "target business",
               "local market", "niche", "wichita", "kansas"),
           (Agent.PYTCH, Agent.VERTICAL_AI), 2.0),

    Signal(_kw("pitch", "pitches", "sales pitch", "cold outreach", "local business",
               "plumber", "electrician", "contractor", "dentist", "restaurant",
               "broken website", "no website", "lead gen", "outreach"),
           (Agent.PYTCH,), 3.0, "pitch", lambda m: "enabled"),

    Signal(_kw("osint", "recon", "research the", "look up", "find info",
               "investigate", "background check", "company info"),
           (Agent.VERTICAL_AI,), 2.5, "osint", lambda m: "enabled"),

    Signal(_kw("lead", "leads", "prospect", "prospects", "target business",
               "local market", "niche", "wichita", "kansas"),
           (Agent.PYTCH, Agent.VERTICAL_AI), 2.0),

    # --- backend (GEMINI) ---
    Signal(_kw("python backend", "backend code", "write a python", "rest api",
               "fastapi", "flask", "django"),
           (Agent.GEMINI,), 3.0, "backend", lambda m: "python"),
    Signal(_kw("backend", "server", "endpoint", "api"),
           (Agent.GEMINI,), 1.0),

    # --- frontend (VIBE) ---
    Signal(_kw("react native", "react-native"),
           (Agent.VIBE,), 3.0, "frontend", lambda m: "react-native"),
    Signal(_kw("frontend", "ui component", "component", "vibe", "react"),
           (Agent.VIBE,), 1.5, "frontend", lambda m: "frontend"),

    # --- security (FREEBUFF) ---
    Signal(_kw("security review", "vulnerability", "attack vector", "pentest",
               "penetration", "exploit", "harden", "owasp"),
           (Agent.FREEBUFF,), 3.0, "security", lambda m: "enabled"),

    # --- documentation (PYTCH) ---
    Signal(_kw("documentation", "docs", "readme", "api spec", "architecture doc"),
           (Agent.PYTCH,), 3.0, "documentation", lambda m: "enabled"),
    Signal(_kw("document", "spec"),
           (Agent.PYTCH,), 1.0),

    # --- deployment (ZEROCLAW) ---
    Signal(_kw("deploy", "deployment", "ship", "go live", "launch", "production"),
           (Agent.ZEROCLAW,), 3.0, "deploy", lambda m: "enabled"),
    # explicit target: capture the named platform
    Signal(re.compile(r"deploy(?:ment)?\s+(?:to|on)\s+(\w+)", re.I),
           (Agent.ZEROCLAW,), 2.0, "deploy_target", lambda m: m.group(1).lower()),

    # --- analysis (VERTICAL_AI) ---
    # light weights: overloaded words, so analysis fires only when it dominates,
    # not because someone said "review" once.
    Signal(_kw("analyze", "analysis", "optimize", "refactor", "consistency"),
           (Agent.VERTICAL_AI,), 1.5, "analysis", lambda m: "enabled"),

    # --- supervision (MOLT) ---
    Signal(_kw("supervise", "monitor", "watchdog", "polish", "keep alive"),
           (Agent.MOLT,), 2.0, "supervision", lambda m: "enabled"),

    # --- timeline (DNA) ---
    Signal(_kw("timeline", "roadmap", "schedule", "phases", "milestones"),
           (Agent.DNA,), 2.5, "timeline", lambda m: "enabled"),

    # --- pricing (FRONT_DESK) ---
    Signal(_kw("pricing", "price", "tier", "tiers", "commercial", "sell",
               "package", "monetize"),
           (Agent.FRONT_DESK,), 2.5, "pricing", lambda m: "enabled"),

    # --- compatibility (constraint only; weight 0, routes nothing on its own) ---
    Signal(re.compile(
            r"(?:plays?\s+well\s+with|compatible\s+with|integrat\w*\s+with|works?\s+with)\s+([\w.\-]+)",
            re.I),
           (), 0.0, "compatibility", lambda m: m.group(1)),

    # --- database (constraint only; informs the backend agent) ---
    Signal(re.compile(rf"(?<!\w)({'|'.join(DATABASES)})(?!\w)", re.I),
           (), 0.0, "database", lambda m: m.group(1).lower()),
]

# an agent must reach this cumulative score to be included
AGENT_FLOOR = 2.0


@dataclass
class Plan:
    agents: list[str] = field(default_factory=list)        # ordered -- the contract
    deploy_target: Optional[str] = None
    deploy: bool = False
    compatibility: list[str] = field(default_factory=list)
    database: Optional[str] = None
    needs_frontend: bool = False
    needs_documentation: bool = False
    needs_security_review: bool = False
    constraints: dict[str, str] = field(default_factory=dict)
    scores: dict[str, float] = field(default_factory=dict) # agent -> score
    confidence: float = 0.0
    errors: list[str] = field(default_factory=list)        # surfaced, not swallowed


# canonical execution order; only agents that cleared the floor appear
_ORDER = [
    Agent.GEMINI, Agent.VIBE, Agent.PYTCH, Agent.FREEBUFF,
    Agent.VERTICAL_AI, Agent.DNA, Agent.MOLT, Agent.FRONT_DESK, Agent.ZEROCLAW,
]


def parse(prompt: str) -> Plan:
    """Read a prompt, return a Plan. Pure: no I/O, no side effects."""
    plan = Plan()
    scores: dict[Agent, float] = {a: 0.0 for a in Agent}

    for sig in _SIGNALS:
        for m in sig.pattern.finditer(prompt):
            for agent in sig.agents:
                scores[agent] += sig.weight
            if sig.key and sig.extract:
                try:
                    value = sig.extract(m)
                except (IndexError, AttributeError) as e:
                    # malformed capture -- surface it, don't hide it
                    plan.errors.append(f"{sig.key}: {type(e).__name__}")
                    continue
                _apply_constraint(plan, sig.key, value)

    # --- implicit rules (minimal and explicit) ---
    if scores[Agent.ZEROCLAW] >= AGENT_FLOOR:           # deploying implies supervision
        plan.deploy = True
        scores[Agent.MOLT] = max(scores[Agent.MOLT], AGENT_FLOOR)
    if scores[Agent.VIBE] >= AGENT_FLOOR and scores[Agent.GEMINI] < AGENT_FLOOR:
        scores[Agent.GEMINI] = AGENT_FLOOR              # a real frontend needs a backend
    builders = [Agent.GEMINI, Agent.VIBE, Agent.PYTCH]  # 2+ builders -> analysis
    if sum(1 for b in builders if scores[b] >= AGENT_FLOOR) >= 2:
        scores[Agent.VERTICAL_AI] = max(scores[Agent.VERTICAL_AI], AGENT_FLOOR)

    chosen = {a for a, s in scores.items() if s >= AGENT_FLOOR}
    plan.agents = [a.value for a in _ORDER if a in chosen]
    plan.scores = {a.value: round(scores[a], 1) for a in _ORDER if a in chosen}

    # needs_* flags reflect what ACTUALLY fires, not what merely matched a word.
    # ("plays well with React" must not claim needs_frontend if VIBE never
    # cleared the floor -- that left the plan internally inconsistent.)
    plan.needs_frontend = Agent.VIBE in chosen
    plan.needs_documentation = Agent.PYTCH in chosen
    plan.needs_security_review = Agent.FREEBUFF in chosen

    # confidence = how decisively agents cleared the floor (margin), not word count
    if chosen:
        margins = [scores[a] - AGENT_FLOOR for a in chosen]
        avg_margin = sum(margins) / len(margins)
        plan.confidence = round(min(1.0, 0.6 + avg_margin / 10.0), 2)
    else:
        plan.confidence = 0.0

    return plan


def _apply_constraint(plan: Plan, key: str, value: str) -> None:
    # Note: needs_frontend / needs_documentation / needs_security_review are NOT
    # set here -- they're derived from the final chosen agents in parse(), so the
    # flags can never disagree with the agent list.
    if key == "deploy_target":
        if value in DEPLOY_TARGETS:
            plan.deploy_target = value
        else:
            plan.constraints["deploy_target_raw"] = value  # recorded, not trusted
            return
    elif key == "compatibility":
        if value not in plan.compatibility:
            plan.compatibility.append(value)
    elif key == "database":
        plan.database = "postgres" if value == "postgresql" else value
    plan.constraints[key] = value


def pretty(plan: Plan) -> str:
    lines = ["MEATWATCH PLAN", "=" * 46,
             f"confidence: {plan.confidence:.0%}", "", "agents (in order):"]
    if plan.agents:
        for i, a in enumerate(plan.agents, 1):
            lines.append(f"  {i}. {a:<12} (score {plan.scores.get(a, 0.0)})")
    else:
        lines.append("  (none -- prompt too vague; be more specific)")
    if plan.deploy_target:
        lines.append(f"\ndeploy target: {plan.deploy_target}")
    if plan.compatibility:
        lines.append(f"compatibility: {', '.join(plan.compatibility)}")
    if plan.database:
        lines.append(f"database: {plan.database}")
    flags = [f for f, on in (("frontend", plan.needs_frontend),
                             ("docs", plan.needs_documentation),
                             ("security", plan.needs_security_review)) if on]
    if flags:
        lines.append("needs: " + ", ".join(flags))
    if plan.errors:
        lines.append("errors: " + "; ".join(plan.errors))
    return "\n".join(lines)


def main(argv: list[str]) -> int:
    args = argv[1:]
    pretty_mode = False
    if args and args[0] in ("--pretty", "-p"):
        pretty_mode = True
        args = args[1:]
    if not args:
        sys.stderr.write('usage: meatwatch.py [--pretty] "<prompt>"\n')
        return 1

    plan = parse(" ".join(args))
    print(pretty(plan) if pretty_mode else json.dumps(asdict(plan), indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
