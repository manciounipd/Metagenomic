#!/usr/bin/env Rscript
#===============================================================================#
# S2 - Clustering dei campioni da matrice Sourmash                              #
#                                                                               #
# Legge la matrice piu' recente (SourmashCluster<date>.csv da S1) e raggruppa   #
# i campioni (TUTTI, oppure solo quelli della lista) in blocchi greedy.         #
#                                                                               #
# I nuovi blocchi hanno numero SEMPRE CRESCENTE: partono dopo il massimo         #
# blocco gia' esistente su disco (cartelle Blocchi/Blocco<N>).                  #
# Un campione puo' ricomparire in blocchi diversi: non importa.                 #
#                                                                               #
# Output (unico file, 3 colonne: campioni  cluster_name  somiglianza_media):    #
#   Cluster_new_<date>.txt   -> i blocchi creati in questo run                  #
#                                                                               #
# Flags:                                                                        #
#   --file-list FILE   campioni target (1 per riga). Se assente = TUTTI         #
#   --mode solo|vicini le due opzioni di analisi della lista:                   #
#                        solo   -> relazioni SOLO tra i campioni della lista    #
#                        vicini -> la lista aggancia anche i vecchi piu' vicini #
#                        (default: solo)                                        #
#   --min N            min campioni per blocco   (default 5)                    #
#   --max N            max campioni per blocco   (default 10)                   #
#   --max-drop X       stop se la similarita' cala > X (default 0.01)                    #
#   --workdir DIR      default /mnt/nfs/home/enrico.mancin/HardBioinfo/Sourmash          #
#   -h | --help                                                                 #
#                                                                               #
# Esempi:                                                                       #
#   Rscript S2.R                                  # tutti i campioni            #
#   Rscript S2.R --file-list readstodo.txt        # solo la lista              #
#   apptainer exec ../../apptainer.library/tidyverse_diffbind.sif \            #
#       Rscript S2.R --file-list readstodo.txt                                 #
#===============================================================================#

suppressMessages(require(tidyverse))

# =========================
# 0. ARG PARSE
# =========================
args <- commandArgs(trailingOnly = TRUE)

LIST     <- ""
MODE     <- "solo"   # solo = lista tra loro | vicini = aggancia anche i vecchi vicini
MIN_C    <- 5
MAX_C    <- 10
MAX_DROP <- 0.01
WORKDIR  <- "/mnt/nfs/home/enrico.mancin/HardBioinfo/Sourmash"

self <- sub("--file=", "", grep("--file=", commandArgs(FALSE), value = TRUE))

i <- 1
while (i <= length(args)) {
  a <- args[i]
  if (a == "--file-list")     { LIST     <- args[i+1]; i <- i + 2 }
  else if (a == "--mode")     { MODE     <- args[i+1]; i <- i + 2 }
  else if (a == "--min")      { MIN_C    <- as.integer(args[i+1]); i <- i + 2 }
  else if (a == "--max")      { MAX_C    <- as.integer(args[i+1]); i <- i + 2 }
  else if (a == "--max-drop") { MAX_DROP <- as.numeric(args[i+1]); i <- i + 2 }
  else if (a == "--workdir")  { WORKDIR  <- args[i+1]; i <- i + 2 }
  else if (a %in% c("-h","--help")) {
    if (length(self) == 1) cat(grep("^#", readLines(self), value = TRUE), sep = "\n")
    quit(status = 0)
  }
  else stop("Opzione sconosciuta: ", a)
}

if (!MODE %in% c("solo","vicini")) stop("--mode deve essere 'solo' o 'vicini'")

setwd(WORKDIR)

# =========================
# 1. LETTURA MATRICE (piu' recente)
# =========================
cat("Leggo la matrice piu' recente...\n")
files <- list.files(pattern = "^SourmashCluster[0-9]{4}-[0-9]{2}-[0-9]{2}\\.csv$")
if (length(files) == 0) stop("Nessun SourmashCluster<date>.csv in ", WORKDIR)
dates <- as.Date(gsub("SourmashCluster|\\.csv", "", files))
ultimo_file <- files[which.max(dates)]
cat("Uso file:", ultimo_file, "\n")

compare_df <- read.csv(ultimo_file, check.names = FALSE)
rownames(compare_df) <- colnames(compare_df)     # matrice quadrata, stesso ordine
compare_mat <- as.matrix(compare_df)
cat("Dimensione matrice:", paste(dim(compare_mat), collapse = " x "), "\n")
cat("Range valori:", paste(round(range(compare_mat, na.rm = TRUE), 4), collapse = " - "), "\n")

# =========================
# 2. CAMPIONI DA CLUSTERIZZARE (tutti | lista)
# =========================
if (LIST != "") {
  if (!file.exists(LIST)) stop("Lista non trovata: ", LIST)
  target <- unique(trimws(readLines(LIST)))
  target <- target[target != ""]
  cat("Campioni nella lista:", length(target), "\n")
  mancanti <- setdiff(target, rownames(compare_mat))
  if (length(mancanti) > 0) {
    cat("ATTENZIONE:", length(mancanti), "campioni della lista NON in matrice (ignorati):\n")
    cat("  ", paste(head(mancanti, 20), collapse = ", "),
        if (length(mancanti) > 20) " ..." else "", "\n", sep = "")
  }
  target <- intersect(target, rownames(compare_mat))
} else {
  target <- rownames(compare_mat)
  cat("Nessuna lista: uso TUTTI i campioni della matrice\n")
}
if (length(target) == 0) stop("Nessun campione da clusterizzare.")
cat("Campioni target validi:", length(target), "\n")

# --- distribuzione similarita' target-vs-target (informativa) ---------------
sub <- compare_mat[target, target, drop = FALSE]
vals <- sub[upper.tri(sub)]; vals <- vals[is.finite(vals)]
if (length(vals) > 0) {
  cat("\n--- Similarita' off-diagonal (target vs target) ---\n")
  print(round(quantile(vals, c(0,.10,.25,.50,.75,.90,.95,1), na.rm = TRUE), 4))
  cat("media:", round(mean(vals), 4), "\n")
  cat("---------------------------------------------------\n")
}

# =========================
# 3. FUNZIONI
# =========================
sim_media_cluster <- function(campioni_cluster, mat) {
  if (length(campioni_cluster) < 2) return(1)
  sm <- mat[campioni_cluster, campioni_cluster, drop = FALSE]
  mean(sm[upper.tri(sm)], na.rm = TRUE)
}

# greedy: OGNI campione finisce in un blocco (blocchi < MIN_C ammessi, non importa)
# greedy generalizzato:
#   seeds = campioni che DEVONO essere piazzati (la lista)
#   pool  = universo di candidati da cui pescare (seeds+eventuali vecchi)
# Costruisce blocchi partendo dai seeds; ogni blocco puo' pescare dal pool.
# Si ferma quando tutti i seeds sono piazzati (i vecchi rimasti non fanno blocco).
greedy_cluster <- function(seeds, pool, mat, min_c, max_c, max_drop) {
  mat <- mat[pool, pool, drop = FALSE]
  seeds_da_piazzare <- seeds
  disponibili <- pool
  clusters <- list()

  while (length(seeds_da_piazzare) > 0) {
    pivot <- seeds_da_piazzare[1]
    cluster_corrente <- pivot
    disponibili <- setdiff(disponibili, pivot)
    sim_corrente <- NA

    while (length(cluster_corrente) < min_c) {
      cand <- disponibili
      if (length(cand) == 0) break
      s <- sapply(cand, function(c) sim_media_cluster(c(cluster_corrente, c), mat))
      nxt <- names(which.max(s))
      cluster_corrente <- c(cluster_corrente, nxt)
      sim_corrente <- sim_media_cluster(cluster_corrente, mat)
      disponibili <- setdiff(disponibili, nxt)
    }
    while (length(cluster_corrente) < max_c) {
      cand <- disponibili
      if (length(cand) == 0) break
      s <- sapply(cand, function(c) sim_media_cluster(c(cluster_corrente, c), mat))
      nxt <- names(which.max(s))
      nuova <- sim_media_cluster(c(cluster_corrente, nxt), mat)
      if (!is.na(sim_corrente) && nuova < (sim_corrente - max_drop)) break
      cluster_corrente <- c(cluster_corrente, nxt)
      sim_corrente <- nuova
      disponibili <- setdiff(disponibili, nxt)
    }

    # i seeds finiti in questo blocco sono piazzati
    seeds_da_piazzare <- setdiff(seeds_da_piazzare, cluster_corrente)

    cat("  Blocco", length(clusters) + 1,
        "- campioni:", length(cluster_corrente),
        "- di cui in lista:", sum(cluster_corrente %in% seeds),
        "- seeds rimasti:", length(seeds_da_piazzare), "\n")
    clusters[[length(clusters) + 1]] <- data.frame(
      campioni          = cluster_corrente,
      cluster_name      = length(clusters) + 1,
      somiglianza_media = sim_corrente,
      in_lista          = cluster_corrente %in% seeds,
      stringsAsFactors  = FALSE
    )
  }
  do.call(rbind, clusters)
}

# =========================
# 4. OFFSET: numero sempre crescente
#    fonte di verita' = ultima cartella Blocchi/Blocco<N> gia' su disco
# =========================
offset <- 0
dirs <- list.dirs("Blocchi", recursive = FALSE, full.names = FALSE)
dirs <- as.integer(gsub("^Blocco", "", dirs[grepl("^Blocco[0-9]+$", dirs)]))
if (length(dirs) > 0) offset <- max(dirs, na.rm = TRUE)
cat("\nUltimo blocco su disco (Blocchi/):", offset, "-> i nuovi partono da", offset + 1, "\n")

# =========================
# 5. CLUSTERING + OUTPUT
# =========================
if (MODE == "solo") {
  cat("\n=== MODE solo: raggruppo i campioni della lista SOLO tra loro ===\n")
  pool <- target
} else {
  cat("\n=== MODE vicini: la lista puo' agganciare anche i vecchi piu' vicini ===\n")
  pool <- rownames(compare_mat)   # tutta la matrice: lista + vecchi
}

new <- greedy_cluster(target, pool, compare_mat, MIN_C, MAX_C, MAX_DROP)
new$cluster_name <- new$cluster_name + offset          # numerazione crescente

out_new <- paste0("Cluster_new_", Sys.Date(), ".txt")
write.table(new, out_new, sep = " ", quote = FALSE, row.names = FALSE)
cat("Scritto:", out_new,
    "(", length(unique(new$cluster_name)), "blocchi,",
    sum(new$in_lista), "campioni in lista,",
    sum(!new$in_lista), "vecchi agganciati )\n")

cat("\nFatto. Nuovi blocchi:", paste(range(new$cluster_name), collapse = "-"), "\n")
