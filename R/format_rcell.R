#' Format `rcell` objects
#'
#' This is a wrapper for [formatters::format_value()] for use with `CellValue` objects
#'
#' @inheritParams lyt_args
#' @inheritParams gen_args
#' @param x (`CellValue` or `ANY`)\cr an object of class `CellValue`, or a raw value.
#' @param format (`string` or `function`)\cr the format label or formatter function to
#'   apply to `x`.
#' @param output (`string`)\cr output type.
#' @param pr_row_format (`list`)\cr list of default formats coming from the general row.
#' @param pr_row_na_str (`list`)\cr list of default `"NA"` strings coming from the general row.
#' @param shell (`flag`)\cr whether the formats themselves should be returned instead of the
#'   values with formats applied. Defaults to `FALSE`.
#'
#' @return Formatted text.
#'
#' @examples
#' cll <- CellValue(pi, format = "xx.xxx")
#' format_rcell(cll)
#'
#' # Cell values precedes the row values
#' cll <- CellValue(pi, format = "xx.xxx")
#' format_rcell(cll, pr_row_format = "xx.x")
#'
#' # Similarly for NA values
#' cll <- CellValue(NA, format = "xx.xxx", format_na_str = "This is THE NA")
#' format_rcell(cll, pr_row_na_str = "This is NA")
#'
#' @export
format_rcell <- function(x, format,
                         output = c("ascii", "html"),
                         na_str = obj_na_str(x) %||% "NA",
                         pr_row_format = NULL,
                         pr_row_na_str = NULL,
                         round_type,
                         shell = FALSE) {
  # Check for format and parent row format
  format <- if (missing(format)) obj_format(x) else format
  if (is.null(format) && !is.null(pr_row_format)) {
    format <- pr_row_format
  }
  if (missing(round_type) && !is.null(obj_round_type(x))) {
    round_type <- obj_round_type(x)
  }
  if (missing(round_type) && is.null(obj_round_type(x))) {
    round_type <- valid_round_type[1]
  }
  # Check for na_str from parent
  if (is.null(obj_na_str(x)) && !is.null(pr_row_na_str)) {
    na_str <- pr_row_na_str
  }

  # Main call to external function or shell
  if (shell) {
    return(format)
  }
  format_value(rawvalues(x),
    format = format,
    output = output,
    na_str = na_str,
    round_type = round_type
  )
}

# Vectorised cell formatting for matrix_form() ---------------------------------
#
# matrix_form() needs the formatted string of every body cell twice: for the row
# heights (nlines(TableRow), called by make_row_df()) and for the strings matrix
# (get_formatted_cells()). Both format one cell at a time with format_rcell() and
# formatters::format_value(). .formatted_cells_vec() formats a whole table in one
# pass instead: cells are grouped by format label and na_str, and the common labels
# are formatted as vectors with the same steps as format_value() and its helpers
# round_fmt(), val_pct_helper() and sep_2d_helper(). All other cells (format
# functions, 3d labels, values of other types or lengths, vector na_str) go
# through format_rcell() as before. The strings are the same as the ones from
# get_formatted_cells(); they are then also used for the row heights.

# 1d labels: paste0(pre, round_fmt(x * m, d), post); values above gt (below lt)
# are shown as cap
.vfmt1 <- function(d = NA_real_, m = 1, pre = "", post = "", gt = NA_real_, lt = NA_real_, cap = "") {
  list(n = 1L, d = d, m = m, pre = pre, post = post, gt = gt, lt = lt, cap = cap)
}

# 2d labels: paste0(pre, round_fmt(x[1], d1), mid, round_fmt(x[2] * m2, d2), post)
.vfmt2 <- function(d1, d2, m2 = 1, pre = "", mid, post = "") {
  list(n = 2L, d1 = d1, d2 = d2, m2 = m2, pre = pre, mid = mid, post = post)
}

# as val_pct_helper()
.vfmt_pct <- function(d1, d2, pct = TRUE, pre = "") {
  .vfmt2(d1, d2, m2 = if (pct) 100 else 1, pre = pre, mid = " (", post = if (pct) "%)" else ")")
}

# as sep_2d_helper()
.vfmt_sep <- function(d, sep, wrap = FALSE) {
  .vfmt2(d, d, pre = if (wrap) "(" else "", mid = sep, post = if (wrap) ")" else "")
}

.vec_formats <- list(
  "xx" = .vfmt1(),
  "default" = .vfmt1(),
  "xx." = .vfmt1(0),
  "xx.x" = .vfmt1(1),
  "xx.xx" = .vfmt1(2),
  "xx.xxx" = .vfmt1(3),
  "xx.xxxx" = .vfmt1(4),
  "xx%" = .vfmt1(m = 100, post = "%"),
  "xx.%" = .vfmt1(0, m = 100, post = "%"),
  "xx.x%" = .vfmt1(1, m = 100, post = "%"),
  "xx.xx%" = .vfmt1(2, m = 100, post = "%"),
  "xx.xxx%" = .vfmt1(3, m = 100, post = "%"),
  "(N=xx)" = .vfmt1(pre = "(N=", post = ")"),
  "N=xx" = .vfmt1(pre = "N="),
  ">999.9" = .vfmt1(1, gt = 999.9, cap = ">999.9"),
  ">999.99" = .vfmt1(2, gt = 999.99, cap = ">999.99"),
  "x.xxxx | (<0.0001)" = .vfmt1(4, lt = 1e-04, cap = "<0.0001"),
  "xx / xx" = .vfmt_sep(NA, " / "),
  "xx. / xx." = .vfmt_sep(0, " / "),
  "xx.x / xx.x" = .vfmt_sep(1, " / "),
  "xx.xx / xx.xx" = .vfmt_sep(2, " / "),
  "xx.xxx / xx.xxx" = .vfmt_sep(3, " / "),
  "N=xx (xx%)" = .vfmt_pct(NA, NA, pre = "N="),
  "xx (xx%)" = .vfmt_pct(NA, NA),
  "xx (xx.%)" = .vfmt_pct(NA, 0),
  "xx (xx.x%)" = .vfmt_pct(NA, 1),
  "xx (xx.xx%)" = .vfmt_pct(NA, 2),
  "xx. (xx.%)" = .vfmt_pct(0, 0),
  "xx.x (xx.x%)" = .vfmt_pct(1, 1),
  "xx.xx (xx.xx%)" = .vfmt_pct(2, 2),
  "(xx, xx)" = .vfmt_sep(NA, ", ", wrap = TRUE),
  "(xx., xx.)" = .vfmt_sep(0, ", ", wrap = TRUE),
  "(xx.x, xx.x)" = .vfmt_sep(1, ", ", wrap = TRUE),
  "(xx.xx, xx.xx)" = .vfmt_sep(2, ", ", wrap = TRUE),
  "(xx.xxx, xx.xxx)" = .vfmt_sep(3, ", ", wrap = TRUE),
  "(xx.xxxx, xx.xxxx)" = .vfmt_sep(4, ", ", wrap = TRUE),
  "xx - xx" = .vfmt_sep(NA, " - "),
  "xx.x - xx.x" = .vfmt_sep(1, " - "),
  "xx.xx - xx.xx" = .vfmt_sep(2, " - "),
  "xx (xx)" = .vfmt_pct(NA, NA, pct = FALSE),
  "xx. (xx.)" = .vfmt_pct(0, 0, pct = FALSE),
  "xx.x (xx.x)" = .vfmt_pct(1, 1, pct = FALSE),
  "xx.xx (xx.xx)" = .vfmt_pct(2, 2, pct = FALSE),
  "xx (xx.)" = .vfmt_pct(NA, 0, pct = FALSE),
  "xx (xx.x)" = .vfmt_pct(NA, 1, pct = FALSE),
  "xx (xx.xx)" = .vfmt_pct(NA, 2, pct = FALSE),
  "xx. (xx.x)" = .vfmt_pct(0, 1, pct = FALSE),
  "xx.x (xx.xx)" = .vfmt_pct(1, 2, pct = FALSE),
  "xx.xx (xx.xxx)" = .vfmt_pct(2, 3, pct = FALSE),
  "xx, xx" = .vfmt_sep(NA, ", "),
  "xx.x, xx.x" = .vfmt_sep(1, ", "),
  "xx.xx, xx.xx" = .vfmt_sep(2, ", "),
  "xx.x to xx.x" = .vfmt_sep(1, " to ")
)

.vec_formats_n <- vapply(.vec_formats, `[[`, 1L, "n")

# integer values keep their type only for labels without rounding or scaling
# (format_value() turns them into doubles otherwise)
.vec_formats_int <- names(.vec_formats)[vapply(.vec_formats, function(s) {
  if (s$n == 1L) is.na(s$d) && s$m == 1 && is.na(s$gt) && is.na(s$lt) else is.na(s$d1) && is.na(s$d2) && s$m2 == 1
}, NA)]

# round(), formatters' round_iec_mod() and round_sas() for a vector (the latter two
# work on one value only)
.round_vec <- function(x, digits, round_type) {
  if (round_type == "iec") {
    return(round(x, digits))
  }
  posneg <- sign(x)
  if (round_type == "iec_mod") {
    z <- round(abs(x), digits)
  } else {
    z <- abs(x) * 10^digits
    z <- z + 0.5 + sqrt(.Machine$double.eps)
    z <- trunc(z)
    z <- z / 10^digits
  }
  nz <- z != 0
  z[nz] <- z[nz] * posneg[nz]
  z
}

# round_fmt() for a vector
.round_fmt_vec <- function(x, digits, na_str, round_type) {
  out <- rep_len(na_str, length(x))
  ok <- !is.na(x)
  out[ok] <- if (is.na(digits)) {
    paste0(x[ok])
  } else {
    sprintf(paste0("%.", digits, "f"), .round_vec(x[ok], digits, round_type))
  }
  out
}

# vals: list of numeric values (length spec$n each, not all NA); one string each
.format_values_vec <- function(vals, spec, na_str, round_type) {
  x <- unlist(vals, use.names = FALSE)
  if (spec$n == 1L) {
    if (spec$m != 1) {
      x <- x * spec$m
    }
    out <- paste0(spec$pre, .round_fmt_vec(x, spec$d, na_str, round_type), spec$post)
    if (!is.na(spec$gt)) out[x > spec$gt] <- spec$cap
    if (!is.na(spec$lt)) out[x < spec$lt] <- spec$cap
    return(out)
  }
  x1 <- x[c(TRUE, FALSE)]
  x2 <- x[c(FALSE, TRUE)]
  if (spec$m2 != 1) {
    x2 <- x2 * spec$m2
  }
  paste0(
    spec$pre, .round_fmt_vec(x1, spec$d1, na_str, round_type),
    spec$mid, .round_fmt_vec(x2, spec$d2, na_str, round_type), spec$post
  )
}

# The visible rows of obj (label rows included) in get_formatted_cells() order.
# NULL if some row does not have nc columns.
.gfc_rows <- function(obj, nc) {
  acc <- new.env(parent = emptyenv())
  acc$rows <- vector("list", 64L)
  acc$n <- 0L
  acc$ok <- TRUE
  add <- function(r) {
    if (ncol(r) != nc) {
      acc$ok <- FALSE
      return(invisible(NULL))
    }
    acc$n <- acc$n + 1L
    if (acc$n > length(acc$rows)) length(acc$rows) <- 2L * length(acc$rows)
    acc$rows[[acc$n]] <- r
    invisible(NULL)
  }
  walk <- function(x) {
    if (!acc$ok) {
      return(invisible(NULL))
    }
    if (is(x, "LabelRow")) {
      if (labelrow_visible(x)) add(x)
    } else if (is(x, "TableRow")) {
      add(x)
    } else if (is(x, "TableTree")) {
      walk(tt_labelrow(x))
      walk(content_table(x))
      lapply(tree_children(x), walk)
    } else if (is(x, "ElementaryTable")) {
      walk(tt_labelrow(x))
      lapply(tree_children(x), walk)
    } else {
      acc$ok <- FALSE
    }
    invisible(NULL)
  }
  walk(obj)
  if (!acc$ok) {
    return(NULL)
  }
  acc$rows[seq_len(acc$n)]
}

# get_formatted_cells(obj, round_type = round_type) and get_formatted_cells(obj, shell = TRUE)
# (or NULL when a format is not a string) in one pass, plus the rows they come from.
# NULL when the table has a shape this does not handle; the caller then uses
# get_formatted_cells().
.formatted_cells_vec <- function(obj, round_type) {
  nc <- ncol(obj)
  if (nc == 0L || !is.character(round_type) || length(round_type) != 1L || !round_type %in% valid_round_type) {
    return(NULL)
  }
  rows <- .gfc_rows(obj, nc)
  if (length(rows) == 0L) {
    return(NULL)
  }
  is_row <- !vapply(rows, is, NA, class2 = "LabelRow")
  ti <- which(is_row)
  trows <- rows[ti]
  strings <- matrix("", length(rows), nc)
  shell <- matrix("", length(rows), nc)
  shell[!is_row, ] <- "-"

  # as get_formatted_cells(TableRow): the row's format and na_str for cells without their own
  row_fmt <- lapply(trows, function(r) obj_format(r) %||% "xx")
  row_na <- lapply(trows, function(r) obj_na_str(r) %||% "NA")
  cells <- lapply(trows, row_cells)
  spans <- lapply(trows, row_cspans)
  ncell <- lengths(cells)
  if (!identical(ncell, lengths(spans))) {
    return(NULL)
  }
  spans <- unlist(spans, use.names = FALSE)
  cells <- unlist(cells, recursive = FALSE, use.names = FALSE)
  cq <- rep.int(seq_along(trows), ncell)
  if (any(ncell == 0L) || length(cells) != length(cq) || !is.integer(spans) || any(rowsum(spans, cq) != nc)) {
    return(NULL)
  }

  # format, na_str and value of each cell; CellValue accessors are attribute reads
  plain <- vapply(cells, function(ce) identical(class(ce), "CellValue"), NA)
  fmt <- lapply(cells, attr, which = "format", exact = TRUE)
  nas <- lapply(cells, attr, which = "format_na_str", exact = TRUE)
  vals <- vector("list", length(cells))
  vals[plain] <- lapply(cells[plain], `[[`, 1L)
  if (!all(plain)) {
    o <- which(!plain)
    fmt[o] <- lapply(cells[o], obj_format)
    nas[o] <- lapply(cells[o], obj_na_str)
    vals[o] <- lapply(cells[o], rawvalues)
  }
  nofmt <- vapply(fmt, is.null, NA)
  fmt[nofmt] <- row_fmt[cq[nofmt]]
  nona <- vapply(nas, is.null, NA)
  nas[nona] <- row_na[cq[nona]]

  fmt_chr <- vapply(fmt, is.character, NA)
  if (!all(fmt_chr)) {
    shell <- NULL
  }

  # na_str as format_value() uses it: one string ("NA" for NA or character(0))
  na_ok <- vapply(nas, function(s) is.character(s) && length(s) <= 1L, NA)
  na1 <- rep(NA_character_, length(cells))
  na1[na_ok] <- vapply(nas[na_ok], function(s) if (length(s) == 0L || is.na(s)) "NA" else s, "")

  vlen <- lengths(vals)
  plain_val <- vapply(vals, function(v) is.atomic(v) && !is.object(v), NA)
  all_na <- plain_val & vlen > 0L & vapply(vals, function(v) all(is.na(v)), NA)
  vtype <- vapply(vals, typeof, "")
  fstr <- rep(NA_character_, length(cells))
  one <- fmt_chr & lengths(fmt) == 1L
  fstr[one] <- unlist(fmt[one], use.names = FALSE)
  need <- .vec_formats_n[fstr]
  vec <- !is.na(need) & na_ok & plain_val & !all_na & vlen == need &
    (vtype == "double" | (vtype == "integer" & fstr %in% .vec_formats_int))

  out <- character(length(cells))
  out[vlen == 0L] <- "" # format_value() of a zero-length value
  done <- vlen == 0L | (all_na & na_ok)
  out[all_na & na_ok] <- na1[all_na & na_ok]
  vec <- vec & !done
  for (g in split(which(vec), paste(fstr[vec], na1[vec], vtype[vec], sep = "\r"))) {
    out[g] <- .format_values_vec(vals[g], .vec_formats[[fstr[g[1L]]]], na1[g[1L]], round_type)
  }
  for (p in which(!vec & !done)) {
    q <- cq[p]
    o <- format_rcell(cells[[p]],
      pr_row_format = row_fmt[[q]],
      pr_row_na_str = row_na[[q]],
      shell = FALSE,
      round_type = round_type
    )
    if (!is.function(o) && is.character(o)) {
      o <- paste(o, collapse = ", ")
    }
    if (!(is.character(o) && length(o) == 1L)) {
      return(NULL)
    }
    out[p] <- o
  }

  # spanned cells are repeated over their columns
  cstart <- (cumsum(spans) - spans) %% nc + 1L
  pos <- cbind(rep(ti[cq], spans), sequence(spans, from = cstart))
  strings[pos] <- rep(out, spans)
  if (!is.null(shell)) {
    shell[pos] <- rep(vapply(fmt, paste, "", collapse = ", "), spans)
  }

  # row heights for make_row_df() without column widths, for the whole table at once: what
  # nlines(TableRow) returns with colwidths and max_width NULL, max(lengths(strsplit(c(label, cells),
  # "\n", fixed = TRUE))) plus 0 footnote lines, for the rows without row or cell footnotes (NA for
  # the others). A spanned cell's string is repeated over its columns, so the maximum over all
  # columns is the one over the spans.
  ext <- rep(NA_integer_, length(rows))
  labs <- lapply(trows, obj_label)
  has_fn <- !plain | lengths(lapply(cells, attr, which = "footnotes", exact = TRUE)) > 0L
  nofn <- lengths(lapply(trows, row_footnotes)) == 0L &
    tabulate(cq[has_fn], nbins = length(trows)) == 0L &
    vapply(labs, function(l) is.character(l) && length(l) == 1L, NA)
  if (any(nofn)) {
    rr <- ti[nofn]
    cl <- matrix(lengths(strsplit(strings[rr, , drop = FALSE], "\n", fixed = TRUE)), nrow = length(rr))
    ll <- lengths(strsplit(unlist(labs[nofn], use.names = FALSE), "\n", fixed = TRUE))
    ext[rr] <- do.call(pmax, c(list(ll), lapply(seq_len(nc), function(j) cl[, j])))
  }

  # for matrix_form(): the cell alignments as get_cell_aligns() gives them, and
  # whether the body has any footnote
  aligns <- NULL
  if (all(plain)) {
    aligns <- matrix("center", length(rows), nc)
    aligns[pos] <- rep(vapply(cells, function(ce) attr(ce, "align", exact = TRUE) %||% "center", ""), spans)
  }
  no_fnotes <- !any(has_fn) && all(lengths(lapply(rows, row_footnotes)) == 0L)

  list(
    strings = strings, shell = shell, rows = rows, round_type = round_type, ext = ext,
    aligns = aligns, no_fnotes = no_fnotes
  )
}

# Formatted cells of the table matrix_form() or make_row_df() is working on, for the
# rows' make_row_df() (list() while there are none)
.formatted_cells_env <- new.env(parent = emptyenv())

.with_formatted_cells <- function(fcells, expr) {
  old <- .formatted_cells_env$cur
  .formatted_cells_env$cur <- fcells
  on.exit(.formatted_cells_env$cur <- old)
  expr
}

# The cells of row number rownum as matrix_form() has formatted them already
# (as.vector(get_formatted_cells(row))) and the row height without column widths
# (NA when the row has footnotes), or NULL
.cached_row <- function(row, rownum) {
  cur <- .formatted_cells_env$cur
  if (length(cur) == 0L || rownum > length(cur$rows) || !identical(cur$rows[[rownum]], row)) {
    return(NULL)
  }
  if (!identical(obj_round_type(row), cur$round_type)) {
    return(NULL)
  }
  list(strings = cur$strings[rownum, ], ext = cur$ext[rownum])
}
