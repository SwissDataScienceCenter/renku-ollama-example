#!/usr/bin/env bash
# Start the Ollama server if it is not running, wait until it answers,
# and optionally pull a model.
#
#   scripts/start-ollama.sh                      start (or check) the server
#   scripts/start-ollama.sh qwen2.5-coder:7b     ... and pull this model if missing
#   scripts/start-ollama.sh --restart [MODEL]    stop and start again, e.g. with
#                                                another OLLAMA_MODELS
#
# The session already starts the server (init.d/10-start-ollama.sh); this
# script is for checking it, restarting it, or using it outside Renku.
set -euo pipefail

log="${OLLAMA_LOG:-/tmp/ollama.log}"
url="http://${OLLAMA_HOST:-127.0.0.1:11434}"
restart=0
if [[ "${1:-}" == "--restart" ]]; then restart=1; shift; fi
model="${1:-}"

command -v ollama >/dev/null || { echo "ollama is not on PATH: is this the project's environment?" >&2; exit 1; }

answers() { curl -fsS --max-time 2 "${url}/api/version" >/dev/null 2>&1; }
server_pids() { pgrep -u "$(id -u)" -f "ollama serve" || true; }
wait_until_answers() {
  for _ in $(seq 1 60); do answers && return 0; sleep 1; done
  echo "Ollama did not answer within 60 s; see ${log}" >&2
  return 1
}

if [[ ${restart} -eq 1 && -n "$(server_pids)" ]]; then
  echo "Stopping the running Ollama server..."
  kill $(server_pids) 2>/dev/null || true
  for _ in $(seq 1 20); do [[ -z "$(server_pids)" ]] && break; sleep 0.5; done
  if [[ -n "$(server_pids)" ]]; then
    echo "Could not stop Ollama (PIDs $(server_pids | tr '\n' ' '))" >&2
    exit 1
  fi
fi

if [[ -n "$(server_pids)" ]]; then
  # Already running, or still starting (the session start-up script).
  wait_until_answers
  echo "Ollama is running at ${url}"
else
  base="${RENKU_MOUNT_DIR:-$HOME}"
  models="${OLLAMA_MODELS:-${base}/ollama-models}"
  if [[ ! -d "${models}" ]]; then
    echo "Models folder ${models} does not exist, using ${base}/ollama-models-local"
    models="${base}/ollama-models-local"
    mkdir -p "${models}"
  fi
  echo "Starting Ollama (log in ${log})..."
  OLLAMA_MODELS="${models}" setsid nohup ollama serve >>"${log}" 2>&1 </dev/null &
  wait_until_answers
  echo "Ollama is running at ${url}"
fi

# The models folder the running server really uses.
pid="$(server_pids | head -n 1)"
models="$(tr '\0' '\n' <"/proc/${pid}/environ" 2>/dev/null | sed -n 's/^OLLAMA_MODELS=//p')"
models="${models:-$HOME/.ollama/models}"
access="read/write"; [[ -w "${models}" ]] || access="read-only"
echo "Models folder: ${models} (${access})"

if [[ -n "${model}" ]]; then
  if ollama show "${model}" >/dev/null 2>&1; then
    echo "Model ${model} is already available"
  elif [[ "${access}" == "read-only" ]]; then
    echo "Cannot pull ${model}: the models folder is read-only. See README, 'Choosing where models live'." >&2
    exit 1
  else
    ollama pull "${model}"
  fi
fi

echo
echo "Models available:"
ollama list
echo
# conda itself is not in Renku images; its package records are.
meta="$(dirname "$(command -v ollama)")/../conda-meta"
ls "${meta}" 2>/dev/null | sed -n 's/^ollama-\([0-9.]*\)-\(.*\)\.json$/Ollama build: \1 \2 (cuda_* = GPU build, cpu_* = CPU only)/p' || true
grep -E "inference compute" "${log}" 2>/dev/null | tail -n 1 | sed 's/^.*msg=/Hardware: /' || true
