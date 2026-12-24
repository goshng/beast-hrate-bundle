#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

export OPENBLAS="${OPENBLAS:-${ROOT_DIR}/openblas/lib/libopenblas.a}"
export WORK="${WORK:-${ROOT_DIR}/work}"

usage() {
	cat <<'EOF'
Usage: ./bench.sh <beast|hratebench|compare> [script args...]

Examples:
  ./bench.sh beast --sites 1k --only S4-bal-N8-b0.01 --no-wait
  ./bench.sh hratebench --sites 1k
  ./bench.sh compare
EOF
	exit 1
}

[[ $# -ge 1 ]] || usage
TARGET="$1"
shift

case "$TARGET" in
beast) SCRIPT="${ROOT_DIR}/scripts/run_beast.py" ;;
hratebench) SCRIPT="${ROOT_DIR}/scripts/run_hratebench.py" ;;
compare) SCRIPT="${ROOT_DIR}/scripts/compare.py" ;;
*) usage ;;
esac

if [[ ! -f "$OPENBLAS" ]]; then
	echo "Missing OPENBLAS: $OPENBLAS" >&2
	exit 1
fi
if [[ ! -f "$SCRIPT" ]]; then
	echo "Missing script: $SCRIPT" >&2
	exit 1
fi

LOG_DIR="${WORK}/logs"
mkdir -p "$LOG_DIR"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
LOG_FILE="${LOG_DIR}/${TARGET}-${STAMP}.log"

if [[ -f "${ROOT_DIR}/pyproject.toml" ]] && command -v uv >/dev/null 2>&1; then
	RUNNER=(uv run --offline --no-sync python)
elif [[ -x "${ROOT_DIR}/venv/bin/python" ]]; then
	RUNNER=("${ROOT_DIR}/venv/bin/python")
else
	RUNNER=(python3)
fi

echo "Logging to ${LOG_FILE}"
set -o pipefail
"${RUNNER[@]}" "$SCRIPT" "$@" 2>&1 | tee -a "$LOG_FILE"
