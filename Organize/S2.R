library(readxl)
library(dplyr)
library(tidyr)
library(data.table)

rclone_bin <- "/usr/bin/rclone" #Sys.which("rclone")
if (rclone_bin == "") {
  for (p in c("/usr/bin/rclone", "/usr/local/bin/rclone",
              "~/go/bin/rclone", "~/.local/bin/rclone")) {
    if (file.exists(path.expand(p))) { rclone_bin <- p; break }
  }
}
if (rclone_bin == "") stop("rclone non trovato.")

rclone_copy <- function(source, dest) {
  ret <- system(sprintf("%s copy %s %s --progress", rclone_bin, source, dest))
  if (ret != 0) stop("rclone fallito.")
}

# ---- Step 1: plate layout ----

process_lab_data <- function(
  rclone_source = "Mancio:Microboost/LabData",
  local_dir     = ".",
  excel_file    = "Microboost_sample_processing.xlsx",
  sheet_number  = "plates scheme"   # era 2, ora punta al foglio giusto per nome
) {

  rclone_copy(rclone_source, local_dir)
  data   <- read_excel(file.path(local_dir, excel_file), sheet = sheet_number, col_names = FALSE)
  starts <- which(data[, 1] == "a")

  all_all <- list()
  for (i in seq_along(starts)) {
    block <- data[starts[i]:(starts[i] + 7), ]
    dove  <- which(block[1, ] == "a")
    if (length(dove) != 2) {
      warning(sprintf("Block %d: %d anchor(s) — skipping.", i, length(dove)))
      next
    }
    read_plate <- function(col) {
      m <- as.data.frame(block[, col:(col + 12)])
      row.names(m) <- m[, 1]; colnames(m) <- as.character(0:12)
      pivot_longer(m, cols = -"0", names_to = "column", values_to = "value")
    }
    merged          <- merge(read_plate(dove[1]), read_plate(dove[2]), by = c("0", "column"))
    merged$value.x  <- gsub("\\.0$", "", merged$value.x)
    merged$nPiastra <- i
    names(merged)   <- c("riga", "colonna", "nPROV", "DiBio", "nPiastra")
    all_all[[i]]    <- merged
  }
  do.call(rbind, all_all)
}

# ---- Step 2: sequencing run list ----

process_lab_data2 <- function(
  rclone_source = "Mancio:Microboost/LabData",
  local_dir     = ".",
  excel_file    = "RCraw_reads_list.xlsx",
  sheet_number  = 1
) {
  rclone_copy(rclone_source, local_dir)
  read_excel(file.path(local_dir, excel_file), sheet = sheet_number, col_names = TRUE)
}

# ---- Main ----

correspondence <- process_lab_data() %>%
  mutate(nPROV = ifelse(is.na(nPROV) & !is.na(DiBio), "Coli", nPROV))

seq_runs <- process_lab_data2()

ok <- merge(
  correspondence[, c("nPROV", "DiBio", "nPiastra")],
  seq_runs[, c("sample_fixed", "run", "PIASTRA","path")],
  by.x  = c("DiBio", "nPiastra"),
  by.y  = c("sample_fixed", "PIASTRA"),
  all.y = TRUE)

print(ok)
if (nrow(ok) != nrow(seq_runs))
  warning(sprintf("Row mismatch: %d vs %d", nrow(ok), nrow(seq_runs)))

unmatched <- filter(ok, is.na(nPROV))$DiBio
if (length(unmatched) > 0) stop("Unmatched DiBio: ", paste(unmatched, collapse = ", "))

#fwrite(ok, "~/HardBioinfo/Traccito/lab_seq_merged.csv")
message(sprintf("Done: %d rows, %d nPROV groups.", nrow(ok), n_distinct(ok$nPROV)))

fwrite(ok, "~/HardBioinfo/lab_seq_merged.tsv", sep = "\t")

system(sprintf("/usr/bin/rclone copy %s Mancio:Microboost/LabData/ --progress",
               path.expand("~/HardBioinfo/lab_seq_merged.tsv")))
