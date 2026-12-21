#!/bin/bash
#set -e
Binnette="/mnt/nfs/home/enrico.mancin/script_definitivi/singularity/sif/binette_1.1.2.sif"
Minlen=1800
Threads=17
ls ${Binnette}
echo "Running Binette refinement..."
CHECKM2_DB="/mnt/nfs/home/enrico.mancin/HardBioinfo/DatBasesForProgram/checkm2_db/CheckM2_database/"

check_or_download_checkm2_db() {
    echo "Checking CheckM2 database in: ${CHECKM2_DB}"
    if [ -d "${CHECKM2_DB}" ] && [ "$(ls -A "${CHECKM2_DB}" 2>/dev/null | wc -l)" -gt 0 ]; then
        echo "CheckM2 database directory exists and is non-empty: ${CHECKM2_DB}"
        return 0
    fi
    echo "CheckM2 database not found. Creating directory and downloading..."
    mkdir -p "${CHECKM2_DB}"
    apptainer exec "${Binnette}" \
        checkm2 database --download --path "${CHECKM2_DB}"
    echo "Download finished. Verifying directory..."
    if [ ! -d "${CHECKM2_DB}" ] || [ "$(ls -A "${CHECKM2_DB}" 2>/dev/null | wc -l)" -eq 0 ]; then
        echo "ERROR: CheckM2 database download seems to have failed or directory is empty: ${CHECKM2_DB}" >&2
        exit 1
    fi
    echo "CheckM2 database successfully installed at: ${CHECKM2_DB}"
}

########################
# Main
########################
check_or_download_checkm2_db

for Blocco in "$@"; do
  echo "Working on Blocco${Blocco}"
  base="/mnt/nfs/home/enrico.mancin/HardBioinfo/Blocchi/Blocco${Blocco}"
  fasta="${base}/contig/final.contigs_${Minlen}.fa"
  bam_dir="${base}"
  bam_pattern="${bam_dir}/*.sorted.bam"
  out_SemiBin="${base}/Bin_SemiBin"
  out_MetaBat="${base}/Bin_MetaBAT2"
  out_Binny="${base}/Bin_Binny"
  out_VAMB="${base}/Bin_VAMB"
  log_dir="${base}/logs"
  binette_out="${base}/Binette"
  
  # --- Check if Binette results already exist ---
  if [ -d "$binette_out/final_bins" ] ; then 
    echo "Binette results already exist in $binette_out. Skipping..."
    continue
  fi
  
  mkdir -p "$binette_out"
  mkdir -p "$log_dir"
  
  # --- NUOVA LOGICA PER I BIN DI SEMIBIN ---
  bins_dir="${out_SemiBin}/output_bins"
  if compgen -G "${bins_dir}/"*.fa.gz > /dev/null; then
      echo "Decompressing SemiBin .fa.gz bins..."
      gzip -d -f "${bins_dir}/"*.fa.gz
  elif compgen -G "${bins_dir}/"*.fa > /dev/null; then
      echo "SemiBin bins already decompressed (.fa present)"
  elif ls -A "$bins_dir" > /dev/null 2>&1; then
      echo "ERROR: SemiBin bins present but no .fa or .fa.gz files in $bins_dir" >&2
      ls "$bins_dir" >&2
      exit 1
  else
      echo "ERROR: SemiBin output directory is empty: $bins_dir" >&2
      exit 1
  fi
  # --- FINE BLOCCO NUOVO ---
  
  echo "run binette..."
echo "run binette..."
export CHECKM2DB="/mnt/nfs/home/enrico.mancin/HardBioinfo/DatBasesForProgram/checkm2_db/CheckM2_database/CheckM2_database/uniref100.KO.1.dmnd"

apptainer exec "${Binnette}" binette -d "$out_MetaBat/" \
          "$out_SemiBin/output_bins/" \
          "$out_VAMB/bins/" \
      -c "$fasta" \
      -t "$Threads" \
      -o "$binette_out"
done
