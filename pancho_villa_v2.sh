#!/data/data/com.termux/files/usr/bin/bash
#
# PANCHO VILLA v3 -- orchestrator. MEATWATCH is the bullet; Pancho aims and fires.
#
#   ./pancho_villa.sh "Build a Python backend that plays well with React, deploy to Render."
#
# Pancho asks MEATWATCH (JSON) which agents to fire, then launches exactly those
# in tmux windows. Prompts are passed to agents through the environment, never
# interpolated into a shell string -- so quotes, $, backticks, and the full
# Pancho salute can't break parsing or execute as code.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MEATWATCH="${SCRIPT_DIR}/meatwatch_v2.py"
WORK_DIR="${WORK_DIR:-$PWD}"
LOG_DIR="${WORK_DIR}/.pancho-logs"
# src/ root, derived from this script at src/pancho/. Override with WHORL_SRC.
WHORL_SRC="${WHORL_SRC:-$(cd "$SCRIPT_DIR/.." && pwd)}"

# --- agent command table --------------------------------------------------
# Each agent reads its task from $PANCHO_PROMPT (exported per-launch), so the
# command strings contain NO user text. Override any of these via env if your
# tools live elsewhere, e.g.  PANCHO_CMD_gemini="/custom/path".
declare -A CMD=(
  [gemini]='gemini cli "$PANCHO_PROMPT"'
  [freebuff]='freebuff "$PANCHO_PROMPT"'
  [vibe]='tsx /data/data/com.termux/files/usr/lib/node_modules/vibe-cli/index.ts "$PANCHO_PROMPT"'
  [pytch]='python3 Pytch/pytch.py --mode docs --input-pseudocode "$PANCHO_PROMPT"'
  [vertical-ai]='python3 vertical_ai.py --prompt "$PANCHO_PROMPT"'
  [dna]='python3 scripts/dna.py --prompt "$PANCHO_PROMPT"'
  [molt]='python3 "$WHORL_SRC/molt/molt.py" --instruction "$PANCHO_PROMPT"'
  [front-desk]='python3 front_desk_lady.py --action set_pricing --roadmap "$PANCHO_PROMPT"'
  [zeroclaw]='python3 zeroclaw-android/bridge.py --deploy --instructions "$PANCHO_PROMPT"'
)

die() { printf '\033[1;31m✕ %s\033[0m\n' "$*" >&2; exit 1; }
info() { printf '\033[90m· %s\033[0m\n' "$*"; }
ok()   { printf '\033[32m✓ %s\033[0m\n' "$*"; }

[ -f "$MEATWATCH" ] || die "MEATWATCH not found at $MEATWATCH"
command -v python3 >/dev/null || die "python3 not found"

PROMPT="${1:-}"
if [ -z "$PROMPT" ]; then
  cat <<'USAGE'
PANCHO VILLA v3
  ./pancho_villa.sh "<your prompt>"

  example:
    ./pancho_villa.sh "Build a Python backend that plays well with React,
      deploy to Render, and document the API."

  MEATWATCH detects the constraints and fires the right agents.
USAGE
  exit 1
fi

mkdir -p "$LOG_DIR"

# --- run MEATWATCH, get JSON ---------------------------------------------
info "MEATWATCH analyzing…"
PLAN_JSON="$(python3 "$MEATWATCH" "$PROMPT")" || die "MEATWATCH failed"

# pull the fields we need with python (no jq dependency, no grep/awk fragility).
# read agents as newline-separated; read scalars individually.
AGENTS="$(printf '%s' "$PLAN_JSON" | python3 -c '
import sys, json
p = json.load(sys.stdin)
print("\n".join(p["agents"]))
')"
DEPLOY_TARGET="$(printf '%s' "$PLAN_JSON" | python3 -c '
import sys, json
print(json.load(sys.stdin).get("deploy_target") or "")
')"
CONFIDENCE="$(printf '%s' "$PLAN_JSON" | python3 -c '
import sys, json
print(json.load(sys.stdin).get("confidence", 0))
')"

# show the human-readable plan for the operator
python3 "$MEATWATCH" --pretty "$PROMPT"
echo

if [ -z "$AGENTS" ]; then
  die "MEATWATCH selected no agents (confidence ${CONFIDENCE}). Be more specific."
fi

# --- launch ---------------------------------------------------------------
HAVE_TMUX=0
command -v tmux >/dev/null && HAVE_TMUX=1
[ "$HAVE_TMUX" -eq 1 ] || info "tmux not found -- running agents in background instead"

launch() {
  local agent="$1" cmd="$2" log="$LOG_DIR/$agent.log"
  # per-agent prompt: give each the lead-dev framing + any deploy context.
  # exported, NOT interpolated -- the command string references $PANCHO_PROMPT.
  local p="You are the lead developer and senior engineer for the '$agent' phase. $PROMPT"
  if [ "$agent" = "zeroclaw" ] && [ -n "$DEPLOY_TARGET" ]; then
    p="$p Deploy target: $DEPLOY_TARGET."
  fi

  if [ "$HAVE_TMUX" -eq 1 ]; then
    # pass the prompt into the tmux window's environment, then run the command.
    # bash -c receives the command template; $PANCHO_PROMPT is resolved inside.
    tmux new-window -n "$agent" -e "PANCHO_PROMPT=$p" \
      "bash -c '$cmd' 2>&1 | tee '$log'; echo; echo '[exit $?] press enter'; read"
    ok "$agent → tmux window"
  else
    PANCHO_PROMPT="$p" bash -c "$cmd" >"$log" 2>&1 &
    ok "$agent → pid $! (log: $log)"
  fi
}

info "firing $(printf '%s' "$AGENTS" | tr '\n' ' ')"
echo
while IFS= read -r agent; do
  [ -z "$agent" ] && continue
  cmd="${CMD[$agent]:-}"
  # allow env override: PANCHO_CMD_<agent>
  override_var="PANCHO_CMD_${agent//-/_}"
  if [ -n "${!override_var:-}" ]; then
    cmd="${!override_var} \"\$PANCHO_PROMPT\""
  fi
  [ -z "$cmd" ] && { info "no command for '$agent' -- skipping"; continue; }
  launch "$agent" "$cmd"
done <<< "$AGENTS"

echo
ok "Pancho Villa fired ${AGENTS//$'\n'/, }"
info "logs in $LOG_DIR/   ·   tmux list-windows to see them"
