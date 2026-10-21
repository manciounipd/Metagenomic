#!/usr/bin/env bash
set -euo pipefail

# ============================================================
# S6.sh — Host removal con bowtie2, parallelismo per campione
#
# Usage:
#   bash S6.sh                                    # usa file di oggi
#   bash S6.sh ALL                                # tutti i campioni in INPUT_DIR
#   bash S6.sh samples_over_*.txt                 # file specificato
#   bash S6.sh --threads 10 --parallel 6 ALL      # custom
#   bash S6.sh --force ALL                        # sovrascrive tutto
# ============================================================

target_path="/mnt/nfs/home/enrico.mancin/HardBioinfo"
data=$(date +"%d-%m-%Y")
DATE=$(date +"%Y%m%d")

INPUT_DIR="${target_path}/filtered_reads_v1_over1M"
OUTPUT_DIR="${target_path}/clean_reads"
GENOME_DIR_BASE="${target_path}/DatBasesForProgram/genome"
LOGS_DIR="${target_path}/logs"
Bowtie="$HOME/script_definitivi/singularity/sif/botwie.sif"

# Default: 6 campioni in parallelo, 10 thread ciascuno = 60 thread totali
THREADS=10
PARALLEL_JOBS=7
FORCE=0

mkdir -p "$OUTPUT_DIR" "$LOGS_DIR"

# ============================================================
# Parsing argomento
# ============================================================
PASS_SAMPLES="${target_path}/tmp_pass_${DATE}.txt"
> "$PASS_SAMPLES"

while [[ "$#" -gt 0 ]]; do
    case "$1" in
        --threads)
            THREADS="$2"
            shift 2
            ;;
        --parallel)
            PARALLEL_JOBS="$2"
            shift 2
            ;;
        --force)
            FORCE=1
            echo "Modalita: FORCE — sovrascrive output esistenti"
            shift
            ;;
        ALL)
            echo "Modalita: ALL — processo tutti i campioni in $INPUT_DIR"
            ls "$INPUT_DIR"/s*_paired_R1.fastq.gz 2>/dev/null \
                | xargs -I{} basename {} _paired_R1.fastq.gz \
                > "$PASS_SAMPLES"
            shift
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

# se nessun campione — usa file di oggi
if [[ ! -s "$PASS_SAMPLES" ]]; then
    STATUS_FILE=$(ls "${target_path}"/samples_over_${data}_over_*.txt 2>/dev/null | head -1)
    if [[ -z "${STATUS_FILE:-}" ]]; then
        echo "Error: nessun file samples_over trovato per oggi" >&2
        ls "${target_path}"/samples_over_*.txt 2>/dev/null || echo "Nessun file trovato" >&2
        rm -f "$PASS_SAMPLES"
        exit 1
    fi
    echo "Input file: $STATUS_FILE"
    awk -F'\t' 'NR>1 && $4=="PASS" {print $1}' "$STATUS_FILE" > "$PASS_SAMPLES"
fi

# Deduplica
sort -u "$PASS_SAMPLES" -o "$PASS_SAMPLES"

# ============================================================
# Prompt conferma
# ============================================================
echo ""
echo "=== HOST REMOVAL (bowtie2) ==="
echo "Input dir:      $INPUT_DIR"
echo "Output dir:     $OUTPUT_DIR"
echo "Genome dir:     $GENOME_DIR_BASE"
echo "Genomi:         $(ls $GENOME_DIR_BASE/)"
echo "Threads/sample: $THREADS"
echo "Paralleli:      $PARALLEL_JOBS"
echo "Thread totali:  $((THREADS * PARALLEL_JOBS))"
echo "Force:          $([[ $FORCE -eq 1 ]] && echo 'SI' || echo 'NO')"
echo "n campioni:     $(wc -l < $PASS_SAMPLES)"
echo ""
read -rp "Procedere? [y/N] " confirm < /dev/tty
[[ "$confirm" == "y" ]] || { echo "Abortito."; rm -f "$PASS_SAMPLES"; exit 0; }
echo ""

# ============================================================
# Funzione per processare un singolo campione
# ============================================================
process_sample() {
    local SAMPLE_ID="$1"
    local INPUT_DIR="$2"
    local OUTPUT_DIR="$3"
    local GENOME_DIR_BASE="$4"
    local LOGS_DIR="$5"
    local Bowtie="$6"
    local THREADS="$7"
    local FORCE="$8"

    local R1="${INPUT_DIR}/${SAMPLE_ID}_paired_R1.fastq.gz"
    local R2="${INPUT_DIR}/${SAMPLE_ID}_paired_R2.fastq.gz"
    local FINAL_R1="${OUTPUT_DIR}/${SAMPLE_ID}_CLEAN_R1.fastq.gz"
    local FINAL_R2="${OUTPUT_DIR}/${SAMPLE_ID}_CLEAN_R2.fastq.gz"

    if [[ ! -f "$R1" ]]; then
        echo "⚠ SKIP $SAMPLE_ID: $R1 non trovato"
        return
    fi

    # Skip se già processato (solo se non --force)
    if [[ -f "$FINAL_R1" && -f "$FINAL_R2" && "$FORCE" -eq 0 ]]; then
        echo "⏩ SKIP $SAMPLE_ID: già presente in $OUTPUT_DIR"
        return
    fi

    # Force — rimuovi output esistente
    if [[ "$FORCE" -eq 1 ]]; then
        rm -f "$FINAL_R1" "$FINAL_R2"
    fi

    echo "▶ $SAMPLE_ID"

    local IN1="$R1"
    local IN2="$R2"

    for GENOME_NAME in $(ls "${GENOME_DIR_BASE}/"); do
        local GENOME_DIR="${GENOME_DIR_BASE}/${GENOME_NAME}"
        local TMP_R1="${OUTPUT_DIR}/${SAMPLE_ID}_tmp_R1.fastq.gz"
        local TMP_R2="${OUTPUT_DIR}/${SAMPLE_ID}_tmp_R2.fastq.gz"

        echo "  🧹 Removing ${GENOME_NAME} from $SAMPLE_ID ..."
        apptainer exec "$Bowtie" bowtie2 \
            -x "${GENOME_DIR}/index" \
            --fast \
            -1 "$IN1" \
            -2 "$IN2" \
            -p "$THREADS" \
            --un-conc-gz "${OUTPUT_DIR}/${SAMPLE_ID}_NOHOST.fastq.gz" \
            > /dev/null 2> "${LOGS_DIR}/remove_${GENOME_NAME}_${SAMPLE_ID}.log"

        mv "${OUTPUT_DIR}/${SAMPLE_ID}_NOHOST.fastq.1.gz" "$TMP_R1"
        mv "${OUTPUT_DIR}/${SAMPLE_ID}_NOHOST.fastq.2.gz" "$TMP_R2"

        IN1="$TMP_R1"
        IN2="$TMP_R2"
    done

    mv "$IN1" "$FINAL_R1"
    mv "$IN2" "$FINAL_R2"
    echo "✅ $SAMPLE_ID → CLEAN_R1/R2"
}

export -f process_sample

# ============================================================
# Lancia campioni in parallelo con xargs -P
# ============================================================
cat "$PASS_SAMPLES" | xargs -P "$PARALLEL_JOBS" -I{} bash -c \
    'process_sample "$@"' _ {} \
    "$INPUT_DIR" \
    "$OUTPUT_DIR" \
    "$GENOME_DIR_BASE" \
    "$LOGS_DIR" \
    "$Bowtie" \
    "$THREADS" \
    "$FORCE"

rm -f "$PASS_SAMPLES"

echo ""
echo "=== DONE ==="
echo "Output: $OUTPUT_DIR"
echo "Logs:   $LOGS_DIR"
