#!/bin/bash
#===============================================================================#
# S4 - Copia le singole reads (CLEAN) dentro i Blocchi gia' creati da S3        #
#                                                                               #
# S3 crea i Blocchi unendo (cat) le reads in R1.fastq.gz/R2.fastq.gz.           #
# S4 aggiunge, DENTRO la stessa cartella Blocco<N>/ (no sottocartelle),         #
# anche le reads SINGOLE per campione (<sample>_CLEAN_R1.fastq.gz, ecc).        #
#                                                                               #
# DA DOVE PARTIRE (auto, se non passi --start-block):                          #
#   scorre i Blocco<N> su disco e trova l'ULTIMO che ha gia' dentro file        #
#   *_CLEAN_R1.fastq.gz (singole, non sottocartelle) -> quello e' l'ultimo      #
#   fatto. Si riparte da li' + 1.                                               #
#   Es: ultimo trovato = Blocco128 -> si parte da Blocco129.                    #
#                                                                               #
# MAPPATURA file -> disco:                                                      #
#   il Cluster_new_<date>.txt parte SEMPRE da blocco 1.                         #
#   blocco file 1 -> Blocco(ultimo_trovato+1), blocco file 2 -> +2, ecc.        #
#   (stessa logica di OFFSET di S3)                                            #
#                                                                               #
# Uso:                                                                          #
#   ./S4.sh Cluster_new_<date>.txt                     # auto-detect da disco  #
#   ./S4.sh Cluster_new_<date>.txt --start-block 128    # forza OFFSET=128     #
#   ./S4.sh Cluster_new_<date>.txt --samples lista.txt  # solo blocchi toccati #
#   ./S4.sh Cluster_new_<date>.txt --dry-run            # preview senza copiare#
#===============================================================================#
set -euo pipefail
cd /mnt/nfs/home/enrico.mancin/HardBioinfo/Sourmash

#======= Directories & prefissi
READS_DIR="/mnt/nfs/home/enrico.mancin/HardBioinfo/clean_reads"
ASSEMBLY_BASE_DIR="/mnt/nfs/home/enrico.mancin/HardBioinfo/Blocchi"
R1_PREFIX="CLEAN_R1.fastq.gz"
R2_PREFIX="CLEAN_R2.fastq.gz"

#======= Parse argomenti
FILE_BLOCK="$(ls -1 Cluster_new_[0-9]*-[0-9]*-[0-9]*.txt 2>/dev/null | sort | tail -1)"
SAMPLES_LIST=""
START_BLOCK_OVERRIDE=""
DRY_RUN=false
POS=()

while [[ $# -gt 0 ]]; do
    case "$1" in
        --samples)     SAMPLES_LIST="$2"; shift 2 ;;
        --start-block) START_BLOCK_OVERRIDE="$2"; shift 2 ;;
        --dry-run)     DRY_RUN=true; shift ;;
        -h|--help)     grep '^#' "$0" | sed 's/^#//'; exit 0 ;;
        *)             POS+=("$1"); shift ;;
    esac
done

[[ ${#POS[@]} -ge 1 ]] && FILE_BLOCK="${POS[0]}"

if [[ -z "$FILE_BLOCK" ]]; then
    echo "Nessun Cluster_new_<date>.txt trovato in $(pwd). Passa il file come 1' argomento." >&2
    exit 1
fi
[[ -f "$FILE_BLOCK" ]] || { echo "Block file $FILE_BLOCK non trovato." >&2; exit 1; }

if [[ "$DRY_RUN" == "true" ]]; then
    echo "[DRY-RUN MODE] Nessuna operazione verra' eseguita"
    echo ""
fi

echo "File blocchi : $FILE_BLOCK"
max_file=$(awk 'NR>1{print $2}' "$FILE_BLOCK" | sort -n | tail -1)
echo "Blocchi nel file : 1..$max_file"

#======= OFFSET
if [[ -n "$START_BLOCK_OVERRIDE" ]]; then
    OFFSET="$START_BLOCK_OVERRIDE"
    echo "OFFSET manuale (--start-block): $OFFSET"
else
    # AUTO: trova su disco l'ULTIMO Blocco che ha gia' *_CLEAN_R1.fastq.gz dentro
    # (file flat, direttamente in Blocco<N>/, non in sottocartelle)
    mapfile -t ALL_DISK < <(
        ls -d "$ASSEMBLY_BASE_DIR"/Blocco* 2>/dev/null \
        | sed 's#.*/Blocco##' | grep -E '^[0-9]+$' | sort -n
    )

    LAST_CLEAN=0
    for N in "${ALL_DISK[@]}"; do
        if ls "$ASSEMBLY_BASE_DIR/Blocco$N"/*_${R1_PREFIX} >/dev/null 2>&1; then
            LAST_CLEAN="$N"
        fi
    done

    OFFSET="$LAST_CLEAN"
    echo "Auto-detect: ultimo Blocco con *_${R1_PREFIX}: Blocco$LAST_CLEAN -> OFFSET=$OFFSET"
fi

echo "Mappatura: blocco file 1..$max_file -> disco Blocco$((OFFSET+1))..Blocco$((OFFSET+max_file))"

#======= Decidi i blocchi (numeri DEL FILE) da processare
BLOCKS=()

if [[ -n "$SAMPLES_LIST" ]]; then
    [[ -f "$SAMPLES_LIST" ]] || { echo "Lista $SAMPLES_LIST non trovata." >&2; exit 1; }
    mapfile -t WANT < <(grep -v '^[[:space:]]*$' "$SAMPLES_LIST")
    mapfile -t BLOCKS < <(
        awk 'NR==FNR{w[$1]=1; next} FNR>1 && ($1 in w){print $2}' \
            <(printf '%s\n' "${WANT[@]}") "$FILE_BLOCK" | sort -nu
    )
    echo "Modalita': --samples ($SAMPLES_LIST) -> blocchi toccati: ${BLOCKS[*]:-nessuno}"
else
    mapfile -t BLOCKS < <(awk 'NR>1{print $2}' "$FILE_BLOCK" | sort -nu)
    echo "Modalita': tutti i ${#BLOCKS[@]} blocchi del file"
fi

if [[ ${#BLOCKS[@]} -eq 0 ]]; then
    echo "Nessun blocco da processare."; exit 0
fi

#======= Loop sui blocchi
for BLOCCO in "${BLOCKS[@]}"; do
    DISK_BLOCCO=$(( BLOCCO + OFFSET ))
    BLOCK_DIR="$ASSEMBLY_BASE_DIR/Blocco$DISK_BLOCCO"

    echo "============================"
    echo "Blocco file $BLOCCO -> disco Blocco$DISK_BLOCCO"
    echo "============================"

    if [[ ! -d "$BLOCK_DIR" ]]; then
        echo "  WARN: $BLOCK_DIR non esiste. Salto."
        continue
    fi

    mapfile -t SAMPLE < <(awk -v B="$BLOCCO" 'NR>1 && $2==B {print $1}' "$FILE_BLOCK")
    echo "  campioni nel blocco: ${#SAMPLE[@]}"

    count_ok=0
    for SA in "${SAMPLE[@]}"; do
        D1="$READS_DIR/${SA}_${R1_PREFIX}"
        D2="$READS_DIR/${SA}_${R2_PREFIX}"

        if [[ -f "$D1" && -f "$D2" ]]; then
            DEST_R1="$BLOCK_DIR/${SA}_${R1_PREFIX}"
            DEST_R2="$BLOCK_DIR/${SA}_${R2_PREFIX}"

            if [[ "$DRY_RUN" == "true" ]]; then
                echo "    [DRY] cp $D1 -> $DEST_R1"
                echo "    [DRY] cp $D2 -> $DEST_R2"
            else
                cp "$D1" "$DEST_R1"
                cp "$D2" "$DEST_R2"
                echo "    $SA -> OK"
            fi
            ((count_ok++)) || true
        else
            echo "    $SA -> WARN: reads mancanti (salto)"
        fi
    done
    echo "  Totale copiati: $count_ok / ${#SAMPLE[@]} campioni"
done

echo ""
[[ "$DRY_RUN" == "true" ]] && echo "[DRY-RUN] Simulazione completata."
echo "Fatto. Blocchi file processati: ${BLOCKS[*]}"
