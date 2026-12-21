context("value formatting")

test_that("sprintf_format works correctly", {
  myfun <- sprintf_format("hi there %1.4f")

  lyt <- basic_table() |>
    split_cols_by("Species") |>
    analyze("Sepal.Width", afun = mean, format = myfun)

  tbl <- build_table(lyt, iris)

  matform <- matrix_form(tbl)

  expect_identical(
    matform$strings[2, ],
    c(
      "mean", "hi there 3.4280",
      myfun(2.77),
      myfun(mean(subset(iris, Species == "virginica")$Sepal.Width))
    )
  )
})



test_that("table_shell works", {
  tbl <- rtable(c("A", "B"),
    rrow("Hiya",
      rcell(c(2, .2),
        format = "xx (xx.x%)"
      ),
      rcell(c(.1, .2)),
      format = "xx.x - xx.x"
    ),
    rrow("bye", 5.2345, 17.2),
    format = "xx.xx"
  )


  tblsh <- rtable(
    c("A", "B"),
    rrow("Hiya", "xx (xx.x%)", "xx.x - xx.x"),
    rrow("bye", "xx.xx", "xx.xx")
  )

  expect_identical(
    toString(tblsh),
    paste0(capture_output(table_shell(tbl)), "\n")
  )

  tbl2 <- rtable(c("A", "B"),
    rrow("Hiya",
      rcell(c(2, .2),
        format = function(x, ...) paste0(x)
      ),
      rcell(c(.1, .2)),
      format = "xx.x - xx.x"
    ),
    rrow("bye", 5.2345, 17.2),
    format = "xx.xx"
  )

  tbl2sh <- rtable(
    c("A", "B"),
    rrow("Hiya", "<fnc>", "xx.x - xx.x"),
    rrow("bye", "xx.xx", "xx.xx")
  )

  expect_identical(
    toString(tbl2sh),
    paste0(capture_output(table_shell(tbl2)), "\n")
  )
})

test_that("rcell format_na_str functionality works", {
  expect_identical(
    format_rcell(rcell(NA_real_,
      format = "xx.xx",
      format_na_str = "hiya"
    )),
    "hiya"
  )

  ## default still works
  expect_identical(
    format_rcell(rcell(NA_real_, format = "xx.x")),
    "NA"
  )

  irs <- in_rows(
    val1 = NA_real_, val2 = NA_integer_,
    .formats = list(val1 = "xx.x", val2 = "xx.x"),
    .format_na_strs = list(val1 = "hiya", val2 = "lowdown")
  )
})

test_that("format_na_str functionality works in get_formatted_cells (i.e. printing) and make_afun", {
  DM2 <- subset(DM, COUNTRY %in% c("USA", "CAN", "CHN"))
  DM2$AGE <- NA
  DM2$AGE[1] <- 1

  s_summary <- function(x) {
    stopifnot(is.numeric(x))

    list(
      n = sum(!is.na(x)),
      mean = mean(x),
      min_max = range(x)
    )
  }

  a_summary <- make_afun(
    fun = s_summary,
    .formats = c(n = "xx", mean = "xx.xx", min_max = "xx.xx - xx.xx"),
    .labels = c(n = "n", mean = "Mean", min_max = "min - max")
  )

  a_summary3 <- make_afun(a_summary,
    .formats = c(mean = "xx.xxx"),
    .format_na_strs = c(mean = "Ridiculous")
  )

  l <- basic_table() |>
    split_cols_by("ARM") |>
    split_rows_by("COUNTRY", split_fun = drop_split_levels) |>
    summarize_row_groups(label_fstr = "%s (n)") |>
    analyze("AGE", afun = a_summary3, format = "xx.xx")

  tbl <- suppressWarnings(build_table(l, DM2))
  tbl
  expect_identical(
    get_formatted_cells(tbl)[3, 1, drop = TRUE],
    "Ridiculous"
  )
})

test_that("format and na_str inheritance", {
  skip_if_not_installed("dplyr")
  require(dplyr, quietly = TRUE)

  # Test data
  DM2 <- DM |>
    filter(ARM != levels(DM$ARM)[3]) |>
    mutate(ARM = as.factor(as.character(ARM)))
  DM2$AGE[1] <- NA # Adding one NA

  # Manually building the table
  weird_afun <- function(x, ...) {
    in_rows(
      cell_fmt = rcell(mean(x, na.rm = TRUE), format = "xx.x"),
      no_cell_fmt = rcell(median(x, na.rm = TRUE)),
      no_cell_na_str = rcell(NA, format = "xx.x"),
      cell_na_str_no_cell_fmt = rcell(NA, format_na_str = "what"),
      cell_fmt_range = rcell(range(x, na.rm = TRUE), format = "xx.x - xx.x"),
      cell_na_str_range = rcell(c(NA, 2), format = "xx.x - xx.x", format_na_str = "bah"),
      no_cell_na_str_no_cell_fmt_range = rcell(c(NA, 2), format = "xx.x - xx.x")
    )
  }

  # Main builder
  tbl <- basic_table() |>
    split_cols_by("ARM") |>
    analyze("AGE", weird_afun, format = "xx.xx", na_str = "lol") |>
    build_table(DM2)

  # Get the ASCII table
  result <- get_formatted_cells(tbl) # Main function

  skip_if_not_installed("dplyr")
  require(dplyr, quietly = TRUE)

  # Expected data-set is built with dplyr
  expected <- DM2 |>
    dplyr::group_by(ARM) |>
    summarise(
      m_age = format_value(mean(AGE, na.rm = TRUE), format = "xx.x"),
      me_age = format_value(median(AGE, na.rm = TRUE), format = "xx.xx"),
      m_range = paste(sapply(range(AGE, na.rm = TRUE), format_value, format = "xx.x"), collapse = " - ")
    ) |>
    mutate(b = "lol", c = "what", d = "bah - 2.0", e = "lol - 2.0") |>
    select(m_age, me_age, b, c, m_range, d, e) |>
    mutate_all(as.character) |>
    t() |>
    as.matrix()
  dimnames(expected) <- NULL # Fixing attributes

  # Check if it preserves the format and na_str replacements
  expect_identical(result, expected)

  # Get the ASCII table of formats (shell)
  result <- get_formatted_cells(tbl, shell = TRUE) # Main function

  # Expected ASCII table (manual insertion)
  one_col <- c("xx.x", "xx.xx", "xx.x", "xx.xx", "xx.x - xx.x", "xx.x - xx.x", "xx.x - xx.x")
  expected <- cbind(one_col, one_col)
  dimnames(expected) <- NULL # Fixing attributes

  # Check if it preserves the shell format
  expect_identical(result, expected)
})


test_that("sas-style formatting works", {
  dumbafun <- function(x) rcell(0.845, format = "xx.xx")
  lyt <- basic_table() |>
    analyze("AGE", dumbafun)

  tbl <- build_table(lyt, DM)
  str1 <- toString(tbl)
  str2 <- toString(tbl, round_type = "sas")
  expect_true(grepl("0.84", str1, fixed = TRUE))
  expect_true(grepl("0.85", str2, fixed = TRUE))
})

test_that("vectorised cell formatting in matrix_form gives the same result as format_rcell", {
  labs <- unlist(list_valid_format_labels(), use.names = FALSE)
  vals <- list(
    "1" = list(0, 0.125, -0.125, 2.5, -2.5, 0.0005, 999.95, 1e5, 1e-5, NA, NaN, Inf, -Inf, 5L, 100000L, NULL),
    "2" = list(c(1, 0.5), c(2.5, 0.0125), c(0, NaN), c(NA, NA), c(NA, 0.25), c(5, NA), c(Inf, -Inf), c(100000L, 3L)),
    "3" = list(c(1.25, 0.5, 2.5), c(NA, 1, 2), c(NA, NA, NA))
  )
  nchar_fmt <- function(f) {
    if (f %in% list_valid_format_labels()[["1d"]]) "1" else if (f %in% list_valid_format_labels()[["2d"]]) "2" else "3"
  }
  rows <- lapply(labs, function(f) {
    vs <- vals[[nchar_fmt(f)]]
    do.call(rrow, c(
      list(f),
      lapply(vs, rcell, format = f),
      list(rcell(vs[[2]], format = f, format_na_str = "NE"), rcell(NA, format = f, format_na_str = NA_character_))
    ))
  })
  ## rows of different lengths: one table per format label
  for (i in seq_along(rows)) {
    for (rt in valid_round_type) {
      tbl <- rtable(header = as.character(seq_len(ncol(rows[[i]]))), rows[[i]], round_type = rt)
      mf <- matrix_form(tbl)
      mf_ref <- withr::with_options(list(rtables.vectorised_formatting = FALSE), matrix_form(tbl))
      expect_identical(mf, mf_ref)
    }
  }

  ## inherited row formats and na_str, spans, format functions, a row with its own round type
  tbl <- rtable(
    header = c("a", "b", "c"),
    rrow("r1", 1.25, 2.5, 3.75, format = "xx.x"),
    rrow("r2", NA, 2, rcell(NA, format_na_str = "-"), format = "xx.xx"),
    rrow("label only"),
    rrow("r3", rcell(c(3, 0.5), colspan = 2L, format = "xx (xx.x%)"), 0.125),
    rrow("r4", rcell(1.5, format = function(x, ...) "a\nb"), rcell(c(1, 2)), rcell(2.5, format = "xx.x"))
  )
  tbl@children[[1]]@round_type <- "sas"
  expect_identical(
    matrix_form(tbl, indent_rownames = TRUE),
    withr::with_options(list(rtables.vectorised_formatting = FALSE), matrix_form(tbl, indent_rownames = TRUE))
  )
})

test_that("make_row_df and matrix_form with the formatted cells give the same result as without", {
  per_row <- function(expr) withr::with_options(list(rtables.vectorised_formatting = FALSE), expr)
  lyt <- basic_table() |>
    split_cols_by("ARM") |>
    split_rows_by("STRATA1", section_div = "-", label_pos = "visible") |>
    summarize_row_groups() |>
    split_rows_by("SEX", split_fun = drop_split_levels, indent_mod = 1L) |>
    analyze(c("AGE", "BMRKR2"), afun = function(x, ...) {
      if (is.numeric(x)) {
        in_rows("Mean\n(SD)" = c(mean(x), sd(x)), .formats = "xx.x (xx.x)")
      } else {
        in_rows(.list = as.list(table(x)), .row_footnotes = list("a row footnote"))
      }
    })
  tbl <- build_table(lyt, ex_adsl)
  fnotes_at_path(tbl, rowpath = c("STRATA1", "A", "@content", "A"), colpath = c("ARM", "A: Drug X")) <-
    "a cell footnote"
  tbl_nofn <- build_table(basic_table() |> split_cols_by("ARM") |> analyze(c("AGE", "SEX")), ex_adsl)
  for (tt in list(tbl, tbl_nofn, tbl[1:5, ], tbl_nofn[, 1:2])) {
    expect_identical(make_row_df(tt), per_row(make_row_df(tt)))
    cw <- rep(8, ncol(tt) + 1)
    expect_identical(make_row_df(tt, colwidths = cw), per_row(make_row_df(tt, colwidths = cw)))
    expect_identical(make_row_df(tt, visible_only = FALSE), per_row(make_row_df(tt, visible_only = FALSE)))
    expect_identical(matrix_form(tt), per_row(matrix_form(tt)))
    expect_identical(toString(tt), per_row(toString(tt)))
  }
})
