#!/bin/bash
set -euo pipefail

FROM="/mnt/bck/man-agri09/bck00/raw_read_nPROV"
RAW_BASE="/mnt/bck/man-agri09/bck00/MicroboostRaw"
NFS_READ="/mnt/nfs/home/enrico.mancin/HardBioinfo/raw_read"
MAP_FILE="$HOME/script_definitivi_definitivi/SampleandPiastre/lab_seq_merged.tsv"
OUT_NROV="$HOME/HardBioinfo/size_nPROV.tsv"
OUT_RAW="$HOME/HardBioinfo/size_raw.tsv"
OUT_NFS="$HOME/HardBioinfo/size_nfs.tsv"
DRIVE_DEST="Mancio:Microboost/CheckDibio"

# ============================================================
# FILE 1 — size per nPROV (merged, raw_read_nPROV)
# ============================================================
echo "=== FILE 1: size raw_read_nPROV ==="
echo -e "nPROV\tsize_R1_human\tsize_R1_bytes\tsize_R2_human\tsize_R2_bytes" > "$OUT_NROV"

for r1 in "$FROM"/*_R1.fastq.gz; do
    [[ -f "$r1" ]] || continue
    r2="${r1/_R1.fastq.gz/_R2.fastq.gz}"
    sample=$(basename "$r1" _R1.fastq.gz)

    size_r1_h=$(du -sh "$r1" | cut -f1)
    size_r1_b=$(stat -c%s "$r1")

    if [[ -f "$r2" ]]; then
        size_r2_h=$(du -sh "$r2" | cut -f1)
        size_r2_b=$(stat -c%s "$r2")
    else
        size_r2_h="MISSING"
        size_r2_b="MISSING"
    fi

    echo -e "${sample}\t${size_r1_h}\t${size_r1_b}\t${size_r2_h}\t${size_r2_b}" | tee -a "$OUT_NROV"
done

echo ""
echo "nPROV totali: $(( $(wc -l < "$OUT_NROV") - 1 ))"

# ============================================================
# FILE 2 — size per raw originali (dal TSV)
# ============================================================
echo ""
echo "=== FILE 2: size raw originali ==="
echo -e "DiBio\tnPROV\trun\tR1_path\tsize_R1_human\tsize_R1_bytes\tsize_R2_human\tsize_R2_bytes" > "$OUT_RAW"
count=0

while IFS=$'\t' read -r DiBio nPiastra nPROV run path_r1; do
    [[ -z "$DiBio" || -z "$nPROV" || -z "$run" ]] && continue
    [[ "$nPROV" == "NA" ]] && continue

    path_r1_clean="${path_r1#./}"
    r1="${RAW_BASE}/${path_r1_clean}"
    r2="${r1/_R1.fastq.gz/_R2.fastq.gz}"
     count=$((count + 1))   # ((count++))
    echo -ne "[$count] $DiBio $nPROV\r"

    if [[ -f "$r1" ]]; then
        size_r1_h=$(du -sh "$r1" | cut -f1)
        size_r1_b=$(stat -c%s "$r1")
    else
        size_r1_h="MISSING"; size_r1_b="MISSING"
    fi

    if [[ -f "$r2" ]]; then
        size_r2_h=$(du -sh "$r2" | cut -f1)
        size_r2_b=$(stat -c%s "$r2")
    else
        size_r2_h="MISSING"; size_r2_b="MISSING"
    fi

    echo -e "${DiBio}\t${nPROV}\t${run}\t${r1}\t${size_r1_h}\t${size_r1_b}\t${size_r2_h}\t${size_r2_b}" >> "$OUT_RAW"

done < <(awk 'BEGIN{FS="\t"} NR>1{
    path=$5; for(i=6;i<=NF;i++) path=path" "$i
    gsub(/^\.\//,"",path)
    print $1"\t"$2"\t"$3"\t"$4"\t"path
}' "$MAP_FILE")

echo ""
echo "Raw totali: $(( $(wc -l < "$OUT_RAW") - 1 ))"

# ============================================================
# FILE 3 — size per NFS (raw_read su HardBioinfo)
# ============================================================
echo ""
echo "=== FILE 3: size NFS raw_read ==="
echo -e "nPROV\tsize_R1_human\tsize_R1_bytes\tsize_R2_human\tsize_R2_bytes" > "$OUT_NFS"

for r1 in "$NFS_READ"/*_R1.fastq.gz; do
    [[ -f "$r1" ]] || continue
    r2="${r1/_R1.fastq.gz/_R2.fastq.gz}"
    sample=$(basename "$r1" _R1.fastq.gz)

    size_r1_h=$(du -sh "$r1" | cut -f1)
    size_r1_b=$(stat -c%s "$r1")

    if [[ -f "$r2" ]]; then
        size_r2_h=$(du -sh "$r2" | cut -f1)
        size_r2_b=$(stat -c%s "$r2")
    else
        size_r2_h="MISSING"; size_r2_b="MISSING"
    fi

    echo -e "${sample}\t${size_r1_h}\t${size_r1_b}\t${size_r2_h}\t${size_r2_b}" | tee -a "$OUT_NFS"
done

echo ""
echo "NFS totali: $(( $(wc -l < "$OUT_NFS") - 1 ))"

# ============================================================
# PUSH SU GOOGLE DRIVE
# ============================================================
echo ""
echo "=== PUSH su Google Drive (mancio) ==="
rclone copy "$OUT_NROV" "$DRIVE_DEST" --progress
rclone copy "$OUT_RAW"  "$DRIVE_DEST" --progress
rclone copy "$OUT_NFS"  "$DRIVE_DEST" --progress

echo ""
echo "=== DONE ==="
echo "Drive dest: $DRIVE_DEST"
echo "size_nPROV.tsv → $OUT_NROV"
echo "size_raw.tsv   → $OUT_RAW"
echo "size_nfs.tsv   → $OUT_NFS"
