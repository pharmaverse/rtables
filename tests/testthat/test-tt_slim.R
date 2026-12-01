slim_test_tables <- function() {
  adsl <- ex_adsl
  adae <- ex_adae

  basic <- basic_table() |>
    split_cols_by("ARM") |>
    analyze("AGE") |>
    build_table(adsl)

  nested <- basic_table(title = "Title", subtitles = "Subtitle", main_footer = "Footer", show_colcounts = TRUE) |>
    split_cols_by("ARM") |>
    split_cols_by("SEX", split_fun = keep_split_levels(c("F", "M"))) |>
    add_overall_col("All") |>
    split_rows_by("STRATA1", label_pos = "visible", section_div = " ") |>
    summarize_row_groups() |>
    split_rows_by("RACE", split_fun = drop_split_levels) |>
    analyze(c("AGE", "BMRKR1")) |>
    build_table(adsl)

  ae <- basic_table() |>
    split_cols_by("ARM") |>
    split_rows_by("AEBODSYS", split_fun = drop_split_levels, child_labels = "visible") |>
    summarize_row_groups() |>
    analyze("AEDECOD", afun = function(x) {
      tab <- table(droplevels(x))
      in_rows(.list = as.list(as.numeric(tab)), .names = names(tab))
    }) |>
    build_table(adae)

  pruned <- prune_table(ae)
  sorted <- sort_at_path(ae, "AEBODSYS", scorefun = cont_n_allcols)

  with_fnote <- basic
  fnotes_at_path(with_fnote, rowpath = row_paths(with_fnote)[[1]]) <- "a row footnote"

  manual <- rtable(
    header = c("A", "B"),
    rrow("row 1", 1, 2),
    rrow("row 2", 3, 4)
  )

  list(
    basic = basic, nested = nested, ae = ae, pruned = pruned, sorted = sorted,
    with_fnote = with_fnote, manual = manual, rbound = rbind(basic, basic)
  )
}

testthat::test_that("tt_rehydrate(tt_slim(tt)) is identical to tt", {
  for (nm in names(tbls <- slim_test_tables())) {
    tt <- tbls[[nm]]
    testthat::expect_identical(tt_rehydrate(tt_slim(tt)), tt, info = nm)
  }
})

testthat::test_that("a slimmed table survives serialization like the original does", {
  for (nm in names(tbls <- slim_test_tables())) {
    tt <- tbls[[nm]]
    plain <- unserialize(serialize(tt, NULL))
    restored <- tt_rehydrate(unserialize(serialize(tt_slim(tt), NULL)))
    testthat::expect_identical(toString(restored), toString(plain), info = nm)
    testthat::expect_identical(matrix_form(restored)$strings, matrix_form(plain)$strings, info = nm)
    testthat::expect_identical(row_paths(restored), row_paths(plain), info = nm)
    testthat::expect_identical(as_result_df(restored), as_result_df(plain), info = nm)
  }
})

testthat::test_that("tt_slim reduces the serialized size of tables with many rows and columns", {
  tt <- slim_test_tables()$nested
  full <- length(serialize(tt, NULL))
  slim <- length(serialize(tt_slim(tt), NULL))
  testthat::expect_lt(slim, full / 10)
})

testthat::test_that("tt_slim stores each distinct function-valued cell format once", {
  fmt <- function(x, ...) sprintf("%.2f", x)
  tt <- basic_table() |>
    split_cols_by("ARM") |>
    split_rows_by("STRATA1") |>
    analyze("AGE", afun = function(x) in_rows(mean = mean(x), .formats = list(mean = fmt))) |>
    build_table(ex_adsl)

  slim <- tt_slim(tt)
  testthat::expect_length(attr(slim, "rtables_slim_formats"), 1L)
  testthat::expect_lt(length(serialize(slim, NULL)), length(serialize(tt, NULL)))
  testthat::expect_identical(tt_rehydrate(slim), tt)
  testthat::expect_identical(toString(tt_rehydrate(slim)), toString(tt))
})

testthat::test_that("tt_slim and tt_rehydrate are idempotent and pass through regular tables", {
  tt <- slim_test_tables()$nested
  slim <- tt_slim(tt)
  testthat::expect_identical(tt_slim(slim), slim)
  testthat::expect_identical(tt_rehydrate(tt), tt)
  testthat::expect_null(attr(tt_rehydrate(slim), "rtables_slim"))
  testthat::expect_null(attr(tt_rehydrate(slim), "rtables_slim_formats"))
})

testthat::test_that("tt_slim and tt_rehydrate reject non-table input", {
  testthat::expect_error(tt_slim(data.frame(x = 1)))
  testthat::expect_error(tt_rehydrate(list()))
})

testthat::test_that("tt_slim also compacts column information that differs from the table's own", {
  # Tables built from separately created layouts carry column information that is equivalent
  # but not identical() (their split functions are different closures); rbind() keeps each one.
  make_lyt <- function(var) {
    basic_table() |>
      split_cols_by("ARM", split_fun = keep_split_levels(c("A: Drug X", "B: Placebo", "C: Combination"))) |>
      split_rows_by("STRATA1") |>
      analyze(var)
  }
  tt <- rbind(build_table(make_lyt("AGE"), ex_adsl), build_table(make_lyt("BMRKR1"), ex_adsl))
  testthat::expect_false(identical(col_info(tree_children(tt)[[2]]), col_info(tt)))

  slim <- tt_slim(tt)
  testthat::expect_identical(tt_rehydrate(slim), tt)
  testthat::expect_lt(length(serialize(slim, NULL)), length(serialize(tt, NULL)) / 3)
})
