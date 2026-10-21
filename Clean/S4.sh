#!/bin/bash
set -euo pipefail

# ============================================================
# S4.sh — Controlla che ogni campione abbia R1 e R2
# in raw_read e raw_read_over1M
# ============================================================

target_path="/mnt/nfs/home/enrico.mancin/HardBioinfo"
data=$(date +"%d-%m-%Y")

RAW_DIR="${target_path}/raw_read_over1M"
OVER_DIR="${target_path}/filtered_reads_v1_over1M"

OUT="${target_path}/check_paired_${data}.tsv"

echo ""
echo "=== CHECK R1+R2 PAIRED ==="
echo "Raw dir:    $RAW_DIR"
echo "Over1M dir: $OVER_DIR"
echo "Output:     $OUT"
echo ""

echo -e "sample\traw_R1\traw_R2\tover_R1\tover_R2\tstatus" > "$OUT"

OK=0
FAIL=0

# Loop su tutti gli R1 in raw_read
for r1 in "$RAW_DIR"/*_R1.fastq.gz; do
    [[ -f "$r1" ]] || continue
    sample=$(basename "$r1" _R1.fastq.gz)

    raw_r1_ok="YES"; raw_r2_ok="YES"
    over_r1_ok="YES"; over_r2_ok="YES"

    [[ ! -f "${RAW_DIR}/${sample}_R1.fastq.gz" ]] && raw_r1_ok="NO"
    [[ ! -f "${RAW_DIR}/${sample}_R2.fastq.gz" ]] && raw_r2_ok="NO"

	# NEW (correct):
	[[ ! -f "${OVER_DIR}/${sample}_paired_R1.fastq.gz" ]] && over_r1_ok="NO"
	[[ ! -f "${OVER_DIR}/${sample}_paired_R2.fastq.gz" ]] && over_r2_ok="NO"

    if [[ "$raw_r1_ok" == "YES" && "$raw_r2_ok" == "YES" && \
          "$over_r1_ok" == "YES" && "$over_r2_ok" == "YES" ]]; then
        status="OK"
        ((OK++)) || true
    else
        status="FAIL"
        echo "❌ $sample raw=(${raw_r1_ok}/${raw_r2_ok}) over=(${over_r1_ok}/${over_r2_ok})"
        ((FAIL++)) || true
    fi

    printf "%s\t%s\t%s\t%s\t%s\t%s\n" \
        "$sample" "$raw_r1_ok" "$raw_r2_ok" \
        "$over_r1_ok" "$over_r2_ok" "$status" >> "$OUT"

done

echo ""
echo "=== DONE ==="
echo "Output: $OUT"
echo "OK:     $OK"
echo "FAIL:   $FAIL"
