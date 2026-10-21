#!/bin/bash

# Usage: nohup ./mulxxxe.sh 1 2 3 4 > mapping.log 2>&1 &
set -eo pipefail

Bioinfo="/mnt/nfs/home/enrico.mancin/script_definitivi/singularity/sif/MainBioinfo.sif"

#apptainer exec  ${Bioinfo}  bwa-mem2
#apptainer exec  ${Bioinfo}   samtools

# ==========================
# Usage check
# ==========================
if [ $# -lt 1 ]; then
    echo "Usage: $0 <BLOCCO1> [BLOCCO2 ...]" mamba run -n binny  \
    -a "$fasta_abs" \
    -b "${bam_abs[@]}" \
    -o "$out_abs" \
    -t "$Threads" \
    --min_cont_length_cutoff "$Minlen" \
    --min_completeness 0 \
    --start_completeness 0 \
    --include_depth_initial \
    --include_depth_main \
    --write_contig_data \
    --extract_scmags
    exit 1
fi

# ==========================
# Configuration
# ==========================

Where_Reads="/mnt/nfs/home/enrico.mancin/HardBioinfo/Blocchi/"
Where_Blocchi="/mnt/nfs/home/enrico.mancin/HardBioinfo/Blocchi/"
THREADS=20
MIN_LEN=1800
cwd=$(pwd)

# ==========================
# Loop over all input blocks
# ==========================

for BLOCCO in "$@"; do
    
    echo "============================================="
    echo "Processing block $BLOCCO..."
    echo "============================================="

    BLOCK_DIR="${Where_Blocchi}Blocco${BLOCCO}"
    NEW_DIR="${BLOCK_DIR}/logs_indexing"
    MAP_DIR="${BLOCK_DIR}"
    CONTIG="${BLOCK_DIR}/contig/final.contigs_${MIN_LEN}.fa"

    mkdir -p "$NEW_DIR" "$MAP_DIR"

   
    # ==========================
    # Indexing (bwa-mem2)
    # ==========================
    echo "A. Indexing assembly for binning..."
    #if [ ! -f "${CONTIG}.0123" ]; then
        apptainer exec ${Bioinfo} bwa-mem2 index "$CONTIG"
    #else
    #    echo "Index already exists, skipping bwa-mem2 index."
    #fi

    # ==========================
    # Loop over samples
    # ==========================
    reads=$(ls "${BLOCK_DIR}"/*_CLEAN_R1.fastq.gz)

    for R1 in $reads; do
        echo "==> Processing sample $R1"

        R2=$(echo $R1 | sed "s:R1:R2:g" )
        R=$(basename "$R1" | sed 's/_CLEAN_R1.fastq.gz//')

        BAM="${R}_on_final.sorted.bam"
        LOGS="${NEW_DIR}/${R}_bwamem2.log"
        TMP_DIR="${NEW_DIR}/tmp_${R}"

        rm -rf "$TMP_DIR"
        mkdir -p "$TMP_DIR"

        find "$cwd" -maxdepth 1 -type f -name "${R}_on_final.sorted.bam.tmp.*" -delete 2>/dev/null || true

        # ==========================
        # Mapping (bwa-mem2)
        # ==========================
        echo "B. Mapping reads to assembly and creating sorted BAM..."

        apptainer exec ${Bioinfo} bwa-mem2 mem \
            -t "$THREADS" \
            "$CONTIG" \
            "$R1" "$R2" 2> "$LOGS" \
        | apptainer exec ${Bioinfo} samtools sort -@ "$THREADS" -T "${TMP_DIR}/sorttmp" -o "$BAM"

        # ==========================
        # Index BAM
        # ==========================
        echo "C. Indexing BAM..."
        apptainer exec ${Bioinfo} samtools index "$BAM"

        mv "$BAM"* "$MAP_DIR/"

        # ==========================
        # Alignment rate (bwa-mem2)
        # ==========================
        echo "D. Extracting alignment rate..."
        
        apptainer exec ${Bioinfo} samtools flagstat "$MAP_DIR/$BAM" \
                    | awk '/in total/ {total=$1} / mapped \(/ {mapped=$1} END {printf "%.2f\n", (mapped/total)*100}'   >> "${NEW_DIR}/alignment_rate.txt"

        rm -rf "$TMP_DIR"

        echo "✅ Finished mapping for sample $R."
        echo "---------------------------------------------"
    done

    echo "✅ Finished processing block $BLOCCO."
    echo
done

echo "🎉 All blocks processed successfully!"
echo "Next step: select only reads with at least 20% mapping rate."

exit 0
