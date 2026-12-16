#!/bin/bash
# OrgDb for every gene set under DATA_ROOT (orgdb.conf); only gene sets whose inputs (or these
# scripts) changed are rebuilt. Runs here, or as a Slurm job via submit_orgdb.sh.
#   bash run_all_orgdb.sh [data root]          FORCE=1 rebuilds everything
# Gene sets = folders <data root>/<Organism>/<assembly>/<gene_set> with features.tsv + go-basic.obo.
set -uo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ORGDB_CONF=${ORGDB_CONF:-$HERE/orgdb.conf}
[ -r "$ORGDB_CONF" ] || { echo "ERROR: no settings file $ORGDB_CONF (copy orgdb.conf.example to orgdb.conf)" >&2; exit 1; }
# shellcheck disable=SC1090
source "$ORGDB_CONF"
DATA_ROOT=${1:-$DATA_ROOT}

ok=0; skipped=0; failed=()
for f in "$DATA_ROOT"/*/*/*/features.tsv; do
  d=$(dirname "$f")
  [ -f "$d/go-basic.obo" ] || { echo "no go-basic.obo, skipped: $d"; continue; }
  if out=$(ORGDB_CONF=$ORGDB_CONF bash "$HERE/make_orgdb.sh" "$d" 2>&1); then
    if grep -q "^up to date" <<<"$out"; then skipped=$((skipped+1)); echo "$out"
    else ok=$((ok+1)); echo "built: $d"; grep -E "^genes:|^package:" <<<"$out"; fi
  else
    rc=$?
    failed+=("$d"); echo "FAILED (exit $rc): $d"; tail -5 <<<"$out"
  fi
done
echo "== built $ok, up to date $skipped, failed ${#failed[@]}"
[ ${#failed[@]} -eq 0 ] || printf '   %s\n' "${failed[@]}"
[ ${#failed[@]} -eq 0 ]
