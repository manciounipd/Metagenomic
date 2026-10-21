#!/bin/bash
set -euo pipefail

# ============================================================
# Paths
# ============================================================

BASE="$HOME/HardBioinfo"

#READS_DIR="$BASE/reads_noHost" #

READS_DIR="$BASE/clean_reads" # intanto questo


DREP_FINAL="$BASE/Drep/DrepxDrep/drepfinal"
MAG_DIR="$DREP_FINAL/dereplicated_genomes"

WORKDIR="$BASE/Coverage"

SIF_DIR="$HOME/script_definitivi/singularity/sif"

STROBE_SIF="$SIF_DIR/strobealign.sif"
COVERM_SIF="$SIF_DIR/coverm.sif"
BIOINFO_SIF="$SIF_DIR/MainBioinfo.sif"

THREADS=60

# ============================================================
# Output folders
# ============================================================

REF_DIR="$DREP_FINAL/mag_reference"
BAM_DIR="$WORKDIR/bam"
COVERAGE_DIR="$WORKDIR/coverage"

REF="$REF_DIR/all_mags_renamed.fa"

mkdir -p "$REF_DIR"
mkdir -p "$BAM_DIR"
mkdir -p "$COVERAGE_DIR"

# ============================================================
# Checks
# ============================================================

echo "========================================"
echo "Checking input paths"
echo "========================================"

if [[ ! -d "$READS_DIR" ]]; then
    echo "ERROR: READS_DIR does not exist: $READS_DIR" >&2
    exit 1
fi

if [[ ! -d "$MAG_DIR" ]]; then
    echo "ERROR: MAG_DIR does not exist: $MAG_DIR" >&2
    exit 1
fi

if [[ ! -f "$STROBE_SIF" ]]; then
    echo "ERROR: strobealign container not found: $STROBE_SIF" >&2
    echo "If strobealign is inside MainBioinfo.sif, change STROBE_SIF to BIOINFO_SIF." >&2
    exit 1
fi

if [[ ! -f "$COVERM_SIF" ]]; then
    echo "ERROR: CoverM container not found: $COVERM_SIF" >&2
    exit 1
fi

if [[ ! -f "$BIOINFO_SIF" ]]; then
    echo "ERROR: Bioinfo container not found: $BIOINFO_SIF" >&2
    exit 1
fi

echo "READS_DIR:    $READS_DIR"
echo "MAG_DIR:      $MAG_DIR"
echo "WORKDIR:      $WORKDIR"
echo "REF:          $REF"
echo "BAM_DIR:      $BAM_DIR"
echo "THREADS:      $THREADS"

# ============================================================
# Step 1: create combined renamed MAG reference
# ============================================================

echo "========================================"
echo "Step 1: Creating combined MAG reference"
echo "========================================"

if [[ ! -f "$REF" ]]; then

    echo "Creating: $REF"

    n_mag=0

    for fa in "$MAG_DIR"/*.fa ; do
        [[ -e "$fa" ]] || continue

        MAG=$(basename "$fa")
        MAG="${MAG%.fa}"
        MAG="${MAG%.fna}"
        MAG="${MAG%.fasta}"

        echo "Adding MAG: $MAG"

        awk -v mag="$MAG" '
            /^>/ {
                print ">" mag "_" substr($0,2)
                next
            }
            {
                print
            }
        ' "$fa"

        n_mag=$((n_mag + 1))

    done > "$REF"

    if [[ "$n_mag" -eq 0 ]]; then
        echo "ERROR: no MAG FASTA files found in $MAG_DIR" >&2
        rm -f "$REF"
        exit 1
    fi

    echo "Reference created with $n_mag MAGs"

else
    echo "Skipping: reference already exists: $REF"
fi

# FASTA index, useful for downstream checks
if [[ ! -f "${REF}.fai" ]]; then
    echo "Indexing reference with samtools faidx..."
    apptainer exec "$BIOINFO_SIF" samtools faidx "$REF"
else
    echo "Skipping faidx: ${REF}.fai already exists"
fi

# ============================================================
# Step 2: map each sample with strobealign
# ============================================================

echo "========================================"
echo "Step 2: Mapping reads with strobealign"
echo "========================================"

for R1 in "$READS_DIR"/*_CLEAN_R1.fastq.gz; do

    [[ -e "$R1" ]] || continue

    SAMPLE=$(basename "$R1" _CLEAN_R1.fastq.gz)
    R2="$READS_DIR/${SAMPLE}_CLEAN_R2.fastq.gz"

    if [[ ! -f "$R2" ]]; then
        echo "WARNING: missing R2 for $SAMPLE, skipping" >&2
        continue
    fi

    BAM="$BAM_DIR/${SAMPLE}.sorted.bam"
    BAI="$BAM_DIR/${SAMPLE}.sorted.bam.bai"
    LOG="$BAM_DIR/${SAMPLE}.strobealign.log"

    echo "----------------------------------------"
    echo "Sample: $SAMPLE"
    echo "R1: $R1"
    echo "R2: $R2"
    echo "BAM: $BAM"

    if [[ ! -f "$BAM" ]]; then

        echo "--- Mapping and sorting..."

        apptainer exec \
            --bind "$BASE:$BASE" \
            "$STROBE_SIF" \
            strobealign \
            -t "$THREADS" \
            "$REF" \
            "$R1" \
            "$R2" \
            2> "$LOG" \
        | apptainer exec \
            --bind "$BASE:$BASE" \
            "$BIOINFO_SIF" \
            samtools view \
            -@ "$THREADS" \
            -b \
            -F 4 \
            - \
        | apptainer exec \
            --bind "$BASE:$BASE" \
            "$BIOINFO_SIF" \
            samtools sort \
            -@ "$THREADS" \
            -o "$BAM" \
            -

    else
        echo "Skipping mapping: BAM already exists"
    fi

    if [[ ! -f "$BAI" ]]; then
        echo "--- Indexing BAM..."
        apptainer exec \
            --bind "$BASE:$BASE" \
            "$BIOINFO_SIF" \
            samtools index "$BAM"
    else
        echo "Skipping index: BAM index already exists"
    fi

    echo "--- Quick BAM check:"
    apptainer exec \
        --bind "$BASE:$BASE" \
        "$BIOINFO_SIF" \
        samtools flagstat "$BAM" | head -n 5

    echo "DONE: $SAMPLE"

done

# ============================================================
# Step 3: run CoverM
# ============================================================

echo "========================================"
echo "Step 3: Running CoverM"
echo "========================================"

COVERAGE_TABLE="$COVERAGE_DIR/MAGs_coverage.tsv"


    n_bam=$(find "$BAM_DIR" -maxdepth 1 -name "*.sorted.bam" | wc -l)

    if [[ "$n_bam" -eq 0 ]]; then
        echo "ERROR: no BAM files found in $BAM_DIR" >&2
        exit 1
    fi

    echo "Number of BAM files: $n_bam"
    echo "Output: $COVERAGE_TABLE"

    apptainer exec \
        --bind "$BASE:$BASE" \
        "$COVERM_SIF" \
        coverm genome \
        --bam-files "$BAM_DIR"/*.sorted.bam \
           --genome-fasta-extension fa \
        --genome-fasta-directory "$MAG_DIR" \
        --methods trimmed_mean covered_fraction rpkm \
        --min-covered-fraction 0 \
        -t "$THREADS" \
        -o "$COVERAGE_TABLE"

    echo "CoverM done: $COVERAGE_TABLE"



echo "========================================"
echo "All done"
echo "========================================"
