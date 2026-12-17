#!/bin/bash
# Evaluate one model on one app: vLLM server + app server + browser + harness, all on one node.
#
# Submit from the repo root. The defaults run LFM3-1.7B on an RTX 2080 Ti:
#   sbatch slurm/eval.sbatch
# Settings are environment variables, and sbatch options override the #SBATCH lines:
#   TASKS=task_e1 sbatch slurm/eval.sbatch
#   TASKS=all sbatch --time=10:00:00 slurm/eval.sbatch            (every task of the app)
#   TASKS=all DIFFICULTY=easy sbatch slurm/eval.sbatch             (every easy task)
#   sbatch --partition=l40 slurm/eval.sbatch
#
# Requires ~/wai-env.sh, vLLM in $SCRATCH_DIR/venv-vllm, the repo installed with
# `uv sync --frozen`, and the model weights already downloaded with `hf download`.

#SBATCH --job-name=wai-eval
#SBATCH --partition=rtx2080
#SBATCH --gres=gpu:1
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=4
#SBATCH --mem=32G
#SBATCH --time=01:00:00
# %u = user, %x = job name, %j = job id. Slurm does not create this folder.
#SBATCH --output=/scratch.hpc/%u/logs/%x_%j.out

# --- settings ---
MODEL="${MODEL:-LiquidAI/LFM3-1.7B}"
APP="${APP:-apps/gmail}"
TASKS="${TASKS:-task_e1,task_e2,task_e3}"   # task ids separated by commas, or "all"
DIFFICULTY="${DIFFICULTY:-}"                 # with TASKS=all only: easy, medium or hard
WORKERS="${WORKERS:-1}"
MAX_STEPS="${MAX_STEPS:-15}"
MAX_MODEL_LEN="${MAX_MODEL_LEN:-32768}"
DTYPE="${DTYPE:-auto}"       # auto = the model's own, or float16 on GPUs without bfloat16 (2080 Ti)
PORT=8100        # vLLM
APP_PORT=8001    # app server; workers use APP_PORT, APP_PORT+1, ...

# Extra `vllm serve` options, split on spaces. LFM3 reasons by default: turn it off,
# because browser-use asks for a JSON answer straight away. VLLM_ARGS="" removes this.
NO_THINKING='--default-chat-template-kwargs {"enable_thinking":false}'
VLLM_ARGS="${VLLM_ARGS-$NO_THINKING}"

# For every model: JSON answers without spaces or newlines between fields. Otherwise a small
# model can write blank lines until the token limit, and the truncated answer wastes a step.
JSON_CONFIG='{"backend":"xgrammar","disable_any_whitespace":true}'

# --- environment ---
source ~/wai-env.sh
cd "$SLURM_SUBMIT_DIR" || exit 1
export HF_HUB_OFFLINE=1                  # use only weights already in $HF_HOME
export PYTHONUNBUFFERED=1                # write the log as it happens
export BROWSER_USE_DISABLE_EXTENSIONS=1  # no ad blockers needed on local apps
export LLM_MODEL="$MODEL"
export LLM_BASE_URL="http://localhost:$PORT/v1"

VLLM="$SCRATCH_DIR/venv-vllm/bin/vllm"
VLLM_LOG="$SCRATCH_DIR/logs/vllm_$SLURM_JOB_ID.log"
TAG="${MODEL##*/}-job$SLURM_JOB_ID"

# Printed in the log and saved with the results: the harness does not record these
run_info() {
    echo "job:            $SLURM_JOB_ID on $(hostname)"
    echo "date:           $(date '+%F %T')"
    echo "commit:         $(git rev-parse --short HEAD)"
    echo "uncommitted:    $(git status --porcelain --untracked-files=no | wc -l) files"
    echo "gpu:            $(nvidia-smi --query-gpu=name,memory.total --format=csv,noheader)"
    echo "vllm:           $("$SCRATCH_DIR/venv-vllm/bin/python" -c 'from importlib.metadata import version; print(version("vllm"))')"
    echo "model:          $MODEL"
    echo "max_model_len:  $MAX_MODEL_LEN"
    echo "dtype:          $DTYPE"
    echo "vllm_args:      ${VLLM_ARGS:-none}"
    echo "json_config:    $JSON_CONFIG"
    echo "temperature:    ${LLM_TEMPERATURE:-default (0.2)}"
    echo "freq_penalty:   ${LLM_FREQUENCY_PENALTY:-default (0.3)}"
    echo "max_tokens:     ${LLM_MAX_TOKENS:-default (4096)}"
    echo "app / tasks:    $APP / $TASKS${DIFFICULTY:+ ($DIFFICULTY)}"
    echo "ports:          vllm $PORT, app $APP_PORT"
    echo "workers:        $WORKERS"
    echo "max_steps:      $MAX_STEPS"
}
INFO="$(run_info)"
echo "$INFO"

# --- 1. start vLLM in the background, and stop it however the script ends ---
# $VLLM_ARGS is unquoted on purpose, so that it can hold several options
"$VLLM" serve "$MODEL" --served-model-name "$MODEL" --port "$PORT" \
    --max-model-len "$MAX_MODEL_LEN" --dtype "$DTYPE" \
    --structured-outputs-config "$JSON_CONFIG" $VLLM_ARGS > "$VLLM_LOG" 2>&1 &
VLLM_PID=$!
trap 'kill $VLLM_PID 2>/dev/null; wait $VLLM_PID 2>/dev/null' EXIT

# --- 2. wait until it answers (at most 15 minutes) ---
echo "Waiting for vLLM, log in $VLLM_LOG"
SECONDS=0
until curl -sf "http://localhost:$PORT/health" > /dev/null; do
    if ! kill -0 $VLLM_PID 2>/dev/null; then
        echo "ERROR: vLLM stopped during startup. Last lines of its log:"
        tail -n 30 "$VLLM_LOG"
        exit 1
    fi
    if [ $SECONDS -gt 900 ]; then
        echo "ERROR: vLLM not ready after 15 minutes"
        exit 1
    fi
    sleep 5
done
echo "vLLM ready after ${SECONDS}s"

# --- 3. run the harness ---
SELECT=()
if [ "$TASKS" != "all" ]; then
    SELECT=(--task-id "$TASKS")
elif [ -n "$DIFFICULTY" ]; then
    SELECT=(--difficulty "$DIFFICULTY")
fi
.venv/bin/python evaluation/run_eval_parallel.py --model openai-compat --web-app "$APP" \
    "${SELECT[@]}" --workers "$WORKERS" --base-port "$APP_PORT" --max-steps "$MAX_STEPS" --tag "$TAG"
STATUS=$?

# --- 4. save the settings next to the results ---
for dir in "$APP"/results/*"_${TAG}_parallel"; do
    [ -d "$dir" ] && echo "$INFO" > "$dir/run_info.txt" && echo "Results in $dir"
done
echo "Harness exit code: $STATUS"
exit $STATUS
