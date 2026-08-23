# PANCHO VILLA + MEATWATCH

Orchestration layer for ShipWrekD OS. One prompt in, parallel agents executing surgically.

## What it is

**Pancho Villa** is the orchestrator. You give it one prompt and a deployment goal.

**MEATWATCH** is the constraint parser. It listens to your prompt, extracts what you actually need (deploy target, database choice, frontend vs backend, security requirements, documentation), and tells Pancho which of the 9 agents to fire.

Instead of firing all 9 agents in parallel regardless of what you ask, this dispatches only what's needed, in the right order, so nothing wastes cycles.

## The 9 agents

1. **GEMINI** — Script generation, backend code
2. **FREEBUFF** — Security review, attack vector analysis
3. **VIBE** — Frontend (React Native, UI components)
4. **PYTCH** — Documentation, API specs, architecture docs
5. **VERTICAL-AI** — Analysis, cross-project consistency, refinement
6. **DNA** — Timeline generation, roadmap, phases
7. **MOLT** — Process supervision, refinement, polishing
8. **FRONT-DESK** — Pricing tiers, commercialization
9. **ZEROCLAW** — Deployment to target (Render, Railway, Vercel, etc.)

## Usage

### Quick start

```bash
./pancho_villa.sh "Build a Python backend that plays well with React, deploy to Render."
```

MEATWATCH detects:
- Backend (Python) → fires GEMINI
- Frontend (React) → fires VIBE
- Deploy to Render → fires ZEROCLAW (+ MOLT to supervise)
- Compatibility (React) → fires VERTICAL-AI to ensure consistency

Result: 4 agents fire in parallel, not all 9.

### Detailed prompt

```bash
./pancho_villa.sh "I need a React Native UI with security review, PostgreSQL backend, and docs. Deploy to Vercel."
```

MEATWATCH detects:
- React Native → VIBE
- Security review → FREEBUFF
- PostgreSQL → GENERAT backend aware of db choice
- Documentation → PYTCH
- Deploy to Vercel → ZEROCLAW
- Implied: VERTICAL-AI to tie it together, MOLT to supervise

Result: 7 agents, surgical order.

### Using MEATWATCH standalone

Test the constraint parser without running agents:

```bash
python3 meatwatch.py "your prompt here"
```

Or get JSON for scripting:

```bash
python3 meatwatch.py --json "your prompt here"
```

## How it works

### Parsing phase

MEATWATCH walks your prompt with regex patterns looking for signals:

- **Backend signals**: "python backend", "write a backend"
- **Frontend signals**: "react native", "ui component", "vibe"
- **Deploy signals**: "deploy to render", "deploy to vercel", "ship"
- **Database signals**: "sqlite", "postgres", "mongodb"
- **Security signals**: "security review", "vulnerability", "pentest"
- **Documentation signals**: "docs", "readme", "architecture"
- **Compatibility signals**: "plays well with X", "integrates with Y"

Each signal has a weight. MEATWATCH scores them and extracts the most likely values.

### Dispatch phase

MEATWATCH builds a `DeploymentPlan`:

```python
plan = {
    "agents": [list of agents to fire],
    "agent_order": [execution order],
    "deploy_target": "render" | "vercel" | ... | None,
    "compatibility": [list of things it must integrate with],
    "needs_frontend": bool,
    "needs_documentation": bool,
    "needs_database": "sqlite" | "postgres" | ... | None,
    "needs_security_review": bool,
    "confidence": 0.0-1.0,  # how sure we are about the extraction
}
```

Pancho reads this plan and fires only the agents in the list, in the specified order.

### Execution phase

For each agent:
1. Pancho starts a new tmux window (or background process)
2. Customizes the prompt: "You are the lead developer for the [agent] phase. [original prompt]"
3. Fires the agent CLI with the customized prompt
4. Captures logs to `.pancho-logs/[agent].log`

All agents run in parallel (unless dependencies force ordering).

## Extending MEATWATCH

Add new signals by extending `_SIGNALS` in `meatwatch.py`:

```python
_SIGNALS = [
    # ... existing signals ...
    (re.compile(r"your_pattern_here", re.I),
     [Agent.YOUR_AGENT],  # which agent(s) to fire
     "key_name",          # constraint key
     lambda m: m.group(1)),  # value extractor
]
```

Pattern matching is case-insensitive regex. Value extractors receive the regex match object.

## Confidence scoring

MEATWATCH reports confidence (0-100%):

- **90-100%**: Explicit signals found, plan is clear
- **70-90%**: Several signals, reasonable confidence
- **50-70%**: Some signals, but ambiguous
- **30-50%**: Few signals, low confidence, probably needs user clarification
- **<30%**: Almost no signals, vague prompt

Low-confidence plans fire fewer agents or none at all. This prevents Pancho from doing the wrong thing.

## Configuration

Set these environment variables to customize paths:

```bash
export WORK_DIR="/path/to/work"          # where logs go
export MEATWATCH_RULES="/path/to/rules"  # custom signal rules
```

Agent commands are hardcoded in the `AGENT_CMD` map in `pancho_villa.sh`. Update them if your tools live elsewhere:

```bash
AGENT_CMD[gemini]="/my/custom/gemini/path"
AGENT_CMD[vibe]="/my/custom/vibe/path"
# etc.
```

## Debugging

View the execution plan without running agents:

```bash
python3 meatwatch.py "your prompt"
```

View logs after execution:

```bash
cat .pancho-logs/gemini.log
cat .pancho-logs/zeroclaw.log
# etc.
```

Use `tmux list-windows` to see running agents.

## Design notes

- **One prompt in, parallel execution out**: MEATWATCH extracts intent once, Pancho executes it.
- **No sequential bottlenecks**: Agents run in parallel by default. Order only when necessary.
- **Confidence as a brake**: Low-confidence prompts don't fire agents. Better to ask for clarification than do the wrong thing.
- **Lead dev per agent**: Each agent gets customized context ("You are the lead dev for X phase"), so it understands its role in the larger system.
- **Surgical dispatch**: Only fire what you need. No wasted cycles on agents that don't apply.

This is the automation layer underneath ShipWrekD OS. When you ship, it ships.
