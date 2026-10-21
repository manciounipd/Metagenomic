#!/bin/bash 
data=$(date '+%Y-%m-%d')

comm -23 \
    <(ls ~/HardBioinfo/raw_read_over1M/s*_R1.fastq.gz | xargs -I{} basename {} _R1.fastq.gz | sort) \
    <(ls ~/HardBioinfo/filtered_reads_v1_over1M/s*_paired_R1.fastq.gz | xargs -I{} basename {} _paired_R1.fastq.gz | sort) \
    > ~/HardBioinfo/missing_filtered.txt

wc -l ~/HardBioinfo/missing_filtered.txt
