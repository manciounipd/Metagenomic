# MetaG — shotgun metagenomics pipeline

Bash and R scripts that take paired-end shotgun metagenomic reads from raw FASTQ files to:

- a dereplicated set of metagenome-assembled genomes (MAGs), with the coverage of each MAG in every sample, and
- per-sample taxonomic profiles (MetaPhlAn 4; optional, not used in the data descriptor below).

Samples are not assembled one by one. They are grouped into small blocks of similar samples (using sourmash), and each block is co-assembled and binned separately. The MAGs from all blocks are then dereplicated together.

The scripts were written for the Microboost project and run on a single Linux server. They are run by hand, in order; there is no workflow manager. Every bioinformatics tool runs from an Apptainer container, built from the definition files in [`containers/`](containers). Script messages and some file names are in Italian.

## Data descriptor

These scripts produced the dataset described in the data descriptor of the longitudinal faecal metagenomes of 519 dairy cows (1,382 samples, 11 farms), submitted to *Scientific Data*.

| | Where |
|---|---|
| Reads and high-quality MAGs | NCBI BioProject [PRJNA1581852](https://www.ncbi.nlm.nih.gov/bioproject/PRJNA1581852) |
| Sample metadata, medium-quality MAGs, statistics, climate data | Zenodo, [10.5281/zenodo.25476346](https://doi.org/10.5281/zenodo.25476346) |
| This code (all versions) | Zenodo, [10.5281/zenodo.25478410](https://doi.org/10.5281/zenodo.25478410) |

Tool versions and non-default parameters are reported in the Methods of the article and in the definition files in [`containers/`](containers). GTDB-Tk (taxonomy) and MetaPresence (presence/absence) were run as single commands with the parameters given in the Methods, from `containers/gtdbtk.def` and `containers/metapresence.def`; there is no script for them in this repository.

## Workflow

```mermaid
flowchart TD
    raw["Raw FASTQ, several sequencing runs"] -->|"1 Organize"| merged["One R1/R2 pair per sample"]
    merged -->|"2 Clean: read filter, fastp, host removal"| clean["Clean reads"]
    clean -.->|"2 Clean/S7: MetaPhlAn 4 (optional)"| tax["Taxonomic profiles"]
    clean -->|"3 Clust: sourmash, grouping"| blocks["Blocks of 5–10 similar samples"]
    blocks -->|"4 Coassembly: MEGAHIT, mapping, binning, Binette"| bins["Refined bins per block"]
    bins -->|"CheckM2, dRep in two rounds"| mags["Dereplicated MAGs"]
    mags -->|"strobealign + CoverM"| cov["MAG coverage per sample"]
    clean -.->|"reads"| cov
```

| Stage | Folder | Steps |
|---|---|---|
| 1 | [`Organize/`](Organize) | download raw runs, count reads, build the sample sheet, merge runs per sample |
| 2 | [`Clean/`](Clean) | read-count filter, fastp, host removal, MetaPhlAn 4 |
| 3 | [`Clust/`](Clust) | sourmash sketches, grouping of samples into co-assembly blocks |
| 4 | [`Coassembly/`](Coassembly) | MEGAHIT, read mapping, binning, Binette, CheckM2, dRep, CoverM |

Within each folder, scripts are numbered in the order they are run (`S1`, `S2`, …). A letter suffix (`S1b`, `S2a`) marks an optional or alternative step.

## Requirements

- Linux, bash ≥ 4, GNU coreutils and findutils
- GNU awk: `Organize/S1.sh` uses `match()` with a capture array, which only gawk supports
- [Apptainer](https://apptainer.org/) (or Singularity)
- [rclone](https://rclone.org/) with a Google Drive remote (Organize stage)
- R with `readxl`, `dplyr`, `tidyr` and `data.table` (`Organize/S2.R`), and `tidyverse` (`Clust/S2.R`)
- `rsync` (`Organize/S5.sh`); `screen` only for `VambPP.sh`

### Containers

Every tool used for the data descriptor runs from an Apptainer image built from a definition file in [`containers/`](containers). The definition files pin the tool versions reported in the article (see [`containers/README.md`](containers/README.md)). Please cite these tools if you use the pipeline.

The scripts look for the images in `~/script_definitivi/singularity/sif/`, under the file names in the first column. Some definition files are used for more than one image name.

| Image the scripts call | Build from | Tools | Used by |
|---|---|---|---|
| `seqkit.sif` | `qc.def` | SeqKit | Organize/S1_RC, Clean/S1, Coassembly/S1_mkassembly, S1b |
| `fastp.sif` | `qc.def` | fastp | Clean/S2_support |
| `botwie.sif` | `host_removal.def` | Bowtie 2, SAMtools | Clean/S6 |
| `sourmash_4.8.4.sif` | `sourmash.def` | sourmash | Clust/S1 |
| any R with tidyverse | `r.def` | R, tidyverse | Clust/S2.R |
| `megahit.sif` | `megahit.def` | MEGAHIT | Coassembly/S1_mkassembly |
| `quast.sif` | `quast.def` | QUAST | Coassembly/S1b_checkcontigs, and the QUAST step of S1_mkassembly (see below) |
| `MainBioinfo.sif` | `mapping.def` | bwa-mem2, SAMtools | Coassembly/S2, S6 |
| `strobealign.sif` | `mapping.def` | strobealign | Coassembly/S6 |
| `metabat.sif` | `metabat2.def` | MetaBAT2 | ScriptBinning/metabat2 |
| `semibin2.sif` | `semibin2.def` | SemiBin2 | ScriptBinning/SemiBin2 |
| `Vamb.sif` | `vamb.def` | VAMB | ScriptBinning/vamb, VambPP |
| `binette_1.1.2.sif` | `binette.def` | Binette, CheckM2, DIAMOND | Coassembly/S4 |
| `checkm2.sif` | `checkm2.def` | CheckM2, DIAMOND | Coassembly/S5_Check |
| `Drep2.sif` | `drep.def` | dRep, Mash, FastANI | Coassembly/S5_Drep, S5_Drepx2, S6_Drepx2 |
| `coverm.sif` | `coverm.def` | CoverM | Coassembly/S6 |
| (no script) | `gtdbtk.def` | GTDB-Tk | taxonomy of the final MAGs |
| (no script) | `metapresence.def` | MetaPresence | presence/absence of each MAG per sample |

To build all the images under the names the scripts expect:

```bash
SIF=~/script_definitivi/singularity/sif
mkdir -p "$SIF"
while read -r image def; do
    apptainer build "$SIF/$image" "containers/$def"
done <<'LIST'
seqkit.sif qc.def
fastp.sif qc.def
botwie.sif host_removal.def
sourmash_4.8.4.sif sourmash.def
megahit.sif megahit.def
quast.sif quast.def
MainBioinfo.sif mapping.def
strobealign.sif mapping.def
metabat.sif metabat2.def
semibin2.sif semibin2.def
Vamb.sif vamb.def
binette_1.1.2.sif binette.def
checkm2.sif checkm2.def
Drep2.sif drep.def
coverm.sif coverm.def
LIST
apptainer build "$SIF/gtdbtk.sif" containers/gtdbtk.def
apptainer build "$SIF/metapresence.sif" containers/metapresence.def
apptainer build "$SIF/r.sif" containers/r.def
```

`Coassembly/S1_mkassembly.sh` runs QUAST (`quast.py`) from `megahit.sif`, because on the original server both tools were in that image. `megahit.def` contains MEGAHIT and SeqKit only, so with images built from `containers/`, change `megahit.sif` to `quast.sif` on the `quast.py` line of that script.

Two optional steps are not part of the data descriptor and have no definition file: MetaPhlAn 4 (`metaphlan4_2_4.sif`, Clean/S7) and Binny (`conda.sif`, ScriptBinning/binny).

### Databases

| Database | Location under `HardBioinfo/` | Notes |
|---|---|---|
| Host genome(s), Bowtie 2 index | `DatBasesForProgram/genome/<name>/index.*` | one subfolder per genome; reads are filtered against each one in turn |
| MetaPhlAn (optional) | `metaphlan_db/` | install once before running `Clean/S7.sh` (command below) |
| CheckM2 | `DatBasesForProgram/checkm2_db/CheckM2_database/` | `Coassembly/S4_Binnette.sh` downloads it if it is missing |
| GTDB | any directory | release R226, for GTDB-Tk; bind it into the container and set `GTDBTK_DATA_PATH` (see [`containers/README.md`](containers/README.md)) |

```bash
apptainer exec --bind "$HOME/HardBioinfo:$HOME/HardBioinfo" \
    ~/script_definitivi/singularity/sif/metaphlan4_2_4.sif \
    metaphlan --install --db_dir "$HOME/HardBioinfo/metaphlan_db" --nproc 8
```

## Configuration

There is no configuration file. Paths, thread counts and a few block ranges are set at the top of each script. The main locations are:

| Path | Content |
|---|---|
| `/mnt/bck/man-agri09/bck00/MicroboostRaw/` | raw FASTQ files as delivered, one folder per run |
| `/mnt/bck/man-agri09/bck00/raw_read_nPROV/` | raw reads merged per sample (backup disk) |
| `~/HardBioinfo/` (= `/mnt/nfs/home/enrico.mancin/HardBioinfo/`) | working directory for all other steps |
| `~/script_definitivi/singularity/sif/` | container images |
| `Mancio:` | rclone remote (Google Drive) |

To run the pipeline on another machine, this lists the lines to change:

```bash
grep -rnE '/mnt/|HardBioinfo|script_definitivi|Mancio:' .
```

Some scripts point to where the scripts are installed on the server, not to their place in this repository:

- `Clean/S2.sh` calls `~/script_definitivi_definitivi/Clean_2/S2_support.sh` (here: `Clean/S2_support.sh`).
- `Coassembly/S3_binningOrchestrazione.sh` calls `~/script_definitivi_definitivi/MagCreation/ScriptBinning/*.sh` (here: `Coassembly/ScriptBinning/`).
- `Organize/S6.sh` and `Organize/S3_old.sh` read the sample sheet from `~/script_definitivi_definitivi/SampleandPiastre/`. The other Organize scripts use `~/HardBioinfo/lab_seq_merged.tsv`.

## Sample IDs

| Term | Meaning |
|---|---|
| `DiBio` | sample code in the FASTQ file names from the sequencing facility |
| `nPROV` | the lab's biological sample ID; from `Organize/S3_beta.sh` onwards, files are named `s<nPROV>` |
| `nPiastra`, `PIASTRA` | plate number in the lab's plate layout |
| `run` | sequencing run (`mancin_run<N>`); when a sample was sequenced in several runs, its reads are merged |
| `Blocco<N>` | a co-assembly block (*blocco* = block): one folder holding 5–10 similar samples |

## 1. Organize — one FASTQ pair per sample

| Script | What it does | Main output |
|---|---|---|
| `S0_down.sh` | Downloads the raw data shared on Google Drive (rclone) | `MicroboostRaw/` |
| `S1_RC.sh` | Counts the reads of every raw `*_R1*.fastq.gz` with SeqKit; files already in the table are skipped | `HardBioinfo/RCraw.csv` |
| `S1.sh` | Parses `RCraw.csv`: run from the path, sample code from the file name (`NO1` → `N01`, `F43_A01` → `F43`; `_R1.1M` subsamples are skipped) | `HardBioinfo/RCraw_reads_list.txt` |
| `S2.R` | Downloads `Microboost/LabData` from Drive, reads the plate layout (sheet `plates scheme` of `Microboost_sample_processing.xlsx`) and joins it to the run list. Stops if a DiBio code has no nPROV. Uploads the result to Drive | `HardBioinfo/lab_seq_merged.tsv` |
| `S3_beta.sh` | Concatenates all the runs of each selected sample. The selected samples' files are deleted first and rebuilt from all their runs | `raw_read_nPROV/s<nPROV>_R{1,2}.fastq.gz`, a log TSV |
| `S4.sh` | Checks that every nPROV in the sheet has R1 and R2 | `HardBioinfo/missing_nPROV.txt` |
| `S5.sh` | Compares the backup copy with `HardBioinfo/raw_read/` (new, changed, unchanged), asks for confirmation, copies with rsync, and lists the samples to process (*da aggiornare* = to update) | `confronto_size.tsv`, `nPROV_da_aggiornare_<YYYYMMDD>.txt` |
| `S6.sh` | File-size reports for the three copies (merged, raw, working directory), uploaded to Drive | `size_nPROV.tsv`, `size_raw.tsv`, `size_nfs.tsv` |
| `S3_old.sh` | Older version of `S3_beta.sh`: selection by run only, with a gzip integrity check | |

**Manual step.** `S1_RC.sh` and `S1.sh` end with a reminder to upload their output to Drive by hand and edit it there. `S2.R` reads the run list as `Microboost/LabData/RCraw_reads_list.xlsx` and needs an extra `PIASTRA` column: the plate number, counted in the order the plates appear in the `plates scheme` sheet. `S2.R` downloads the whole `LabData` folder into the current directory.

```bash
bash Organize/S3_beta.sh ALL                         # every sample
bash Organize/S3_beta.sh mancin_run7 mancin_run8     # samples sequenced in these runs
bash Organize/S3_beta.sh --nPROV 1066 1095           # these samples
bash Organize/S3_beta.sh --nPROV nprov_list.txt      # one nPROV number per line
```

## 2. Clean — filtering, host removal, taxonomic profiles

The input is the sample list written by `Organize/S5.sh`. Without arguments, `S1.sh` and `S2.sh` read today's `nPROV_da_aggiornare_<YYYYMMDD>.txt`, and `S6.sh` and `S7.sh` read today's `samples_over_*` file written by `S1.sh`. On a different day, pass the files explicitly.

| Script | What it does | Output (in `HardBioinfo/`) |
|---|---|---|
| `S1.sh` | Counts reads with SeqKit, several samples in parallel. Samples with more than `--threshold` million R1 reads (default 1) are copied on | `raw_read_over1M/`, `samples_status_<DD-MM-YYYY>.txt`, `samples_over_<DD-MM-YYYY>_over_<N>M.txt` |
| `S2.sh` | Runs `S2_support.sh` (fastp) on each sample: adapter detection, poly-G trimming, sliding-window trimming of both ends (window 4, mean Q20), `--qualified_quality_phred 18`, minimum length 70 bp | `filtered_reads_v1_over1M/s*_paired_R{1,2}.fastq.gz`, unpaired reads, `QC_report/` |
| `S3.sh` | Checks that the PASS samples are in `raw_read_over1M/` with the same file size as in `raw_read/` | `check_pass_vs_raw_<date>.tsv` |
| `S4.sh` | Checks that every sample in `raw_read_over1M/` has both fastp outputs | `check_paired_<date>.tsv` |
| `S5.sh` | Lists the samples that have no fastp output | `missing_filtered.txt` |
| `S6.sh` | Host removal: Bowtie 2 (`--fast`) against each index in `DatBasesForProgram/genome/` in turn, keeping the pairs that do not align concordantly | `clean_reads/s*_CLEAN_R{1,2}.fastq.gz`, `logs/` |
| `S7.sh` | MetaPhlAn 4 on R1+R2 of each sample (`--stat_q 0.05`), then merges all profiles into one table | `metaphlan/s*_profile.txt`, `metaphlan/table_<YYYYMMDD>.txt` |

```bash
bash Clean/S1.sh [--threshold 1] [--threads 4] [list.txt ...]   # --threads = samples run in parallel
bash Clean/S2.sh [list.txt ...]
bash Clean/S3.sh ~/HardBioinfo/samples_over_<DD-MM-YYYY>_over_1M.txt
bash Clean/S6.sh [--threads 10] [--parallel 7] [--force] [ALL | samples_over_file.txt]
bash Clean/S7.sh [--threads 6] [--parallel 10] [--force] [--yes] [ALL | samples_over_file.txt]
```

`S1.sh`, `S3.sh`, `S6.sh` and `S7.sh` ask for confirmation before they start (`S7.sh --yes` skips the question). `ALL` processes every sample in the input folder.

## 3. Clust — grouping samples into blocks

| Script | What it does | Output |
|---|---|---|
| `S1.sh` | sourmash sketch (k = 31, scaled = 1000) of each sample's clean reads, in parallel; existing signatures are reused. Then compares all the signatures in `sourmash_out/` | `sourmash_out/*.sig`, `Sourmash/SourmashCluster<YYYY-MM-DD>.csv` |
| `S2.R` | Builds blocks from the most recent matrix (see below) | `Sourmash/Cluster_new_<YYYY-MM-DD>.txt` |
| `S3.sh` | Concatenates the clean reads of each block's samples: this is the co-assembly input | `Blocchi/Blocco<N>/R{1,2}.fastq.gz` |
| `S4.sh` | Copies each sample's clean reads into its block folder, for mapping each sample separately | `Blocchi/Blocco<N>/s*_CLEAN_R{1,2}.fastq.gz` |

**How `S2.R` builds blocks.** It starts a block from the first sample not yet placed. It then adds, one at a time, the sample that gives the block the highest mean pairwise similarity. It always adds samples until the block has `--min` samples (default 5). After that it keeps adding, up to `--max` samples (default 10), as long as the mean similarity does not drop by more than `--max-drop` (default 0.01). With `--file-list`, only the listed samples are placed:

- `--mode solo` (default): the listed samples are grouped only among themselves.
- `--mode vicini`: blocks can also take the closest samples from earlier runs, so a sample can end up in more than one block.

The output has one row per sample and block: `campioni` (sample), `cluster_name` (block), `somiglianza_media` (mean similarity of the block) and `in_lista` (whether the sample was in the list).

**Block numbers.** Blocks in `Cluster_new_<date>.txt` are numbered from 1. `S3.sh` writes block *k* to `Blocco<k+M>`, where *M* is the highest block number already on disk, so existing blocks are never overwritten. `S4.sh` finds the same *M* by looking for the last block that already holds per-sample reads (`--start-block` overrides it).

```bash
bash Clust/S1.sh [--file-list samples.txt] [--nproc 4]
Rscript Clust/S2.R [--file-list new_samples.txt] [--mode solo] [--min 5] [--max 10] [--max-drop 0.01]
bash Clust/S3.sh [Cluster_new_<date>.txt] [START END] [--samples list.txt]
bash Clust/S4.sh [Cluster_new_<date>.txt] [--start-block N] [--samples list.txt] [--dry-run]
```

Sample lists for this stage contain `s<nPROV>` names, one per line. `S2.R`, `S3.sh` and `S4.sh` work from `HardBioinfo/Sourmash/` (`S2.R --workdir` changes it), so relative paths to list files are resolved there. Without a file argument, `S3.sh` and `S4.sh` use the latest `Cluster_new_*.txt`.

### Assembling on a remote server

Blocks can also be assembled on a remote machine. The scripts that copy blocks there and bring the contigs back (`Clust/SendToCluster/`) are not in this repository, because they contain the server's access details. Contigs assembled remotely are filtered and checked locally with `Coassembly/S1b_checkcontigs.sh`.

## 4. Coassembly — from blocks to MAGs

Unless noted otherwise, scripts take one or more block numbers and write into `Blocchi/Blocco<N>/`:

```bash
bash Coassembly/S1_mkassembly.sh 101 102 103
```

| Script | What it does | Output |
|---|---|---|
| `S1_mkassembly.sh` | MEGAHIT co-assembly of the merged reads (k = 37–107 in steps of 10, and 131; `--min-count 1`; contigs ≥ 1800 bp), length filter, QUAST. Blocks that already have contigs are skipped | `contig/final.contigs.fa`, `contig/final.contigs_1800.fa` |
| `S1b_checkcontigs.sh` | Length filter and QUAST for contigs assembled elsewhere | `contig/final.contigs_1800.fa` |
| `S1c_remove_heavyfiles.sh` | No arguments. Deletes `contig/intermediate_contigs/` in every block to free disk space | |
| `S2a_putmag.sh` | Like `Clust/S3.sh`, but links each sample's reads into `Blocco<N>/<sample>/` (symlinks) instead of merging them | |
| `S2_mappingReadsOnContig.sh` | Indexes the contigs with bwa-mem2, maps each sample of the block, sorts and indexes the BAM files, and logs the alignment rate | `s*_on_final.sorted.bam`, `logs_indexing/alignment_rate.txt` |
| `S3_binningOrchestrazione.sh` | Runs the binners in `ScriptBinning/`: SemiBin2, MetaBAT2, then VAMB (the Binny call is commented out). A binner is skipped when its output folder is already filled for all the given blocks | `Bin_SemiBin/`, `Bin_MetaBAT2/`, `Bin_VAMB/` |
| `S4_Binnette.sh` | Binette refinement of the MetaBAT2 and SemiBin2 bins (VAMB bins are not used). Blocks that already have results are skipped | `Binette/final_bins/*.fa` |
| `S5_Check.sh` | No arguments: set `START_BLOCK` and `N_BLOCKS` (last block) in the script. CheckM2 on the Binette bins; blocks with empty or header-less FASTA files are skipped | `CheckM2/quality_report.tsv` |
| `S5_Drep.sh FROM TO` | Links the Binette bins of blocks FROM–TO (renamed `Blocco<N>_<bin>.fa`) and dereplicates them with dRep: 95 % ANI, completeness ≥ 40 %, contamination ≤ 20 % | `Drep/drep_<FROM>_<TO>/drep_out/` |
| `S5_Drepx2.sh` | No arguments. Pools the genomes kept by every `drep_*` run and dereplicates them again: completeness ≥ 50 %, contamination ≤ 20 % | `Drep/DrepxDrep/drepfinal/` |
| `S6_Drepx2.sh` | Same as `S5_Drepx2.sh`, but in a dated folder, and it copies the final MAGs to `mag_reference/` | `Drep/DrepxDrep_<YYYY-MM-DD>/Drepfinal/` |
| `S6.sh` | No arguments. Joins the final MAGs into one reference (contigs renamed `<MAG>_<contig>`), maps every sample in `clean_reads/` with strobealign, and computes MAG coverage with CoverM (trimmed mean, covered fraction, RPKM) | `Coverage/bam/`, `Coverage/coverage/MAGs_coverage.tsv` |

`S6.sh` reads the MAGs from `Drep/DrepxDrep/drepfinal/`, the output of `S5_Drepx2.sh`. If you use `S6_Drepx2.sh` instead, change `DREP_FINAL` in `S6.sh`.

### Binners (`Coassembly/ScriptBinning/`)

Each wrapper takes block numbers, uses all the BAM files of the block and contigs ≥ 1800 bp, and writes a `logs/<tool>.done` marker so finished blocks are skipped.

| Script | Tool | Notes |
|---|---|---|
| `SemiBin2.sh` | SemiBin2 `single_easy_bin` | the `.done` check is commented out, so it always runs |
| `metabat2.sh` | MetaBAT2 | also writes `contig_depth.txt`, which VAMB needs |
| `vamb.sh` | VAMB `bin default` | builds `abundance.tsv` from `contig_depth.txt`; one block at a time; called by the orchestrator |
| `VambPP.sh` | VAMB | like `vamb.sh`, but runs up to 30 blocks at once in detached `screen` sessions |
| `binny.sh` | Binny | runs in a conda env inside `conda.sif`; not called by the orchestrator, so check its paths before using it |

## Typical run

```bash
# 1. Organize
bash Organize/S0_down.sh
bash Organize/S1_RC.sh && bash Organize/S1.sh    # then upload and edit the tables on Drive
Rscript Organize/S2.R
bash Organize/S3_beta.sh --nPROV nprov_list.txt
bash Organize/S4.sh
bash Organize/S5.sh                              # writes nPROV_da_aggiornare_<YYYYMMDD>.txt

# 2. Clean (on the same day, so the day's lists are picked up)
bash Clean/S1.sh
bash Clean/S2.sh
bash Clean/S3.sh ~/HardBioinfo/samples_over_<DD-MM-YYYY>_over_1M.txt
bash Clean/S4.sh
bash Clean/S5.sh
bash Clean/S6.sh
bash Clean/S7.sh

# 3. Clust
bash Clust/S1.sh
Rscript Clust/S2.R --file-list new_samples.txt   # s<nPROV> names
bash Clust/S3.sh
bash Clust/S4.sh

# 4. Coassembly (use the block numbers printed by Clust/S3.sh)
bash Coassembly/S1_mkassembly.sh 101 102 103
bash Coassembly/S2_mappingReadsOnContig.sh 101 102 103
bash Coassembly/S3_binningOrchestrazione.sh 101 102 103
bash Coassembly/S4_Binnette.sh 101 102 103
bash Coassembly/S5_Check.sh                      # after setting the block range in the script
bash Coassembly/S5_Drep.sh 101 103
bash Coassembly/S5_Drepx2.sh
bash Coassembly/S6.sh
```

Most steps take hours, so start them inside `screen` or `tmux`.

## Re-running

Most steps skip work that is already done (existing signatures, contigs, BAM files, `.done` markers, CheckM2 reports), so a step can be started again after a failure. These scripts rebuild their output on every run instead: `Organize/S3_beta.sh` (for the selected samples), `Clean/S1.sh`, `Clean/S2.sh`, `Coassembly/S2_mappingReadsOnContig.sh` and `Coassembly/S5_Drepx2.sh`. `Clean/S6.sh` and `Clean/S7.sh` redo finished samples only with `--force`.

## Output layout

```
HardBioinfo/
├── lab_seq_merged.tsv                 sample sheet (Organize/S2.R)
├── nPROV_da_aggiornare_<date>.txt     samples to process (Organize/S5.sh)
├── raw_read/                          one R1/R2 pair per sample
├── raw_read_over1M/                   samples above the read-count threshold
├── filtered_reads_v1_over1M/          fastp output and QC_report/
├── clean_reads/                       host-free reads, s<nPROV>_CLEAN_R{1,2}.fastq.gz
├── metaphlan/                         MetaPhlAn profiles and merged table
├── metaphlan_db/
├── sourmash_out/                      one .sig per sample
├── Sourmash/                          similarity matrices, Cluster_new_<date>.txt
├── Blocchi/
│   └── Blocco<N>/
│       ├── R1.fastq.gz, R2.fastq.gz   merged reads of the block
│       ├── s*_CLEAN_R{1,2}.fastq.gz   reads of each sample
│       ├── contig/final.contigs_1800.fa
│       ├── s*_on_final.sorted.bam
│       ├── contig_depth.txt, abundance.tsv
│       ├── Bin_SemiBin/, Bin_MetaBAT2/, Bin_VAMB/
│       ├── Binette/final_bins/
│       └── CheckM2/quality_report.tsv
├── Drep/
│   ├── drep_<from>_<to>/drep_out/
│   └── DrepxDrep/drepfinal/dereplicated_genomes/
├── Coverage/
│   ├── bam/
│   └── coverage/MAGs_coverage.tsv
└── DatBasesForProgram/
    ├── genome/<host>/index.*          Bowtie 2 indexes
    └── checkm2_db/
```

## Author

Enrico Mancin — University of Padova
