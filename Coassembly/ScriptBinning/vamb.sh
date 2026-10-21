#!/usr/bin/env bash
set -euo pipefail

Vamb="/mnt/nfs/home/enrico.mancin/script_definitivi/singularity/sif/Vamb.sif"
Minlen=1800
echo "RuNNING VAMB SINGLE CORE !"

for Blocco in "$@"; do
  echo "=== VAMB: BLOCK_${Blocco} ==="

  base="/mnt/nfs/home/enrico.mancin/HardBioinfo/Blocchi/Blocco${Blocco}"
  fasta="${base}/contig/final.contigs_${Minlen}.fa"
  out="${base}/Bin_VAMB"
  log_dir="${base}/logs"
  mkdir -p "$log_dir"

  if [ -f "${log_dir}/VAMB.done" ]; then
    echo "VAMB already done — skipping."
    continue
  fi

  if [ ! -f "${base}/contig_depth.txt" ]; then
    echo "❌ contig_depth.txt missing (run MetaBAT2 first)"
    exit 1
  fi

  # Build abundance file
  awk -F'\t' 'BEGIN{OFS="\t"} {out=$1; for(i=4;i<=NF;i++){out=out OFS $i}; print out}' \
    "${base}/contig_depth.txt" > "${base}/abundance.tsv"

  sed -i '1s/^contigName/contigname/' "${base}/abundance.tsv"

  rm -rf "$out"

  apptainer exec "${Vamb}" \
    vamb bin default \
      --outdir "$out" \
      --fasta "$fasta" \
      --abundance_tsv "${base}/abundance.tsv" \
      --minfasta "$Minlen" #\
   #   > "${log_dir}/VAMB.log" 2>&1

  if [ $? -eq 0 ]; then
    find "${out}/bins/" -type f -name "*.fna" \
      -exec bash -c 'cp "$0" "${0%.fna}.fa"' {} \;
    touch "${log_dir}/VAMB.done"
    echo "✔ VAMB completed."
  else
    echo "❌ VAMB failed — check ${log_dir}/VAMB.log"
  fi

done
