#!/bin/bash
set -uo pipefail

CheckM2="/mnt/nfs/home/enrico.mancin/script_definitivi/singularity/sif/checkm2.sif"
CHECKM2_DB="$HOME/HardBioinfo/DatBasesForProgram/checkm2_db/CheckM2_database"


export TMPDIR="/tmp/drep_$$"
mkdir -p "$TMPDIR"

LOCAL_SIF="/tmp/Drep2_$$.sif"
echo "Copying .sif to local..."
cp "$Drep" "$LOCAL_SIF"
Drep="$LOCAL_SIF"



BASE="$HOME/HardBioinfo"
N_BLOCKS=185
THREADS=30

# Change if you want to restart from another block
START_BLOCK=130
END_BLOCK="$N_BLOCKS"

echo "========================================"
echo "Running CheckM2 on all MAGs"
echo "BASE: $BASE"
echo "Blocks: $START_BLOCK-$END_BLOCK"
echo "THREADS: $THREADS"
echo "========================================"

for i in $(seq "$START_BLOCK" "$END_BLOCK"); do

    BIN_DIR="$BASE/Blocchi/Blocco${i}/Binette/final_bins"
    OUT_DIR="$BASE/Blocchi/Blocco${i}/CheckM2"
    LOG_FILE="$OUT_DIR/checkm2.log"

    echo
    echo "========================================"
    echo "Processing Blocco${i}"
    echo "BIN_DIR: $BIN_DIR"
    echo "OUT_DIR: $OUT_DIR"
    echo "========================================"

    if [[ ! -d "$BIN_DIR" ]]; then
        echo "WARNING: bin directory not found, skipping: $BIN_DIR"
        continue
    fi

    shopt -s nullglob
    mags=( "$BIN_DIR"/*.fa )
    shopt -u nullglob

    if [[ "${#mags[@]}" -eq 0 ]]; then
        echo "WARNING: no .fa MAGs found in $BIN_DIR, skipping"
        continue
    fi

    mkdir -p "$OUT_DIR"

    if [[ -f "$OUT_DIR/quality_report.tsv" ]]; then
        echo "CheckM2 already completed for Blocco${i}: $OUT_DIR/quality_report.tsv"
        continue
    fi

    echo "Number of MAGs: ${#mags[@]}"

    echo "Checking empty FASTA files..."
    find "$BIN_DIR" -maxdepth 1 -type f -name "*.fa" -size 0 > "$OUT_DIR/empty_fastas.txt"

    if [[ -s "$OUT_DIR/empty_fastas.txt" ]]; then
        echo "ERROR: empty FASTA files found in Blocco${i}"
        cat "$OUT_DIR/empty_fastas.txt"
        echo "Skipping Blocco${i}"
        continue
    fi

    echo "Checking FASTA files without headers..."
    > "$OUT_DIR/bad_fastas_no_header.txt"

    for f in "${mags[@]}"; do
        n_headers=$(grep -c "^>" "$f" || true)
        if [[ "$n_headers" -eq 0 ]]; then
            echo "$f" >> "$OUT_DIR/bad_fastas_no_header.txt"
        fi
    done

    if [[ -s "$OUT_DIR/bad_fastas_no_header.txt" ]]; then
        echo "ERROR: FASTA files without headers found in Blocco${i}"
        cat "$OUT_DIR/bad_fastas_no_header.txt"
        echo "Skipping Blocco${i}"
        continue
    fi

    echo "Running CheckM2..."
   
if apptainer exec \
    --bind "$CHECKM2_DB:/checkm2_db" \
    --bind "$BIN_DIR:/bins" \
    --bind "$OUT_DIR:/out" \
    "$CheckM2" checkm2 predict \
    --threads "$THREADS" \
    --input /bins \
    --output-directory /out \
    --database_path /checkm2_db \
    -x fa \
    --force \
    > "$LOG_FILE" 2>&1; then

        if [[ -f "$OUT_DIR/quality_report.tsv" ]]; then
            echo "OK: CheckM2 completed for Blocco${i}"
            echo "Report: $OUT_DIR/quality_report.tsv"
        else
            echo "ERROR: CheckM2 exited but quality_report.tsv was not created for Blocco${i}"
            echo "Log: $LOG_FILE"
            tail -n 50 "$LOG_FILE"
        fi

    else
        echo "ERROR: CheckM2 failed for Blocco${i}"
        echo "Log: $LOG_FILE"
        tail -n 80 "$LOG_FILE"
        continue
    fi

done
# Pulizia automatica alla fine
trap "rm -rf $TMPDIR $LOCAL_SIF" EXIT


echo
echo "========================================"
echo "CheckM2 loop finished"
echo "Completed reports:"
find "$BASE/Blocchi" -path "*/CheckM2/quality_report.tsv" | sort | wc -l

echo
echo "Missing reports:"
for i in $(seq "$START_BLOCK" "$END_BLOCK"); do
    report="$BASE/Blocchi/Blocco${i}/CheckM2/quality_report.tsv"
    if [[ ! -f "$report" ]]; then
        echo "Missing: Blocco${i}"
    fi
done
echo "========================================"
