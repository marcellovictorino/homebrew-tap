#!/bin/bash
# Exercises update-tap.sh and check-formulas.sh against stubbed gh, curl and
# brew (no network, no Homebrew changes), in a scratch git repository whose
# origin is a local bare repository.
#
# Why: one formula whose release lookup or build failed used to hold back
# every formula's update; a scan-rejected candidate must also stay unpublished.
# A formula with a placeholder checksum must fail before Homebrew is touched.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/bin" "$work/tap"

cat > "$work/bin/gh" <<'STUB'
#!/bin/bash
if [[ "$1" == api && "$2" == repos/o/scanfail/contents/Formula/scanfail-template.rb\?ref=v0.6.0 ]]; then
  if [[ "$#" -ne 4 || "$3" != -H || "$4" != 'Accept: application/vnd.github.raw' ]]; then
    echo "unexpected formula-template arguments" >&2
    exit 2
  fi
  cat <<'FORMULA'
class X < Formula
  url "https://github.com/o/scanfail/archive/refs/tags/v0.6.0.tar.gz"
  sha256 "1111111111111111111111111111111111111111111111111111111111111111" # placeholder
  # scan-failure
end
FORMULA
  exit
fi
if [[ "$1" == release && "$2" == view && "$3" == --repo ]]; then
  if [[ "$#" -ne 8 || "$5" != --json || "$6" != tagName || "$7" != --jq || "$8" != .tagName ]]; then
    echo "unexpected gh release view arguments" >&2
    exit 2
  fi
  case "$4" in
    o/a|o/badbuild|o/scanfail|o/zzclean) echo v0.6.0 ;;
    o/b) echo v2.0.0 ;;
    o/same) echo v0.5.0 ;;
    o/broken) echo "HTTP 401: Bad credentials" >&2; exit 1 ;;
    *) echo "unexpected gh release view repo: $4" >&2; exit 2 ;;
  esac
  exit
fi
if [[ "$1" == api ]]; then
  case "$2" in
    repos/*/commits/*)
      if [[ "$#" -ne 4 || "$3" != --jq || "$4" != .sha ]]; then
        echo "unexpected gh api commit arguments" >&2
        exit 2
      fi ;;
  esac
  case "$2" in
    repos/o/a/commits/v0.6.0) echo aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa ;;
    repos/o/b/commits/v2.0.0) echo bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb ;;
    repos/o/badbuild/commits/v0.6.0) echo cccccccccccccccccccccccccccccccccccccccc ;;
    repos/o/scanfail/commits/v0.6.0) echo dddddddddddddddddddddddddddddddddddddddd ;;
    repos/o/zzclean/commits/v0.6.0) echo eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee ;;
    *) echo "unexpected gh api path: $2" >&2; exit 2 ;;
  esac
  exit
fi
echo "unexpected gh command: $1" >&2
exit 2
STUB
cat > "$work/bin/curl" <<'STUB'
#!/bin/bash
printf "archive bytes for %s" "${@: -1}"
STUB
cat > "$work/bin/gitleaks" <<'STUB'
#!/bin/bash
if [[ "$#" -ne 8 || "$1" != dir || "$3" != --config || "$4" != .gitleaks.toml ||
      "$5" != --ignore-gitleaks-allow || "$6" != --redact || "$7" != --exit-code || "$8" != 1 ]]; then
  echo "unexpected Gitleaks arguments" >&2
  exit 2
fi
[ -f "$2" ] || exit 2
printf '%s\n' "$2" >> "$GITLEAKS_LOG"
if grep -q 'scan-failure' "$2"; then
  echo "fixture finding" >&2
  exit 1
fi
STUB
export GITLEAKS_LOG="$work/gitleaks.log"
# brew: nothing installed; every step succeeds except installing "badbuild".
cat > "$work/bin/brew" <<STUB
#!/bin/bash
# One line per call, arguments joined by a unit separator, so the log keeps argument boundaries.
{ printf '%s\037' brew "\$@"; echo; } >> "$work/brew.log"
case "\$1" in
  --repo) echo "$work/scratch-tap" ;;
  trust) exit 1 ;;
  install)
    if [[ "\$#" -ne 3 || "\$2" != --build-from-source ]]; then echo "unexpected brew install arguments" >&2; exit 2; fi
    case "\$3" in */badbuild) echo "build failed" >&2; exit 1 ;; esac ;;
esac
exit 0
STUB
chmod +x "$work/bin/"*
export PATH="$work/bin:$PATH"

old=$(printf '1%.0s' {1..64}); zc=$(printf '0%.0s' {1..40})
cd "$work/tap"
git init -q -b main
git config user.name test; git config user.email test@example.invalid
mkdir Formula
mk() { # name repo version
  printf '# updater: %s\nclass X < Formula\n  url "https://github.com/%s/archive/refs/tags/v%s.tar.gz"\n  sha256 "%s"\n  COMMIT = "%s".freeze\nend\n' \
    "$2" "$2" "$3" "$old" "$zc" > "Formula/$1.rb"
}
mk a o/a 0.5.0
mk b o/b 1.0.0
mk badbuild o/badbuild 0.5.0
mk broken o/broken 0.5.0
mk same o/same 0.5.0
printf '%s\n' \
  '# updater: o/scanfail' \
  '# template: Formula/scanfail-template.rb' \
  'class X < Formula' \
  '  url "https://github.com/o/scanfail/archive/refs/tags/v0.5.0.tar.gz"' \
  "  sha256 \"$old\"" \
  "  COMMIT = \"$zc\".freeze" \
  'end' > Formula/scanfail.rb
mk zzclean o/zzclean 0.5.0
git add -A; git commit -qm start
git init -q --bare "$work/origin.git"
git remote add origin "$work/origin.git"
git push -q origin main
cp -R Formula "$work/before"

fail() { echo "FAIL: $*" >&2; exit 1; }
if out=$("$here/update-tap.sh" 2>&1); then fail "run with failed formulas exited 0"; fi
echo "$out"

# Each updated formula is its own commit, touching only its own file, pushed.
log=$(git --git-dir="$work/origin.git" log --format='%s' main)
[ "$(echo "$log" | head -n3)" = "$(printf 'chore(zzclean): update to the latest release\nchore(b): update to the latest release\nchore(a): update to the latest release')" ] \
  || fail "pushed commits: $log"
for n in a b zzclean; do
  files=$(git --git-dir="$work/origin.git" log --format= --name-only --grep="^chore($n):" main)
  [ "$files" = "Formula/$n.rb" ] || fail "$n commit touched: $files"
done
grep -q 'tags/v0.6.0.tar.gz' Formula/a.rb || fail "a: not bumped"
grep -q 'tags/v2.0.0.tar.gz' Formula/b.rb || fail "b: not bumped"
grep -q 'tags/v0.6.0.tar.gz' Formula/zzclean.rb || fail "zzclean: not bumped after scan failure"
# Failed formulas are left as they were, uncommitted, and named.
for n in badbuild broken same scanfail; do
  cmp -s "Formula/$n.rb" "$work/before/$n.rb" || fail "$n: changed but should not"
done
pushed_log=$(git --git-dir="$work/origin.git" log --format='%s' main)
if [[ "$pushed_log" == *"chore(scanfail):"* ]]; then
  fail "scan rejected by Gitleaks was pushed"
fi
# The recorder and this needle must agree on the format, or the guard below can never fire.
grep -Fqx "$(printf '%s\037' brew install --build-from-source local/formula-check/badbuild)" "$work/brew.log" ||
  fail "brew.log has no record of the badbuild install call"
if grep -Fqx "$(printf '%s\037' brew install --build-from-source local/formula-check/scanfail)" "$work/brew.log"; then
  fail "scan-rejected formula reached its build check"
fi
for n in a b scanfail zzclean; do
  grep -Fqx "Formula/$n.rb" "$work/gitleaks.log" || fail "$n: candidate formula was not scanned"
done
[ -z "$(git status --porcelain)" ] || fail "working copy not clean: $(git status --porcelain)"
[[ "$out" == *"error: not updated: badbuild broken scanfail"* ]] || fail "failures not named"

# An edit already in the working copy is neither discarded nor published.
echo "# local edit" >> Formula/same.rb
head=$(git rev-parse HEAD)
if "$here/update-tap.sh" >/dev/null 2>&1; then fail "run with an uncommitted formula edit exited 0"; fi
grep -q '^# local edit$' Formula/same.rb || fail "uncommitted edit discarded"
[ "$(git rev-parse HEAD)" = "$head" ] || fail "committed despite an uncommitted edit"
git checkout -q -- Formula/same.rb

# A formula for a release not yet tagged (all-zero checksum) fails the check
# before Homebrew is touched.
: > "$work/brew.log"
sed -i.bak "s/$old/$(printf '0%.0s' {1..64})/" Formula/same.rb
if out=$("$here/check-formulas.sh" Formula/same.rb 2>&1); then fail "placeholder formula passed the check"; fi
[[ "$out" == *"tag the project's release first"* ]] || fail "placeholder message: $out"
[ ! -s "$work/brew.log" ] || fail "brew touched for a placeholder: $(cat "$work/brew.log")"
echo "PASS"
