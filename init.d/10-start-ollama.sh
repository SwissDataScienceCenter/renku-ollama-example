#!/usr/bin/env bash
# Start the Ollama server in the background at every session start.
#
# Renku runs init.d scripts before the session opens. This script must
# return quickly, must not keep file descriptor 3 open (Renku reads it
# until it closes), and must never stop the session from starting:
# every problem is only logged.
# To start, restart or check the server by hand, use scripts/start-ollama.sh.

log="${OLLAMA_LOG:-/tmp/ollama.log}"
url="http://${OLLAMA_HOST:-127.0.0.1:11434}"

# Put scripts/ on PATH, so `start-ollama.sh` works from any folder.
# The project's code is in /workspace/source on RenkuLab, /workspace locally.
for d in "${CNB_APP_DIR:-}" /workspace/source /workspace; do
  if [[ -n "${d}" && -x "${d}/scripts/start-ollama.sh" ]]; then
    { printf 'PATH = "%s:%s"\n' "${PATH}" "${d}/scripts" >&3; } 2>/dev/null || true
    break
  fi
done

if ! command -v ollama >/dev/null 2>&1; then
  echo "init.d: ollama is not on PATH, not starting it" >&2
  exit 0
fi

if pgrep -u "$(id -u)" -f "ollama serve" >/dev/null 2>&1 \
   || curl -fsS --max-time 2 "${url}/api/version" >/dev/null 2>&1; then
  exit 0  # already running
fi

# Where models are stored: OLLAMA_MODELS from the launcher, else a folder
# in the session's working directory. If the folder does not exist (for
# example the data connector is not linked), fall back to a local folder.
base="${RENKU_MOUNT_DIR:-$HOME}"
models="${OLLAMA_MODELS:-${base}/ollama-models}"
if [[ ! -d "${models}" ]]; then
  echo "init.d: ${models} does not exist, using ${base}/ollama-models-local" >>"${log}"
  models="${base}/ollama-models-local"
  mkdir -p "${models}" 2>/dev/null || true
fi

echo "init.d: starting ollama serve, models in ${models}" >>"${log}"
OLLAMA_MODELS="${models}" setsid nohup ollama serve >>"${log}" 2>&1 </dev/null 3>&- &
exit 0
