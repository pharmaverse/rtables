# https://github.com/pharmaverse/rtables/issues/1127

#' Save/Load a Table To Disk Efficiently
#'
#' Serializes a table to disk avoiding duplication of redundant
#' S4 structures (notably the column information).
#'
#' @details
#' Column info (an `InstantiatedColumnInfo` object) is extracted
#' from the table and then set to `NULL` for all elements of the table.
#'
#' A list containing the column info and the column-info-less dehydrated table
#' is then serialized to `file`.
#'
#' @note
#' Tables saved with `save_table` *must* be loaded with `load_table`,
#' as the latter handles re-hydrating the table's column info and returns
#' the table object. Calling `readRDS` on `file` will load *the list containing
#' the column info and the dehydrated table*.
#'
#' @param tt (`TableTree`, or `ElementaryTable`)\cr The table.
#' @param file (`string` or `connection`)\cr the file to write to (`save_table()`) or read from (`load_table()`).
#' @param ... passed to [base::saveRDS()]
#'
#' @return `save_table()` returns `NULL` invisibly, it is called for its side effect of writing `file`.
#'   `load_table()` returns the table.
#' @export
save_table <- function(tt, file, ...) {
  stopifnot(is(tt, "VTableTree"))

  cinfo <- col_info(tt)
  dehyd_tt <- tt
  col_info(dehyd_tt) <- NULL
  saveRDS(list(cinfo = cinfo, dehydrated_tt = dehyd_tt), file = file, ...)
}

#' @rdname save_table
#' @export
load_table <- function(file) {
  obj <- readRDS(file)
  tt <- obj$dehydrated_tt
  col_info(tt) <- obj$cinfo ## recursive
  tt
}
