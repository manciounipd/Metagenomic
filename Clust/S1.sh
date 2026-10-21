#!/bin/bash
#===============================================================================#
# Sourmash signatures + distance matrix  (parallel sketching)                   #
# Input : reads_noHost/*_CLEAN_R1.fastq.gz  (+ matching _R2)                     #
# Output: sourmash_out/*.sig                                                     #
#         compare_all_<date>.npy , SourmashCluster<date>.csv                     #
#                                                                               #
# Flags:                                                                         #
#   --file-list FILE          sample basenames, one per line (default: ALL)     #
#   --nproc N                  how many sketches in parallel   (default: 4)      #
#   --threads-per-process N    threads per sketch (NOTE: sourmash=single-thread) #
#   -h | --help                                                                  #
#===============================================================================#
data=$(date '+%Y-%m-%d')

indir="/mnt/nfs/home/enrico.mancin/HardBioinfo/clean_reads"
outdir="/mnt/nfs/home/enrico.mancin/HardBioinfo/sourmash_out"
sif="/mnt/nfs/home/enrico.mancin/script_definitivi/singularity/sif/sourmash_4.8.4.sif"

# ---- defaults ------------------------------------------------------------
LIST=""
MAX_JOBS=4
THREADS=1

# ---- arg parse -----------------------------------------------------------
usage() {
    grep '^#   ' "$0" | sed 's/^#   //'
    exit "${1:-0}"
}
while [ $# -gt 0 ]; do
    case "$1" in
        --file-list)          LIST="$2";     shift 2 ;;
        --nproc)              MAX_JOBS="$2"; shift 2 ;;
        --threads-per-process) THREADS="$2";  shift 2 ;;
        -h|--help)            usage 0 ;;
        *) echo "Unknown option: $1"; usage 1 ;;
    esac
done

mkdir -p "$outdir"

# ---- build sample list ---------------------------------------------------
samples=()
if [ -n "$LIST" ]; then
    [ -f "$LIST" ] || { echo "ERROR: list not found: $LIST"; exit 1; }
    echo "==== $(wc -l < "$LIST") samples from $LIST | nproc=$MAX_JOBS | threads/proc=$THREADS ===="
    mapfile -t samples < <(grep -v '^\s*$' "$LIST")
else
    echo "==== ALL samples in $indir | nproc=$MAX_JOBS | threads/proc=$THREADS ===="
    for r1 in "$indir"/*_CLEAN_R1.fastq.gz; do
        samples+=("$(basename "$r1" _CLEAN_R1.fastq.gz)")
    done
fi

# ---- one sketch (background) ---------------------------------------------
sketch_one() {
    local sample="$1"
    local r1="$indir/${sample}_CLEAN_R1.fastq.gz"
    local r2="$indir/${sample}_CLEAN_R2.fastq.gz"
    local out="$outdir/${sample}.sig"

    if [ -s "$out" ]; then
        echo "SKIP  $sample (sig exists)"; return
    fi
    [ -f "$r1" ] || { echo "ERROR: R1 not found: $r1"; return; }
    [ -f "$r2" ] || { echo "ERROR: R2 not found: $r2"; return; }

    echo "START $sample"
    apptainer exec "$sif" \
        sourmash sketch dna \
        -p scaled=1000,k=31 \
        "$r1" "$r2" \
        --name "$sample" \
        -o "$out" \
        && echo "DONE  $sample" \
        || echo "FAIL  $sample"
}

# ---- dispatch with parallelism gate --------------------------------------
for sample in "${samples[@]}"; do
    while [ "$(jobs -rp | wc -l)" -ge "$MAX_JOBS" ]; do
        wait -n
    done
    sketch_one "$sample" &
done
wait   # all sketches done before comparing

# ---- compare : ALWAYS, on the FULL sig set -------------------------------
echo "Now make the matrix"
apptainer exec "$sif" \
    sourmash compare "$outdir"/*.sig \
    -o "compare_all_${data}.npy" \
    --csv "~/HardBioinfo/Sourmash/SourmashCluster${data}.csv"

echo "Merged matrix -> compare_all_${data}.npy  +  SourmashCluster${data}.csv"
