zero_amount_file <- function(toolchain) {
	lines <- c(
		"2016-08-18 * Payroll",
		"  Assets:Checking     10.00 USD",
		"  Income:Salary      -10.00 USD",
		"  Assets:PreTax401k    0.00 IRAUSD"
	)
	if (toolchain %in% c("beancount", "bean-query", "rledger")) {
		lines[1] <- '2016-08-18 * "Payroll"'
		accounts <- c("Assets:Checking", "Income:Salary", "Assets:PreTax401k")
		lines <- c(paste("2016-01-01 open", accounts), "", lines)
		ext <- ".beancount"
	} else {
		ext <- paste0(".", toolchain)
	}
	file <- tempfile(fileext = ext)
	writeLines(lines, file)
	file
}
