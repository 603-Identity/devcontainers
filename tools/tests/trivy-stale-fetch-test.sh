#!/usr/bin/env bash
# shellcheck disable=SC1091,SC2016
# Offline tests for .github/scripts/trivy-stale-fetch.sh. The real script runs against a fake `gh`
# first on PATH that serves fixtures from a scratch directory and logs its calls; the artifact zips
# are built here with python3's zipfile. No network. Needs bash, jq, unzip and python3.
set -uo pipefail
# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
suite trivy-stale-fetch

SCRIPT="$ROOT_DIR/.github/scripts/trivy-stale-fetch.sh"
REPO=603-Identity/devcontainers
WFPATH=.github/workflows/trivy-daily.yml
BUMP=$(printf 'c%.0s' $(seq 40))
S=$(mktemp -d)
trap 'rm -rf "$S"' EXIT
mkdir -p "$S/bin"

# Fake gh: `gh api PATH [--jq F]`. Fixtures under $FX: runs.json, compare.<sha>, art.<id>.json,
# zip.<artifact id>; a `<name>.rc` file next to one makes that call fail with that code.
cat >"$S/bin/gh" <<'EOF2'
#!/usr/bin/env bash
printf 'gh %s\n' "$*" >>"$FX/calls.log"
[ "${1:-}" = api ] || exit 2
path=$2
serve() { # serve <fixture file>
  local rc=0
  [ ! -f "$1.rc" ] || rc=$(cat "$1.rc")
  [ "$rc" = 0 ] || { echo "HTTP 500 secret-api-value" >&2; exit "$rc"; }
  [ -f "$1" ] || { echo "HTTP 404" >&2; exit 1; }
  cat "$1"
}
case $path in
  repos/*/actions/workflows/trivy-daily.yml/runs\?event=schedule\&status=success\&per_page=30) serve "$FX/runs.json" ;;
  repos/*/compare/*) sha=${path#*/compare/}; sha=${sha%%...*}; serve "$FX/compare.$sha" ;;
  repos/*/actions/runs/*/artifacts*) id=${path#*/runs/}; id=${id%%/*}; serve "$FX/art.$id.json" ;;
  repos/*/actions/artifacts/*/zip) id=${path#*/artifacts/}; id=${id%%/*}; serve "$FX/zip.$id" ;;
  *) echo "fake gh: unsupported $path" >&2; exit 2 ;;
esac
EOF2
chmod +x "$S/bin/gh"

sha() { local i out=; for ((i = 0; i < 40; i++)); do out+=$1; done; printf '%s' "$out"; } # sha a -> forty a's

mkzip() { # mkzip FILE MEMBER[=SIZE]...  (members hold SIZE bytes of x, default a short list)
  python3 -I - "$@" <<'PY'
import sys, zipfile
f = sys.argv[1]
with zipfile.ZipFile(f, "w", zipfile.ZIP_DEFLATED) as z:
    for m in sys.argv[2:]:
        name, _, size = m.partition("=")
        z.writestr(name, b"x" * int(size) if size else b"CVE-1\tusr/bin/x\n")
PY
}

run_json() { # run_json ID SHA [key=value jq-assignments]... -> one workflow_runs element
  local id=$1 head=$2
  shift 2
  jq -n --arg id "$id" --arg head "$head" --arg repo "$REPO" --arg p "$WFPATH" \
    '{id: ($id|tonumber? // $id), head_sha: $head, event: "schedule", conclusion: "success",
      head_repository: {full_name: $repo}, path: $p}' |
    jq -c "${1:-.}"
}

new() { # new RUN_JSON...  -> fresh fixture dir with those runs listed newest first
  export FX="$S/fx"
  rm -rf "$FX" "$S/out"
  mkdir -p "$FX"
  : >"$FX/calls.log"
  printf '%s\n' "$@" | jq -s '{workflow_runs: .}' >"$FX/runs.json"
  : >"$S/summary"
}
ok_compare() { printf 'ahead\n' >"$FX/compare.$1"; }
ok_art() { # ok_art RUNID ARTID
  jq -n --argjson a "$2" '{artifacts: [{id: $a, name: "trivy-stale", expired: false}]}' >"$FX/art.$1.json"
}
run() { # run [OUT]: sets RC, OUT_TXT, ERR_TXT
  RC=0
  PATH="$S/bin:$PATH" GH_TOKEN=t GITHUB_REPOSITORY=$REPO GITHUB_SHA=$BUMP GITHUB_STEP_SUMMARY="$S/summary" \
    bash "$SCRIPT" "${1:-$S/out}" >"$S/stdout" 2>"$S/stderr" || RC=$?
  OUT_TXT=$(cat "$S/stdout") ERR_TXT=$(cat "$S/stderr")
}
assert_nothing_written() { # name
  assert_eq "$1: OUTDIR holds no stale.tsv" "no" "$([ -e "$S/out/stale.tsv" ] && echo yes || echo no)"
  assert_eq "$1: nothing left in OUTDIR" "no" "$([ -e "$S/out" ] && echo yes || echo no)"
  assert_eq "$1: the step summary is empty" "0" "$(wc -c <"$S/summary" | tr -d ' ')"
}
assert_stop() { # assert_stop NAME: exit 0, exactly one fixed warning, no API value
  assert_rc "$1" 0 "$RC"
  assert_eq "$1: one ::warning:: line" "1" "$(printf '%s\n' "$OUT_TXT" | grep -c '^::warning::trivy-stale-fetch: ')"
  assert_eq "$1: the warning holds no API value" "0" "$(printf '%s\n%s' "$OUT_TXT" "$ERR_TXT" | grep -c 'secret-api-value')"
  assert_nothing_written "$1"
}

A=$(sha a) B=$(sha b)

# the first qualifying run is taken and named in the step summary
new "$(run_json 101 "$A")" "$(run_json 102 "$B")"
ok_compare "$A"; ok_compare "$B"; ok_art 101 7001; ok_art 102 7002
mkzip "$FX/zip.7001" stale.tsv; mkzip "$FX/zip.7002" stale.tsv=3
run
assert_rc "first qualifying run" 0 "$RC"
assert_eq "first qualifying run: stale.tsv is the member" $'CVE-1\tusr/bin/x' "$(cat "$S/out/stale.tsv" 2>/dev/null)"
assert_eq "first qualifying run: only stale.tsv is left" "stale.tsv" "$(ls -A "$S/out")"
assert_eq "first qualifying run: the summary names the run" "yes" "$(grep -q 'daily run 101\.' "$S/summary" && echo yes || echo no)"
assert_eq "first qualifying run: the second run was never looked at" "0" "$(grep -c '/runs/102/' "$FX/calls.log")"
assert_eq "first qualifying run: no output at all" "" "$OUT_TXT$ERR_TXT"

# identical is accepted too
new "$(run_json 101 "$A")"
printf 'identical\n' >"$FX/compare.$A"; ok_art 101 7001; mkzip "$FX/zip.7001" stale.tsv
run
assert_rc "identical head" 0 "$RC"
assert_eq "identical head: used" "yes" "$([ -e "$S/out/stale.tsv" ] && echo yes || echo no)"

# an empty stale.tsv member is a success
new "$(run_json 101 "$A")"
ok_compare "$A"; ok_art 101 7001; mkzip "$FX/zip.7001" stale.tsv=0
python3 -I - "$FX/zip.7001" <<'PY'
import sys, zipfile
with zipfile.ZipFile(sys.argv[1], "w") as z:
    z.writestr("stale.tsv", b"")
PY
run
assert_rc "empty member" 0 "$RC"
assert_eq "empty member: an empty file is left" "0" "$(wc -c <"$S/out/stale.tsv" | tr -d ' ')"

# each per-run refusal is skipped and the next run is taken
skip_case() { # skip_case NAME JQ-assignment-for-run-101  (run 102 is good)
  new "$(run_json 101 "$A" "$2")" "$(run_json 102 "$B")"
  ok_compare "$A"; ok_compare "$B"; ok_art 101 7001; ok_art 102 7002
  mkzip "$FX/zip.7001" stale.tsv=5; mkzip "$FX/zip.7002" stale.tsv=3
  run
  assert_rc "skip $1" 0 "$RC"
  assert_eq "skip $1: the next run is taken" "xxx" "$(cat "$S/out/stale.tsv" 2>/dev/null)"
  assert_eq "skip $1: the summary names run 102" "yes" "$(grep -q 'daily run 102\.' "$S/summary" && echo yes || echo no)"
  assert_eq "skip $1: nothing was downloaded from run 101" "0" "$(grep -c 'artifacts/7001/' "$FX/calls.log")"
}
skip_case "a dispatch event" '.event = "workflow_dispatch"'
skip_case "a failure conclusion" '.conclusion = "failure"'
skip_case "another repository" '.head_repository.full_name = "evil/devcontainers"'
skip_case "a null head repository" '.head_repository = null'
skip_case "another workflow path" '.path = ".github/workflows/other.yml"'
skip_case "a path with a ref suffix" '.path = ".github/workflows/trivy-daily.yml@refs/heads/x"'
skip_case "a malformed id" '.id = "12x"'
skip_case "a short sha" '.head_sha = "abc123"'
skip_case "an uppercase sha" '.head_sha = (.head_sha | ascii_upcase)'

for st in behind diverged "ahead; rm" ""; do
  new "$(run_json 101 "$A")" "$(run_json 102 "$B")"
  printf '%s\n' "$st" >"$FX/compare.$A"; ok_compare "$B"; ok_art 101 7001; ok_art 102 7002
  mkzip "$FX/zip.7001" stale.tsv=5; mkzip "$FX/zip.7002" stale.tsv=3
  run
  assert_rc "compare status '$st'" 0 "$RC"
  assert_eq "compare status '$st': the next run is taken" "xxx" "$(cat "$S/out/stale.tsv" 2>/dev/null)"
done

new "$(run_json 101 "$A")" "$(run_json 102 "$B")"
ok_compare "$A"; ok_compare "$B"; ok_art 101 7001; ok_art 102 7002
echo '{"artifacts": []}' >"$FX/art.101.json"; mkzip "$FX/zip.7002" stale.tsv=3
run
assert_rc "no artifact" 0 "$RC"
assert_eq "no artifact: the next run is taken" "xxx" "$(cat "$S/out/stale.tsv" 2>/dev/null)"

new "$(run_json 101 "$A")" "$(run_json 102 "$B")"
ok_compare "$A"; ok_compare "$B"; ok_art 102 7002
echo '{"artifacts": [{"id": 7001, "name": "trivy-stale", "expired": true}, {"id": 7009, "name": "other", "expired": false}]}' >"$FX/art.101.json"
mkzip "$FX/zip.7002" stale.tsv=3
run
assert_rc "expired artifact" 0 "$RC"
assert_eq "expired artifact: the next run is taken" "xxx" "$(cat "$S/out/stale.tsv" 2>/dev/null)"

# only the first 20 runs are considered
runs=()
for i in $(seq 1 21); do runs+=("$(run_json "$((200 + i))" "$A" '.event = "workflow_dispatch"')"); done
runs[20]=$(run_json 300 "$A")
new "${runs[@]}"
ok_compare "$A"; ok_art 300 7300; mkzip "$FX/zip.7300" stale.tsv=3
run
assert_stop "the qualifying run is the 21st"

# each stop writes nothing and gives one fixed warning holding no API value
new "$(run_json 101 "$A")"; echo 1 >"$FX/runs.json.rc"; echo '{}' >"$FX/runs.json"
run; assert_stop "a failed listing"
new "$(run_json 101 "$A")"; echo 'not json' >"$FX/runs.json"
run; assert_stop "an unreadable listing"
new "$(run_json 101 "$A")"
run; assert_stop "a listing with no qualifying run (no compare data)"
new "$(run_json 101 "$A" '.event = "push"')"
run; assert_stop "no qualifying run"
new "$(run_json 101 "$A")" "$(run_json 102 "$B")"
ok_compare "$B"; echo 1 >"$FX/compare.$A.rc"; ok_art 102 7002
run; assert_stop "a failed compare call"
assert_eq "a failed compare call: the next run is not tried" "0" "$(grep -c "compare/$B" "$FX/calls.log")"
new "$(run_json 101 "$A")"
ok_compare "$A"; echo 1 >"$FX/art.101.json.rc"; ok_art 101 7001
run; assert_stop "a failed artifact listing"

dl_case() { # dl_case NAME: a good run whose zip fixture was just prepared by the caller
  run; assert_stop "$1"
}
new "$(run_json 101 "$A")"; ok_compare "$A"; ok_art 101 7001; echo 1 >"$FX/zip.7001.rc"
dl_case "a failed download"
new "$(run_json 101 "$A")"; ok_compare "$A"; ok_art 101 7001
head -c 2000000 /dev/urandom >"$FX/zip.7001"
dl_case "a zip over the cap"
new "$(run_json 101 "$A")"; ok_compare "$A"; ok_art 101 7001
head -c 100 /dev/urandom >"$FX/zip.7001"
dl_case "bytes that are not a zip"
new "$(run_json 101 "$A")"; ok_compare "$A"; ok_art 101 7001
python3 -I - "$FX/zip.7001" <<'PY'
import sys, zipfile
zipfile.ZipFile(sys.argv[1], "w").close()
PY
dl_case "a zip with zero members"
new "$(run_json 101 "$A")"; ok_compare "$A"; ok_art 101 7001; mkzip "$FX/zip.7001" stale.tsv other.txt
dl_case "a zip with two members"
new "$(run_json 101 "$A")"; ok_compare "$A"; ok_art 101 7001; mkzip "$FX/zip.7001" sub/stale.tsv
dl_case "a member with a directory part"
new "$(run_json 101 "$A")"; ok_compare "$A"; ok_art 101 7001; mkzip "$FX/zip.7001" other.tsv
dl_case "a member with another name"
new "$(run_json 101 "$A")"; ok_compare "$A"; ok_art 101 7001; mkzip "$FX/zip.7001" stale.tsv=65537
dl_case "a member over 64 KiB"
new "$(run_json 101 "$A")"; ok_compare "$A"; ok_art 101 7001; mkzip "$FX/zip.7001" stale.tsv=65536
run
assert_rc "a member of exactly 64 KiB" 0 "$RC"
assert_eq "a member of exactly 64 KiB: kept whole" "65536" "$(wc -c <"$S/out/stale.tsv" | tr -d ' ')"

# usage errors
new "$(run_json 101 "$A")"; mkdir "$S/out"
run; assert_rc "OUTDIR already exists" 2 "$RC"
assert_eq "OUTDIR already exists: the directory is untouched" "yes" "$([ -d "$S/out" ] && echo yes || echo no)"
rm -rf "$S/out"
RC=0; PATH="$S/bin:$PATH" GH_TOKEN=t GITHUB_REPOSITORY=$REPO GITHUB_SHA=$BUMP bash "$SCRIPT" >/dev/null 2>&1 || RC=$?
assert_rc "no argument" 2 "$RC"
RC=0; PATH="$S/bin:$PATH" GH_TOKEN=t GITHUB_REPOSITORY=$REPO GITHUB_SHA=$BUMP bash "$SCRIPT" "$S/out" extra >/dev/null 2>&1 || RC=$?
assert_rc "two arguments" 2 "$RC"
RC=0; PATH="$S/bin:$PATH" GH_TOKEN=t GITHUB_REPOSITORY=$REPO GITHUB_SHA=short bash "$SCRIPT" "$S/out" >/dev/null 2>&1 || RC=$?
assert_rc "a malformed GITHUB_SHA" 2 "$RC"
RC=0; PATH="$S/bin:$PATH" GH_TOKEN="" GITHUB_REPOSITORY=$REPO GITHUB_SHA=$BUMP bash "$SCRIPT" "$S/out" >/dev/null 2>&1 || RC=$?
assert_rc "an empty GH_TOKEN" 2 "$RC"
RC=0; PATH="$S/bin:$PATH" GH_TOKEN=t GITHUB_REPOSITORY='a b' GITHUB_SHA=$BUMP bash "$SCRIPT" "$S/out" >/dev/null 2>&1 || RC=$?
assert_rc "a malformed GITHUB_REPOSITORY" 2 "$RC"
assert_eq "usage errors create no OUTDIR" "no" "$([ -e "$S/out" ] && echo yes || echo no)"

summary
