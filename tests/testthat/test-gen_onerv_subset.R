## gen_onerv() subsets only the analysis column when the analysis function takes `x`.
## The `x` an afun receives must be the same as before: compare an x-afun with the equivalent
## df-afun (which still gets every column) on several layouts, data.frame and tibble.

describe_x <- function(x) {
  in_rows(
    .list = list(
      n = length(x),
      cls = paste(class(x), collapse = "/"),
      lbl = if (is.null(attr(x, "label"))) "" else attr(x, "label"),
      lev = if (is.factor(x)) paste(levels(x), collapse = "|") else "",
      val = paste(utils::head(as.character(x), 3), collapse = ",")
    ),
    .formats = rep("xx", 5)
  )
}

x_afun <- function(x, ...) describe_x(x)
df_afun <- function(var) function(df, ...) describe_x(df[[var]])

check_same <- function(lyt_fun, var, df, ...) {
  tx <- build_table(lyt_fun(analyze(basic_table(), var, afun = x_afun, ...)), df)
  tdf <- build_table(lyt_fun(analyze(basic_table(), var, afun = df_afun(var), ...)), df)
  expect_identical(matrix_form(tx)$strings, matrix_form(tdf)$strings)
}

dat <- ex_adsl
attr(dat$AGE, "label") <- "Age (years)"
dat$SEX[c(1, 5, 9)] <- NA
lyts <- list(
  plain = function(l) l,
  cols = function(l) split_cols_by(l, "ARM"),
  rows_cols = function(l) split_rows_by(split_cols_by(l, "ARM"), "STRATA1"),
  nested_cols = function(l) split_cols_by(split_cols_by(l, "ARM"), "SEX")
)

testthat::test_that("x-taking afuns get the same x (data.frame)", {
  for (lf in lyts) {
    check_same(lf, "AGE", dat)
    check_same(lf, "SEX", dat)
    check_same(lf, "SEX", dat, inclNAs = TRUE)
  }
})

testthat::test_that("x-taking afuns get the same x (tibble)", {
  skip_if_not_installed("tibble")
  tb <- tibble::as_tibble(dat)
  for (lf in lyts) {
    check_same(lf, "AGE", tb)
    check_same(lf, "SEX", tb, inclNAs = TRUE)
  }
})

testthat::test_that("tables with ref_group, .alt_df, .spl_context and analyze_colvars are unchanged", {
  lyt_ref <- basic_table() |>
    split_cols_by("ARM", ref_group = "B: Placebo") |>
    analyze("AGE", afun = function(x, .ref_group, .in_ref_col) {
      in_rows(diff = if (.in_ref_col) 0 else mean(x) - mean(.ref_group), .formats = "xx.xx")
    })
  expect_silent(tt <- build_table(lyt_ref, dat))
  expect_identical(nrow(tt), 1L)

  lyt_alt <- basic_table() |>
    split_cols_by("ARM") |>
    analyze("AGE", afun = function(x, .alt_df) in_rows(n = length(x), alt = nrow(.alt_df), .formats = c("xx", "xx")))
  tt_alt <- build_table(lyt_alt, dat, alt_counts_df = dat)
  tt_alt_x <- build_table(
    basic_table() |>
      split_cols_by("ARM") |>
      analyze("AGE", afun = function(df, .alt_df) in_rows(n = nrow(df), alt = nrow(.alt_df), .formats = c("xx", "xx"))),
    dat,
    alt_counts_df = dat
  )
  expect_identical(matrix_form(tt_alt)$strings, matrix_form(tt_alt_x)$strings)

  lyt_ctx <- basic_table() |>
    split_cols_by("ARM") |>
    split_rows_by("SEX") |>
    analyze("AGE", afun = function(x, .spl_context) {
      in_rows(n = length(x), sub = sum(.spl_context$cur_col_subset[[1]]), .formats = c("xx", "xx"))
    })
  expect_silent(build_table(lyt_ctx, dat))
})
