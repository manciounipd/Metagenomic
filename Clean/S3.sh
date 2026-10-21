#!/bin/bash
set -euo pipefail

# ============================================================
# S3.sh — Prende i PASS da samples_over_*.txt e controlla che:
# 1. Il file esista in raw_read_over1M
# 2. Abbia la stessa size di raw_read
#
# Usage:
#   bash S8.sh samples_over_12-06-2026_over_.7M.txt
# ============================================================

target_path="/mnt/nfs/home/enrico.mancin/HardBioinfo"
data=$(date +"%d-%m-%Y")

RAW_DIR="${target_path}/raw_read"
OVER_DIR="${target_path}/raw_read_over1M"
OUT="${target_path}/check_pass_vs_raw_${data}.tsv"

# ============================================================
# Argomento — file samples_over
# ============================================================
STATUS_FILE="${1:?Usage: bash S8.sh samples_over_*.txt}"

if [[ ! -f "$STATUS_FILE" ]]; then
    echo "Error: file non trovato: $STATUS_FILE" >&2
    exit 1
fi

echo ""
echo "=== CHECK PASS: raw_read_over1M vs raw_read ==="
echo "Input file:  $STATUS_FILE"
echo "Raw dir:     $RAW_DIR"
echo "Over1M dir:  $OVER_DIR"
echo "Output:      $OUT"

# Estrai solo i PASS (salta header)
PASS_SAMPLES=$(mktemp)
awk -F'\t' 'NR>1 && $4=="PASS" {print $1}' "$STATUS_FILE" > "$PASS_SAMPLES"

echo "n PASS:      $(wc -l < $PASS_SAMPLES)"
echo ""
read -rp "Procedere? [y/N] " confirm
[[ "$confirm" == "y" ]] || { echo "Abortito."; rm -f "$PASS_SAMPLES"; exit 0; }
echo ""

# ============================================================
# Header output
# ============================================================
echo -e "sample\tsize_raw_R1\tsize_raw_R1_h\tsize_raw_R2\tsize_raw_R2_h\tsize_over_R1\tsize_over_R1_h\tsize_over_R2\tsize_over_R2_h\texists\tsize_match\tstatus" > "$OUT"

OK=0
FAIL=0
MISSING=0

# ============================================================
# Loop sui PASS
# ============================================================
while read -r sample; do
    [[ -z "$sample" ]] && continue

    raw_r1="${RAW_DIR}/${sample}_R1.fastq.gz"
    raw_r2="${RAW_DIR}/${sample}_R2.fastq.gz"
    over_r1="${OVER_DIR}/${sample}_R1.fastq.gz"
    over_r2="${OVER_DIR}/${sample}_R2.fastq.gz"

    echo -ne "🔄 $sample\r"

    # Check raw esiste
    if [[ ! -f "$raw_r1" || ! -f "$raw_r2" ]]; then
        echo "⚠️  $sample: raw mancante"
        printf "%s\tMISSING\tMISSING\tMISSING\tMISSING\tMISSING\tMISSING\tMISSING\tMISSING\tNO\tNO\tMISSING_RAW\n" \
            "$sample" >> "$OUT"
        ((MISSING++)) || true
        continue
    fi

    # Check over1M esiste
    if [[ ! -f "$over_r1" || ! -f "$over_r2" ]]; then
        echo "❌ $sample: MANCANTE in raw_read_over1M"
        size_raw_r1=$(stat -c%s "$raw_r1")
        size_raw_r1_h=$(du -sh "$raw_r1" | cut -f1)
        size_raw_r2=$(stat -c%s "$raw_r2")
        size_raw_r2_h=$(du -sh "$raw_r2" | cut -f1)
        printf "%s\t%s\t%s\t%s\t%s\tMISSING\tMISSING\tMISSING\tMISSING\tNO\tNO\tMISSING_OVER\n" \
            "$sample" "$size_raw_r1" "$size_raw_r1_h" "$size_raw_r2" "$size_raw_r2_h" >> "$OUT"
        ((MISSING++)) || true
        continue
    fi

    # Size raw
    size_raw_r1=$(stat -c%s "$raw_r1")
    size_raw_r1_h=$(du -sh "$raw_r1" | cut -f1)
    size_raw_r2=$(stat -c%s "$raw_r2")
    size_raw_r2_h=$(du -sh "$raw_r2" | cut -f1)

    # Size over1M
    size_over_r1=$(stat -c%s "$over_r1")
    size_over_r1_h=$(du -sh "$over_r1" | cut -f1)
    size_over_r2=$(stat -c%s "$over_r2")
    size_over_r2_h=$(du -sh "$over_r2" | cut -f1)

    # Check size identica
    if [[ "$size_over_r1" -eq "$size_raw_r1" && "$size_over_r2" -eq "$size_raw_r2" ]]; then
        size_match="YES"
        status="OK"
        echo "✅ $sample raw=(${size_raw_r1_h}/${size_raw_r2_h}) over=(${size_over_r1_h}/${size_over_r2_h})"
        ((OK++)) || true
    else
        size_match="NO"
        status="FAIL"
        echo "❌ $sample raw=(${size_raw_r1_h}/${size_raw_r2_h}) over=(${size_over_r1_h}/${size_over_r2_h})"
        ((FAIL++)) || true
    fi

    printf "%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\tYES\t%s\t%s\n" \
        "$sample" \
        "$size_raw_r1" "$size_raw_r1_h" \
        "$size_raw_r2" "$size_raw_r2_h" \
        "$size_over_r1" "$size_over_r1_h" \
        "$size_over_r2" "$size_over_r2_h" \
        "$size_match" "$status" >> "$OUT"

done < "$PASS_SAMPLES"

rm -f "$PASS_SAMPLES"

echo ""
echo "=== DONE ==="
echo "Output:  $OUT"
echo "OK:      $OK"
echo "FAIL:    $FAIL"
echo "MISSING: $MISSING"
