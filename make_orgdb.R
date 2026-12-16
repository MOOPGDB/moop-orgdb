#!/usr/bin/env Rscript
# Build one OrgDb package for one gene set from the tables prep_orgdb_tables.py wrote,
# plus the <Genus_species>.<gene_set>.go.json that compbio's Shiny GO app looks for.
# Usage: Rscript make_orgdb.R <table dir> <output dir>
# Package name: org.<G><species>.<GeneSet>.eg.db  (gene set cleaned to letters, digits and dots)
# Based on the old moop/sbgenomes/scripts/post_process/CreateOrgFile.r (ejr, sm2699, 2025).
suppressPackageStartupMessages({
  library(AnnotationForge)
  library(jsonlite)
})

args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 2) stop("Usage: Rscript make_orgdb.R <table dir> <output dir>")
tab_dir <- args[1]
out_dir <- args[2]
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

meta <- fromJSON(file.path(tab_dir, "meta.json"))
gene_info <- read.delim(file.path(tab_dir, "gene_info.tsv"), colClasses = "character", quote = "")
go <- read.delim(file.path(tab_dir, "go.tsv"), colClasses = "character", quote = "")

gs_clean <- gsub("^\\.+|\\.+$", "", gsub("[^A-Za-z0-9]+", ".", meta$gene_set))
# makeOrgPackage names the package org.<G><species>.eg.db; the gene set goes in through 'species'
species_tag <- paste0(meta$species, ".", gs_clean)
pkg_name <- paste0("org.", toupper(substr(meta$genus, 1, 1)), species_tag, ".eg.db")
pkg_path <- file.path(normalizePath(out_dir), pkg_name)
if (dir.exists(pkg_path)) unlink(pkg_path, recursive = TRUE)

makeOrgPackage(
  gene_info = gene_info,
  go = go,
  version = "1.0.0",
  maintainer = "SBGENOMES MOOP <noreply@stowers.org>",
  author = "SBGENOMES MOOP pipeline",
  outputDir = out_dir,
  tax_id = meta$taxon_id,
  genus = meta$genus,
  species = species_tag,
  goTable = "go",
  verbose = FALSE
)
stopifnot(dir.exists(pkg_path))

# JSON in the same format as the old Generate_GOJSONs.R, one per gene set
json_name <- paste0(meta$genus, "_", meta$species, ".", meta$gene_set, ".go.json")
df <- data.frame(
  orgdb = pkg_path,
  genus = meta$genus,
  species = meta$species,
  genome = meta$assembly,
  annotation = meta$gene_set,
  taxid = as.integer(meta$taxon_id),
  date = format(Sys.Date(), "%Y-%m-%d"),
  source = "MOOP"
)
write_json(df, file.path(out_dir, json_name), dataframe = "columns", pretty = TRUE)

# README.txt in the output folder: what was built, from which files, and the GO versions used
summary_lines <- readLines(file.path(tab_dir, "summary.txt"))
readme <- c(
  paste0("OrgDb for ", meta$genus, " ", meta$species, ", gene set ", meta$gene_set,
         " on assembly ", meta$assembly, " (NCBI taxon ", meta$taxon_id, ")"),
  paste0("Built: ", format(Sys.time(), "%Y-%m-%d %H:%M"), " by moop-orgdb ", Sys.getenv("ORGDB_VERSION", "unknown")),
  "",
  "GO versions",
  paste0("  GO release (go-basic.obo):  ", meta$go_obo_version),
  paste0("  GO.db in R:                 ", as.character(packageVersion("GO.db")),
         "  (terms newer than this GO.db are dropped by AnnotationForge)"),
  "",
  "GO terms from the MOOP build data folder:",
  paste0("  ", meta$data_dir),
  "  InterPro2GO.iprscan.moop.tsv, PANTHER2GO.iprscan.moop.tsv, EggNOG2GO.eggnog.reduced.moop.tsv, <CODE>.OMA2GO.moop.tsv",
  "  Per gene: all sources together, one row per term, reduced to the most specific terms (is_a).",
  "  Evidence code IEA for every term. The source of each term is not in the OrgDb:",
  "  see tables/go_by_source.tsv (gene, term, sources; before reduction).",
  "",
  "Counts",
  paste0("  ", summary_lines[-1]),
  "",
  "Files",
  paste0("  ", pkg_name, "/   the OrgDb package (install.packages(<dir>, repos = NULL, type = \"source\"))"),
  paste0("  ", json_name, "   package description for a Shiny GO app (no GO terms)"),
  "  tables/   gene_info.tsv, go.tsv (what went into the package), go_by_source.tsv, meta.json, summary.txt"
)
writeLines(readme, file.path(out_dir, "README.txt"))
cat("package:", pkg_path, "\njson:   ", file.path(out_dir, json_name), "\n")
