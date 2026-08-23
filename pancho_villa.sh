#!/bin/bash

# --- Configuration --- 
# Set your API keys as environment variables or configure them directly within the respective scripts.
# export GEMINI_API_KEY="YOUR_GEMINI_API_KEY"

# --- Function to run commands in new terminal windows --- 
run_in_new_window() {
  local cmd="$1"
  local title="$2"
  echo "Running \"$title\" in a new window..."
  termux-open-url "termux://run?command=$(echo -n "tmux new-window -n '$title' '$cmd'" | xxd -plain | tr -d '
')"
  sleep 2 # Give some time for the new window to open
}

# --- Dynamic Input --- 
if [ -z "$1" ]; then
  echo "Usage: ./pancho_villa.sh \"<Gemini CLI Prompt>\" \"<Freebuff CLI Prompt>\" \"<Vibe CLI Prompt>\" \"<Pytch Docs Prompt>\" \"<Vertical AI Prompt>\" \"<Automation DNA Prompt>\" \"<Molt Refine Prompt>\" \"<Front Desk Lady Prompt>\" \"<ZeroClaw Deploy Instructions>\""
  exit 1
fi

GEMINI_PROMPT="$1"
FREEBUFF_PROMPT="$2"
VIBE_PROMPT="$3"
PYTCH_DOCS_PROMPT="$4"
VERTICAL_AI_PROMPT="$5"
DNA_PROMPT="$6"
MOLT_PROMPT="$7"
FRONT_DESK_LADY_PROMPT="$8"
ZEROCLAW_DEPLOY_INSTRUCTIONS="$9"

# --- Core Workflow --- 

# 1. Gemini CLI: Initial script generation

run_in_new_window "gemini cli \"$GEMINI_PROMPT\"" "Gemini-CLI"

# 2. Freebuff CLI: Blackhat Node.js/JS attack vectors
run_in_new_window "freebuff \"$FREEBUFF_PROMPT\"" "Freebuff-CLI"

# 3. Vibe CLI: Frontend script for React Native with Northwind animations
run_in_new_window "tsx /data/data/com.termux/files/usr/lib/node_modules/vibe-cli/index.ts \"$VIBE_PROMPT\"" "Vibe-CLI"

# 4. Pytch: Docs generation (assuming Pytch/pytch.py accepts prompts directly or via stdin)
#    Pytch might require additional setup or a specific command for documentation generation.
#    Adjust the command below based on Pytch's actual CLI interface.
run_in_new_window "python3 Pytch/pytch.py --mode docs --input-pseudocode \"$PYTCH_DOCS_PROMPT\"" "Pytch-Docs"

# 5. Vertical AI: Analysis and Refinement (assuming scripts/run_vertical_ai.sh takes input or has an interactive mode)
#    This will likely require more complex interaction. For a one-shot, we assume it can take a prompt.
run_in_new_window "~/vertical-ai/scripts/run_vertical_ai.sh --prompt \"$VERTICAL_AI_PROMPT\"" "Vertical-AI"

# 6. Automation DNA: Outlines timeline, workflow, and roadmap generation
#    Assuming dna.py can generate a roadmap based on input.
run_in_new_window "python3 scripts/dna.py --prompt \"$DNA_PROMPT\"" "Automation-DNA"

# 7. Molt: Refinement and Enhancement (assuming molt_watchdog.py can take direct instructions)
#    Molt is described as a watchdog, so direct prompting might be unusual. This is a placeholder.
run_in_new_window "python3 molt_watchdog.py --instruction \"$MOLT_PROMPT\"" "Molt-Refine"

# 8. Front Desk Lady: Sets tiers and pricing
#    This likely involves interaction or specific input format. Placeholder for now.
run_in_new_window "python3 front_desk_lady.py --action set_pricing --roadmap \"$FRONT_DESK_LADY_PROMPT\"" "Front-Desk-Lady"

# 9. ZeroClaw: Deployment
#    This will need detailed instructions based on modmind's output. Placeholder for now.
ZEROCLAW_DEPLOY_INSTRUCTIONS="Deploy the project according to instructions from modmind."
run_in_new_window "python3 zeroclaw-android/bridge.py --deploy --instructions "$ZEROCLAW_DEPLOY_INSTRUCTIONS"" "ZeroClaw-Deploy"

echo "Pancho Villa workflow initiated! Check your new terminal windows."
