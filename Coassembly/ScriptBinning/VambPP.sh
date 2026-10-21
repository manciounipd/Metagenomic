#!/usr/bin/env bash
set -euo pipefail

Vamb="/mnt/nfs/home/enrico.mancin/script_definitivi/singularity/sif/Vamb.sif"
Minlen=1800
MAX_PARALLEL=30            # Max simultaneous VAMB instances
BASE_PATH="/mnt/nfs/home/enrico.mancin/HardBioinfo/Blocchi"

echo "RUNNING VAMB PARALLEL (max $MAX_PARALLEL simultaneous)"

# Count running VAMB screens
count_running() {
    screen -ls 2>/dev/null | grep -c "vamb_blocco" || echo 0
}

# Run VAMB for one blocco (called in screen)
run_vamb_single() {
    local Blocco=$1
    local base="${BASE_PATH}/Blocco${Blocco}"
    local fasta="${base}/contig/final.contigs_${Minlen}.fa"
    local out="${base}/Bin_VAMB"
    local log_dir="${base}/logs"
    
    mkdir -p "$log_dir"
    
    if [ -f "${log_dir}/VAMB.done" ]; then
        echo "VAMB already done — skipping."
        return 0
    fi
    
    if [ ! -f "${base}/contig_depth.txt" ]; then
        echo "❌ contig_depth.txt missing (run MetaBAT2 first)"
        return 1
    fi
    
    # Build abundance file
    awk -F'\t' 'BEGIN{OFS="\t"} {out=$1; for(i=4;i<=NF;i++){out=out OFS $i}; print out}' \
        "${base}/contig_depth.txt" > "${base}/abundance.tsv"
    sed -i '1s/^contigName/contigname/' "${base}/abundance.tsv"
    
    rm -rf "$out"
    
    echo "=== VAMB: BLOCK_${Blocco} ===" | tee -a "${log_dir}/VAMB.log"
    
    apptainer exec "${Vamb}" \
        vamb bin default \
            --outdir "$out" \
            --fasta "$fasta" \
            --abundance_tsv "${base}/abundance.tsv" \
            --minfasta "$Minlen" >> "${log_dir}/VAMB.log" 2>&1
    
    if [ $? -eq 0 ]; then
        find "${out}/bins/" -type f -name "*.fna" \
            -exec bash -c 'cp "$0" "${0%.fna}.fa"' {} \;
        touch "${log_dir}/VAMB.done"
        echo "✔ VAMB completed for Blocco${Blocco}."
    else
        echo "❌ VAMB failed for Blocco${Blocco} — check ${log_dir}/VAMB.log"
        return 1
    fi
}

export -f run_vamb_single
export Vamb Minlen BASE_PATH

# Launch jobs
for Blocco in "$@"; do
    # Wait if too many running
    while [ "$(count_running)" -ge "$MAX_PARALLEL" ]; do
        echo "Waiting... $(count_running)/$MAX_PARALLEL VAMB sessions running"
        sleep 20
    done
    
    echo "Launching VAMB for Blocco$Blocco..."
    screen -S "vamb_blocco${Blocco}" -dm bash -c "run_vamb_single $Blocco"
done

echo ""
echo "All jobs queued. Monitor with:"
echo "  screen -ls | grep vamb"
echo "  screen -r vamb_bloccoXXX"
echo "  tail -f /mnt/nfs/home/enrico.mancin/HardBioinfo/Blocchi/Blocco*/logs/VAMB.log"
