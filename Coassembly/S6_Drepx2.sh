#!/bin/bash
set -euo pipefail

# ============================================================
# Paths
# ============================================================

BASE="$HOME/HardBioinfo"
DREP_BASE="$BASE/Drep"

# Datestamped RUN folder: everything for this run lives here
DATE=$(date +%Y-%m-%d)
DREP_COMBINED_DIR="$DREP_BASE/DrepxDrep_${DATE}"

# Fixed internal names (stable paths for downstream scripts)
INPUT_GENOMES_DIR="$DREP_COMBINED_DIR/input_genomes"
DREP_FINAL_DIR="$DREP_COMBINED_DIR/Drepfinal"
MAG_REF_DIR="$DREP_FINAL_DIR/mag_reference"

DREP_SIF="/mnt/nfs/home/enrico.mancin/script_definitivi/singularity/sif/Drep2.sif"
THREADS=55

# ============================================================
# Setup
# ============================================================

echo "========================================"
echo "dRep Aggregation & Dereplicate"
echo "========================================"
echo "Base:      $DREP_BASE"
echo "Run dir:   $DREP_COMBINED_DIR"
echo "Input:     $INPUT_GENOMES_DIR"
echo "Final:     $DREP_FINAL_DIR"
echo "Threads:   $THREADS"
echo ""

cd "$DREP_BASE" || exit 1

mkdir -p "$DREP_COMBINED_DIR"
mkdir -p "$INPUT_GENOMES_DIR"

# ============================================================
# Step 1: Copy genomes from each drep_* directory
# ============================================================

echo "========================================"
echo "Step 1: Collecting genomes from drep_*/drep_out/"
echo "========================================"

echo "Copying genomes (skip if exists)..."

for drep_dir in drep_*; do
    if [[ ! -d "$drep_dir" ]]; then
        continue
    fi

    genome_dir="$drep_dir/drep_out/dereplicated_genomes"

    if [[ ! -d "$genome_dir" ]]; then
        echo "WARNING: $genome_dir does not exist, skipping"
        continue
    fi

    echo "Processing $drep_dir..."
    # cp -n = no overwrite (skip if exists)
    cp -n "$genome_dir"/*.fa "$INPUT_GENOMES_DIR/" 2>/dev/null || true
done

n_fa_final=$(ls "$INPUT_GENOMES_DIR"/*.fa 2>/dev/null | wc -l)
echo "Total collected in $INPUT_GENOMES_DIR: $n_fa_final"

if [[ "$n_fa_final" -eq 0 ]]; then
    echo "ERROR: no *.fa files found in $INPUT_GENOMES_DIR" >&2
    exit 1
fi

# ============================================================
# Step 2: Run dRep
# ============================================================

echo ""
echo "========================================"
echo "Step 2: Running dRep dereplicate"
echo "========================================"

mkdir -p "$DREP_FINAL_DIR"

echo "Output: $DREP_FINAL_DIR"
echo "Input genomes: $INPUT_GENOMES_DIR/*.fa"
echo ""

cd "$INPUT_GENOMES_DIR" || exit 1

echo "Running dRep dereplicate..."
apptainer exec \
    "$DREP_SIF" \
    dRep dereplicate "$DREP_FINAL_DIR" \
    -g ./*.fa \
    -p "$THREADS" \
    --checkM_method taxonomy_wf \
    -sa 0.95 \
    -comp 50 \
    -con 20

# ============================================================
# Step 3: Collect final MAGs into a clean single folder
# ============================================================

echo ""
echo "========================================"
echo "Step 3: Collecting final MAGs"
echo "========================================"

mkdir -p "$MAG_REF_DIR"

# dRep writes final genomes here
cp "$DREP_FINAL_DIR/dereplicated_genomes/"*.fa "$MAG_REF_DIR/" 2>/dev/null || true

n_final=$(ls "$MAG_REF_DIR"/*.fa 2>/dev/null | wc -l)
echo "Final MAGs collected in: $MAG_REF_DIR"
echo "Number of final MAGs: $n_final"

echo ""
echo "========================================"
echo "dRep complete"
echo "========================================"
echo "Run folder:  $DREP_COMBINED_DIR/"
echo "Final MAGs:  $MAG_REF_DIR/"
echo "========================================"
