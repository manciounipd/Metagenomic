#!/usr/bin/env bash
set -euo pipefail
shopt -s nullglob

conda_sif="/mnt/nfs/home/enrico.mancin/script_definitivi/singularity/sif/conda.sif"
Minlen=1800
Threads=20


mkdir -p $HOME/conda_pkgs
mkdir -p $HOME/conda_envs


for Blocco in "$@"; do
  echo "=== Binny: BLOCK_${Blocco} ==="

  base="Blocchi1/Blocco${Blocco}"
  fasta="${base}/contig/final.contigs_${Minlen}.fa"
  bam_files=("${base}"/*.sorted.bam)

  out="${base}/Bin_Binny"
  log_dir="${base}/logs"
  mkdir -p "$log_dir"

  if [ ${#bam_files[@]} -eq 0 ]; then
    echo "❌ No BAM files found"
    exit 1
  fi

  if [ -f "${log_dir}/Binny.done" ]; then
    echo "Binny already done — skipping."
    continue
  fi

  rm -rf "$out"
  mkdir -p "$out"

  fasta_abs=$(realpath "$fasta")
  out_abs=$(realpath "$out")

  bam_abs=()
  for f in "${bam_files[@]}"; do
    bam_abs+=("$(realpath "$f")")
  done


apptainer exec ${conda_sif} \
  mamba run -n binny binny \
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

  touch "${log_dir}/Binny.done"
  echo "✔ Binny completed."
done