# data-raw/build_data.r
# Einlesen der XLSX-Dateien schuljahrübergreifend, Zwischenspeichern als csv/rds

devtools::load_all(".")
library(dplyr)
library(purrr)
library(readr)

# ---- Optionen ---------------------------------------------------------------
skip_existing    <- TRUE    # Jahre überspringen, wenn Jahres-Aggregat existiert
copy_inbox       <- TRUE    # inbox/2026 -> data-raw/2026_27 kopieren
overwrite_copy   <- FALSE   # bereits kopierte Dateien überschreiben?
run_bind         <- TRUE    # Schuljahre verbinden und als .rda speichern
run_inspection   <- TRUE

inbox_dir   <- "~/cloud-erfurt/EWF-bekigeki/Rohdaten-2026/bekicheck-20260915/inbox/done/"
new_year    <- "2026_27"
path        <- "data-raw"   # ggf. system.file("data-raw", package = "bekihist")

school_years <- 2017:2026
school_years <- paste0(school_years, "_", sprintf("%02d", (school_years + 1) %% 100))

# ---- 0) Inbox -> data-raw/2026_27 kopieren -----------------------------------
if (copy_inbox) {
  target_dir <- file.path(path, new_year)
  dir.create(target_dir, recursive = TRUE, showWarnings = FALSE)

  files <- list.files(inbox_dir, full.names = TRUE, recursive = TRUE,
                      all.files = FALSE, no.. = TRUE)
  files <- files[!dir.exists(files)]

  if (length(files) == 0) {
    message("Keine Dateien in ", inbox_dir, " gefunden.")
  } else {
    # Unterordnerstruktur beibehalten
    rel  <- sub(paste0("^", normalizePath(inbox_dir, winslash = "/"), "/?"), "",
                normalizePath(files, winslash = "/"))
    dest <- file.path(target_dir, rel)
    walk(unique(dirname(dest)), dir.create, recursive = TRUE, showWarnings = FALSE)
    ok <- file.copy(files, dest, overwrite = overwrite_copy)
    message(sum(ok), " von ", length(files), " Dateien nach ", target_dir, " kopiert.")
  }
}

# ---- 1) Pro Schuljahr einlesen -----------------------------------------------
year_done <- function(sy) {
  # Aggregat z. B. data-raw/2025_26.csv oder data-raw/2025_26/2025_26.csv
  any(file.exists(
    file.path(path, paste0(sy, ".csv")),
    file.path(path, sy, paste0(sy, ".csv"))
  ))
}

years_to_process <- if (skip_existing) {
                      keep <- !map_lgl(school_years, year_done)
                      if (any(!keep)) message("Übersprungen (Aggregat existiert): ",
                                              paste(school_years[!keep], collapse = ", "))
                      school_years[keep]
                    } else school_years

# Das neue Jahr nur verarbeiten, wenn der Ordner existiert
years_to_process <- years_to_process[dir.exists(file.path(path, years_to_process))]

for (school_year in years_to_process) {
  message("Lese ", school_year, " ...")
  read_school_year_xlsx(base_path = path, school_year = school_year)
}

# ---- 2) Schuljahre verbinden -------------------------------------------------
if (run_bind) {
  search_cols <- c(
    "Geschlecht", "Geburtsdatum_XLSX", "Geburtsdatum_Tag", "Geburtsdatum_Monat",
    "Geburtsdatum_Jahr", "Groesse_cm", "Masse_kg", "Schulsport_AG",
    "Vereinsmitglied", "Verein_1", "Verein_2", "Verein_3", "Verein_Woche",
    "S20_s", "BPT_m", "SLJ_cm", "OLB_s", "Star_s", "Run_m_1",
    "Run_54_m_Runden", "Run_Pylonen", "Run_m_2", "Anmerkungen"
  )

  # Nur Zeilen behalten, in denen mindestens eine search_col einen gültigen
  # Wert (kein Missing-Code) enthält.
  suf <- bind_school_years(
    base_path        = path,
    school_years     = school_years,
    file_name_prefix = "beki_scientific_use_file",
    search_cols      = search_cols,
    missing_codes    = c("--wählen--", "")
  )

  print(head(suf))

  beki_scientific_use_file <- suf$all_values_relevant
  dir.create("data", showWarnings = FALSE)
  save(beki_scientific_use_file, file = "data/beki_scientific_use_file.rda")
  devtools::document()

  # Temp-Ordner (Deduplizierung) löschen
  unlink(file.path(path, "tmp"), recursive = TRUE)
}

# ---- 3) Inspektion -----------------------------------------------------------
if (run_bind && run_inspection) {
  df <- suf$all_values_relevant

  print(count(df, School_year))
  print(colnames(df))
  dplyr::glimpse(df)

  # Falsche Merges
  df |>
    filter(Nr.x != Nr.y) |>
    select(Erhebungswelle, XLSX_Dateiname, Nr.x, Nr.y) |>
    print(n = Inf)

  # Eindeutige Kind-Nr. je Klasse
  df |>
    count(School_year, Schulnummer, Klassenname, Nr.x) |>
    filter(n > 1) |>
    print(n = Inf)
}
