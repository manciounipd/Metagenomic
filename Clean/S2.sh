#!/bin/bash
set -euo pipefail

data=$(date '+%Y-%m-%d')
DATE=$(date '+%Y%m%d')
target_path="/mnt/nfs/home/enrico.mancin/HardBioinfo"
SUPPORT="$HOME/script_definitivi_definitivi/Clean_2/S2_support.sh"

# ============================================================
# Parsing argomenti
# Usage:
#   bash S2.sh                          # usa nPROV_da_aggiornare_oggi.txt
#   bash S2.sh file1.txt file2.txt      # usa file specificati
# ============================================================

FILES=()
for arg in "$@"; do
    FILES+=("$arg")
done

# Merge campioni
MERGED_SAMPLES="${target_path}/tmp_samples_${DATE}.txt"
> "$MERGED_SAMPLES"  # reset file


if [[ "${#FILES[@]}" -eq 0 ]]; then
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

# Deduplica
sort -u "$MERGED_SAMPLES" -o "$MERGED_SAMPLES"

# ============================================================
# Prompt conferma
# ============================================================
echo ""
echo "=== FASTP QC/TRIMMING ==="
echo "n campioni:   $(wc -l < $MERGED_SAMPLES)"
echo "Input dir:    ${target_path}/raw_read_over1M"
echo "Output dir:   ${target_path}/filtered_reads_v1_over1M"
echo "Support:      $SUPPORT"
echo ""
#echo "Campioni da processare:"
#cat "$(wc -l $MERGED_SAMPLES)"
#echo ""





# ============================================================
# Loop
# ============================================================
echo ""
cd "$target_path"

# ============================================================
# Loop
# ============================================================
echo ""
cd "$target_path"

while read -r sample; do
    [[ -z "$sample" ]] && continue
    [[ "${sample:0:1}" == "#" ]] && continue

    R1="${target_path}/raw_read_over1M/${sample}_R1.fastq.gz"
    R2="${target_path}/raw_read_over1M/${sample}_R2.fastq.gz"

    if [[ ! -f "$R1" || ! -f "$R2" ]]; then
        echo "⚠ SKIP $sample — R1/R2 non trovati in raw_read_over1M" >&2
        continue
    fi

    echo "▶ $sample"
    bash "$SUPPORT" "$sample"  > /dev/null 2>&1

done < "$MERGED_SAMPLES"

rm -f "$MERGED_SAMPLES"

echo ""
echo "=== DONE ==="
echo "Output: ${target_path}/filtered_reads_v1_over1M"




rm -f "$MERGED_SAMPLES"
 #rm "$MERGED_SAMPLES"

echo ""
echo "=== DONE ==="
echo "Output: ${target_path}/filtered_reads_v1_over1M"
