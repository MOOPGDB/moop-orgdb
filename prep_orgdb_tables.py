#!/usr/bin/env python3
"""Make the gene and GO tables for one gene set's OrgDb from the MOOP build data folder.

Usage: prep_orgdb_tables.py <gene set data dir> <output dir>
  data dir: <MOOP build data>/<Organism>/<assembly>/<gene_set>
  (its ../../organism.json gives genus, species, taxon_id)

GO comes from MOOP's final files (the terms the gene pages show):
  InterPro2GO.iprscan, PANTHER2GO.iprscan, EggNOG2GO.eggnog.reduced (NOT the full eggNOG file), *.OMA2GO  (.moop.tsv)
Rows there are per transcript or protein; they are moved onto their gene (features.tsv: protein -> cds -> mRNA -> gene).
A term given by several sources becomes one gene-term row (sources kept in go_by_source.tsv only).
Then, like the old CreateOrgFile.r + reduce_goterms.py, the terms of ALL sources together are reduced to each gene's
most specific ones: a term is dropped when one of its is_a descendants is also on that gene; obsolete terms and
terms not in go-basic.obo are dropped. The GO release (go-basic.obo data-version) goes into meta.json and summary.txt.

Writes: gene_info.tsv (GID SYMBOL GENENAME, every gene), go.tsv (GID GO EVIDENCE=IEA, reduced),
        go_by_source.tsv (GID GO SOURCE, before reduction), meta.json, summary.txt
"""
import sys, os, re, json, glob, collections

SOURCES = [('InterPro2GO.iprscan.moop.tsv', 'InterPro'),
           ('PANTHER2GO.iprscan.moop.tsv', 'PANTHER'),
           ('EggNOG2GO.eggnog.reduced.moop.tsv', 'eggNOG_reduced')]


def read_obo(path):
    """Return (parents: term -> set of is_a parents, obsolete: set, alt: alt_id -> id)."""
    parents, obsolete, alt = {}, set(), {}
    term, is_term = None, False
    with open(path) as fh:
        for line in fh:
            line = line.rstrip('\n')
            if line.startswith('['):
                term = None
                is_term = (line == '[Term]')
                continue
            if not is_term:
                continue
            if line.startswith('id: '):
                term = line[4:].strip()
                parents[term] = set()
            elif term is None:
                continue
            elif line.startswith('is_a: '):
                parents[term].add(line[6:].split('!')[0].strip())
            elif line.startswith('is_obsolete: true'):
                obsolete.add(term)
            elif line.startswith('alt_id: '):
                alt[line[8:].strip()] = term
    return parents, obsolete, alt


def ancestors_of(term, parents, cache):
    if term in cache:
        return cache[term]
    out = set()
    for p in parents.get(term, ()):
        out.add(p)
        out |= ancestors_of(p, parents, cache)
    cache[term] = out
    return out


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    data, outdir = sys.argv[1].rstrip('/'), sys.argv[2]
    os.makedirs(outdir, exist_ok=True)
    gene_set = os.path.basename(data)
    assembly = os.path.basename(os.path.dirname(data))
    org_dir = os.path.dirname(os.path.dirname(data))
    organism = json.load(open(os.path.join(org_dir, 'organism.json')))

    # genes and transcript -> gene
    genes = collections.OrderedDict()   # gene id -> (symbol, description)
    to_gene = {}
    parent_of = {}   # feature id -> parent id
    with open(os.path.join(data, 'features.tsv')) as fh:
        for line in fh:
            if line.startswith('#'):
                continue
            col = line.rstrip('\n').split('\t')
            if len(col) < 4:
                continue
            fid, ftype, parent, ptype = col[0], col[1], col[2], col[3]
            sym = col[4].strip() if len(col) > 4 else ''
            desc = re.sub(r'\s*\[[^\]]*\]\s*$', '', col[5]).strip() if len(col) > 5 else ''
            if ftype == 'gene':
                genes[fid] = (sym, desc)
                to_gene[fid] = fid
            elif parent:
                parent_of[fid] = parent
    # any feature -> its gene, through its parents (RefSeq: protein -> cds -> mRNA -> gene)
    for fid in parent_of:
        seen, up = set(), fid
        while up in parent_of and up not in seen and up not in genes:
            seen.add(up)
            up = parent_of[up]
        if up in genes:
            to_gene[fid] = up

    # IDs MOOP rewrote (strip_id_prefix.pl): features.tsv has the new form, the GO files may have the old one.
    # Same rule as moop-pipeline's load_annotations_sqlite.pl: the manifest .id_prefix_stripped beside the
    # files holds '<strip>\t<add>'; an ID that does not match as it is gets <strip> replaced by <add>.
    strip, add = '', ''
    manifest = os.path.join(data, '.id_prefix_stripped')
    if os.path.exists(manifest):
        with open(manifest) as fh:
            first = fh.readline().rstrip('\n').split('\t')
        strip, add = first[0], (first[1] if len(first) > 1 else '')

    def gene_of(fid):
        for cand in (fid, re.sub(r'\.p\d*$', '', fid)):
            if cand in to_gene:
                return to_gene[cand]
            if (strip or add) and cand.startswith(strip):
                rewritten = add + cand[len(strip):]
                if rewritten in to_gene:
                    return to_gene[rewritten]
        return None

    # GO terms per gene, with their sources
    files = [(os.path.join(data, f), s) for f, s in SOURCES]
    files += [(f, 'OMA') for f in sorted(glob.glob(os.path.join(data, '*.OMA2GO.moop.tsv')))]
    by_source = collections.defaultdict(set)   # (gene, GO) -> sources
    counts = collections.Counter()
    unmapped = collections.Counter()
    for path, source in files:
        if not os.path.exists(path):
            counts[source + ' (file missing)'] += 0
            continue
        with open(path) as fh:
            for line in fh:
                if line.startswith('#') or not line.strip():
                    continue
                col = line.split('\t')
                fid, go = col[0].strip(), col[1].strip()
                if not go.startswith('GO:'):
                    continue
                gene = gene_of(fid)
                if gene is None:
                    unmapped[source] += 1
                    continue
                by_source[(gene, go)].add(source)
                counts[source] += 1

    # reduce to the most specific terms per gene
    parents, obsolete, alt = read_obo(os.path.join(data, 'go-basic.obo'))
    cache = {}
    per_gene = collections.defaultdict(set)
    dropped = collections.Counter()
    for (gene, go) in by_source:
        go2 = alt.get(go, go)
        if go2 not in parents:
            dropped['not in go-basic.obo'] += 1
        elif go2 in obsolete:
            dropped['obsolete'] += 1
        else:
            per_gene[gene].add(go2)
    reduced = {}
    for gene, terms in per_gene.items():
        anc = set()
        for t in terms:
            anc |= ancestors_of(t, parents, cache)
        reduced[gene] = sorted(terms - anc)

    with open(os.path.join(outdir, 'gene_info.tsv'), 'w') as fh:
        fh.write('GID\tSYMBOL\tGENENAME\n')
        for gid, (sym, desc) in genes.items():
            fh.write(f"{gid}\t{sym or gid}\t{desc or sym or gid}\n")
    n_go = 0
    with open(os.path.join(outdir, 'go.tsv'), 'w') as fh:
        fh.write('GID\tGO\tEVIDENCE\n')
        for gid in genes:
            for go in reduced.get(gid, ()):
                fh.write(f'{gid}\t{go}\tIEA\n')
                n_go += 1
    with open(os.path.join(outdir, 'go_by_source.tsv'), 'w') as fh:
        fh.write('GID\tGO\tSOURCE\n')
        for (gid, go), srcs in sorted(by_source.items()):
            fh.write(f"{gid}\t{go}\t{','.join(sorted(srcs))}\n")

    genus, species = organism['genus'], organism['species']
    meta = {'genus': genus, 'species': species, 'taxon_id': str(organism['taxon_id']),
            'assembly': assembly, 'gene_set': gene_set, 'data_dir': data,
            'go_obo_version': next((l.split(': ', 1)[1].strip() for l in open(os.path.join(data, 'go-basic.obo'))
                                    if l.startswith('data-version')), '')}
    json.dump(meta, open(os.path.join(outdir, 'meta.json'), 'w'), indent=2)

    with_go = sum(1 for g in genes if reduced.get(g))
    lines = [f'{genus} {species} {assembly} {gene_set}',
             f'genes: {len(genes)}   genes with GO: {with_go}   gene-GO pairs after reduction: {n_go}',
             'GO rows read per source: ' + ', '.join(f'{k} {v}' for k, v in counts.items()),
             'GO rows whose id is not a gene/transcript in features.tsv: ' + (', '.join(f'{k} {v}' for k, v in unmapped.items()) or '0'),
             'gene-GO pairs dropped before reduction: ' + (', '.join(f'{k} {v}' for k, v in dropped.items()) or '0'),
             f"GO graph: go-basic.obo {meta['go_obo_version']}"]
    open(os.path.join(outdir, 'summary.txt'), 'w').write('\n'.join(lines) + '\n')
    print('\n'.join(lines))


if __name__ == '__main__':
    main()
