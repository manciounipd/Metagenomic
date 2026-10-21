#!/bin/bash
set -euo pipefail

RAW_BASE="/mnt/bck/man-agri09/bck00/MicroboostRaw"
TARGET_BASE="/mnt/bck/man-agri09/bck00/" # MODIFICATO FALLO FUORI
MAP_FILE="$HOME/HardBioinfo/lab_seq_merged.tsv"
OUTDIR="$TARGET_BASE/raw_read_nPROV"
LOG="$TARGET_BASE/make_raw_read_nPROV_log.tsv"

# ============================================================
# Controllo argomenti
# Usage:
#   bash S3.sh ALL
#   bash S3.sh run1 run2 ...
#   bash S3.sh --nPROV 1066 1095 1082 ...
# ============================================================

if [[ "$#" -eq 0 ]]; then
    echo "ERROR: specifica almeno un run, 'ALL', oppure '--nPROV n1 n2 ...'" >&2
    echo "Usage:" >&2
    echo "  $0 ALL" >&2
    echo "  $0 <run1> [run2 ...]" >&2
    echo "  $0 --nPROV <nPROV1> [nPROV2 ...]" >&2
    exit 1
fi

RUNS=()
NPROVS=()
MODE="run"  # run | all | nprov





if [[ "$1" == "ALL" ]]; then
    MODE="all"
    echo "Modalita: ALL — processo tutti i run"
elif [[ "$1" == "--nPROV" ]]; then
    MODE="nprov"
    shift
    if [[ "$#" -eq 1 && -f "$1" ]]; then
        # un solo argomento ed è un file esistente: leggo un nPROV per riga
        mapfile -t NPROVS < <(tr -d '\r' < "$1" | grep -v '^[[:space:]]*$')
        echo "Modalita: nPROV (da file $1) — ${#NPROVS[@]} campioni"
    else
        NPROVS=("$@")
        echo "Modalita: nPROV — processo campioni: ${NPROVS[*]}"
    fi
else                                              # <-- mancava
    MODE="run"                                    # <-- mancava
    RUNS=("$@")                                   # <-- mancava
    echo "Modalita: run — processo: ${RUNS[*]}"   # <-- mancava
fi                                                 # <-- chiude l'if esterno, mancava

mkdir -p "$OUTDIR"
if [[ ! -f "$MAP_FILE" ]]; then
    echo "ERROR: mapping file not found: $MAP_FILE" >&2
    exit 1
fi



echo "MAP_FILE: $MAP_FILE"
echo "RAW_BASE: $RAW_BASE"
echo "OUTDIR:   $OUTDIR"

cd "$RAW_BASE"

# awk che gestisce spazi nel path ($5 fino a fine riga)
parse_tsv() {
    awk 'BEGIN{FS="\t"} NR>1{
        path=$5
        for(i=6;i<=NF;i++) path=path" "$i
        gsub(/^\.\//,"",path)
        print $1"\t"$3"\t"$4"\t"path
    }' "$MAP_FILE"
}


# ============================================================
# FASE 0 — Summary: cosa sto per processare
# ============================================================

# ============================================================
# FASE 0 — Summary: cosa sto per processare
# ============================================================
echo ""
echo "=== SUMMARY: nPROV da processare ==="
echo ""

declare -A NPROV_TO_DIBI=()
declare -A NPROV_TO_RUNS=()

while IFS=$'\t' read -r DiBio nPROV run path_r1; do
    [[ -z "$DiBio" || -z "$nPROV" || -z "$run" ]] && continue
    [[ "$nPROV" == "NA" ]] && continue

    match=0
    if [[ "$MODE" == "all" ]]; then match=1
    elif [[ "$MODE" == "run" ]]; then
        for r in "${RUNS[@]}"; do [[ "$run" == "$r" ]] && match=1 && break; done
    elif [[ "$MODE" == "nprov" ]]; then
        for n in "${NPROVS[@]}"; do [[ "$nPROV" == "$n" ]] && match=1 && break; done
    fi

    if [[ "$match" -eq 1 ]]; then
        NPROV_TO_DIBI["$nPROV"]="$DiBio"
        if [[ -z "${NPROV_TO_RUNS[$nPROV]+x}" ]]; then
            NPROV_TO_RUNS["$nPROV"]="$run"
        else
            NPROV_TO_RUNS["$nPROV"]+=",$run"
        fi
    fi
done < <(parse_tsv)

printf "%-8s %-25s %s\n" "nPROV" "DiBio" "runs"
printf "%-8s %-25s %s\n" "----" "-----" "----"
for nPROV in "${!NPROV_TO_DIBI[@]}"; do
    printf "%-8s %-25s %s\n" "$nPROV" "${NPROV_TO_DIBI[$nPROV]}" "${NPROV_TO_RUNS[$nPROV]}"
done | sort -k1 -n

echo ""
echo "Totale nPROV: ${#NPROV_TO_DIBI[@]}"
echo ""

# ============================================================
# FASE 1 — Identifica nPROV da rifare e rimuove output esistenti
# ============================================================
echo ""
echo "=== FASE 1: identifico nPROV coinvolti e resetto output ==="


declare -A TO_REDO=()  # <== aggiungi =() declare -A TO_REDO

while IFS=$'\t' read -r DiBio nPROV run path_r1; do
    [[ -z "$DiBio" || -z "$nPROV" || -z "$run" ]] && continue
    [[ "$nPROV" == "NA" ]] && continue

    match=0
    if [[ "$MODE" == "all" ]]; then
        match=1
    elif [[ "$MODE" == "run" ]]; then
        for r in "${RUNS[@]}"; do
            [[ "$run" == "$r" ]] && match=1 && break
        done
    elif [[ "$MODE" == "nprov" ]]; then
        for n in "${NPROVS[@]}"; do
            [[ "$nPROV" == "$n" ]] && match=1 && break
        done
    fi

    if [[ "$match" -eq 1 ]]; then
        if [[ -z "${TO_REDO[$nPROV]+x}" ]]; then
            TO_REDO["$nPROV"]=1
            rm -f "$OUTDIR/s${nPROV}_R1.fastq.gz" "$OUTDIR/s${nPROV}_R2.fastq.gz"
            echo "[RESET] nPROV=${nPROV}"
        fi
    fi

done < <(parse_tsv)

echo "Totale nPROV da ricostruire: ${#TO_REDO[@]}"

# ============================================================
# FASE 2 — Ricostruisce da TUTTI i run per i nPROV in TO_REDO
# ============================================================
echo ""
echo "=== FASE 2: ricostruzione da tutti i run ==="

echo -e "DiBio\tnPROV\tR1_source\tR2_source\tR1_output\tR2_output\taction" > "$LOG"

while IFS=$'\t' read -r DiBio nPROV run path_r1; do
    [[ -z "$DiBio" || -z "$nPROV" || -z "$run" ]] && continue
    [[ "$nPROV" == "NA" ]] && continue
    [[ -z "${TO_REDO[$nPROV]+x}" ]] && continue

    new_sample="s${nPROV}"
    out_r1="$OUTDIR/${new_sample}_R1.fastq.gz"
    out_r2="$OUTDIR/${new_sample}_R2.fastq.gz"

    r1="${RAW_BASE}/${path_r1}"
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

done < <(parse_tsv)

# ============================================================
# Gzip integrity check
# ============================================================
echo ""

#echo "=== Checking gzip integrity ==="
#for f in "$OUTDIR"/*.fastq.gz; do
#    [[ -f "$f" ]] || continue
#    gzip -t "$f" && echo "[OK] $(basename $f)" || echo "[CORRUPT] $(basename $f)"
#done

echo ""
echo "Done."
echo "Output folder: $OUTDIR"
echo "Log: $LOG"

