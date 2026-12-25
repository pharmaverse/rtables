.reindex_one_pos <- function(refs, cur_idx_fun) {
  if (length(refs) == 0) {
    return(refs)
  }

  lapply(refs, function(refi) {
    ## these can be symbols, e.g. ^, † now, those are
    ## special and don't get reindexed cause they're not numbered
    ## to begin with
    idx <- ref_index(refi)
    if (is.na(idx) || !is.na(as.integer(idx))) {
      ref_index(refi) <- cur_idx_fun(refi)
    }
    refi
  })
}

setGeneric(".idx_helper", function(tr, cur_idx_fun) standardGeneric(".idx_helper"))

setMethod(
  ".idx_helper", "TableRow",
  function(tr, cur_idx_fun) {
    row_footnotes(tr) <- .reindex_one_pos(
      row_footnotes(tr),
      cur_idx_fun
    )

    cell_footnotes(tr) <- lapply(cell_footnotes(tr), ## crfs,
      .reindex_one_pos,
      cur_idx_fun = cur_idx_fun
    )
    tr
  }
)

setMethod(
  ".idx_helper", "VTableTree",
  function(tr, cur_idx_fun) {
    if (!labelrow_visible(tr)) {
      stop("got a row footnote on a non-visible label row. this should never happen") # nocov
    }
    lr <- tt_labelrow(tr)

    row_footnotes(lr) <- .reindex_one_pos(
      row_footnotes(lr),
      cur_idx_fun
    )

    tt_labelrow(tr) <- lr

    tr
  }
)

index_col_refs <- function(tt, cur_idx_fun) {
  ctree <- coltree(tt)
  ctree <- .index_col_refs_inner(ctree, cur_idx_fun)
  coltree(tt) <- ctree
  tt
}

.index_col_refs_inner <- function(ctree, cur_idx_fun) {
  col_footnotes(ctree) <- .reindex_one_pos(
    col_footnotes(ctree),
    cur_idx_fun
  )

  if (is(ctree, "LayoutColTree")) {
    tree_children(ctree) <- lapply(tree_children(ctree),
      .index_col_refs_inner,
      cur_idx_fun = cur_idx_fun
    )
  }
  ctree
  ## cfs <- col_footnotes(ctree)
  ## if(length(unlist(cfs)) > 0) {
  ##     col_footnotes(ctree) <- .reindex_one_pos(lapply(cfs,
  ##                                      function(refs) lapply(refs, function(refi) {
}

## make_row_df() formats every cell, so it raises any error (and warning) that
## formatting a cell raises. When update_ref_indexing() skips it, raise them
## here: a row is formatted with the same nlines() call as in make_row_df()
## unless all its cells have a numeric or logical value, a format label that
## matches the value's length and a character na_str, which format_value()
## always formats without condition (the row's round_type is checked too; a
## cell's own round_type is not used here, as in get_formatted_cells()).
.check_cell_formats <- function(tt) {
  rws <- collect_leaves(tt, incl.cont = TRUE, add.labrows = FALSE)
  if (length(rws) == 0) {
    return(invisible(NULL))
  }
  cells <- lapply(rws, row_cells)
  ncells <- lengths(cells)
  row_idx <- rep.int(seq_along(rws), ncells)
  cells <- unlist(cells, recursive = FALSE, use.names = FALSE)
  row_fmt <- lapply(rws, function(rw) obj_format(rw) %||% "xx")
  row_na_str <- lapply(rws, function(rw) obj_na_str(rw) %||% "NA")
  row_rt <- lapply(rws, obj_round_type)

  vals <- lapply(cells, `[[`, 1L)
  fmts <- lapply(cells, attr, which = "format", exact = TRUE)
  no_fmt <- vapply(fmts, is.null, NA)
  fmts[no_fmt] <- row_fmt[row_idx[no_fmt]]
  na_strs <- lapply(cells, attr, which = "format_na_str", exact = TRUE)
  no_na_str <- vapply(na_strs, is.null, NA)
  na_strs[no_na_str] <- row_na_str[row_idx[no_na_str]]

  lbls <- list_valid_format_labels()
  lbl_dim <- c(rep(1L, length(lbls[[1]])), rep(2L, length(lbls[[2]])), rep(3L, length(lbls[[3]])))
  names(lbl_dim) <- unlist(lbls, use.names = FALSE)
  is_lbl <- vapply(fmts, function(f) is.character(f) && length(f) == 1L && !is.na(f), NA)
  fmt_chr <- rep(NA_character_, length(fmts))
  fmt_chr[is_lbl] <- unlist(fmts[is_lbl], use.names = FALSE)
  fmt_dim <- unname(lbl_dim[fmt_chr])
  lens <- lengths(vals)

  safe <- lens == 0L | (
    !is.na(fmt_dim) & (fmt_chr %in% c("xx", "default") | lens == fmt_dim) &
      vapply(vals, function(v) (is.numeric(v) || is.logical(v)) && !is.object(v), NA) &
      vapply(na_strs, is.character, NA)
  )
  ok_rt <- vapply(row_rt, function(rt) {
    is.null(rt) || identical(rt, valid_round_type) || (is.character(rt) && length(rt) == 1L && rt %in% valid_round_type)
  }, NA)
  bad_rows <- sort(unique(c(row_idx[!safe], which(!ok_rt))))
  for (i in bad_rows) {
    nlines(rws[[i]], colwidths = NULL, max_width = NULL, fontspec = NULL, col_gap = 3)
  }
  invisible(NULL)
}

#' Update footnote indices on a built table
#'
#' Re-indexes footnotes within a built table.
#'
#' @inheritParams gen_args
#'
#' @details
#' After adding or removing referential footnotes manually, or after subsetting a table, the reference indexes
#' (i.e. the number associated with specific footnotes) may be incorrect. This function recalculates these based
#' on the full table.
#'
#' @note In the future this should not generally need to be called manually.
#'
#' @export
update_ref_indexing <- function(tt) {
  col_fnotes <- c(list(row_fnotes = list()), col_footnotes(tt))
  row_fnotes <- row_footnotes(tt)
  cell_fnotes <- cell_footnotes(tt)
  all_fns <- rbind(col_fnotes, cbind(row_fnotes, cell_fnotes))
  all_fns <- unlist(t(all_fns))
  unique_fnotes <- unique(sapply(all_fns, ref_msg))

  cur_index <- function(ref_fn) {
    match(ref_msg(ref_fn), unique_fnotes)
  }

  if (ncol(tt) > 0) {
    tt <- index_col_refs(tt, cur_index)
  } ## col_info(tt) <- index_col_refs(col_info(tt), cur_index)
  ## TODO when column refs are a thing we will
  ## still need to do those here before returning!!!
  ## no referential footnotes on columns or visible rows: nothing left to
  ## re-index, so skip make_row_df(), which formats every cell
  if (nrow(tt) == 0) {
    return(tt)
  }
  if (length(all_fns) == 0) {
    .check_cell_formats(tt)
    return(tt)
  }

  rdf <- make_row_df(tt)

  rdf <- rdf[rdf$nreflines > 0, ]
  if (nrow(rdf) == 0) {
    return(tt)
  }

  for (i in seq_len(nrow(rdf))) {
    path <- unname(rdf$path[[i]])
    tt_at_path(tt, path) <-
      .idx_helper(
        tt_at_path(tt, path),
        cur_index
      )
  }
  tt
}
