# moop-orgdb

Builds one R OrgDb package per MOOP gene set, for GO enrichment (clusterProfiler, or a Shiny GO app).
The GO terms come from MOOP's gene-page GO files. The packages are not shipped to the MOOP site.

This is part of MOOP. It reads a MOOP build data folder; it is not useful on its own.

## Where this fits in MOOP

<!-- The same table is in every MOOP tool repo; keep them in step. -->
moop-pipeline builds each gene set (`organism.sqlite` and its files) and ships it to the site with copy2moop.

| Repo | Needs moop-pipeline results | moop-pipeline uses its results | Run it |
|---|---|---|---|
| moop-oma | — | ✓ names (human orthologs) and GO terms | before the gene set is built |
| moop-rosettastone | ✓ gene sets, names, organism.sqlite (MOOP mode) | ✓ crosswalk.sqlite, shipped by copy2moop | after all of an organism's gene sets are built |
| moop-orthofinder | ✓ organism.sqlite and protein.aa.fa of the clade's gene sets | ✓ homologs.sqlite per clade, shipped by copy2moop | after the clade's gene sets are built |
| moop-expression | ✓ the built gene set | ✓ expression bundles, shipped by copy2moop | after the gene set is built |
| **moop-orgdb** (this repo) | **✓ features.tsv and the GO files** | **— (not shipped)** | **after the gene set is built** |

✓ = yes, — = no. moop-oma also calls moop-pipeline's `find_reference_genome.pl` (`MOOP_PIPELINE` in `oma.conf`).

## Requirements

- A MOOP build data folder (`DATA_ROOT`) with the files below.
- Python 3; R with AnnotationForge, GO.db and jsonlite.
- Slurm, for `submit_orgdb.sh`.

## Input files

Read from `<DATA_ROOT>/<Organism>/<assembly>/<gene_set>/`. These are MOOP's final files: the GO terms the gene pages show.

| File | What is taken from it |
|---|---|
| `features.tsv` | genes; transcript/protein -> gene; gene symbol and description |
| `InterPro2GO.iprscan.moop.tsv` | GO from InterProScan |
| `PANTHER2GO.iprscan.moop.tsv` | GO from PANTHER |
| `EggNOG2GO.eggnog.reduced.moop.tsv` | GO from eggNOG, reduced file only (the full eggNOG GO file is not read) |
| `<CODE>.OMA2GO.moop.tsv` | GO from OMA |
| `go-basic.obo` | the GO graph: term parents (for the reduction), obsolete terms, alternative ids; its release is recorded in each output's `README.txt` |
| `../../organism.json` | genus, species, taxon id |

## Set up

Settings live in a working folder, not in the repo. Every script reads `./orgdb.conf` from the folder you run it in, or the file given with `-c FILE` (`lib/conf.sh`, the same rule as every MOOP tool).

```bash
mkdir -p <working folder> && cd <working folder>
cp <repo>/orgdb.conf.example orgdb.conf     # fill in the paths
```

## Run

```bash
bash <repo>/make_orgdb.sh <data root>/<Organism>/<assembly>/<gene_set>   # one gene set
bash <repo>/submit_orgdb.sh                                        # every gene set, as a Slurm job
```

Only gene sets whose inputs (or these scripts) changed since their last build are rebuilt. `FORCE=1` rebuilds.

Output, per gene set: `<ORGDB_ROOT>/<Organism>/<assembly>/<gene_set>/`

| File | What |
|---|---|
| `org.<G><species>.<GeneSet>.eg.db/` | the OrgDb package |
| `<Genus_species>.<gene_set>.go.json` | package description for a Shiny GO app (path, species, gene set; no GO terms) |
| `README.txt` | what was built, GO versions, counts |
| `tables/` | gene and GO tables (`go_by_source.tsv`: sources per term), `summary.txt` |

## Use in R

```r
install.packages("<dir>/org.Nvectensis.NV2.eg.db", repos = NULL, type = "source")
library(org.Nvectensis.NV2.eg.db); library(clusterProfiler)
enrichGO(gene = my_genes, OrgDb = org.Nvectensis.NV2.eg.db, keyType = "GID", ont = "BP",
         universe = keys(org.Nvectensis.NV2.eg.db, "GID"))
```

Keys are MOOP gene ids; SYMBOL and GENENAME are MOOP's gene names.

## Method

- GO from InterPro, PANTHER, eggNOG (reduced file) and OMA.
- Rows are per transcript or protein; they are moved onto their gene, so each gene counts once.
- A term given by several sources becomes one row for that gene.
- The terms of all sources together are reduced to each gene's most specific terms: a term is dropped when one of
  its `is_a` descendants is also on that gene. This is done for every source, not only eggNOG (whose file is already
  reduced in MOOP). Obsolete terms and terms not in `go-basic.obo` are dropped.
- Evidence code IEA for every term.
- GO terms newer than the installed GO.db are dropped by AnnotationForge.
- Enrichment is not affected by the reduction: the OrgDb also holds every term's ancestors (`GOALL`), which
  clusterProfiler uses.

## Sources of a term

The OrgDb has no source column, so enrichment results do not show which source gave a term.
The sources are in `tables/go_by_source.tsv` (gene, term, sources such as `InterPro,OMA`; before reduction).
An enriched term is often an ancestor of the term a gene has; its source is then that of the more specific term below it.

## GO versions

Each output folder has a `README.txt` with the GO release (`go-basic.obo`), the GO.db version in R, the
input folder, counts, and the moop-orgdb version that built it.
