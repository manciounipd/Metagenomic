#!/bin/bash
# Parametri
MIN_LEN=1800
THREADS=40  # if lucio is runing not my buisiness
    # Imposta numero di thread per librerie multi-thread

export OMP_NUM_THREADS=$THREADS
export OPENBLAS_NUM_THREADS=$THREADS
export MKL_NUM_THREADS=$THREADS
export NUMEXPR_MAX_THREADS=$THREADS
export NUMEXPR_MAX_MEMORY=800000000000


if [ $# -lt 1 ]; then
    echo "Uso: $0 <BLOCCO1> [BLOCCO2 ...]"
    exit 1
fi

cd ~/HardBioinfo
cwd=$(pwd)


for BLOCCO in "$@"; do
    
    echo "Processing BLOCCO: $BLOCCO"

    cd "$cwd"
    cd  Blocchi/Blocco$BLOCCO 

    echo "Step 1 ==> create contig"

    if [ ! -e contig/final.contigs.fa ]
    then
        rm -rf contig
        apptainer exec ~/script_definitivi/singularity/sif/megahit.sif  megahit -1 R1.fastq.gz -2 R2.fastq.gz --num-cpu-threads $THREADS --memory 0.85 \
            --k-list 37,47,57,67,77,87,97,107,131  --min-count 1 \
                --prune-level 2 --merge-level 17,0.93 --continue  -o contig --min-contig-len  $MIN_LEN

        echo "=== Filtra i contig di lunghezza >= $MIN_LEN ==="
        apptainer exec ~/script_definitivi/singularity/sif/seqkit.sif seqkit seq -m $MIN_LEN -g contig/final.contigs.fa > contig/final.contigs_${MIN_LEN}.fa
      
        echo "get assemble quality"
        apptainer exec ~/script_definitivi/singularity/sif/megahit.sif  quast.py contig/final.contigs_${MIN_LEN}.fa 

        echo "==== Lavora sulle Reads.."

    fi

echo "done conting of Blocco_$i"
cd ..

done


echo "Finito..."




