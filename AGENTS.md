# Agent instructions

Homebrew tap. Workflows and their tests live in `.github/`; `README.md` describes the tap.

## Rules and their enforcers

| Rule | Enforcer |
| --- | --- |
| Test stand-ins record each argument separately (no `"$*"` recorded or matched) | `.github/scripts/check-test-stubs.sh` (2) |
| Gitleaks workflow design | roborev (5) |

The number is the enforcement rung: 1 make it impossible, 2 a lint or CI check whose error names the fix, 3 a test, 4 a written rule only, 5 the reviewer (semantic judgement). A class that recurs despite its enforcer means the enforcer is wrong: fix it rather than add a second rule.
