#!/bin/bash
# Runs the decision filter of rerun-no-runner.yml on the jobs of real past runs of
# this repository (attempt 1), so the rule is checked against what GitHub reported.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
filter=$(ruby -ryaml -e 'puts YAML.load_file(ARGV[0])["jobs"]["rerun"]["steps"][0]["env"]["DECISION"]' "$here/../workflows/rerun-no-runner.yml")
decide() { jq -r "$filter" < "$1"; }
fail=0
check() { # run-id, expected, why
  got=$(decide "$here/fixtures/jobs-$1-attempt1.json")
  if [ "$got" = "$2" ]; then echo "ok   run $1: $got ($3)"; else echo "FAIL run $1: got $got, want $2 ($3)" >&2; fail=1; fi
}
check 50116950480 rerun "ci tap job cancelled, no runner, no steps"
check 50060217033 rerun "update job cancelled, no runner, no steps"
check 50103555742 leave "update job failed on a runner, with steps"
# A real failure beside a no-runner job: the failed job decides.
mixed=$(mktemp)
jq -s '{jobs: (.[0].jobs + .[1].jobs)}' "$here/fixtures/jobs-50116950480-attempt1.json" "$here/fixtures/jobs-50103555742-attempt1.json" > "$mixed"
if [ "$(decide "$mixed")" = leave ]; then echo "ok   no-runner job beside a failed job: leave"; else echo "FAIL mixed run" >&2; fail=1; fi
# A no-runner job beside a job that timed out after getting a runner is not a no-runner run.
timed=$(mktemp); trap 'rm -f "$mixed" "$timed"' EXIT
jq -s '{jobs: (.[0].jobs + [.[0].jobs[0] | .name = "other" | .conclusion = "timed_out" | .runner_name = "GitHub Actions 1"])}' "$here/fixtures/jobs-50116950480-attempt1.json" > "$timed"
if [ "$(decide "$timed")" = leave ]; then echo "ok   no-runner job beside a timed-out job: leave"; else echo "FAIL timed-out mix" >&2; fail=1; fi
exit $fail
