#!/bin/bash
set -euo pipefail

Drep="/mnt/nfs/home/enrico.mancin/script_definitivi/singularity/sif/Drep2.sif"
CHECKM2_DB="$HOME/HardBioinfo/DatBasesForProgram/checkm2_db/CheckM2_database"
Minlen=1800

THREADS=30
N_BLOCKS=128
LBLOCK=50

if [[ $# -lt 2 ]]; then
    echo "Usage: $0 <from> <to>"
    exit 1
fi
from=$1
to=$2


export TMPDIR="/tmp/drep_$$"
mkdir -p "$TMPDIR"

LOCAL_SIF="/tmp/Drep2_$$.sif"
echo "Copying .sif to local..."
cp "$Drep" "$LOCAL_SIF"
Drep="$LOCAL_SIF"


BASE="$HOME/HardBioinfo"
WORKDIR="$BASE/Drep"

mkdir -p "$WORKDIR"
cd "$WORKDIR"



folder="drep_${from}_${to}"


echo "Total blocks: $N_BLOCKS"
echo "Last completed block ends at: ${last_to:-none}"
echo "New dRep block: $from-$to"
echo "Folder: $folder"

mkdir -p "$folder"

outdir_root="$WORKDIR/$folder"
drep_dir="$outdir_root/drep_out"

cd "$outdir_root"

for i in $(seq "$from" "$to"); do

    block_dir="$BASE/Blocchi/Blocco${i}/Binette/final_bins"

    echo ">>> Processing block: $block_dir"

    if [[ ! -d "$block_dir" ]]; then
        echo "ERROR: block directory not found: $block_dir"
        exit 1
    fi

    shopt -s nullglob
    bins=( "$block_dir"/*.fa )
    shopt -u nullglob

    if [[ "${#bins[@]}" -eq 0 ]]; then
        echo "ERROR: no .fa files found in: $block_dir"
        exit 1
    fi

    for b in "${bins[@]}"; do
        bin=$(basename "$b")
        dest="Blocco${i}_${bin}"

        if [[ -e "$dest" ]]; then
            continue
        fi

         ln -s  "$b" "$dest"
    done

done

#n_bins=$(find "." -maxdepth 1 -type f -name "*.fa" | wc -l)
#echo "Total bins collected for dRep: $n_bins"


echo "Check bin"
for f in ./*.fa; do
    n=$(grep -c "^>" "$f" || true)
    if [[ "$n" -eq 0 ]]; then
        echo "NO_HEADER: $f   togli"
       rm $f
    fi
done



mkdir -p "$drep_dir"

apptainer exec  --unsquash  \
    --bind "$BASE/Blocchi:$BASE/Blocchi" \
    "$Drep" dRep dereplicate "$drep_dir" -g ./*.fa -p "$THREADS" --checkM_method taxonomy_wf -sa 0.95  -comp 40 -con 20


trap "rm -rf $TMPDIR $LOCAL_SIF" EXIT
echo "end"
