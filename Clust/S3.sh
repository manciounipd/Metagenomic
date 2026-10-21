#!/bin/bash
#===============================================================================#
# S3 - Merge delle reads per BLOCCO (cluster) -> R1.fastq.gz / R2.fastq.gz       #
#                                                                               #
# Legge la tabella dei blocchi di S2 (default: ultimo Cluster_new_<date>.txt)    #
# e concatena le reads di ogni campione dentro Blocchi/Blocco<N>/.               #
#                                                                               #
# QUALE blocco processare:                                                       #
#   default  -> AUTO: prende l'ultimo Blocco<N> gia' su disco e fa (N+1 .. max) #
#               = solo i blocchi NUOVI  (giusto per S2 --mode new)              #
#   START END -> override manuale del range                                     #
#   --samples FILE -> processa SOLO i blocchi che contengono i campioni della    #
#                     lista (giusto per S2 --mode all, ri-merga anche i blocchi #
#                     esistenti a cui sono stati aggiunti campioni)             #
#                                                                               #
# Uso:                                                                          #
#   ./S3.sh                              # auto: blocchi nuovi                  #
#   ./S3.sh Cluster_new_<date>.txt 7 9           # forza blocchi 7..9                   #
#   ./S3.sh --samples readstodo.txt      # blocchi toccati dalla lista          #
#   ./S3.sh Cluster_new_<date>.txt --samples readstodo.txt                             #
#===============================================================================#
set -euo pipefail
cd /mnt/nfs/home/enrico.mancin/HardBioinfo/Sourmash

#======= Directories & prefissi
READS_DIR="/mnt/nfs/home/enrico.mancin/HardBioinfo/clean_reads"
ASSEMBLY_BASE_DIR="/mnt/nfs/home/enrico.mancin/HardBioinfo/Blocchi"
R1_PREFIX="CLEAN_R1.fastq.gz"
R2_PREFIX="CLEAN_R2.fastq.gz"

#======= Parse argomenti (separa --samples dai posizionali)
# default FILE_BLOCK = l'ultimo Cluster_new_<date>.txt per data
FILE_BLOCK="$(ls -1 Cluster_new_[0-9]*-[0-9]*-[0-9]*.txt 2>/dev/null | sort | tail -1)"
SAMPLES_LIST=""
POS=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        --samples) SAMPLES_LIST="$2"; shift 2 ;;
        -h|--help) grep '^#' "$0" | sed 's/^#//'; exit 0 ;;
        *)         POS+=("$1"); shift ;;
    esac
done
# posizionali: [BLOCK_FILE] [START] [END]
[[ ${#POS[@]} -ge 1 ]] && FILE_BLOCK="${POS[0]}"
START="${POS[1]:-}"
END="${POS[2]:-}"

if [[ -z "$FILE_BLOCK" ]]; then
    echo "Nessun Cluster_new_<date>.txt trovato in $(pwd). Passa il file come 1' argomento." >&2
    exit 1
fi
[[ -f "$FILE_BLOCK" ]] || { echo "Block file $FILE_BLOCK non trovato." >&2; exit 1; }
mkdir -p "$ASSEMBLY_BASE_DIR"

echo "File blocchi : $FILE_BLOCK"
echo "Reads trovate: $(find "$READS_DIR" -type f -name "*_${R2_PREFIX}" 2>/dev/null | wc -l) in $READS_DIR"

#======= OFFSET: i blocchi del file partono da 1, su disco si appende dopo l'ultimo
# I numeri di blocco nel FILE (Cluster_new) sono 1..N di QUESTO run.
# Su disco esistono gia' Blocco1..Blocco<max> di run precedenti: per non
# sovrascriverli, ogni blocco B del file viene scritto come Blocco<B+OFFSET>.
last_disk=$(ls -d "$ASSEMBLY_BASE_DIR"/Blocco* 2>/dev/null \
            | sed 's#.*/Blocco##' | grep -E '^[0-9]+$' | sort -n | tail -1)
OFFSET="${last_disk:-0}"
max_file=$(awk 'NR>1{print $2}' "$FILE_BLOCK" | sort -n | tail -1)
echo "Blocchi nel file : 1..$max_file"
echo "Ultimo su disco  : $OFFSET  -> i nuovi diventano $((OFFSET+1))..$((OFFSET+max_file))"

#======= Decidi la LISTA dei blocchi da processare (numeri DEL FILE)
BLOCKS=()

if [[ -n "$SAMPLES_LIST" ]]; then
    # --- modalita' LISTA: blocchi (del file) che contengono i campioni -------
    [[ -f "$SAMPLES_LIST" ]] || { echo "Lista $SAMPLES_LIST non trovata." >&2; exit 1; }
    mapfile -t WANT < <(grep -v '^[[:space:]]*$' "$SAMPLES_LIST")
    mapfile -t BLOCKS < <(
        awk 'NR==FNR{w[$1]=1; next} FNR>1 && ($1 in w){print $2}' \
            <(printf '%s\n' "${WANT[@]}") "$FILE_BLOCK" | sort -nu
    )
    echo "Modalita': --samples ($SAMPLES_LIST) -> blocchi (file) toccati: ${BLOCKS[*]:-nessuno}"

elif [[ -n "$START" && -n "$END" ]]; then
    # --- override manuale (numeri del FILE) ----------------------------------
    mapfile -t BLOCKS < <(seq "$START" "$END")
    echo "Modalita': range manuale (file) $START..$END"

else
    # --- AUTO: TUTTI i blocchi presenti nel file -----------------------------
    mapfile -t BLOCKS < <(awk 'NR>1{print $2}' "$FILE_BLOCK" | sort -nu)
    echo "Modalita': AUTO -> tutti i ${#BLOCKS[@]} blocchi del file"
fi

if [[ ${#BLOCKS[@]} -eq 0 ]]; then
    echo "Nessun blocco da processare."; exit 0
fi

#======= Loop sui blocchi
for BLOCCO in "${BLOCKS[@]}"; do
    DISK_BLOCCO=$(( BLOCCO + OFFSET ))          # numero reale su disco
    echo "============================"
    echo "Blocco file $BLOCCO -> disco Blocco$DISK_BLOCCO"
    echo "============================"
    BLOCK_DIR="$ASSEMBLY_BASE_DIR/Blocco$DISK_BLOCCO"

    if [[ -e "$BLOCK_DIR" ]]; then
        echo "$BLOCK_DIR esiste -> sovrascrivo"
        rm -rf "$BLOCK_DIR"
    fi
    mkdir -p "$BLOCK_DIR"

    # campioni del blocco (uso il numero DEL FILE)
    mapfile -t SAMPLE < <(awk -v B="$BLOCCO" 'NR>1 && $2==B {print $1}' "$FILE_BLOCK")

    R1_FILES=(); R2_FILES=()
    for SA in "${SAMPLE[@]}"; do
        D1="$READS_DIR/${SA}_${R1_PREFIX}"
        D2="$READS_DIR/${SA}_${R2_PREFIX}"
        if [[ -f "$D1" && -f "$D2" ]]; then
            R1_FILES+=("$D1"); R2_FILES+=("$D2")
        else
            echo "  WARN: reads mancanti per $SA (salto il campione)"
        fi
    done

    # guardia: niente reads -> non lasciare una cartella vuota, non far morire set -e
    if [[ ${#R1_FILES[@]} -eq 0 ]]; then
        echo "  Nessuna read valida nel blocco file $BLOCCO (disco $DISK_BLOCCO), rimuovo la cartella e proseguo."
        rmdir "$BLOCK_DIR" 2>/dev/null || true
        continue
    fi

    MERGED_R1="$BLOCK_DIR/R1.fastq.gz"
    MERGED_R2="$BLOCK_DIR/R2.fastq.gz"
    echo "  campioni validi: ${#R1_FILES[@]} (R1) / ${#R2_FILES[@]} (R2)"
    echo "  concateno R1..."; cat "${R1_FILES[@]}" > "$MERGED_R1"
    echo "  concateno R2..."; cat "${R2_FILES[@]}" > "$MERGED_R2"
    echo "  -> $MERGED_R1"
    echo "  -> $MERGED_R2"
done

echo "Fatto. Blocchi file processati: ${BLOCKS[*]}"
echo "       -> su disco: Blocco$((${BLOCKS[0]}+OFFSET)) .. Blocco$((${BLOCKS[-1]}+OFFSET)) (offset=$OFFSET)"
