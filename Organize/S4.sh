#!/bin/bash

TSV=~/HardBioinfo/lab_seq_merged.tsv
DIR=/mnt/bck/man-agri09/bck00/raw_read_nPROV
MISSING_LOG=~/HardBioinfo/missing_nPROV.txt

FOUND=0
MISSING=0

> "$MISSING_LOG"  # reset log

while IFS=$'\t' read -r DiBio nPiastra nPROV run path; do
    [[ "$DiBio" == "DiBio" ]] && continue

    r1="${DIR}/s${nPROV}_R1.fastq.gz"
    r2="${DIR}/s${nPROV}_R2.fastq.gz"

    miss=""
    [[ ! -f "$r1" ]] && miss+=" R1"
    [[ ! -f "$r2" ]] && miss+=" R2"

    if [[ -z "$miss" ]]; then
        echo "OK    nPROV=${nPROV}"
        ((FOUND++))
    else
        echo "MISS  nPROV=${nPROV}  missing:${miss}"
        echo -e "${nPROV}\t${miss}\t${DiBio}\t${run}" >> "$MISSING_LOG"
        ((MISSING++))
    fi

done < "$TSV"

echo ""
echo "--- FOUND: $FOUND | MISSING: $MISSING ---"
echo "Log missing: $MISSING_LOG"
