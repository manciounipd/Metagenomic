#!/bin/bash

echo "Number of blocks:"
find ~/HardBioinfo/Blocchi -maxdepth 1 -type d -name "Blocco*" | wc -l


for BLOCCO in ~/HardBioinfo/Blocchi/Blocco*/; do
TARGET="${BLOCCO}contig/intermediate_contigs"

    if [[ -d "$TARGET" ]]; then
        echo "${BLOCCO}contig/intermediate_contigs"
        echo "Removing: $TARGET"
        rm -rf "$TARGET"
    else
        echo "Not found: $TARGET"
    fi
done
