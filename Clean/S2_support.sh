#!/bin/bash

set -euo pipefail

cd /mnt/nfs/home/enrico.mancin/HardBioinfo

SAMPLE="${1:?Usage: bash fastp_single.sh SAMPLE}"

INPUT_DIR="raw_read_over1M"
OUTPUT_DIR="filtered_reads_v1_over1M"
THREADS=40

mkdir -p "$OUTPUT_DIR"
mkdir -p "$OUTPUT_DIR/QC_report"

R1="${INPUT_DIR}/${SAMPLE}_R1.fastq.gz"
R2="${INPUT_DIR}/${SAMPLE}_R2.fastq.gz"

OUT_R1="${OUTPUT_DIR}/${SAMPLE}_paired_R1.fastq.gz"
OUT_R2="${OUTPUT_DIR}/${SAMPLE}_paired_R2.fastq.gz"
UNP1="${OUTPUT_DIR}/${SAMPLE}_unpaired_R1.fastq.gz"
UNP2="${OUTPUT_DIR}/${SAMPLE}_unpaired_R2.fastq.gz"

HTML="${OUTPUT_DIR}/QC_report/${SAMPLE}_fastp.html"
JSON="${OUTPUT_DIR}/QC_report/${SAMPLE}_fastp.json"

if [[ ! -f "$R1" ]]; then
    echo "Error: R1 not found: $R1"
   # exit 1
fi

if [[ ! -f "$R2" ]]; then
    echo "Error: R2 not found: $R2"
    #exit 1
fi

if [[ -f "$OUT_R1" && -f "$OUT_R2" && -f "$HTML" && -f "$JSON" ]]; then
    echo "Removing  $SAMPLE: already processed"
    #exit 0
    rm $OUT_R1 $OUT_R2
fi

echo "Processing sample: $SAMPLE"

apptainer exec ~/script_definitivi/singularity/sif/fastp.sif fastp \
  -i "$R1" \
  -I "$R2" \
  -o "$OUT_R1" \
  -O "$OUT_R2" \
  --trim_poly_g \
  --unpaired1 "$UNP1" \
  --unpaired2 "$UNP2" \
  --detect_adapter_for_pe \
  --trim_tail1 0 --trim_tail2 0 \
  --trim_front1 0 --trim_front2 0 \
  --cut_front \
  --cut_tail \
  --cut_window_size 4 \
  --cut_mean_quality 20 \
  --qualified_quality_phred 18 \
  --length_required 70 \
  --poly_g_min_len 6 \
  --thread "$THREADS" \
  --html "$HTML" \
  --json "$JSON"

echo "Done with $SAMPLE"
