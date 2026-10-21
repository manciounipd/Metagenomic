#!/bin/bash
set -euo pipefail

RAW_DIR="/mnt/bck/man-agri09/bck00/MicroboostRaw"
SEQKIT_SIF="$HOME/script_definitivi/singularity/sif/seqkit.sif"
file="$HOME/HardBioinfo/RCraw.csv"

cd "$RAW_DIR"

echo "========================================"
echo "START $(date '+%Y-%m-%d %H:%M:%S')"
echo "RAW_DIR: $RAW_DIR"
echo "OUTPUT:  $file"
echo "========================================"

if [[ ! -f "$file" ]]; then
    printf "file\tformat\ttype\tnum_seqs\tsum_len\tmin_len\tavg_len\tmax_len\n" > "$file"
fi

find "." -type f -name "*_R1*.fastq.gz" | sort | while IFS= read -r f
do
    echo "Checking: $f"

    # Robust check:
    # works also if old RCraw.csv has spaces instead of tabs
    # works with ./path and path
    if awk -v f="$f" '
    {
        x=$0
        y=f

        sub(/^\.\//, "", x)
        sub(/^\.\//, "", y)

        if (index(x, y) == 1) {
            found=1
            exit
        }
    }
    END {
        exit !found
    }
    ' "$file"; then
        echo "Skipped already present: $f"
        continue
    fi

    echo "Counting reads in: $f"

    apptainer exec "$SEQKIT_SIF" seqkit stats -T "$f" | \
        awk -v f="$f" -F'\t' '
        NR > 1 {
            print f, $2, $3, $4, $5, $6, $7, $8
        }
        ' OFS="\t" >> "$file"
done

echo "==========================================================================="
echo "END $(date '+%Y-%m-%d %H:%M:%S')"
echo "Output written to: $file"
echo "UPDATE ON DRIVE BY HAND IT IS FOUNDMENTAL BECOUSE WE NEED TO MODIFY BY HAND"
echo "============================================================================="
