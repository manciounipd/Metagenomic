#!/bin/bash

FROM="/mnt/bck/man-agri09/bck00/raw_read_nPROV"
DEST="/mnt/nfs/home/enrico.mancin/HardBioinfo/raw_read"
OUT="$HOME/HardBioinfo/confronto_size.tsv"
OVERWRITE_LIST="$HOME/HardBioinfo/da_sovrascrivere.tsv"

echo -e "file\tsize_src\tsize_src_human\tdate_src\tsize_dst\tsize_dst_human\tdate_dst\tstatus" > "$OUT"
echo -e "file\tsize_src\tsize_src_human\tdate_src\tsize_dst\tsize_dst_human\tdate_dst" > "$OVERWRITE_LIST"

for f in "$FROM"/*.fastq.gz; do
    fname=$(basename "$f")
    #echo "Processing: $fname"
    size_src=$(stat -c%s "$f")
    size_src_h=$(du -sh "$f" | cut -f1)
    date_src=$(stat -c%y "$f" | cut -d' ' -f1)
    dst="$DEST/$fname"

    if [[ ! -f "$dst" ]]; then
        size_dst="MISSING"
        size_dst_h="MISSING"
        date_dst="MISSING"
        status="nuovo"
        echo -e "${fname}\t${size_src}\t${size_src_h}\t${date_src}\t${size_dst}\t${size_dst_h}\t${date_dst}" >> "$OVERWRITE_LIST"
    else
        size_dst=$(stat -c%s "$dst")
        size_dst_h=$(du -sh "$dst" | cut -f1)
        date_dst=$(stat -c%y "$dst" | cut -d' ' -f1)
        if [[ "$size_src" -eq "$size_dst" ]]; then
            status="invariato"
        else
            status="diverso"
            echo -e "${fname}\t${size_src}\t${size_src_h}\t${date_src}\t${size_dst}\t${size_dst_h}\t${date_dst}" >> "$OVERWRITE_LIST"
        fi
    fi

    echo -e "${fname}\t${size_src}\t${size_src_h}\t${date_src}\t${size_dst}\t${size_dst_h}\t${date_dst}\t${status}" >> "$OUT"
done

echo ""
echo "=== SUMMARY ==="
echo "Nuovo:     $(grep -c 'nuovo'     "$OUT" || true)"
echo "Diverso:   $(grep -c 'diverso'   "$OUT" || true)"
echo "Invariato: $(grep -c 'invariato' "$OUT" || true)"
echo ""
echo "File da sovrascrivere/copiare: $(( $(wc -l < "$OVERWRITE_LIST") - 1 ))"
echo "Log completo:    $OUT"
echo "Da sovrascrivere: $OVERWRITE_LIST"
echo ""
read -rp "Procedere con la copia reale? [y/N] " confirm
[[ "$confirm" == "y" ]] || { echo "Abortito."; exit 0; }

echo ""
echo "=== COPIA REALE ==="

rsync -av \
    --progress \
    "$FROM"/ \
    "$DEST"/


echo "Done."


# nuovi + diversi insieme
DATE=$(date +%Y%m%d)

awk -F'\t' '$8=="nuovo" || $8=="diverso" {print $1}' \
    ~/HardBioinfo/confronto_size.tsv \
    | sed 's/_R[12]\.fastq\.gz//' \
    | sort -u > ~/HardBioinfo/nPROV_da_aggiornare_${DATE}.txt

wc -l ~/HardBioinfo/nPROV_da_aggiornare_${DATE}.txt
cat ~/HardBioinfo/nPROV_da_aggiornare_${DATE}.txt


