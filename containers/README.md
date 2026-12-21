# Apptainer/Singularity definition files

One definition file per step of the workflow. Tool versions are pinned and match those reported in the Methods of the article.
Except for GTDB-Tk, every image is built from `mambaorg/micromamba:1.5.10`, with packages from bioconda and conda-forge.

| File | Step | Tools |
|---|---|---|
| `qc.def` | read statistics, quality filtering | SeqKit 2.12.0, fastp 0.24.0 |
| `host_removal.def` | bovine and human read removal | Bowtie2 2.5.5, SAMtools 1.23 |
| `sourmash.def` | sample sketches for co-assembly clustering | sourmash 4.8.4 |
| `r.def` | greedy clustering into co-assembly blocks | R 4.4.1, tidyverse 2.0.0 |
| `megahit.def` | co-assembly, contig filtering | MEGAHIT 1.2.9, SeqKit 2.12.0 |
| `quast.def` | assembly statistics | QUAST 5.3.0 |
| `mapping.def` | read mapping | bwa-mem2 2.3, strobealign 0.17.0, SAMtools 1.23 |
| `metabat2.def` | binning | MetaBAT2 2.12.1 |
| `semibin2.def` | binning | SemiBin2 2.2.1 |
| `vamb.def` | binning | VAMB 5.0.4 |
| `binette.def` | bin refinement | Binette 1.1.2, CheckM2 1.1.0, DIAMOND 2.1.11 |
| `checkm2.def` | MAG quality | CheckM2 1.1.0, DIAMOND 2.1.11 |
| `drep.def` | dereplication | dRep 3.6.2, Mash 2.3, FastANI 1.34 |
| `coverm.def` | MAG abundance and coverage | CoverM 0.6.1 |
| `metapresence.def` | presence/absence calling | MetaPresence (GitHub, commit 11af7b3) |
| `gtdbtk.def` | taxonomic classification | GTDB-Tk 2.6.1 (official image `ecogenomic/gtdbtk:2.6.1`) |

## Build

```bash
apptainer build qc.sif qc.def
```

## Reference databases (not included in the images)

- **CheckM2:** run `checkm2 database --download`, then pass the database to CheckM2 with `--database_path`.
- **GTDB-Tk:** use GTDB release R226. Bind the database directory and set `GTDBTK_DATA_PATH`, for example:
  `apptainer exec --bind /path/to/release226:/db --env GTDBTK_DATA_PATH=/db gtdbtk.sif gtdbtk classify_wf ...`
