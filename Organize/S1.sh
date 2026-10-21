#!/bin/bash
cd ~/HardBioinfo
set -euo pipefail

echo "================================="
echo "Step 1 converti le reads x sample"
echo "================================="


awk '
BEGIN {
    OFS = "\t"
    print "run", "sample_original", "sample_fixed", "path", "num_seqs" > "RCraw_reads_list.txt"
}

NR > 1 {
    line = $0

    # prende il path completo anche se contiene spazi
    if (match(line, /(.+_R1\.fastq\.gz)[[:space:]]+FASTQ[[:space:]]+DNA[[:space:]]+([0-9,]+)/, m)) {

        file = m[1]
        reads = m[2]

        # evita subsample tipo _R1.1M.fastq.gz
        if (file ~ /_R1\.1M\.fastq\.gz$/)
            next

        gsub(",", "", reads)

        # estrai run dal path
        run = "NA"
        npath = split(file, a, "/")

        for (i = 1; i <= npath; i++) {
            if (a[i] ~ /run[0-9]+/) {
                run = a[i]
                sub(/^.*run/, "run", run)
                run = "mancin_" run
            }
        }

        # nome file
        fname = a[npath]

        # rimuovi _R1.fastq.gz
        sub(/_R1\.fastq\.gz$/, "", fname)

        # prendi ultima parte dopo "-"
        n = split(fname, b, "-")
        sample_original = b[n]

        # correzione NO1 -> N01
        if (sample_original ~ /^NO[0-9]+$/) {
            sub(/^NO/, "N0", sample_original)
        }

        sample_fixed = sample_original

        # se tipo F43_A01, tieni F43
        if (sample_fixed ~ /_/) {
            split(sample_fixed, c, "_")
            sample_fixed = c[1]
        }

        print run, sample_original, sample_fixed, file, reads >> "RCraw_reads_list.txt"
    }
}
' RCraw.csv

{
    head -n 1 RCraw_reads_list.txt
    tail -n +2 RCraw_reads_list.txt | sort -k1,1 -k3,3V
} > RCraw_reads_list.tmp

mv RCraw_reads_list.tmp RCraw_reads_list.txt



echo "VA caricato a manoooooooooo in drive perche ci sono mdoifche fatte a mano" 
