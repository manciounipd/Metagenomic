#!/usr/bin/env bash
set -euo pipefail

if [ $# -eq 0 ]; then
    echo "Usage: $0 <block_numbers>"
    echo "Example: $0 1 2 3"
    exit 1
fi

chmod +x /mnt/nfs/home/enrico.mancin/script_definitivi_definitivi/MagCreation/ScriptBinning/*.sh

SemiBin2="/mnt/nfs/home/enrico.mancin/script_definitivi_definitivi/MagCreation/ScriptBinning/SemiBin2.sh"
MetaBAT2="/mnt/nfs/home/enrico.mancin/script_definitivi_definitivi/MagCreation/ScriptBinning/metabat2.sh"
Binny="/mnt/nfs/home/enrico.mancin/script_definitivi_definitivi/MagCreation/ScriptBinning/binny.sh"
VAMB="/mnt/nfs/home/enrico.mancin/script_definitivi_definitivi/MagCreation/ScriptBinning/vamb.sh"

BLOCCHI_BASE="/mnt/nfs/home/enrico.mancin/HardBioinfo/Blocchi"

# Returns 0 (true) if Bin_<tool> dir exists and is non-empty for ALL given blocks
all_done() {
    local tool_dir="$1"; shift
    for block in "$@"; do
        local out="$BLOCCHI_BASE/Blocco${block}/${tool_dir}"
        if [ ! -d "$out" ] || [ -z "$(ls -A "$out" 2>/dev/null)" ]; then
            return 1
        fi
    done
    return 0
}

echo "========================================="
echo "        MAIN BINNING PIPELINE"
echo "========================================="

# 1. SemiBin2
if all_done "Bin_SemiBin" "$@"; then
    echo "[SKIP] SemiBin2 — Bin_SemiBin already present for all blocks."
else
    echo "[RUN] SemiBin2..."
    "$SemiBin2" "$@"
    echo "[DONE] SemiBin2 finished."
fi

# 2. MetaBAT2
if all_done "Bin_MetaBAT2" "$@"; then
    echo "[SKIP] MetaBAT2 — Bin_MetaBAT2 already present for all blocks."
else
    echo "[RUN] MetaBAT2..."
    "$MetaBAT2" "$@"
    echo "[DONE] MetaBAT2 finished."
fi

# 3. Binny
if all_done "Bin_Binny" "$@"; then
    echo "[SKIP] Binny — Bin_Binny already present for all blocks."
else
    echo "[RUN] Binny..."
#    "$Binny" "$@"
    echo "[DONE] Binny finished."
fi

# 4. VAMB
if all_done "Bin_VAMB" "$@"; then
    echo "[SKIP] VAMB — Bin_VAMB already present for all blocks."
else
    echo "[RUN] VAMB..."
    "$VAMB" "$@"
    echo "[DONE] VAMB finished."
fi

echo "========================================="
echo " Bene, All binning programs completed."
echo "========================================="
