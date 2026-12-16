#!/bin/bash
# OrgDb for one MOOP gene set (for compbio GO enrichment; NOT shipped to MOOP).
# Usage: make_orgdb.sh <gene set data dir> [output root]
#   data dir:    <DATA_ROOT>/<Organism>/<assembly>/<gene_set>
#   output root: default ORGDB_ROOT from orgdb.conf (or $ORGDB_CONF)
#   writes <root>/<Organism>/<assembly>/<gene_set>/{tables/, org.*.eg.db/, <Genus_species>.<gene_set>.go.json}
# Skips the gene set when it is up to date: a stamp (.orgdb_built) is written only after a successful build,
# and the gene set is rebuilt when any input (features.tsv, go-basic.obo, *2GO*.moop.tsv, organism.json)
# or any of these scripts is newer than the stamp. FORCE=1 rebuilds anyway.
set -euo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ORGDB_CONF=${ORGDB_CONF:-$HERE/orgdb.conf}
[ -r "$ORGDB_CONF" ] || { echo "ERROR: no settings file $ORGDB_CONF (copy orgdb.conf.example to orgdb.conf)" >&2; exit 1; }
# shellcheck disable=SC1090
source "$ORGDB_CONF"
DATA=$(cd "$1" && pwd)
ROOT=${2:-$ORGDB_ROOT}
GS=$(basename "$DATA"); ASM=$(basename "$(dirname "$DATA")"); ORG=$(basename "$(dirname "$(dirname "$DATA")")")
OUT="$ROOT/$ORG/$ASM/$GS"
STAMP="$OUT/.orgdb_built"

if [ -f "$STAMP" ] && [ -z "${FORCE:-}" ]; then
  NEWER=$( { find "$DATA" -maxdepth 1 \( -name features.tsv -o -name go-basic.obo -o -name '*2GO*.moop.tsv' \) -newer "$STAMP"
             find "$(dirname "$(dirname "$DATA")")/organism.json" "$HERE"/prep_orgdb_tables.py "$HERE"/make_orgdb.R -newer "$STAMP"; } | sed -n 1p)   # not head -1: with pipefail, head closing early kills find (SIGPIPE, exit 141, no message)
  if [ -z "$NEWER" ]; then echo "up to date: $ORG/$ASM/$GS"; exit 0; fi
  echo "rebuild ($NEWER changed): $ORG/$ASM/$GS"
fi
rm -f "$STAMP"

if [ -n "${R_MODULE:-}" ]; then module load "$R_MODULE"; fi
python3 -I "$HERE/prep_orgdb_tables.py" "$DATA" "$OUT/tables"
ORGDB_VERSION=$(git -C "$HERE" describe --always --dirty 2>/dev/null || echo unknown) \
  Rscript "$HERE/make_orgdb.R" "$OUT/tables" "$OUT"
date +%F_%T > "$STAMP"
