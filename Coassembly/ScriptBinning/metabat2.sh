#!/usr/bin/env bash
set -euo pipefail
shopt -s nullglob

MetaBat2="/mnt/nfs/home/enrico.mancin/script_definitivi/singularity/sif/metabat.sif"
Minlen=1800
Threads=10

for Blocco in "$@"; do
  echo "=== MetaBAT2: BLOCK_${Blocco} ==="

  base="/mnt/nfs/home/enrico.mancin/HardBioinfo/Blocchi/Blocco${Blocco}"
  fasta="${base}/contig/final.contigs_${Minlen}.fa"
  bam_files=("${base}"/*.sorted.bam)

  out="${base}/Bin_MetaBAT2"
  log_dir="${base}/logs"
  mkdir -p "$out" "$log_dir"

  if [ ${#bam_files[@]} -eq 0 ]; then
    echo "❌ No BAM files found"
    exit 1
  fi

  if [ -f "${log_dir}/MetaBAT2.done" ]; then
    echo "MetaBAT2 already done — skipping."
    continue
  fi

  apptainer exec "${MetaBat2}" \
    jgi_summarize_bam_contig_depths \
    --outputDepth "${base}/contig_depth.txt" \
    "${bam_files[@]}" #\
   # > "${log_dir}/MetaBAT2_depth.log" 2>&1

  apptainer exec "${MetaBat2}" \
    metabat2 \
      -i "$fasta" \
      -a "${base}/contig_depth.txt" \
      --minClsSize "$Minlen" \
      --minContig "$Minlen" \
      -o "${out}/bin" \
      -t "$Threads" #\
    #  > "${log_dir}/MetaBAT2.log" 2>&1

  touch "${log_dir}/MetaBAT2.done"
  echo "✔ MetaBAT2 completed."
done


echo "END of MetaBAT2 script."
