#!/bin/bash
set -euo pipefail

# ============================================================
# Paths
# ============================================================

BASE="$HOME/HardBioinfo"
DREP_BASE="$BASE/Drep"
DREP_COMBINED_DIR="$DREP_BASE/DrepxDrep"
DREP_FINAL_DIR="$DREP_COMBINED_DIR/drepfinal"

DREP_SIF="/mnt/nfs/home/enrico.mancin/script_definitivi/singularity/sif/Drep2.sif"
THREADS=55

# ============================================================
# Setup
# ============================================================

echo "========================================"
echo "dRep Aggregation & Dereplicate"
echo "========================================"
echo "Base:     $DREP_BASE"
echo "Combined: $DREP_COMBINED_DIR"
echo "Final:    $DREP_FINAL_DIR"
echo "Threads:  $THREADS"
echo ""

cd "$DREP_BASE" || exit 1

# Create combined directory if not exists
mkdir -p "$DREP_COMBINED_DIR"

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
    cp -n "$genome_dir"/*.fa "$DREP_COMBINED_DIR/" 2>/dev/null || true
done

n_fa_final=$(ls "$DREP_COMBINED_DIR"/*.fa 2>/dev/null | wc -l)
echo "Total in DrepxDrep: $n_fa_final"

if [[ "$n_fa_final" -eq 0 ]]; then
    echo "ERROR: no *.fa files found in $DREP_COMBINED_DIR" >&2
    exit 1
fi

# ============================================================
# Step 2: Remove old final directory and run dRep
# ============================================================

echo ""
echo "========================================"
echo "Step 2: Running dRep dereplicate"
echo "========================================"

if [[ -d "$DREP_FINAL_DIR" ]]; then
    echo "Removing old drepfinal directory..."
    rm -rf "$DREP_FINAL_DIR"
fi

mkdir -p "$DREP_FINAL_DIR"

echo "Output: $DREP_FINAL_DIR"
echo "Input genomes: $DREP_COMBINED_DIR/*.fa"
echo ""

cd "$DREP_COMBINED_DIR" || exit 1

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

echo ""
echo "========================================"
echo "dRep complete"
echo "========================================"
echo "Output: $DREP_FINAL_DIR/"
echo "========================================"
