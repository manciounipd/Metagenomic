#!/bin/bash
set -euo pipefail
# FILE GUIDA: /mnt/nfs/home/enrico.mancin/HardBioinfo/nPROV_da_aggiornare_{}.txt
# ============================================================
# S4.sh — Filtra campioni con reads > threshold
# Usa seqkit per conteggio veloce + xargs -P per parallelismo
#
# Usage:
#   bash S1.sh                                    # file di oggi, threshold 1M
#   bash S1.sh file1.txt file2.txt                # file specificati, threshold 1M
#   bash S1.sh --threshold 2 file1.txt file2.txt  # threshold 2M
#   bash S1.sh --threads 8 file1.txt              # parallelismo custom
# ============================================================

target_path="/mnt/nfs/home/enrico.mancin/HardBioinfo"
data=$(date +"%d-%m-%Y")
DATE=$(date +"%Y%m%d")

# Container seqkit
SEQKIT="$HOME/script_definitivi/singularity/sif/seqkit.sif"

# ============================================================
# Parsing argomenti
# ============================================================
THRESHOLD_MILLION="1"
PARALLEL_JOBS="4"
FILES=()

while [[ "$#" -gt 0 ]]; do
    case "$1" in
        --threshold)
            THRESHOLD_MILLION="$2"
            shift 2
            ;;
        --threads)
            PARALLEL_JOBS="$2"
            shift 2
            ;;
        *)
            FILES+=("$1")
            shift
            ;;
    esac
done

THRESHOLD=$(awk "BEGIN {printf \"%d\", $THRESHOLD_MILLION * 1000000}")

# ============================================================
# Merge + deduplica campioni da tutti i file input
# ============================================================
MERGED_SAMPLES=$(mktemp)

if [[ "${#FILES[@]}" -eq 0 ]]; then
    # nessun file specificato — usa quello di oggi
    DEFAULT_FILE="${target_path}/nPROV_da_aggiornare_${DATE}.txt"
    if [[ ! -f "$DEFAULT_FILE" ]]; then
        echo "Error: file non trovato: $DEFAULT_FILE" >&2
        ls "${target_path}"/nPROV_da_aggiornare_*.txt 2>/dev/null || echo "Nessun file trovato" >&2
        exit 1
    fi
    echo "Input file: $DEFAULT_FILE"
    cat "$DEFAULT_FILE" >> "$MERGED_SAMPLES"
else
    for f in "${FILES[@]}"; do
        if [[ ! -f "$f" ]]; then
            echo "Warning: file non trovato: $f — skip" >&2
            continue
        fi
        echo "Input file: $f"
        cat "$f" >> "$MERGED_SAMPLES"
    done
fi

# Rimuove duplicati e righe vuote/commenti
grep -v '^#' "$MERGED_SAMPLES" | grep -v '^$' | sort -u > "${MERGED_SAMPLES}.clean"
mv "${MERGED_SAMPLES}.clean" "$MERGED_SAMPLES"


# ============================================================
# Setup cartelle output e file temporanei per race condition
# ============================================================

status_file="${target_path}/samples_status_${data}.txt"
pass_file="${target_path}/samples_over_${data}_over_${THRESHOLD_MILLION}M.txt"
TMP_STATUS="${target_path}/tmp_status_${DATE}"
TMP_PASS="${target_path}/tmp_pass_${DATE}"

mkdir -p "${target_path}/raw_read_over1M"
mkdir -p "$TMP_STATUS"
mkdir -p "$TMP_PASS"

# ============================================================
# Prompt conferma
# ============================================================
echo ""
echo "=== FILTER READS > ${THRESHOLD_MILLION}M ==="
echo "Threshold:    ${THRESHOLD_MILLION}M (${THRESHOLD} reads)"
echo "Parallelismo: ${PARALLEL_JOBS} jobs"
echo "n campioni:   $(wc -l < $MERGED_SAMPLES)"
echo ""
read -rp "Procedere? [y/N] " confirm
[[ "$confirm" == "y" ]] || { echo "Abortito."; rm -f "$MERGED_SAMPLES"; exit 0; }
echo ""

# ============================================================
# Funzione per processare un singolo campione
# Viene esportata e chiamata da xargs -P
# ============================================================
process_sample() {
    local sample="$1"
    local target_path="$2"
    local THRESHOLD="$3"
    local THRESHOLD_MILLION="$4"
    local SEQKIT="$5"
    local TMP_STATUS="$6"
    local TMP_PASS="$7"

    # aggiunge prefisso 's' se non presente
    [[ "${sample:0:1}" != "s" ]] && sample="s${sample}"

    local r1="${target_path}/raw_read/${sample}_R1.fastq.gz"
    local r2="${target_path}/raw_read/${sample}_R2.fastq.gz"
    local out_r1="${target_path}/raw_read_over1M/${sample}_R1.fastq.gz"
    local out_r2="${target_path}/raw_read_over1M/${sample}_R2.fastq.gz"

    # Controlla che R1 e R2 esistano
    if [[ ! -f "$r1" || ! -f "$r2" ]]; then
        echo "⚠️  $sample: R1 o R2 non trovato, skip"
        printf "%s\tMISSING\tMISSING\tMISSING\n" "$sample" > "${TMP_STATUS}/${sample}.txt"
        return
    fi

    echo "🔄 Processing $sample"

    # Rimuove output esistente se presente
    if [[ -f "$out_r1" && -f "$out_r2" ]]; then
        echo "⏩  $sample: already present, removing and remaking"
        rm -f "$out_r1" "$out_r2"
    fi

    # Conta reads con seqkit (molto più veloce di gzip -dc | awk)
    local n_r1 n_r2
    if [[ -f "$SEQKIT" ]]; then
        n_r1=$(apptainer exec "$SEQKIT" seqkit stats -j 2 "$r1" | awk 'NR>1{gsub(",","",$4); print $4}')
        n_r2=$(apptainer exec "$SEQKIT" seqkit stats -j 2 "$r2" | awk 'NR>1{gsub(",","",$4); print $4}')
    else
        # fallback a gzip -dc se seqkit non disponibile
        n_r1=$(gzip -dc "$r1" | awk 'END{print int(NR/4)}')
        n_r2=$(gzip -dc "$r2" | awk 'END{print int(NR/4)}')
    fi

    local n_r1_m n_r2_m
    n_r1_m=$(awk "BEGIN {printf \"%.2f\", $n_r1/1000000}")
    n_r2_m=$(awk "BEGIN {printf \"%.2f\", $n_r2/1000000}")

    # PASS/FAIL — ogni campione scrive su file proprio (evita race condition)
    if (( n_r1 > THRESHOLD )); then
        echo "✅ $sample ... R1=${n_r1_m}M R2=${n_r2_m}M -> PASS"
        cp "$r1" "$out_r1"
        cp "$r2" "$out_r2"
        printf "%s\t%s\t%s\tPASS\n" "$sample" "$n_r1" "$n_r2" > "${TMP_PASS}/${sample}.txt"
        printf "%s\t%s\t%s\tPASS\n" "$sample" "$n_r1" "$n_r2" > "${TMP_STATUS}/${sample}.txt"
    else
        echo "❌ $sample ... R1=${n_r1_m}M R2=${n_r2_m}M -> FAIL"
        printf "%s\t%s\t%s\tFAIL\n" "$sample" "$n_r1" "$n_r2" > "${TMP_STATUS}/${sample}.txt"
    fi
}

export -f process_sample

# ============================================================
# Lancia tutti i campioni in parallelo con xargs -P
# ============================================================
cat "$MERGED_SAMPLES" | xargs -P "$PARALLEL_JOBS" -I{} bash -c \
    'process_sample "$@"' _ {} \
    "$target_path" \
    "$THRESHOLD" \
    "$THRESHOLD_MILLION" \
    "$SEQKIT" \
    "$TMP_STATUS" \
    "$TMP_PASS"

# ============================================================
# Merge file temporanei in file finali
# ============================================================
echo ""
echo "=== Merging risultati ==="

echo -e "sample\tn_R1\tn_R2\tstatus" > "$status_file"
cat "${TMP_STATUS}"/*.txt >> "$status_file" 2>/dev/null || true

echo -e "sample\tn_R1\tn_R2\tstatus" > "$pass_file"
cat "${TMP_PASS}"/*.txt >> "$pass_file" 2>/dev/null || true

# Pulizia file temporanei
rm -rf "$TMP_STATUS" "$TMP_PASS" "$MERGED_SAMPLES"

# ============================================================
# Summary
# ============================================================
echo ""
echo "=== DONE ==="
echo "Status file: $status_file"
echo "Pass file:   $pass_file"
echo "PASS:    $(grep -c 'PASS'    "$status_file" || true)"
echo "FAIL:    $(grep -c 'FAIL'    "$status_file" || true)"
echo "MISSING: $(grep -c 'MISSING' "$status_file" || true)"
