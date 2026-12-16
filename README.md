# moop-orgdb

Builds one R OrgDb package per MOOP gene set, for GO enrichment (clusterProfiler, or a Shiny GO app).
The GO terms are the ones MOOP's gene pages show. The packages are not shipped to the MOOP site.

This is part of MOOP. It reads a MOOP build data folder; it is not useful on its own.

## Requirements

- A MOOP build data folder: `<Organism>/<assembly>/<gene_set>/` with `features.tsv`, `go-basic.obo`
  and the `*2GO*.moop.tsv` files, and `<Organism>/organism.json`.
- Python 3; R with AnnotationForge, GO.db and jsonlite.
- Slurm, for `submit_orgdb.sh`.

## Set up

```bash
cp orgdb.conf.example orgdb.conf     # fill in the paths
```

## Run

```bash
bash make_orgdb.sh <data root>/<Organism>/<assembly>/<gene_set>   # one gene set
bash submit_orgdb.sh                                              # every gene set, as a Slurm job
```

Only gene sets whose inputs (or these scripts) changed since their last build are rebuilt. `FORCE=1` rebuilds.

Output, per gene set: `<ORGDB_ROOT>/<Organism>/<assembly>/<gene_set>/`

| File | What |
|---|---|
| `org.<G><species>.<GeneSet>.eg.db/` | the OrgDb package |
| `<Genus_species>.<gene_set>.go.json` | GO per gene, for a Shiny GO app |
| `tables/` | gene and GO tables, with `summary.txt` |

## Use in R

```r
install.packages("<dir>/org.Nvectensis.NV2.eg.db", repos = NULL, type = "source")
library(org.Nvectensis.NV2.eg.db); library(clusterProfiler)
enrichGO(gene = my_genes, OrgDb = org.Nvectensis.NV2.eg.db, keyType = "GID", ont = "BP",
         universe = keys(org.Nvectensis.NV2.eg.db, "GID"))
```

Keys are MOOP gene ids; SYMBOL and GENENAME are MOOP's gene names.

## Method

- GO from InterPro2GO, PANTHER2GO, eggNOG (reduced file) and OMA, as in MOOP.
- Rows are per transcript; they are moved onto their gene, so each gene counts once.
- Each gene keeps only its most specific terms: a term is dropped when one of its `is_a` descendants
  is also on that gene. Obsolete and unknown terms are dropped. The GO graph is the gene set's own `go-basic.obo`.
- Evidence code IEA for every term.
- GO terms newer than the installed GO.db are dropped by AnnotationForge.
