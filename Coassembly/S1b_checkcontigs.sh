#!/bin/bash
cd ~/HardBioinfo/

MIN_LEN=1800
for BLOCCO in "$@"; do
    
    echo "Processing BLOCCO: $BLOCCO"

    #cd "$cwd"
    cd Blocchi/Blocco$BLOCCO 
#    echo $(ls)
    echo "Step ==> usa contig esistenti"

    if [ -e contig/final.contigs.fa ]
    then
        echo "=== Filtra i contig di lunghezza >= $MIN_LEN ==="
        apptainer exec ~/script_definitivi/singularity/sif/seqkit.sif \
            seqkit seq -m $MIN_LEN -g contig/final.contigs.fa > contig/final.contigs_${MIN_LEN}.fa

        echo "=== Qualità assembly ==="
        apptainer exec ~/script_definitivi/singularity/sif/quast.sif \
            quast.py contig/final.contigs_${MIN_LEN}.fa 

        echo "==== Lavora sulle Reads.."
    else
        echo "contig/final.contigs.fa NON trovato, skip"
    fi

    echo "done contig of Blocco_$BLOCCO"
    cd ..

done

echo "Finito..."
