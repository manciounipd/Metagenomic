#!/usr/bin/env bash
set -euo pipefail

# ============================================================
# S7.sh - MetaPhlAn4 profiling con parallelismo per campione
#
# Usage:
#   bash S7.sh                                    # usa file di oggi
#   bash S7.sh ALL                                # tutti i campioni in INPUT_DIR
#   bash S7.sh samples_over_*.txt                 # file specificato
#   bash S7.sh --threads 6 --parallel 10 ALL      # custom
#   bash S7.sh --force ALL                        # sovrascrive tutto
#   bash S7.sh --yes ALL                          # salta il prompt di conferma
# ============================================================

target_path="/mnt/nfs/home/enrico.mancin/HardBioinfo"
data=$(date +"%d-%m-%Y")
DATE=$(date +"%Y%m%d")

INPUT_DIR="${target_path}/clean_reads"
OUTPUT_DIR="${target_path}/metaphlan"
LOGS_DIR="${target_path}/logs/metaphlan"
METAPHLAN_DB="${target_path}/metaphlan_db"
Metaphlan="/mnt/nfs/home/enrico.mancin/script_definitivi/singularity/sif/metaphlan4_2_4.sif"

SUFFIX_R1="_CLEAN_R1.fastq.gz"
SUFFIX_R2="_CLEAN_R2.fastq.gz"

# Default
THREADS=6
PARALLEL_JOBS=10
FORCE=0
ASSUME_YES=0

export LC_ALL=C
export LANG=C
export LANGUAGE=C

mkdir -p "$OUTPUT_DIR" "$LOGS_DIR"

# ============================================================
# Parsing argomenti
# ============================================================
PASS_SAMPLES="${target_path}/tmp_metaphlan_${DATE}.$$.txt"
: > "$PASS_SAMPLES"
trap 'rm -f "$PASS_SAMPLES"' EXIT

while [[ "$#" -gt 0 ]]; do
    case "$1" in
        --threads)
            [[ $# -ge 2 ]] || { echo "Error: --threads richiede un valore" >&2; exit 1; }
            THREADS="$2"
            shift 2
            ;;
        --parallel)
            [[ $# -ge 2 ]] || { echo "Error: --parallel richiede un valore" >&2; exit 1; }
            PARALLEL_JOBS="$2"
            shift 2
            ;;
        --force)
            FORCE=1
            echo "Modalita: FORCE - sovrascrive output esistenti"
            shift
            ;;
        --yes|-y)
            ASSUME_YES=1
            shift
            ;;
        -h|--help)
            sed -n '3,14p' "$0"
            exit 0
            ;;
        ALL)
            echo "Modalita: ALL - processo tutti i campioni in $INPUT_DIR"
            find "$INPUT_DIR" -maxdepth 1 -type f -name "*${SUFFIX_R1}" -printf '%f\n' \
                | sed "s/${SUFFIX_R1}\$//" \
                >> "$PASS_SAMPLES"
            shift
            ;;
        -*)
            echo "Error: opzione sconosciuta: $1" >&2
            exit 1
            ;;
        *)
            STATUS_FILE="$1"
            if [[ ! -f "$STATUS_FILE" ]]; then
                echo "Error: file non trovato: $STATUS_FILE" >&2
                exit 1
            fi
            echo "Input file: $STATUS_FILE"
            awk -F'\t' 'NR>1 && $4=="PASS" {print $1}' "$STATUS_FILE" >> "$PASS_SAMPLES"
            shift
            ;;
    esac
done

# ============================================================
# Fallback: nessun campione raccolto -> file samples_over di oggi
# ============================================================
if [[ ! -s "$PASS_SAMPLES" ]]; then
    STATUS_FILE=$(find "$target_path" -maxdepth 1 -type f \
                    -name "samples_over_${data}_over_*.txt" | sort | head -1 || true)
    if [[ -z "${STATUS_FILE:-}" ]]; then
        echo "Error: nessun campione raccolto e nessun file samples_over per oggi (${data})" >&2
        echo "File samples_over disponibili:" >&2
        find "$target_path" -maxdepth 1 -type f -name "samples_over_*.txt" >&2 \
            || echo "  nessuno" >&2
        exit 1
    fi
    echo "Input file: $STATUS_FILE"
    awk -F'\t' 'NR>1 && $4=="PASS" {print $1}' "$STATUS_FILE" > "$PASS_SAMPLES"
fi

# Deduplica e ripulisce righe vuote
sort -u "$PASS_SAMPLES" | sed '/^[[:space:]]*$/d' > "${PASS_SAMPLES}.tmp"
mv "${PASS_SAMPLES}.tmp" "$PASS_SAMPLES"

N_SAMPLES=$(wc -l < "$PASS_SAMPLES")
if [[ "$N_SAMPLES" -eq 0 ]]; then
    echo "Error: lista campioni vuota - niente da fare" >&2
    exit 1
fi

# ============================================================
# Controlli preliminari
# ============================================================
if [[ ! -f "$Metaphlan" ]]; then
    echo "Error: container non trovato: $Metaphlan" >&2
    exit 1
fi

if [[ ! -d "$METAPHLAN_DB" ]] || [[ -z "$(ls -A "$METAPHLAN_DB" 2>/dev/null)" ]]; then
    echo "Error: database MetaPhlAn assente o vuoto: $METAPHLAN_DB" >&2
    echo "Scaricare il DB una sola volta in seriale prima di lanciare il batch:" >&2
    echo "  apptainer exec --bind ${target_path}:${target_path} $Metaphlan \\" >&2
    echo "    metaphlan --install --db_dir $METAPHLAN_DB --nproc 8" >&2
    exit 1
fi

# ============================================================
# Riepilogo e conferma
# ============================================================
echo ""
echo "=== METAPHLAN4 PROFILING ==="
echo "Input dir:      $INPUT_DIR"
echo "Output dir:     $OUTPUT_DIR"
echo "Logs dir:       $LOGS_DIR"
echo "MetaPhlAn DB:   $METAPHLAN_DB"
echo "Container:      $Metaphlan"
echo "Threads/sample: $THREADS"
echo "Paralleli:      $PARALLEL_JOBS"
echo "Thread totali:  $((THREADS * PARALLEL_JOBS))"
echo "Force:          $([[ $FORCE -eq 1 ]] && echo 'SI' || echo 'NO')"
echo "n campioni:     $N_SAMPLES"
echo ""

if [[ "$ASSUME_YES" -eq 0 ]]; then
    if [[ -r /dev/tty ]]; then
        read -rp "Procedere? [y/N] " confirm < /dev/tty
    else
        read -rp "Procedere? [y/N] " confirm
    fi
    [[ "$confirm" == "y" || "$confirm" == "Y" ]] || { echo "Abortito."; exit 0; }
fi
echo ""

# ============================================================
# Funzione per processare un singolo campione
# ============================================================
process_sample() {
    local SAMPLE_ID="$1"
    local target_path="$2"
    local INPUT_DIR="$3"
    local OUTPUT_DIR="$4"
    local LOGS_DIR="$5"
    local METAPHLAN_DB="$6"
    local Metaphlan="$7"
    local THREADS="$8"
    local FORCE="$9"
    local SUFFIX_R1="${10}"
    local SUFFIX_R2="${11}"

    local R1="${INPUT_DIR}/${SAMPLE_ID}${SUFFIX_R1}"
    local R2="${INPUT_DIR}/${SAMPLE_ID}${SUFFIX_R2}"
    local OUTPUT_FILE="${OUTPUT_DIR}/${SAMPLE_ID}_profile.txt"
    local LOG_FILE="${LOGS_DIR}/metaphlan_${SAMPLE_ID}.log"
    local DONE_FILE="${OUTPUT_DIR}/${SAMPLE_ID}.done"

    if [[ ! -f "$R1" || ! -f "$R2" ]]; then
        echo "SKIP $SAMPLE_ID: R1/R2 non trovati"
        return 0
    fi

    if [[ "$FORCE" -eq 0 && -f "$DONE_FILE" && -s "$OUTPUT_FILE" ]]; then
        echo "SKIP $SAMPLE_ID: output gia presente"
        return 0
    fi

    if [[ "$FORCE" -eq 1 ]]; then
        rm -f "$OUTPUT_FILE" "$DONE_FILE"
    fi

    echo "RUN  $SAMPLE_ID"

    local exit_code=0
    apptainer exec \
        --bind "${target_path}:${target_path}" \
        "$Metaphlan" \
        bash -c "zcat '${R1}' '${R2}' | metaphlan \
            --input_type fastq \
            --db_dir '${METAPHLAN_DB}' \
            --no_map \
            --nproc ${THREADS} \
            --stat_q 0.05 \
            -o '${OUTPUT_FILE}'" \
        > "$LOG_FILE" 2>&1 || exit_code=$?

    if [[ "$exit_code" -ne 0 || ! -s "$OUTPUT_FILE" ]]; then
        echo "FAIL $SAMPLE_ID (exit=$exit_code) - vedi: $LOG_FILE"
        rm -f "$OUTPUT_FILE" "$DONE_FILE"
        return 0
    fi

    touch "$DONE_FILE"
    echo "OK   $SAMPLE_ID -> $OUTPUT_FILE"
}

export -f process_sample

# ============================================================
# Lancia campioni in parallelo con xargs -P
# ============================================================
xargs -a "$PASS_SAMPLES" -P "$PARALLEL_JOBS" -I{} bash -c \
    'process_sample "$@"' _ {} \
    "$target_path" \
    "$INPUT_DIR" \
    "$OUTPUT_DIR" \
    "$LOGS_DIR" \
    "$METAPHLAN_DB" \
    "$Metaphlan" \
    "$THREADS" \
    "$FORCE" \
    "$SUFFIX_R1" \
    "$SUFFIX_R2" \
    < /dev/null

# ============================================================
# Summary
# ============================================================
n_ok=$(find "$OUTPUT_DIR" -maxdepth 1 -type f -name '*.done' | wc -l)
n_fail=$(( N_SAMPLES - n_ok ))
[[ "$n_fail" -lt 0 ]] && n_fail=0

echo ""
echo "=== SUMMARY ==="
echo "Campioni richiesti: $N_SAMPLES"
echo "Completati (.done): $n_ok"
echo "Mancanti:           $n_fail"

# ============================================================
# Merge tutti i profili
# ============================================================
echo ""
echo "=== MERGE profili MetaPhlAn ==="

mapfile -t PROFILES < <(find "$OUTPUT_DIR" -maxdepth 1 -type f -name '*_profile.txt' | sort)
n_profiles=${#PROFILES[@]}

if [[ "$n_profiles" -eq 0 ]]; then
    echo "Nessun profilo trovato in $OUTPUT_DIR" >&2
    exit 1
fi

apptainer exec \
    --bind "${target_path}:${target_path}" \
    "$Metaphlan" \
    merge_metaphlan_tables.py \
    "${PROFILES[@]}" \
    > "${OUTPUT_DIR}/table_${DATE}.txt"

echo ""
echo "=== DONE ==="
echo "Output:   $OUTPUT_DIR"
echo "Tabella:  ${OUTPUT_DIR}/table_${DATE}.txt"
echo "Logs:     $LOGS_DIR"
echo "Profili:  $n_profiles"
