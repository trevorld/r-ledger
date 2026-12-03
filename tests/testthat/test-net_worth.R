# Copyright 2021 Trevor L Davis <trevor.l.davis@gmail.com>

lfile <- system.file("extdata", "example.ledger", package = "ledger")
hfile <- system.file("extdata", "example.hledger", package = "ledger")
bfile <- system.file("extdata", "example.beancount", package = "ledger")
lefile <- system.file("extdata", "empty.ledger", package = "ledger")
hefile <- system.file("extdata", "empty.hledger", package = "ledger")
befile <- system.file("extdata", "empty.beancount", package = "ledger")
df_file <- data.frame(
	file = c(lfile, hfile, bfile, bfile, bfile),
	toolchain = c("ledger", "hledger", "beancount", "bean-query", "rledger"),
	stringsAsFactors = FALSE
)

skip_toolchain <- function(file, toolchain) {
	if (!is_toolchain_available(toolchain)) {
		skip(paste(toolchain, "binaries not found"))
	}
}

for (ii in seq_len(nrow(df_file))) {
	toolchain <- df_file$toolchain[ii]
	file <- df_file$file[ii]
	net_worth_ <- function(...) ledger::net_worth(..., toolchain = toolchain)

	test_that(paste("net_worth works as expected on", basename(file), "using", toolchain), {
		skip_toolchain(file, toolchain)

		df <- net_worth_(file)
		expect_true(tibble::is_tibble(df))
		expect_equal(df$net_worth, 8125.39)
		expect_equal(
			net_worth_(
				file,
				include = ".*",
				exclude = c("^Equity", "^Income", "^Expenses")
			)$net_worth,
			8125.39
		)
		expect_equal(
			net_worth_(file, c("2016-01-01", "2017-01-01", "2018-01-01"))$net_worth,
			c(5000, 4361.39, 6743.39)
		)
	})

	test_that(paste("net_worth keeps commodity of zero amounts using", toolchain), {
		skip_toolchain(file, toolchain)

		zero_file <- zero_amount_file(toolchain)
		on.exit(unlink(zero_file), add = TRUE)
		df <- net_worth_(zero_file)
		expect_equal(df$commodity, c("IRAUSD", "USD"))
		expect_equal(df$net_worth, c(0, 10))
	})
}

for (toolchain in c("ledger", "hledger")) {
	test_that(paste("net_worth groups by top-level account names with spaces using", toolchain), {
		skip_toolchain(NULL, toolchain)

		jfile <- tempfile(fileext = paste0(".", toolchain))
		on.exit(unlink(jfile), add = TRUE)
		writeLines(
			c(
				"2020-01-01 Opening",
				"    Assets Old:Cash  10 USD",
				"    Assets Old:Savings  20 USD",
				"    Liabilities:Card  -5 USD",
				"    Equity:Opening"
			),
			jfile
		)
		df <- ledger::net_worth(jfile, toolchain = toolchain)
		expect_named(df, c("date", "commodity", "net_worth", "assets old", "liabilities"))
		expect_equal(df[["assets old"]], 30)
	})
}
