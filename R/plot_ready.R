# Run from the repository root after R/prepare_ready.R.
# Usage: Rscript R/plot_ready.R [OUTPUT_PNG]
args <- commandArgs(trailingOnly = TRUE)
if (length(args) > 1L) stop("Usage: Rscript R/plot_ready.R [OUTPUT_PNG]")
destination <- if (length(args)) args[1L] else "docs/figures/ready_preprocessing.png"
root <- file.path("data", "processed", "ready")
tables <- c("brfss", "mendeley", "pima", "common")
data <- setNames(lapply(tables, function(name) {
  read.csv(file.path(root, paste0(name, "_ready.csv")), na.strings = "NA")
}), tables)
labels <- c("BRFSS", "DiaBD", "Pima", "Common")
train <- vapply(data, function(x) sum(x$split == "train"), integer(1))
sizes <- vapply(data, nrow, integer(1))
positive <- sapply(data, function(x) c(mean(x$diabetes), mean(x$diabetes[x$split == "train"]),
                                     mean(x$diabetes[x$split == "test"])))
pima_fields <- c("insulin_2h", "skin_thickness", "diastolic_bp", "bmi", "glucose_ogtt")
missing_labels <- c("Pima insulin", "Pima skin thickness", "Pima diastolic BP",
                    "Pima BMI", "Pima glucose", "DiaBD BMI", "DiaBD glucose", "Common BMI")
missing_n <- c(colSums(is.na(data$pima[pima_fields])),
               sum(is.na(data$mendeley$bmi)), sum(is.na(data$mendeley$glucose)), sum(is.na(data$common$bmi)))
missing_total <- rep(sizes[c("pima", "mendeley", "common")], c(5L, 2L, 1L))
missing <- 100 * missing_n / missing_total

dir.create(dirname(destination), recursive = TRUE, showWarnings = FALSE)
png(destination, width = 1600, height = 1090, res = 140, type = "cairo")
layout(matrix(c(1, 2, 3, 3), nrow = 2, byrow = TRUE), heights = c(1, 1.15))
par(oma = c(0, 0, 3.1, 0), fg = "#243846", col.axis = "#243846",
    col.lab = "#243846", col.main = "#17374C", family = "sans")
blue <- "#227D9B"
pale <- "#BBDCE6"
orange <- "#DC7633"

par(mar = c(4.4, 6.1, 3, 1.2))
# Stack train/test for each file and label the observed row counts.
fractions <- rbind(train / sizes, (sizes - train) / sizes)[, length(labels):1L, drop = FALSE]
at <- barplot(fractions, col = c(blue, pale), border = NA, horiz = TRUE,
              xlim = c(0, 1), axes = FALSE, names.arg = rev(labels), las = 1,
              main = "Train and test row counts", cex.names = 0.86)
text(0.35, at, format(rev(train), big.mark = ","), col = "white", cex = 0.86)
text(0.85, at, format(rev(sizes - train), big.mark = ","), col = "#17374C", cex = 0.86)
# 범례 색 상자는 pch = 15(채운 사각형)로 그린다. fill·border 인자는 R 버전에 따라 이름이 겹쳐 오류가 날 수 있다
legend("bottom", inset = c(0, -0.29), xpd = NA, horiz = TRUE, legend = c("Train", "Test"),
       pch = 15, col = c(blue, pale), pt.cex = 1.8, bty = "n", cex = 0.85)

par(mar = c(4.4, 4.5, 3, 1.15))
at <- barplot(100 * positive, beside = TRUE, col = c("#2C5570", blue, orange), border = NA,
              ylim = c(0, 44), axes = FALSE, names.arg = labels, main = "Diabetes positive rate",
              cex.names = 0.82)
axis(2, at = seq(0, 40, 10), labels = paste0(seq(0, 40, 10), "%"), las = 1, cex.axis = 0.75)
abline(h = 0, col = "#A3B6C2")
text(colMeans(at), 100 * apply(positive, 2, max) + 3, sprintf("%.2f%%", 100 * positive[1, ]), cex = 0.81)
legend("bottom", inset = c(0, -0.3), xpd = NA, horiz = TRUE, legend = c("All", "Train", "Test"),
       pch = 15, col = c("#2C5570", blue, orange), pt.cex = 1.8, bty = "n", cex = 0.85)

par(mar = c(4.05, 10, 3, 2.3))
at <- barplot(rev(missing), horiz = TRUE, col = ifelse(rev(missing) >= 30, orange, blue),
              names.arg = rev(missing_labels), las = 1, xlim = c(0, 61), axes = FALSE,
              main = "Missing values retained in the analysis files", border = NA, cex.names = 0.82)
axis(1, at = seq(0, 60, 10), labels = paste0(seq(0, 60, 10), "%"), cex.axis = 0.8)
abline(v = 30, lty = 2, col = "#9A7354")
text(rev(missing) + 0.6, at, sprintf("%.2f%%  (%s rows)", rev(missing), rev(missing_n)),
     pos = 4, offset = 0.13, cex = 0.8, xpd = NA)
mtext("Dashed line: Pima review threshold (30%). BRFSS has no missing values in this export.",
      side = 1, line = 2.6, cex = 0.78, col = "#526774")
mtext("Diabetes preprocessing and split checks", side = 3, outer = TRUE,
      line = 0.8, font = 2, cex = 1.5, col = "#17374C")
invisible(dev.off())
