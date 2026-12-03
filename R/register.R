# Copyright (c) 2024 Trevor L. Davis <trevor.l.davis@gmail.com>
# Copyright (c) 2018 Jenya Sovetkin <e.sovetkin@gmail.com>
#
# Permission is hereby granted, free of charge, to any person obtaining a copy
# of this software and associated documentation files (the "Software"), to deal
# in the Software without restriction, including without limitation the rights to
# use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies
# of the Software, and to permit persons to whom the Software is furnished to do
# so, subject to the following conditions:
#
# The above copyright notice and this permission notice shall be included in
# all copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
# AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
# OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
# SOFTWARE.

#' Determine default tool chain used for reading in register
#'
#' `default_toolchain` determines default tool chain used for reading in register.
#'
#' @param file Filename for a ledger, hledger, or beancount file.
#'
#' @export
default_toolchain <- function(file) {
	ext <- tools::file_ext(file)
	toolchain <- switch(
		ext,
		ledger = "ledger",
		hledger = "hledger",
		bean = "beancount",
		beancount = "beancount",
		NULL
	)
	if (is.null(toolchain)) {
		stop(paste("Couldn't find an acceptable toolchain for", ext))
	}
	toolchain
}

#' Import a ledger, hledger, or beancount register
#'
#' `register` imports the register from a ledger, hledger, or beancount file as a tibble.
#'
#' @param file Filename for a ledger, hledger, or beancount file.
#' @param ... Arguments passed on to either `register_ledger`,
#'     `register_hledger`, or `register_beancount`
#' @param flags Character vector of additional command line flags to pass
#'     to either `ledger csv` or `hledger register`.
#' @param toolchain Toolchain used to read in register.
#'     Either `"ledger"` (uses `ledger`), `"hledger"` (uses `hledger`),
#'     `"beancount"` (uses `bean-query` if available, else `rledger`),
#'     `"bean-query"` (uses `bean-query` from `beanquery`),
#'     or `"rledger"` (uses `rledger` from `rustledger`).
#' @param date End date.
#'     Only transactions (and implicitly price statements) strictly before this date are used.
#' @return `register` returns a tibble.
#'
#' @importFrom dplyr bind_rows
#' @importFrom dplyr mutate
#' @importFrom dplyr select
#' @importFrom tools file_ext
#' @importFrom rlang .data
#' @export
#' @examples
#'  if (Sys.which("ledger") != "") {
#'      example_ledger_file <- system.file("extdata", "example.ledger", package = "ledger")
#'      dfl <- register(example_ledger_file)
#'      head(dfl)
#'  }
#'  if (Sys.which("hledger") != "") {
#'      example_hledger_file <- system.file("extdata", "example.hledger", package = "ledger")
#'      dfh <- register(example_hledger_file)
#'      head(dfh)
#'  }
#'  if (Sys.which("bean-query") != "" || Sys.which("rledger") != "") {
#'      example_beancount_file <- system.file("extdata", "example.beancount", package = "ledger")
#'      dfb <- register(example_beancount_file)
#'      head(dfb)
#'  }
register <- function(file, ..., toolchain = default_toolchain(file), date = NULL) {
	assert_toolchain_available(toolchain)
	switch(
		toolchain,
		"ledger" = register_ledger(file, ..., date = date),
		"hledger" = register_hledger(file, ..., date = date),
		"beancount" = register_beancount(file, ..., date = date),
		"bean-query" = register_bean_query(file, ..., date = date),
		"rledger" = register_rledger(file, ..., date = date),
		"bean-report_ledger" = {
			.Deprecated(
				msg = paste(
					'`toolchain = "bean-report_ledger" is deprecated.',
					'Use `toolchain = "beancount"` instead.'
				)
			)
			file <- convert_with_bean_report(file, "ledger")
			on.exit(unlink(file), add = TRUE)
			register_ledger(file, ..., date = date)
		},
		"bean-report_hledger" = {
			.Deprecated(
				msg = paste(
					'`toolchain = "bean-report_hledger" is deprecated.',
					'Use `toolchain = "beancount"` instead.'
				)
			)
			file <- convert_with_bean_report(file, "hledger")
			on.exit(unlink(file), add = TRUE)
			register_hledger(file, ..., date = date)
		}
	)
}

#' @importFrom tidyselect matches
select_register_columns <- function(df) {
	select(
		df,
		"date",
		tidyselect::matches("mark$"),
		"payee",
		"description",
		tidyselect::matches("^code$"),
		"account",
		"amount",
		"commodity",
		tidyselect::matches("historical_cost"),
		tidyselect::matches("hc_commodity"),
		tidyselect::matches("market_value"),
		tidyselect::matches("mv_commodity"),
		tidyselect::matches("comment"),
		tidyselect::matches("tags"),
		tidyselect::matches("id")
	)
}

shell_path <- function(filename) shQuote(normalizePath(filename, mustWork = FALSE))

convert_with_bean_report <- function(file, format) {
	tfile <- tempfile(fileext = paste0(".", format))
	args <- c("-o", shell_path(tfile), shell_path(file), format)
	if (is_windows()) {
		# bean-report on Windows seems to choke when called from system2
		shell(paste("bean-report -o", shell_path(tfile), shell_path(file), format), mustWork = TRUE)
	} else {
		run_tool("bean-report", args)
	}
	tfile
}

bql_query <- function(date) {
	query <- paste(
		"select date, flag as mark, account, payee,",
		"narration as description,",
		"number as amount, currency as commodity,",
		"number(cost(position)) as historical_cost,",
		"currency(cost(position)) as hc_commodity,",
		"tags, id,"
	)
	if (!is.null(date)) {
		date <- as.Date(date)
		query <- paste(
			query,
			sprintf("number(value(position,%s)) as market_value,", date - 1),
			sprintf("currency(value(position,%s)) as mv_commodity", date - 1),
			"from close on",
			date
		)
	} else {
		query <- paste(
			query,
			"number(value(position)) as market_value,",
			"currency(value(position)) as mv_commodity"
		)
	}
	query
}

#' @importFrom stringr str_squish
#' @importFrom stringr str_trim
clean_beancount_csv <- function(df) {
	if (nrow(df) == 0L) {
		tibble(
			date = as.Date(character()),
			mark = character(),
			account = character(),
			payee = character(),
			description = character(),
			amount = numeric(),
			commodity = character(),
			historical_cost = numeric(),
			hc_commodity = character(),
			market_value = numeric(),
			mv_commodity = character(),
			tags = character(),
			id = character()
		)
	} else {
		df <- mutate(
			df,
			date = as.Date(str_trim(.data$date)),
			mark = str_trim(.data$mark),
			account = str_trim(.data$account),
			payee = str_trim(.data$payee),
			description = str_trim(.data$description),
			commodity = str_trim(.data$commodity),
			hc_commodity = str_trim(.data$hc_commodity),
			mv_commodity = str_trim(.data$mv_commodity),
			tags = str_squish(.data$tags),
			id = str_trim(.data$id)
		)
		select_register_columns(df)
	}
}

#' @rdname register
#' @export
register_beancount <- function(file, date = NULL) {
	if (has_binary("bean-query")) {
		register_bean_query(file, date)
	} else {
		register_rledger(file, date)
	}
}

#' @importFrom tidyr separate
#' @rdname register
#' @export
register_bean_query <- function(file, date = NULL) {
	cfile <- tempfile(fileext = ".csv")
	query <- bql_query(date)
	args <- c("-f", "csv", "-o", shell_path(cfile), shell_path(file), shQuote(query))
	if (is_windows()) {
		# bean-query on Windows seems to choke when called from system2
		shell(
			paste("bean-query -f csv -o", shell_path(cfile), shell_path(file), shQuote(query)),
			mustWork = TRUE
		)
	} else {
		run_tool("bean-query", args)
	}
	clean_beancount_csv(read_csv_tibble(cfile))
}

#' @rdname register
#' @export
register_rledger <- function(file, date = NULL) {
	cfile <- tempfile(fileext = ".csv")
	query <- bql_query(date)
	args <- c("query", "-f", "csv", "-o", shell_path(cfile), shell_path(file), shQuote(query))
	run_tool("rledger", args)
	clean_beancount_csv(read_csv_tibble(cfile))
}

#' @rdname register
#' @param add_mark Whether to add a column with the mark information.  Only relevant for hledger files.
#' @param add_cost Whether to add historical cost columns.  Only relevant for hledger files.
#' @param add_value Whether to add market value columns.  Only relevant for hledger files.
#' @export
register_hledger <- function(
	file,
	flags = "",
	date = NULL,
	add_mark = TRUE,
	add_cost = TRUE,
	add_value = TRUE
) {
	if (!is.null(date)) {
		flags <- c(flags, paste0("--end=", date))
	}
	df <- read_hledger(file, flags, add_mark)
	if (add_cost) {
		df_c <- read_hledger(file, c(flags, "--cost"), add_mark)
		df$historical_cost <- df_c$amount
		df$hc_commodity <- df_c$commodity
	}
	if (add_value) {
		df_m <- read_hledger(file, c(flags, "-V"), add_mark)
		df$market_value <- df_m$amount
		df$mv_commodity <- df_m$commodity
	}
	select_register_columns(df)
}

read_hledger <- function(hfile, flags = "", add_mark = TRUE) {
	cfile <- tempfile(fileext = ".csv")
	on.exit(unlink(cfile), add = TRUE)
	args <- c("print", "-f", shell_path(hfile), "-o", shell_path(cfile), flags)
	run_tool("hledger", args)
	df <- clean_hledger_csv(read_csv_tibble(cfile))
	if (!add_mark) {
		df <- select(df, -"mark")
	}
	df
}

#' @importFrom tibble tibble
#' @importFrom tibble as_tibble
#' @importFrom utils read.csv
read_csv_tibble <- function(cfile, ...) {
	as_tibble(read.csv(cfile, stringsAsFactors = FALSE, ...))
}

run_tool <- function(cmd, args) {
	output <- suppressWarnings(system2(cmd, args, stdout = TRUE, stderr = TRUE))
	status <- attr(output, "status")
	if (!is.null(status) && status != 0L) {
		msg <- sprintf("%s had an import error (exit status %s):", cmd, status)
		stop(paste(c(msg, output), collapse = "\n"), call. = FALSE)
	}
	output
}

clean_hledger_csv <- function(df) {
	if (nrow(df) > 0L) {
		df <- mutate(df, date = as.Date(date, tryFormats = c("%Y-%m-%d", "%Y/%m/%d")))
		df <- mutate(
			df,
			description = ifelse(
				grepl("\\|$", .data$description),
				paste0(.data$description, " "),
				.data$description
			)
		)
		df <- mutate(
			df,
			description = ifelse(
				grepl("\\|", .data$description),
				.data$description,
				paste0(" | ", .data$description)
			)
		)
		df <- mutate(df, payee = left_of_split(.data$description, " \\| "))
		df <- mutate(df, description = right_of_split(.data$description, " \\| "))
		df <- mutate(
			df,
			payee = ifelse(.data$payee == "", NA, .data$payee),
			description = ifelse(.data$description == "", NA, .data$description)
		)

		df <- mutate(df, amount = gsub(" @.*$", "", .data$amount))
		df <- mutate(df, amount = to_numeric(.data$amount))
		df <- mutate(df, id = as.character(.data$txnidx))

		df <- select(
			df,
			"date",
			"description",
			"payee",
			"amount",
			"commodity",
			"account",
			mark = "status",
			"id"
		)
	} else {
		df <- tibble(
			date = as.Date(character()),
			description = character(),
			payee = character(),
			amount = numeric(),
			commodity = character(),
			account = character(),
			mark = character(),
			id = character()
		)
	}
	df
}

left_of_split <- function(strings, split) {
	sapply(strsplit(strings, split), function(x) x[1])
}
right_of_split <- function(strings, split) {
	sapply(strsplit(strings, split), function(x) x[2])
}

#' @rdname register
#' @export
register_ledger <- function(file, flags = "", date = NULL) {
	if (!is.null(date)) {
		flags <- c(flags, paste0("--end=", date))
	}
	flags <- c(flags, "--empty")
	df <- read_ledger(file, flags)
	select_register_columns(df)
}

read_ledger <- function(lfile, flags) {
	cfile <- tempfile(fileext = ".csv")
	on.exit(unlink(cfile), add = TRUE)
	args <- c("csv", "-f", shell_path(lfile), "-o", shell_path(cfile), flags)
	tryCatch(run_tool("ledger", args), error = function(e) {
		if (
			!is_windows() ||
				!file.exists(lfile) ||
				!grepl("Cannot read journal file", conditionMessage(e), fixed = TRUE)
		) {
			stop(e)
		}
		run_ledger_relative(lfile, cfile, flags)
	})
	clean_ledger_csv(read_csv_tibble(cfile, header = FALSE))
}

is_windows <- function() .Platform$OS.type == "windows"

# Cygwin builds of ledger before 3.5.0 (e.g. Chocolatey's 3.1.1 from 2018)
# treat absolute Windows paths like `C:\...` as relative to the working
# directory (ledger/ledger#1188), so pass them bare file names instead.
# Relative `include` directives won't resolve with this workaround.
run_ledger_relative <- function(lfile, cfile, flags) {
	tlfile <- tempfile(fileext = ".ledger")
	on.exit(unlink(tlfile), add = TRUE)
	file.copy(lfile, tlfile)
	wd <- getwd()
	on.exit(setwd(wd), add = TRUE)
	setwd(dirname(tlfile))
	args <- c("csv", "-f", basename(tlfile), "-o", basename(cfile), flags)
	run_tool("ledger", args)
}

clean_ledger_csv <- function(df) {
	names(df) <- c(
		"date",
		"code",
		"description",
		"account",
		"commodity",
		"amount",
		"mark",
		"comment"
	)
	df <- mutate(
		df,
		date = as.Date(date, "%Y/%m/%d"),
		# When a transaction code is present, ledger embeds the mark in the
		# description instead of the mark column
		mark = ifelse(
			.data$mark == "" & grepl("^[*!] ", .data$description),
			sub("^([*!]) .*", "\\1", .data$description),
			.data$mark
		),
		description = ifelse(
			grepl("^[*!] ", .data$description),
			sub("^[*!] ", "", .data$description),
			.data$description
		),
		description = ifelse(
			grepl("\\|$", .data$description),
			paste0(.data$description, " "),
			.data$description
		),
		description = ifelse(
			grepl("\\|", .data$description),
			.data$description,
			paste0(" | ", .data$description)
		),
		payee = left_of_split(.data$description, " \\| "),
		description = right_of_split(.data$description, " \\| "),
		payee = ifelse(.data$payee == "", NA_character_, .data$payee),
		description = ifelse(.data$description == "", NA_character_, .data$description),
		payee = as.character(.data$payee),
		code = ifelse(.data$code == "", NA_character_, as.character(.data$code)),
		comment = str_trim(as.character(.data$comment))
	)
	df
}

has_binary <- function(binary) {
	Sys.which(binary) != ""
}
is_toolchain_available <- function(toolchain) {
	if (toolchain == "ledger") {
		has_binary("ledger")
	} else if (toolchain == "hledger") {
		has_binary("hledger")
	} else if (toolchain == "beancount") {
		has_binary("bean-query") || has_binary("rledger")
	} else if (toolchain == "bean-query") {
		has_binary("bean-query")
	} else if (toolchain == "rledger") {
		has_binary("rledger")
	} else if (toolchain == "bean-report_ledger") {
		has_binary("ledger") && has_binary("bean-report")
	} else if (toolchain == "bean-report_hledger") {
		has_binary("hledger") && has_binary("bean-report")
	} else {
		FALSE
	}
}

assert_toolchain_available <- function(toolchain) {
	if (!is_toolchain_available(toolchain)) {
		stop(paste(toolchain, "binaries not found on path"))
	}
}
