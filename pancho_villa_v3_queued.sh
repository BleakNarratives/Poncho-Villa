#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MEATWATCH="${SCRIPT_DIR}/meatwatch_v2.py"
WORK_DIR="${WORK_DIR:-$PWD}"
LOG_DIR="${WORK_DIR}/.pancho-logs"
WHORL_SRC="${WHORL_SRC:-$(cd "$SCRIPT_DIR/.." && pwd)}"
PYTCH_CORE="/storage/emulated/0/RootBase/projects/Pytch/src/core"

declare -A CMD=(
  [gemini]='gemini "$PANCHO_PROMPT"'
  [freebuff]='freebuff "$PANCHO_PROMPT"'
  [vibe]='tsx /data/data/com.termux/files/usr/lib/node_modules/vibe-cli/index.ts "$PANCHO_PROMPT"'
  [pytch]='python3 Pytch/pytch.py --mode docs --input-pseudocode "$PANCHO_PROMPT"'
  [vertical-ai]="python3 /storage/emulated/0/RootBase/Official-Vertical-AI-Boardroom/vertical_ai.py --text "$PANCHO_PROMPT" --no-neo4j"
  [dna]='python3 scripts/dna.py --prompt "$PANCHO_PROMPT"'
  [molt]='python3 "$WHORL_SRC/molt/molt.py" --instruction "$PANCHO_PROMPT"'
  [front-desk]='python3 /storage/emulated/0/RootBase/mrs_higgins_saas/front_desk_lady.py --action set_pricing --roadmap "$PANCHO_PROMPT"'
  [zeroclaw]='python3 /storage/emulated/0/RootBase/zeroclaw_android_final/wrapper-v1/bridge.py --deploy --instructions "$PANCHO_PROMPT"'
)

die()  { printf '\033[1;31mx %s\033[0m\n' "$*" >&2; exit 1; }
info() { printf '\033[90m. %s\033[0m\n' "$*"; }
ok()   { printf '\033[32mv %s\033[0m\n' "$*"; }

[ -f "$MEATWATCH" ] || die "MEATWATCH not found at $MEATWATCH"
command -v python3 >/dev/null || die "python3 not found"

PROMPT="${1:-}"
[ -z "$PROMPT" ] && die 'usage: pancho_villa_v3_queued.sh "<prompt>"'

mkdir -p "$LOG_DIR"

info "registering run with task queue..."
RUN_ID="$(PYTCH_PROMPT="$PROMPT" python3 "$PYTCH_CORE/task_queue.py" start_run)"
ok "run_id: $RUN_ID"

info "MEATWATCH analyzing..."
PLAN_JSON="$(python3 "$MEATWATCH" "$PROMPT")" || die "MEATWATCH failed"

AGENTS="$(printf '%s' "$PLAN_JSON" | python3 -c '
import sys,json
p=json.load(sys.stdin)
print("\n".join(p["agents"]))
')"

DEPLOY_TARGET="$(printf '%s' "$PLAN_JSON" | python3 -c '
import sys,json
print(json.load(sys.stdin).get("deploy_target") or "")
')"

CONFIDENCE="$(printf '%s' "$PLAN_JSON" | python3 -c '
import sys,json
print(json.load(sys.stdin).get("confidence",0))
')"

python3 "$MEATWATCH" --pretty "$PROMPT"
echo

[ -z "$AGENTS" ] && die "MEATWATCH selected no agents (confidence ${CONFIDENCE}). Be more specific."

HAVE_TMUX=0
command -v tmux >/dev/null && HAVE_TMUX=1

launch() {
  local agent="$1" cmd="$2" log="$LOG_DIR/$agent.log"
  local p="You are the lead developer for the '$agent' phase. $PROMPT"
  [ "$agent" = "zeroclaw" ] && [ -n "$DEPLOY_TARGET" ] && p="$p Deploy target: $DEPLOY_TARGET."

  local priority="medium"
  case "$agent" in pytch|predicase) priority="high" ;; esac

  PYTCH_PROMPT="$p" python3 "$PYTCH_CORE/task_queue.py" enqueue "$RUN_ID" "$agent" "$priority"

  if [ "$HAVE_TMUX" -eq 1 ]; then
    tmux new-window -n "$agent" -e "PANCHO_PROMPT=$p" \
      "bash -c '$cmd' 2>&1 | tee '$log'; echo; echo '[exit $?] press enter'; read"
    ok "$agent -> tmux + queue"
  else
    PANCHO_PROMPT="$p" bash -c "$cmd" >"$log" 2>&1 &
    ok "$agent -> bg pid $! + queue"
  fi
}

info "firing $(printf '%s' "$AGENTS" | tr '\n' ' ')"
echo

while IFS= read -r agent; do
  [ -z "$agent" ] && continue
  cmd="${CMD[$agent]:-}"
  override_var="PANCHO_CMD_${agent//-/_}"
  [ -n "${!override_var:-}" ] && cmd="${!override_var} \"\$PANCHO_PROMPT\""
  [ -z "$cmd" ] && { info "no command for '$agent' -- skipping"; continue; }
  launch "$agent" "$cmd"
done <<< "$AGENTS"

echo
ok "Pancho fired: ${AGENTS//$'\n'/, }"
ok "Run ID: $RUN_ID"
info "check status:  python3 $PYTCH_CORE/task_queue.py status $RUN_ID"
info "check review:  python3 $PYTCH_CORE/task_queue.py review"
info "logs: $LOG_DIR/"
