#!/bin/bash
# Submits run_all_orgdb.sh as one Slurm job (log in LOG_DIR from orgdb.conf).
#   bash submit_orgdb.sh [data root]           FORCE=1 bash submit_orgdb.sh   rebuilds everything
# Job name: ORGDB_JOB_NAME (default orgdb_<user>).
set -euo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ORGDB_CONF=${ORGDB_CONF:-$HERE/orgdb.conf}
[ -r "$ORGDB_CONF" ] || { echo "ERROR: no settings file $ORGDB_CONF (copy orgdb.conf.example to orgdb.conf)" >&2; exit 1; }
# shellcheck disable=SC1090
source "$ORGDB_CONF"
mkdir -p "$LOG_DIR"
sbatch --job-name="${ORGDB_JOB_NAME:-orgdb_$USER}" --cpus-per-task=4 --mem=24G --time=12:00:00 \
  --output="$LOG_DIR/run_all_orgdb_%j.log" \
  --export=ALL,ORGDB_CONF="$ORGDB_CONF",FORCE="${FORCE:-}" \
  --wrap="bash '$HERE/run_all_orgdb.sh' ${1:+'$1'}"
