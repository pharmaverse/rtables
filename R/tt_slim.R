#' Compact a table for storage and transfer, and restore it
#'
#' Every node of a `TableTree` (sub-tables, content tables, label rows and data
#' rows) carries its own copy of the table's column information, and every cell
#' carries its own format. In memory these copies are shared, but
#' `serialize()`, `saveRDS()` and similar functions do not de-duplicate them:
#' the serialized size of a table grows with the number of nodes times the size
#' of the column information, and with the number of cells times the size of
#' function-valued formats. `utils::object.size()` (and the RStudio
#' Environment pane) count each copy as well.
#'
#' `tt_slim()` stores each distinct column information once on the table and
#' replaces the copies held by the nodes with small placeholders that refer to
#' it; it does the same for function-valued cell formats. `tt_rehydrate()`
#' reverses both steps.
#'
#' A slimmed table is meant for storage and transfer only: call
#' `tt_rehydrate()` before using it with any other function.
#'
#' @param tt (`VTableTree`)\cr a table.
#'
#' @return
#' * `tt_slim()`: the table with shared column information and cell formats
#'   compacted, marked as slim.
#' * `tt_rehydrate()`: the restored table. A table that is not slim is
#'   returned unchanged.
#'
#' `tt_rehydrate(tt_slim(tt))` is `identical()` to `tt`.
#'
#' @examples
#' lyt <- basic_table() |>
#'   split_cols_by("ARM") |>
#'   split_rows_by("STRATA1") |>
#'   analyze("AGE")
#' tbl <- build_table(lyt, ex_adsl)
#'
#' slim <- tt_slim(tbl)
#' length(serialize(tbl, NULL))
#' length(serialize(slim, NULL))
#'
#' identical(tt_rehydrate(slim), tbl)
#'
#' f <- tempfile(fileext = ".rds")
#' saveRDS(tt_slim(tbl), f)
#' restored <- tt_rehydrate(readRDS(f))
#' identical(toString(restored), toString(tbl))
#'
#' @export
tt_slim <- function(tt) {
  checkmate::assert_class(tt, "VTableTree")
  if (.tt_is_slim(tt)) {
    return(tt)
  }
  root_ci <- col_info(tt)
  infos <- .slim_registry(root_ci)
  # one placeholder per distinct column information, shared by all nodes that refer to it
  markers <- new.env(parent = emptyenv())
  out <- .map_node_col_info(tt, function(ci) {
    key <- as.character(infos$intern(ci))
    if (is.null(markers[[key]])) {
      markers[[key]] <- .slim_col_info_marker(as.integer(key))
    }
    markers[[key]]
  })
  methods::slot(out, "col_info", check = FALSE) <- root_ci

  formats <- .slim_registry()
  out <- .map_cells(out, function(cell) {
    f <- attr(cell, "format", exact = TRUE)
    if (is.function(f)) {
      attr(cell, "format") <- structure(formats$intern(f), class = "rtables_slim_format")
    }
    cell
  })

  # the root's column information (entry 1) stays in its slot
  if (length(infos$items()) > 1L) {
    attr(out, "rtables_slim_col_infos") <- infos$items()[-1L]
  }
  if (length(formats$items())) {
    attr(out, "rtables_slim_formats") <- formats$items()
  }
  attr(out, "rtables_slim") <- TRUE
  out
}

#' @rdname tt_slim
#' @export
tt_rehydrate <- function(tt) {
  checkmate::assert_class(tt, "VTableTree")
  if (!.tt_is_slim(tt)) {
    return(tt)
  }
  root_ci <- methods::slot(tt, "col_info")
  infos <- c(list(root_ci), attr(tt, "rtables_slim_col_infos", exact = TRUE))
  formats <- attr(tt, "rtables_slim_formats", exact = TRUE)
  attr(tt, "rtables_slim") <- NULL
  attr(tt, "rtables_slim_col_infos") <- NULL
  attr(tt, "rtables_slim_formats") <- NULL

  out <- .map_node_col_info(tt, function(ci) {
    i <- attr(ci, "rtables_slim_col_info", exact = TRUE)
    if (is.null(i)) ci else infos[[i]]
  })
  methods::slot(out, "col_info", check = FALSE) <- root_ci
  if (length(formats)) {
    out <- .map_cells(out, function(cell) {
      f <- attr(cell, "format", exact = TRUE)
      if (inherits(f, "rtables_slim_format")) {
        attr(cell, "format") <- formats[[unclass(f)]]
      }
      cell
    })
  }
  out
}

.tt_is_slim <- function(tt) isTRUE(attr(tt, "rtables_slim", exact = TRUE))

# A registry of distinct objects (compared with identical()); `intern()` returns
# the position of an object, adding it if it is not there yet.
.slim_registry <- function(...) {
  store <- new.env(parent = emptyenv())
  store$items <- list(...)
  store$last <- 1L
  list(
    intern = function(x) {
      # Neighbouring nodes usually share the same object: try the last match first.
      # identical() returns immediately when both arguments are the same object.
      n <- length(store$items)
      if (n && identical(store$items[[store$last]], x)) {
        return(store$last)
      }
      for (i in seq_len(n)) {
        if (i != store$last && identical(store$items[[i]], x)) {
          store$last <- i
          return(i)
        }
      }
      store$items[[n + 1L]] <- x
      store$last <- n + 1L
      store$last
    },
    items = function() store$items
  )
}

# Placeholder for a node's column information: an empty InstantiatedColumnInfo
# that records the position of the original in the registry.
.slim_col_info_marker <- function(i) {
  x <- InstantiatedColumnInfo()
  attr(x, "rtables_slim_col_info") <- i
  x
}

# Apply `fun(col_info) -> col_info` to every node of the table, including the
# root, label rows and content tables. Lists are modified in place so that their
# attributes are kept.
.map_node_col_info <- function(x, fun) {
  if (methods::.hasSlot(x, "col_info")) {
    methods::slot(x, "col_info", check = FALSE) <- fun(methods::slot(x, "col_info"))
  }
  if (is(x, "VTableTree")) {
    if (methods::.hasSlot(x, "labelrow")) {
      methods::slot(x, "labelrow", check = FALSE) <- .map_node_col_info(methods::slot(x, "labelrow"), fun)
    }
    if (methods::.hasSlot(x, "content") && !is.null(methods::slot(x, "content"))) {
      methods::slot(x, "content", check = FALSE) <- .map_node_col_info(methods::slot(x, "content"), fun)
    }
    kids <- methods::slot(x, "children")
    if (length(kids)) {
      for (i in seq_along(kids)) kids[[i]] <- .map_node_col_info(kids[[i]], fun)
      methods::slot(x, "children", check = FALSE) <- kids
    }
  }
  x
}

# Apply `fun(cell) -> cell` to every cell of every row, including content rows.
.map_cells <- function(x, fun) {
  if (methods::.hasSlot(x, "leaf_value")) {
    lv <- methods::slot(x, "leaf_value")
    if (length(lv)) {
      for (i in seq_along(lv)) lv[[i]] <- fun(lv[[i]])
      methods::slot(x, "leaf_value", check = FALSE) <- lv
    }
  }
  if (is(x, "VTableTree")) {
    if (methods::.hasSlot(x, "content") && !is.null(methods::slot(x, "content"))) {
      methods::slot(x, "content", check = FALSE) <- .map_cells(methods::slot(x, "content"), fun)
    }
    kids <- methods::slot(x, "children")
    if (length(kids)) {
      for (i in seq_along(kids)) kids[[i]] <- .map_cells(kids[[i]], fun)
      methods::slot(x, "children", check = FALSE) <- kids
    }
  }
  x
}
