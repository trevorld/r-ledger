ledger 2.2.0 (development)
==========================

Breaking Changes
----------------

* The `"bean-report_ledger"` and `"bean-report_hledger"` toolchains, deprecated since 2.0.13, are now defunct and throw an error. Use `toolchain = "beancount"` instead, which works with the `bean-query` included in `beancount` 2.x as well as with `beanquery` or `rustledger`.

Bug fixes and minor improvements
--------------------------------

* `net_worth()` now groups accounts by their full top-level account name even when it contains spaces or punctuation (e.g. `Assets Old:Cash` and `My-Bank:Checking` are now summed into `assets old` and `my-bank` columns instead of getting a column per account).
* `prune_coa()` and `prune_coa_string()` now return `""` for every account when `depth = 0` (instead of the top-level account), keep missing accounts as `NA` (instead of `"NA"`), and throw an error for a negative `depth`. `prune_coa_string()` also now returns an empty character vector for empty input instead of throwing an error.
* `register()` and `net_worth()` import errors now include the error message printed by the underlying command-line tool (e.g. `ledger` or `hledger`) instead of only its exit status.
* `register()`, `register_hledger()`, and `register_ledger()` now split the payee from the description at the first `|` (like `hledger` does), so a description may contain `|` and spaces around the `|` are optional (e.g. `Payee|Note` or `Payee | a | b`).
* `register_ledger()` now cleans up its temporary files on Windows.
* `register_ledger()` now passes the absolute path of the journal to `ledger` on Windows too, so relative `include` directives now resolve. It only falls back to running `ledger` on a temporary copy of the journal if `ledger` can't read the absolute path, as Cygwin builds of `ledger` before 3.5.0 can't (#38).

ledger 2.1.1
============

New features
------------

* For `beancount` files we now support `rustledger` (>= 0.15.0) in addition to `bean-query` (#28):

  + `net_worth()` and `register()` now support `toolchain = "bean-query"` and `toolchain = "rledger"` (in addition to `"ledger"`, `"hledger"`, and `"beancount"`).
  + `register_rledger()` added to support the `"rledger"` toolchain from `rustledger` (>= 0.15.0).
  + `register_bean_query()` added to explicitly support the `"bean-query"` toolchain that directly uses the `bean-query` binary.
  + `register_beancount()` continues to use `bean-query` if present but if `bean-query` is not present it now falls back to `rledger`.
    Hence the `"beancount"` toolchain now works if either `beanquery` or `rustledger` are installed.

ledger 2.0.13
=============

Deprecated features
-------------------

* The `"bean-report_ledger"` and `"bean-report_hledger"` toolchains are deprecated since `bean-report` was removed from `beancount` 3.0.
  Use the `"beancount"` toolchain that uses `bean-query` instead.

New features
------------

* `register_ledger()` now imports a transaction `code` column (#25).

Bug fixes and minor improvements
--------------------------------

* `register_ledger()` now extracts marks that are embedded in the descriptions which
  `ledger`'s csv output sometimes does when when both transaction codes and marks are present in the transaction.

ledger 2.0.11
=============

* ``register_beancount()`` and ``register_hledger()`` now import a transaction `id` column (#21).
  Thanks @vikasrawal for suggestion.
* ``register_beancount()`` now coerces the `date` column to a "Date" object.
  ``register_ledger()`` and ``register_hledger()`` already did so.
* ``register_ledger()`` now trims the `comment` column with `stringr::str_trim()`.

ledger 2.0.9
============

* The R package `{rio}` has been downgraded from "Imports" to "Suggests".
  Users who want to use `rio::import()` or `rio::convert()`
  will need to manually install `{rio}`.

ledger 2.0.7
============

* Fixes importing ``hledger`` date for newer versions of ``hledger`` (#19).
  Thanks @chrislloyd for bug report and patch.

ledger 2.0.6
============

* Fixes bug when importing ``hledger`` files with amounts that use comma decimal marks and/or commodity prefixes (#18).
  Thanks @StefanBRas for bug report.
* System dependency for importing ``hledger`` files has been relaxed to ``hledger (>= 1.2)``.  Previously depended on ``hledger (>=1.4)``.

ledger 2.0.4
============

* For ``beancount`` files read in with ``register_beancount()`` with the end ``date`` argument set
  we no longer use any price directives on the end date to determine market value
  but only those strictly before the end date.
  This matches the filtering of transactions and the new ``hledger`` market value behavior.

ledger 2.0.2
============

* For ``ledger`` files ``register()`` no longer filters out transactions with amount equal to zero (#13).

ledger 2.0.0
============

Breaking changes
----------------

* Now ``register()`` returns a ``tibble`` instead of a ``data.frame``.
* By default now reads in ``beancount`` files using the output from ``bean-query``
  instead of ``bean-report`` followed up by ``hledger``.
* Most users of the ``ledger`` R package won't need to change any code.

New functions
-------------

* Now has ``prune_coa`` and ``prune_coa_string`` functions to help simplify plaintext accounting "Chart of Accounts" names to a given maximum depth.
* Lower level ``register_beancount()``, ``register_ledger()``, and ``register_hledger()`` functions are now exported (and documented).

Minor improvements and fixes
----------------------------

* ``register()`` now has a ``date`` argument than can be used to exclude transactions
  (and implicitly price statements) before that date.
* ``register()`` now preserves transaction comments when importing ledger files (#16).  Thanks Jenya Sovetkin for patch.
* ``register()`` now preserves tags when importing beancount files.

ledger 1.0.1
============

* Initial release on CRAN.

ledger 0.8.0
============

* Implemented a workaround to get ``register()`` working with ``ledger `` and ``bean-report`` on Windows (#15).

ledger 0.7.0
============

* Removed ``regex`` argument from ``net_worth`` while adding ``include``, ``exlude``, and ``ignore_case`` arguments.

ledger 0.6.0
============

* Add ``toolchain`` argument to ``register()`` and ``net_worth()``.
* Add new columns to ``net_worth``.

ledger 0.5.3
============

* Removed ``include_cleared``, ``include_pending``, ``include_unmarked``, ``convert_to_cost``, and ``convert_to_market_value`` arguments from ``register()`` (#6).
* Added ``flags`` arguments to ``register()`` (#6).
* Added a new ``mark`` column to imported data frames with values ``"*"``, ``"!"``, or ``""`` (#6).
* For hledger/beancount files added new ``historical_cost``, ``hc_commodity``, ``market_value`` and ``mv_commodity`` columns (#6).
* Wrote and exported S3 methods so can use ``rio::import()`` to read in registers (#7).
* Now throws an error if required binaries not found (#8).
* Fixed bug in importing hledger or beancount files (now automatically casts ``amount`` field to numeric).
* Added new ``net_worth()`` function.



