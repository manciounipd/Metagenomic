#!/usr/bin/env bash
#set -euo pipefail
#shopt -s nullglob
trap '' HUP #speriamo

SemiBin2="/mnt/nfs/home/enrico.mancin/script_definitivi/singularity/sif/semibin2.sif"
Minlen=1800
Threads=12

cd ~/HardBioinfo

for Blocco in "$@"; do
  echo "=== SemiBin2: BLOCK_${Blocco} ==="

  base="Blocchi/Blocco${Blocco}"
  fasta="${base}/contig/final.contigs_${Minlen}.fa"
  bam_files=("${base}"/*.sorted.bam)

  out="${base}/Bin_SemiBin"
  log_dir="${base}/logs"
  mkdir -p "$out" "$log_dir"

  if [ ${#bam_files[@]} -eq 0 ]; then
    echo "❌ No BAM files found"
    exit 1
  fi

 # if [ -f "${log_dir}/SemiBin2.done" ]; then
 #   echo "SemiBin2 already done — skipping."
 #   continue
 # fi

  apptainer exec "${SemiBin2}" \
    SemiBin2 single_easy_bin \
      -i "$fasta" \
      -b "${bam_files[@]}" \
      -o "$out" \
      -t "$Threads" \
      --min-len "$Minlen" #\
      #> "${log_dir}/SemiBin2.log" 2>&1

  touch "${log_dir}/SemiBin2.done"
  echo "✔ SemiBin2 completed."
done
