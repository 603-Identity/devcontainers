#!/usr/bin/env bash
# shellcheck disable=SC1091,SC2016
# Offline tests for .github/scripts/trivy-prune.sh (the delete-only engine of the weekly bump's
# stale-exception leg). Needs bash, GNU coreutils and yq (mikefarah).
set -uo pipefail
# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
suite trivy-prune

SCRIPT="$ROOT_DIR/.github/scripts/trivy-prune.sh"
S=$(mktemp -d)
trap 'rm -rf "$S"' EXIT
T=$'\t'

BASE="$S/base.yaml"
cat >"$BASE" <<'YAML'
# header comment
#
# more header
vulnerabilities:
  - id: CVE-2026-0001
    paths: ["usr/local/bin/tofu"]
    statement: "one"
    expired_at: 2026-12-17
  - id: CVE-2026-0002
    paths: ["usr/local/bin/tofu"]
    statement: "two"
    expired_at: 2026-12-17
  - id: CVE-2026-0003
    paths: ["usr/local/bin/tofu"]
    statement: "three"
    expired_at: 2026-12-17
  - id: CVE-2026-0004
    paths: ["usr/local/bin/gh"]
    statement: "four"
    expired_at: 2026-12-17
  - id: CVE-2026-0004
    paths: ["usr/local/bin/other", "usr/local/bin/more"]
    statement: "four again"
    expired_at: 2026-12-17
secrets: []
YAML

prune() { # prune <args...>: sets RC, ERR
  RC=0
  bash "$SCRIPT" "$@" >"$S/stdout" 2>"$S/stderr" || RC=$?
  ERR=$(cat "$S/stderr")
}
stale() { printf '%s\n' "$@" >"$S/stale.tsv"; } # one stale line per argument
apply() { rm -f "$S/out.yaml" "$S/report.txt"; prune apply "${1:-$BASE}" "$S/stale.tsv" "$S/out.yaml" "$S/report.txt"; }
wrote_nothing() { if [ -e "$S/out.yaml" ] || [ -e "$S/report.txt" ]; then echo no; else echo yes; fi; }
without() { # without <file> <first-line-regex> <count>: the file minus a block of lines starting at the match
  awk -v re="$2" -v n="$3" '$0 ~ re {skip = n} skip > 0 {skip--; next} {print}' "$1"
}

# --- apply removes exactly the listed entries -------------------------------------------------------
stale "CVE-2026-0002${T}usr/local/bin/tofu"
apply
assert_rc "apply one entry" 0 "$RC"
assert_eq "apply one entry: only that entry is gone, the rest byte-identical" "$(without "$BASE" 'id: CVE-2026-0002' 4)" "$(cat "$S/out.yaml")"
assert_eq "apply one entry: the report" "CVE-2026-0002${T}usr/local/bin/tofu"$'\n'"unmatched 0" "$(cat "$S/report.txt")"
assert_eq "apply: nothing on stdout" "0" "$(wc -c <"$S/stdout" | tr -d ' ')"
assert_eq "apply: nothing on stderr" "" "$ERR"

# an id carried by several entries: the path match picks the one
stale "CVE-2026-0004${T}usr/local/bin/other${T}usr/local/bin/more"
apply
assert_rc "apply by path among entries sharing an id" 0 "$RC"
assert_eq "apply by path: only the entry with those paths goes, the rest byte-identical" "$(head -n 20 "$BASE"; echo 'secrets: []')" "$(cat "$S/out.yaml")"
assert_eq "apply by path: the first CVE-2026-0004 entry stays" "1" "$(grep -c 'paths: \["usr/local/bin/gh"\]' "$S/out.yaml")"
stale "CVE-2026-0004${T}usr/local/bin/more${T}usr/local/bin/other"
apply
assert_rc "apply with the paths in another order" 0 "$RC"
assert_eq "apply with the paths in another order: nothing removed" "$(cat "$BASE")" "$(cat "$S/out.yaml")"
assert_eq "apply with the paths in another order: unmatched 1" "unmatched 1" "$(cat "$S/report.txt")"

# consecutive entries sharing one path: only the stale id's entry goes, its neighbours stay
stale "CVE-2026-0002${T}usr/local/bin/tofu"
apply
assert_eq "apply among same-path neighbours: neighbours kept" "2" "$(grep -cE 'id: CVE-2026-000[13]$' "$S/out.yaml")"
assert_eq "apply among same-path neighbours: the stale id is gone" "0" "$(grep -c 'CVE-2026-0002' "$S/out.yaml")"
assert_eq "apply among same-path neighbours: the result is the original minus the one entry" "$(without "$BASE" 'id: CVE-2026-0002' 4)" "$(cat "$S/out.yaml")"

# several lines, some unmatched, in any order
stale "CVE-2026-0003${T}usr/local/bin/tofu" "CVE-2026-9999${T}nope" "CVE-2026-0001${T}usr/local/bin/tofu"
apply
assert_rc "apply several lines" 0 "$RC"
assert_eq "apply several lines: report in file order with the unmatched count" "CVE-2026-0001${T}usr/local/bin/tofu"$'\n'"CVE-2026-0003${T}usr/local/bin/tofu"$'\n'"unmatched 1" "$(cat "$S/report.txt")"
assert_eq "apply several lines: the header stays" "$(head -4 "$BASE")" "$(head -4 "$S/out.yaml")"

# an empty stale file changes nothing
: >"$S/stale.tsv"
apply
assert_rc "apply an empty stale file" 0 "$RC"
assert_eq "apply an empty stale file: identical" "$(cat "$BASE")" "$(cat "$S/out.yaml")"
assert_eq "apply an empty stale file: unmatched 0" "unmatched 0" "$(cat "$S/report.txt")"

# the only entry can be removed
cat >"$S/only.yaml" <<'YAML'
# keep me
vulnerabilities:
  - id: CVE-2026-0001
    paths: ["p/q"]
    statement: "one"
    expired_at: 2026-12-17
YAML
stale "CVE-2026-0001${T}p/q"
apply "$S/only.yaml"
assert_rc "apply the only entry" 0 "$RC"
assert_eq "apply the only entry: the key stays, the list is empty" "# keep me"$'\n'"vulnerabilities:" "$(cat "$S/out.yaml")"
prune check "$S/only.yaml" "$S/out.yaml"
assert_rc "check accepts removing the only entry" 0 "$RC"
printf 'vulnerabilities: []\n' >"$S/after-empty.yaml"
printf 'vulnerabilities:\n  - id: CVE-2026-0001\n    paths: ["p"]\n' >"$S/before-one.yaml"
prune check "$S/before-one.yaml" "$S/after-empty.yaml"
assert_rc "check refuses a changed line even to an empty list" 1 "$RC"

# an entry with no paths or odd paths can never match
printf 'vulnerabilities:\n  - id: CVE-2026-0001\n    statement: "x"\n  - id: CVE-2026-0002\n    paths: "scalar"\n' >"$S/nopaths.yaml"
stale "CVE-2026-0001${T}x" "CVE-2026-0002${T}scalar"
apply "$S/nopaths.yaml"
assert_rc "apply entries without a list of paths" 0 "$RC"
assert_eq "apply entries without a list of paths: unchanged" "$(cat "$S/nopaths.yaml")" "$(cat "$S/out.yaml")"

# --- apply refuses ----------------------------------------------------------------------------------
refuses() { # refuses <description> <stale lines...>
  local d=$1
  shift
  stale "$@"
  apply
  assert_rc "apply refuses $d" 1 "$RC"
  assert_eq "apply refuses $d: nothing written" "yes" "$(wrote_nothing)"
  assert_eq "apply refuses $d: one reason line" "1" "$(wc -l <"$S/stderr" | tr -d ' ')"
}
refuses "workflow-command text in an id" "::error::x${T}p"
refuses "a lower-case id" "cve-2026-0001${T}p"
refuses "an id over 64 characters" "CVE-$(printf 'A%.0s' {1..70})${T}p"
refuses "a duplicate" "CVE-2026-0001${T}p" "CVE-2026-0001${T}p"
refuses "a glob star" "CVE-2026-0001${T}usr/*/tofu"
refuses "a glob question mark" "CVE-2026-0001${T}usr/?/tofu"
refuses "a glob bracket" "CVE-2026-0001${T}usr/[a]/tofu"
refuses "a glob brace" "CVE-2026-0001${T}usr/{a,b}/tofu"
refuses "a comma" "CVE-2026-0001${T}a,b"
refuses "a path over 256 characters" "CVE-2026-0001${T}$(printf 'a%.0s' {1..257})"
refuses "a path outside the keep set" "CVE-2026-0001${T}a|b"
refuses "a carriage return in a path" "CVE-2026-0001${T}a"$'\r'
refuses "an id with no path" "CVE-2026-0001"
refuses "an empty path field" "CVE-2026-0001${T}"
refuses "an empty middle field" "CVE-2026-0001${T}a${T}${T}b"
refuses "a blank line" ""
refuses "a bad line after a good one" "CVE-2026-0001${T}p" "bad"
# one more than the cap
: >"$S/stale.tsv"
for n in $(seq 1 1001); do printf 'CVE-2026-%s\tp\n' "$n" >>"$S/stale.tsv"; done
apply
assert_rc "apply refuses 1001 lines" 1 "$RC"
assert_eq "apply refuses 1001 lines: nothing written" "yes" "$(wrote_nothing)"
head -n 1000 "$S/stale.tsv" >"$S/stale1000.tsv"
mv "$S/stale1000.tsv" "$S/stale.tsv"
apply
assert_rc "apply accepts 1000 lines" 0 "$RC"

# a comment inside a deletion range
cat >"$S/comment.yaml" <<'YAML'
vulnerabilities:
  - id: CVE-2026-0001
    paths: ["p"]
    # a note on this entry
    statement: "one"
  - id: CVE-2026-0002
    paths: ["q"]
YAML
stale "CVE-2026-0001${T}p"
apply "$S/comment.yaml"
assert_rc "apply refuses a comment in a deletion range" 1 "$RC"
assert_eq "apply refuses a comment in a deletion range: nothing written" "yes" "$(wrote_nothing)"
stale "CVE-2026-0002${T}q"
apply "$S/comment.yaml"
assert_rc "apply deletes an entry elsewhere in a file whose other entry holds a comment" 0 "$RC"
# a blank line inside a deletion range
printf 'vulnerabilities:\n  - id: CVE-2026-0001\n    paths: ["p"]\n\n  - id: CVE-2026-0002\n    paths: ["q"]\n' >"$S/blank.yaml"
stale "CVE-2026-0001${T}p"
apply "$S/blank.yaml"
assert_rc "apply refuses a blank line in a deletion range" 1 "$RC"
# a column-0 comment after the last entry is not part of its range
printf 'vulnerabilities:\n  - id: CVE-2026-0001\n    paths: ["p"]\n# trailing note\nsecrets: []\n' >"$S/trail.yaml"
apply "$S/trail.yaml"
assert_rc "apply: a column-0 comment ends the range" 0 "$RC"
assert_eq "apply: the column-0 comment is kept" "vulnerabilities:"$'\n'"# trailing note"$'\n'"secrets: []" "$(cat "$S/out.yaml")"

# a count mismatch: an entry written in flow style has no `  - id:` line
printf 'vulnerabilities:\n  - id: CVE-2026-0001\n    paths: ["p"]\n  - {id: CVE-2026-0002, paths: ["q"]}\n' >"$S/flow.yaml"
stale "CVE-2026-0001${T}p"
apply "$S/flow.yaml"
assert_rc "apply refuses a count mismatch" 1 "$RC"
assert_eq "apply refuses a count mismatch: nothing written" "yes" "$(wrote_nothing)"
# an id line that is not the entry's own start: a second `  - id:` line inside a block scalar
printf 'vulnerabilities:\n  - id: CVE-2026-0001\n    paths: ["p"]\n    statement: |\n      x\n  - id: CVE-2026-0002\n    paths: ["q"]\n  - id:\n' >"$S/idnull.yaml"
apply "$S/idnull.yaml"
assert_rc "apply: an entry with a null id and no paths never matches" 0 "$RC"

# anchors, aliases and merge keys
printf 'base: &b\n  expired_at: 2099-01-01\nvulnerabilities:\n  - id: CVE-2026-0001\n    paths: ["p"]\n    <<: *b\n' >"$S/anchor.yaml"
stale "CVE-2026-0001${T}p"
apply "$S/anchor.yaml"
assert_rc "apply refuses anchors, aliases and merge keys" 1 "$RC"
assert_eq "apply refuses anchors: nothing written" "yes" "$(wrote_nothing)"
printf 'vulnerabilities: nope\n' >"$S/scalar.yaml"
apply "$S/scalar.yaml"
assert_rc "apply refuses a scalar vulnerabilities" 1 "$RC"
printf '%s' $'vulnerabilities:\n  - id: CVE-2026-0001\n    paths: ["p"]' >"$S/nonl.yaml"
apply "$S/nonl.yaml"
assert_rc "apply refuses a file with no final newline" 1 "$RC"
printf -- '- a\n' >"$S/list.yaml"
apply "$S/list.yaml"
assert_rc "apply refuses a top-level list" 1 "$RC"

# the stale file is validated before the ignore file is read
stale "bad"
apply "$S/anchor.yaml"
assert_eq "apply validates the stale file first (its reason, not the ignore file's)" "trivy-prune: refused: a stale line has fewer than two fields" "$ERR"

# the reason line never carries a value from the inputs
stale "::error::boom${T}p"
apply
assert_eq "apply: the reason line holds no input value" "no" "$(case $ERR in *boom*) echo yes ;; *) echo no ;; esac)"

# --- check ------------------------------------------------------------------------------------------
stale "CVE-2026-0002${T}usr/local/bin/tofu"
apply
cp "$S/out.yaml" "$S/good.yaml"
prune check "$BASE" "$S/good.yaml"
assert_rc "check accepts a true deletion" 0 "$RC"
prune check "$BASE" "$BASE"
assert_rc "check accepts no change" 0 "$RC"
assert_eq "check: silent on success" "0" "$(cat "$S/stdout" "$S/stderr" | wc -c | tr -d ' ')"
stale "CVE-2026-0001${T}usr/local/bin/tofu" "CVE-2026-0003${T}usr/local/bin/tofu" "CVE-2026-0004${T}usr/local/bin/gh" "CVE-2026-0004${T}usr/local/bin/other${T}usr/local/bin/more"
apply
prune check "$BASE" "$S/out.yaml"
assert_rc "check accepts deleting every entry" 0 "$RC"

check_refuses() { # check_refuses <description> <after file>
  prune check "$BASE" "$2"
  assert_rc "check refuses $1" 1 "$RC"
}
sed 's/CVE-2026-0003/CVE-2026-0033/' "$BASE" >"$S/t1.yaml"; check_refuses "an edited id" "$S/t1.yaml"
sed 's/"four"/"FOUR"/' "$BASE" >"$S/t2.yaml"; check_refuses "an edited field of a kept entry" "$S/t2.yaml"
sed 's/^# header comment/# header changed/' "$BASE" >"$S/t3.yaml"; check_refuses "a changed header" "$S/t3.yaml"
sed 's/^secrets: \[\]/secrets: [{id: X}]/' "$BASE" >"$S/t4.yaml"; check_refuses "another top-level key" "$S/t4.yaml"
cp "$BASE" "$S/t5.yaml"
printf '  - id: CVE-2026-7777\n    paths: ["usr/local/bin/new"]\n    statement: "added"\n    expired_at: 2026-12-17\n' >"$S/new-entry"
awk -v f="$S/new-entry" '/^secrets:/ { while ((getline l < f) > 0) print l } {print}' "$BASE" >"$S/t5.yaml"; check_refuses "an added entry" "$S/t5.yaml"
awk '/id: CVE-2026-0003/ && !d { print; d = 1; getline; next } {print}' "$BASE" >"$S/t6.yaml"; check_refuses "a part of an entry deleted" "$S/t6.yaml"
awk '/statement: "two"/ { next } {print}' "$BASE" >"$S/t7.yaml"; check_refuses "a line deleted from a kept entry" "$S/t7.yaml"
grep -v '^# more header$' "$BASE" >"$S/t8.yaml"; check_refuses "a deleted header line" "$S/t8.yaml"
awk '/id: CVE-2026-0003/ {skip = 4} skip > 0 {skip--; next} /id: CVE-2026-0002/ {hold = 1} {print}' "$BASE" >"$S/t9.yaml"
cp "$S/t9.yaml" "$S/t9ok.yaml"
prune check "$BASE" "$S/t9ok.yaml"
assert_rc "check accepts a different true deletion" 0 "$RC"
{ sed -n '1,4p' "$BASE"; sed -n '9,12p' "$BASE"; sed -n '5,8p' "$BASE"; sed -n '13,$p' "$BASE"; } >"$S/t10.yaml"; check_refuses "reordered entries" "$S/t10.yaml"
cat "$BASE" "$BASE" >"$S/t11.yaml"; check_refuses "a duplicated file" "$S/t11.yaml"
# deleting a neighbour sharing the same path together with the stale entry
without "$BASE" 'id: CVE-2026-0001' 8 >"$S/t12.yaml"
prune check "$BASE" "$S/t12.yaml"
assert_rc "check accepts two whole neighbouring entries deleted (a pure deletion)" 0 "$RC"
# a stale-only AFTER versus one that also drops a same-path neighbour: the second is not what apply makes
stale "CVE-2026-0002${T}usr/local/bin/tofu"
apply
assert_eq "an AFTER that also drops a same-path neighbour differs from the apply result" "no" "$(cmp -s "$S/out.yaml" <(without "$BASE" 'id: CVE-2026-0002' 8) && echo yes || echo no)"
# a deletion that takes an entry's trailing comment with it
printf 'vulnerabilities:\n  - id: CVE-2026-0001\n    paths: ["p"]\n    # note\n  - id: CVE-2026-0002\n    paths: ["q"]\n' >"$S/cb.yaml"
printf 'vulnerabilities:\n  - id: CVE-2026-0002\n    paths: ["q"]\n' >"$S/ca.yaml"
prune check "$S/cb.yaml" "$S/ca.yaml"
assert_rc "check refuses a deleted run that holds a comment" 1 "$RC"
# a different vulnerabilities reading with the same lines is impossible, but anchors in AFTER are refused
printf 'base: &b\n  x: 1\nvulnerabilities:\n  - id: CVE-2026-0001\n    paths: ["p"]\n    <<: *b\n' >"$S/anc2.yaml"
printf 'base: &b\n  x: 1\nvulnerabilities:\n' >"$S/anc2-after.yaml"
prune check "$S/anc2.yaml" "$S/anc2-after.yaml"
assert_rc "check refuses anchors and merge keys" 1 "$RC"
prune check "$BASE" "$S/scalar.yaml"
assert_rc "check refuses a scalar vulnerabilities in AFTER" 1 "$RC"

# --- usage errors -----------------------------------------------------------------------------------
prune
assert_rc "no subcommand" 2 "$RC"
prune frobnicate a b
assert_rc "an unknown subcommand" 2 "$RC"
prune apply "$BASE" "$S/stale.tsv" "$S/o"
assert_rc "apply with three arguments" 2 "$RC"
prune apply "$BASE" "$S/stale.tsv" "$S/o" "$S/r" extra
assert_rc "apply with five arguments" 2 "$RC"
prune apply "$S/missing.yaml" "$S/stale.tsv" "$S/o" "$S/r"
assert_rc "apply with an unreadable ignore file" 2 "$RC"
prune apply "$BASE" "$S/missing.tsv" "$S/o" "$S/r"
assert_rc "apply with an unreadable stale file" 2 "$RC"
prune check "$BASE"
assert_rc "check with one argument" 2 "$RC"
prune check "$BASE" "$BASE" extra
assert_rc "check with three arguments" 2 "$RC"
prune check "$BASE" "$S/missing.yaml"
assert_rc "check with an unreadable file" 2 "$RC"

summary
