#!/bin/bash
data=$(date +"%d-%m-%Y")

printf "mostra le cartelle"
rclone lsd Mancio:Mancin  --drive-shared-with-me


cd ~/../../../bck/man-agri09/bck00/MicroboostRaw/
printf "scarica..."

rclone copy Mancio:Mancin .  --drive-shared-with-me --progress  #> dowload.log 2>&1 &


mkdir -p ~/HardBioinfo/Tracciato_${data}
