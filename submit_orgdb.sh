#!/bin/bash
# Submits run_all_orgdb.sh as one Slurm job (log in LOG_DIR from orgdb.conf).
#   bash submit_orgdb.sh [-c orgdb.conf] [data root]     FORCE=1 bash submit_orgdb.sh   rebuilds everything
# Settings: -c FILE, else ./orgdb.conf in the folder you run from (lib/conf.sh); the job is given the same file.
# Job name: ORGDB_JOB_NAME (default orgdb_<user>).
set -euo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$HERE/lib/conf.sh"; find_conf orgdb.conf "$@"; set -- "${ARGS[@]}"
# shellcheck disable=SC1090
source "$CONF"
mkdir -p "$LOG_DIR"
# pass the absolute settings path, so the job does not depend on where it starts
sbatch --job-name="${ORGDB_JOB_NAME:-orgdb_$USER}" --cpus-per-task=4 --mem=24G --time=12:00:00 \
  --output="$LOG_DIR/run_all_orgdb_%j.log" \
  --export=ALL,FORCE="${FORCE:-}" \
  --wrap="bash '$HERE/run_all_orgdb.sh' -c '$CONF' ${1:+'$1'}"
