# Copyright 2021 Trevor L Davis <trevor.l.davis@gmail.com>

lfile <- system.file("extdata", "example.ledger", package = "ledger")
hfile <- system.file("extdata", "example.hledger", package = "ledger")
bfile <- system.file("extdata", "example.beancount", package = "ledger")
lefile <- system.file("extdata", "empty.ledger", package = "ledger")
hefile <- system.file("extdata", "empty.hledger", package = "ledger")
befile <- system.file("extdata", "empty.beancount", package = "ledger")
df_file <- data.frame(
	file = c(lfile, hfile, bfile, bfile, bfile, bfile, bfile),
	efile = c(lefile, hefile, befile, befile, befile, befile, befile),
	toolchain = c(
		"ledger",
		"hledger",
		"beancount",
		"bean-query",
		"rledger",
		"bean-report_ledger",
		"bean-report_hledger"
	),
	stringsAsFactors = FALSE
)

test_that("assert_toolchain_available works as expected", {
	expect_error(
		assert_toolchain_available("does-not-exist"),
		"does-not-exist binaries not found on path"
	)
})
test_that("run_tool includes command output in errors", {
	rscript <- file.path(R.home("bin"), "Rscript")
	args <- c("-e", shQuote("message('boom'); quit(status = 2)"))
	expect_error(run_tool(rscript, args), "had an import error \\(exit status 2\\):\nboom")
})
test_that("register reports ledger's own error message", {
	skip_on_cran()
	skip_if_not(is_toolchain_available("ledger"), "ledger binaries not found")
	bad_file <- tempfile(fileext = ".ledger")
	on.exit(unlink(bad_file), add = TRUE)
	writeLines(c("2016-01-01 * Bad", "  Assets:A   10 USD", "  Assets:B   -5 USD"), bad_file)
	expect_error(ledger::register(bad_file, toolchain = "ledger"), "Transaction does not balance")
})
test_that("register_ledger() resolves relative include directives", {
	skip_on_cran()
	skip_if_not(is_toolchain_available("ledger"), "ledger binaries not found")
	dir <- tempfile()
	dir.create(dir)
	on.exit(unlink(dir, recursive = TRUE), add = TRUE)
	main <- file.path(dir, "main.ledger")
	writeLines(c("include other.ledger", "", "2020-01-01 Main", "  A  1 USD", "  B"), main)
	writeLines(c("2020-01-02 Other", "  A  2 USD", "  B"), file.path(dir, "other.ledger"))
	expect_setequal(register_ledger(main)$description, c("Main", "Other"))
})
test_that("register_ledger() falls back to relative paths for old Cygwin ledger builds", {
	skip_on_cran()
	skip_if_not(is_toolchain_available("ledger"), "ledger binaries not found")
	expected <- register_ledger(lfile)
	real_run_tool <- run_tool
	local_mocked_bindings(
		is_windows = function() TRUE,
		run_tool = function(cmd, args) {
			if (grepl("[/\\\\]", args[3L])) {
				stop(
					"ledger had an import error (exit status 1):\nError: Cannot read journal file",
					call. = FALSE
				)
			}
			real_run_tool(cmd, args)
		}
	)
	expect_equal(register_ledger(lfile), expected)
	expect_error(register_ledger(tempfile(fileext = ".ledger")), "Cannot read journal file")
})
test_that("split_payee_description() splits at the first '|'", {
	description <- c(
		"Payee | Desc",
		"Desc",
		"Payee |",
		" | Desc",
		"",
		"Payee | a | b",
		"Payee|Desc",
		" Desc ",
		"  "
	)
	expect_equal(
		split_payee_description(tibble::tibble(description = description)),
		tibble::tibble(
			description = c("Desc", "Desc", NA, "Desc", NA, "a | b", "Desc", "Desc", NA),
			payee = c("Payee", NA, "Payee", NA, NA, "Payee", "Payee", NA, NA)
		)
	)
})
test_that("default_toolchain works as expected", {
	expect_error(ledger::register("test.docx"), "Couldn't find an acceptable toolchain for docx")
})
test_that("register works as expected", {
	expect_error(
		ledger::register("test.docx", toolchain = "docx"),
		"docx binaries not found on path"
	)
	if (is_toolchain_available("ledger")) {
		expect_error(
			ledger::register("test.docx", toolchain = "ledger"),
			"ledger had an import error"
		)
	}
})
test_that("default_toolchain works as expected", {
	if (is_toolchain_available("ledger")) {
		expect_equal(default_toolchain("test.ledger"), "ledger")
	}
	if (is_toolchain_available("hledger")) {
		expect_equal(default_toolchain("test.hledger"), "hledger")
	}
	if (is_toolchain_available("beancount")) {
		expect_equal(default_toolchain("test.beancount"), "beancount")
	}
})

skip_toolchain <- function(file, toolchain) {
	if (!is_toolchain_available(toolchain)) {
		expect_error(ledger::register(file, toolchain = toolchain))
		skip(paste(toolchain, "binaries not found"))
	}
	if (toolchain == "bean-report_hledger") skip_on_appveyor()
}

for (ii in seq_len(nrow(df_file))) {
	toolchain <- df_file$toolchain[ii]
	file <- df_file$file[ii]
	empty_file <- df_file$efile[ii]
	deprecated_toolchains <- c("bean-report_ledger", "bean-report_hledger")
	register_ <- function(...) {
		if (toolchain %in% deprecated_toolchains) {
			suppressWarnings(ledger::register(..., toolchain = toolchain))
		} else {
			ledger::register(..., toolchain = toolchain)
		}
	}

	test_that(paste("register works as expected on", basename(file), "using", toolchain), {
		skip_toolchain(file, toolchain)

		df <- register_(file)
		expect_equal(sum(dplyr::filter(df, account == "Expenses:Taxes:Federal")$amount), 3 * 82.55)
		expect_true(tibble::is_tibble(df))

		mark <- unique(dplyr::filter(df, description == "Federal Income Tax Withholding")$mark)
		expect_equal(mark, "*")

		if (toolchain == "ledger") {
			# code column
			code <- dplyr::filter(
				df,
				description == "Federal Income Tax Withholding",
				date == "2016-01-05"
			)$code
			expect_equal(unique(code), "TAX-001")
			code_na <- dplyr::filter(
				df,
				description == "Federal Income Tax Withholding",
				date == "2017-01-05"
			)$code
			expect_true(all(is.na(code_na)))
			# mark is correctly extracted from description when code is present
			tax_mark <- unique(dplyr::filter(df, code == "TAX-001")$mark)
			expect_equal(tax_mark, "*")
			dep_mark <- unique(dplyr::filter(df, code == "DEP-001")$mark)
			expect_equal(dep_mark, "!")
			# description does not contain leftover mark prefix
			expect_false(any(grepl("^[*!] ", df$description), na.rm = TRUE))
		}
		mark <- dplyr::filter(
			df,
			date == "2018-01-05",
			description == "Deposit to Checking Account",
			account == "Assets:JT-Checking"
		)$mark
		expect_equal(mark, "!")

		investment <- dplyr::filter(df, account == "Assets:JT-Brokerage")
		expect_equal(investment$amount, 4)

		if (require("rio")) {
			df2 <- rio::import(file, toolchain = toolchain)
			df2 <- tibble::as_tibble(df2)
			ftax_sum <- sum(dplyr::filter(df2, account == "Expenses:Taxes:Federal")$amount)
			expect_equal(ftax_sum, 3 * 82.55)
			expect_equal(df, df2)
		}

		if (toolchain %in% c("hledger", "bean-report_hledger")) {
			expect_equal(investment$historical_cost, 1000)
			expect_equal(investment$market_value, 2000)
			df <- register_(file, flags = "tag:restaurant")
			expect_equal(dplyr::filter(df, account == "Expenses:Food:Restaurant")$amount, 20.07)
		} else {
			expect_error(register_(file, flags = "tag:restaurant"))
			expect_error(register_(file, flags = "tag:Link=grocery"))
		}
		if (toolchain %in% c("beancount", "bean-query", "rledger")) {
			expect_equal(investment$historical_cost, 1000)
			expect_equal(investment$market_value, 2000)
		}
		if (toolchain %in% c("ledger", "bean-report_ledger")) {
			expect_warning(investment$market_value)
		}
	})

	test_that(paste("register works as expected on empty file using", toolchain), {
		skip_toolchain(file, toolchain)

		if (!toolchain %in% c("ledger", "bean-report_ledger")) {
			df <- register_(empty_file)
			expect_equal(nrow(df), 0)
		} else {
			expect_error(register_(empty_file))
		}
	})

	test_that(paste("register keeps commodity of zero amounts using", toolchain), {
		skip_if(toolchain %in% deprecated_toolchains)
		skip_toolchain(file, toolchain)

		zero_file <- zero_amount_file(toolchain)
		on.exit(unlink(zero_file), add = TRUE)
		zero <- dplyr::filter(register_(zero_file), account == "Assets:PreTax401k")
		expect_equal(zero$amount, 0)
		expect_equal(zero$commodity, "IRAUSD")
	})
}
