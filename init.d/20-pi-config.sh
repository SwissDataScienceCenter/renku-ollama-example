#!/usr/bin/env bash
# Give Pi this project's Ollama configuration at session start.
#
# Copies pi-config/models.json and pi-config/settings.json into Pi's
# configuration folder (PI_CODING_AGENT_DIR), but only files that are not
# there yet: edits you make during a session are kept.
# To get the repository's version back, delete the file and restart the
# session, or copy it by hand.
#
# (Renku's coding-agent support can copy a .pi/ folder itself, but in
# builder 0.12.4 that fails the build when .pi/settings.json lists no
# "packages"; hence this script.)

# The project's code in the image: /workspace/source on RenkuLab,
# /workspace in a local `pack build`.
src=""
for d in "${CNB_APP_DIR:-}" /workspace/source /workspace; do
  if [[ -n "${d}" && -d "${d}/pi-config" ]]; then src="${d}/pi-config"; break; fi
done
dest="${PI_CODING_AGENT_DIR:-${RENKU_MOUNT_DIR:-$HOME}/.pi/agent}"

[[ -n "${src}" ]] || { echo "init.d: pi-config/ not found in the image" >&2; exit 0; }
mkdir -p "${dest}" 2>/dev/null || { echo "init.d: cannot create ${dest}" >&2; exit 0; }
for f in "${src}"/*.json; do
  [[ -e "${dest}/$(basename "${f}")" ]] || cp "${f}" "${dest}/"
done
exit 0
