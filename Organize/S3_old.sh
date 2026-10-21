#!/bin/bash
set -euo pipefail

RAW_BASE="/mnt/bck/man-agri09/bck00/MicroboostRaw"
TARGET_BASE="/mnt/bck/man-agri09/bck00/MicroboostRaw/"
MAP_FILE="$HOME/script_definitivi_definitivi/SampleandPiastre/lab_seq_merged.tsv"
OUTDIR="$TARGET_BASE/raw_read_nPROV"
LOG="$TARGET_BASE/make_raw_read_nPROV_log.tsv"

# ============================================================
# Controllo argomenti
# ============================================================
if [[ "$#" -eq 0 ]]; then
    echo "ERROR: specifica almeno un run oppure 'ALL'" >&2
    echo "Usage: $0 <run1> [run2 ...] | ALL" >&2
    exit 1
fi

if [[ "$1" == "ALL" ]]; then
    RUNS=()
    echo "Modalita: ALL — processo tutti i run"
else
    RUNS=("$@")
    echo "Run selezionati: ${RUNS[*]}"
fi

mkdir -p "$OUTDIR"

if [[ ! -f "$MAP_FILE" ]]; then
    echo "ERROR: mapping file not found: $MAP_FILE" >&2
    exit 1
fi

echo "MAP_FILE: $MAP_FILE"
echo "RAW_BASE: $RAW_BASE"
echo "OUTDIR:   $OUTDIR"

cd "$RAW_BASE"

# ============================================================
# FASE 1 — Identifica nPROV da rifare e rimuove output esistenti
# ============================================================
echo ""
echo "=== FASE 1: identifico nPROV coinvolti e resetto output ==="

declare -A TO_REDO

while IFS=$'\t' read -r DiBio nPROV run path_r1; do
    [[ -z "$DiBio" || -z "$nPROV" || -z "$run" ]] && continue
    [[ "$nPROV" == "NA" ]] && continue

    # Se ALL, marca tutto; altrimenti solo i run selezionati
    match=0
    if [[ "${#RUNS[@]}" -eq 0 ]]; then
        match=1
    else
        for r in "${RUNS[@]}"; do
            [[ "$run" == "$r" ]] && match=1 && break
        done
    fi

    if [[ "$match" -eq 1 ]]; then
        if [[ -z "${TO_REDO[$nPROV]+x}" ]]; then
            TO_REDO["$nPROV"]=1
            rm -f "$OUTDIR/s${nPROV}_R1.fastq.gz" "$OUTDIR/s${nPROV}_R2.fastq.gz"
            echo "[RESET] nPROV=${nPROV}"
        fi
    fi

done < <(awk 'BEGIN{FS=OFS="\t"} NR>1{print $1,$3,$4,$5}' "$MAP_FILE")

echo "Totale nPROV da ricostruire: ${#TO_REDO[@]}"

# ============================================================
# FASE 2 — Ricostruisce da TUTTI i run per i nPROV in TO_REDO
# ============================================================
echo ""
echo "=== FASE 2: ricostruzione da tutti i run ==="

# Reset log per questa sessione
echo -e "DiBio\tnPROV\tR1_source\tR2_source\tR1_output\tR2_output\taction" > "$LOG"

while IFS=$'\t' read -r DiBio nPROV run path_r1; do
    [[ -z "$DiBio" || -z "$nPROV" || -z "$run" ]] && continue
    [[ "$nPROV" == "NA" ]] && continue

    # Salta se non in TO_REDO
    [[ -z "${TO_REDO[$nPROV]+x}" ]] && continue

    new_sample="s${nPROV}"
    out_r1="$OUTDIR/${new_sample}_R1.fastq.gz"
    out_r2="$OUTDIR/${new_sample}_R2.fastq.gz"

    r1="${RAW_BASE}/${path_r1#./}"
    r2="${r1/_R1.fastq.gz/_R2.fastq.gz}"

    echo "----------------------------------------"
    echo "DiBio: $DiBio | nPROV: $nPROV | run: $run"
    echo "R1: $r1"

    if [[ ! -f "$r1" ]]; then
        echo "[MISSING R1] $r1"
        echo -e "${DiBio}\t${nPROV}\tNA\tNA\t${out_r1}\t${out_r2}\tmissing_R1" >> "$LOG"
        continue
    fi
    if [[ ! -f "$r2" ]]; then
        echo "[MISSING R2] $r2"
        echo -e "${DiBio}\t${nPROV}\t${r1}\t${r2}\t${out_r1}\t${out_r2}\tmissing_R2" >> "$LOG"
        continue
    fi

    echo "[ADD] $r1"
    cat "$r1" >> "$out_r1"
    cat "$r2" >> "$out_r2"
    echo -e "${DiBio}\t${nPROV}\t${r1}\t${r2}\t${out_r1}\t${out_r2}\tadded" >> "$LOG"

done < <(awk 'BEGIN{FS=OFS="\t"} NR>1{print $1,$3,$4,$5}' "$MAP_FILE")

# ============================================================
# Gzip integrity check
# ============================================================
echo ""
echo "=== Checking gzip integrity ==="
for f in "$OUTDIR"/*.fastq.gz; do
    [[ -f "$f" ]] || continue
    gzip -t "$f" && echo "[OK] $(basename $f)" || echo "[CORRUPT] $(basename $f)"
done

echo ""
echo "Done."
echo "Output folder: $OUTDIR"
echo "Log: $LOG"

