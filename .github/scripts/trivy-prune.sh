#!/usr/bin/env bash
# shellcheck disable=SC2016
# The delete-only engine behind the weekly bump's stale-exception leg (bump-binaries.sh,
# docs/trivy-renewal.md). It removes whole `vulnerabilities` entries from .trivyignore.yaml and does
# nothing else: it never adds, edits or reorders a line.
#
# Usage:
#   trivy-prune.sh apply IGNOREFILE STALE OUT REPORT
#       STALE has one line per stale entry (trivy-daily.sh stale): the id, then each path in file
#       order, tab-separated. Every line is validated before the ignore file is read. Every whole
#       entry whose id equals a stale line's id and whose `paths` equal that line's paths, in order,
#       is deleted (by line range: its `  - id:` line up to the line before the next `  - id:` line,
#       the next column-0 line, or the end of the file). OUT is the result. REPORT gets one line per
#       removed entry (id and paths, tab-separated) and a final `unmatched N` line, N being the
#       count of stale lines that matched no entry.
#   trivy-prune.sh check BEFORE AFTER
#       Succeeds only when AFTER is BEFORE with whole entries deleted: no line added or changed, every
#       deleted run is one or more whole entries, and the yq reading of AFTER equals BEFORE's with
#       those entries removed.
#
# Exit status: 0 ok, 1 refused, 2 usage. A refusal prints one fixed reason line to stderr, never a
# value read from either file, and apply writes nothing. Nothing goes to stdout.
#
# Refused: anchors, aliases and merge keys (yq and the YAML spec disagree about them, so the file
# could show this tool one reading and Trivy another); a `vulnerabilities` that is neither a list nor
# null; a count of `  - id:` lines in the `vulnerabilities` block that differs from yq's count of
# entries; a file with no final newline; and, to delete, a range holding a comment or blank line.
# The STALE file is data, never trusted: it is parsed in the job that holds the bump App's token.
set -euo pipefail
export LC_ALL=C

KEEP='[^A-Za-z0-9 ._:/@+~,=()-]'
ID_RE='^[A-Z][A-Z0-9]{1,9}(-[A-Za-z0-9]{1,24}){1,4}$'
MAX_LINES=1000

usage_error() { echo "trivy-prune: $1" >&2; exit 2; }
refuse() { echo "trivy-prune: refused: $1" >&2; exit 1; }

# --- STALE validation ---------------------------------------------------------------------------
declare -A STALESET=()
STALE_LINES=()
read_stale() { # read_stale <file>: validates every line, fills STALE_LINES and STALESET
  local line rest f n=0 first
  local -a F
  while IFS= read -r line || [ -n "$line" ]; do
    n=$((n + 1))
    [ "$n" -le "$MAX_LINES" ] || refuse "the stale list is too long"
    F=()
    rest=$line
    while [[ $rest == *$'\t'* ]]; do
      F+=("${rest%%$'\t'*}")
      rest=${rest#*$'\t'}
    done
    F+=("$rest")
    [ "${#F[@]}" -ge 2 ] || refuse "a stale line has fewer than two fields"
    first=1
    for f in "${F[@]}"; do
      [ -n "$f" ] || refuse "a stale line has an empty field"
      if [ "$first" = 1 ]; then
        first=0
        [ "${#f}" -le 64 ] && [[ $f =~ $ID_RE ]] || refuse "a stale line has a malformed id"
        continue
      fi
      [ "${#f}" -le 256 ] || refuse "a stale line has a path over 256 characters"
      [[ $f != *[\*\?\[\{,]* ]] || refuse "a stale line has a glob or comma in a path"
      ! [[ $f =~ $KEEP ]] || refuse "a stale line has a path outside the allowed characters"
    done
    [ -z "${STALESET[$line]+x}" ] || refuse "the stale list has a duplicate line"
    STALESET[$line]=1
    STALE_LINES+=("$line")
  done <"$1"
}

# --- reading an ignore file ---------------------------------------------------------------------
check_yaml() { # check_yaml <file>: refuses what this tool cannot read the way Trivy does
  local bad kind root
  root=$(yq -r 'tag' "$1" 2>/dev/null) || refuse "yq could not read the ignore file"
  [ "$root" = '!!map' ] || refuse "the ignore file is not a map"
  bad=$(yq -r '[.. | select(anchor != "" or tag == "!!merge" or kind == "alias")] | length' "$1" 2>/dev/null) \
    || refuse "yq could not read the ignore file"
  [ "$bad" = 0 ] || refuse "the ignore file uses anchors, aliases or merge keys"
  kind=$(yq -r '.vulnerabilities | tag' "$1" 2>/dev/null) || refuse "yq could not read the ignore file"
  case $kind in
    '!!seq' | '!!null') ;;
    *) refuse "vulnerabilities is neither a list nor empty" ;;
  esac
}

# Fills LINES (the file's lines), NU units (UK kind L or E, UT text, UC 1 when an entry range holds a
# comment or blank line) and ENT (one yq reading per entry, in order). An entry unit is the range
# described above; every other line is a unit of its own.
LINES=(); UK=(); UT=(); UC=(); ENT=(); NU=0
parse_units() { # parse_units <file>
  local f=$1 i j s n_ids=0 in_vuln=0 line text hold last
  check_yaml "$f"
  last=$(tail -c1 "$f" | od -An -tx1 | tr -d ' \n')
  [ "$last" = 0a ] || refuse "the ignore file has no final newline"
  mapfile -t LINES <"$f"
  UK=(); UT=(); UC=(); NU=0
  i=0
  while [ "$i" -lt "${#LINES[@]}" ]; do
    line=${LINES[$i]}
    if [[ $line =~ ^[^[:space:]#] ]]; then
      in_vuln=0
      [[ $line == vulnerabilities:* ]] && in_vuln=1
    fi
    if [ "$in_vuln" = 1 ] && [[ $line == '  - id:'* ]]; then
      s=$i
      j=$((i + 1))
      while [ "$j" -lt "${#LINES[@]}" ]; do
        [[ ${LINES[$j]} == '  - id:'* || ${LINES[$j]} =~ ^[^[:space:]] ]] && break
        j=$((j + 1))
      done
      text=$line
      hold=0
      for ((n = s + 1; n < j; n++)); do
        text+=$'\n'"${LINES[$n]}"
        [[ ${LINES[$n]} =~ ^[[:space:]]*(#|$) ]] && hold=1
      done
      UK[NU]=E; UT[NU]=$text; UC[NU]=$hold; NU=$((NU + 1))
      n_ids=$((n_ids + 1))
      i=$j
      continue
    fi
    UK[NU]=L; UT[NU]=$line; UC[NU]=0; NU=$((NU + 1))
    i=$((i + 1))
  done
  # one line per entry: id and paths, tab-separated; "-" for an entry that cannot match a stale line
  mapfile -t ENT < <(yq -r '(.vulnerabilities // []) | .[] | ([.id, ((.paths // []) | .[])] | map(tostring)) as $f | (if ((.paths | tag) == "!!seq") and (($f | map(select(test("[\\x01-\\x1f]"))) | length) == 0) then ($f | join("\t")) else "-" end)' "$f" 2>/dev/null) \
    || refuse "yq could not read the ignore file"
  [ "${#ENT[@]}" -eq "$n_ids" ] || refuse "the entry count does not match the count of id lines"
}

cmd_apply() {
  [ "$#" -eq 4 ] || usage_error "usage: trivy-prune.sh apply IGNOREFILE STALE OUT REPORT"
  local ignore=$1 stale=$2 out=$3 report=$4
  { [ -f "$ignore" ] && [ -r "$ignore" ]; } || usage_error "cannot read the ignore file"
  { [ -f "$stale" ] && [ -r "$stale" ]; } || usage_error "cannot read the stale file"
  read_stale "$stale"
  parse_units "$ignore"
  local -A matched=()
  local u k=0 key
  local -a outl=() rep=()
  for ((u = 0; u < NU; u++)); do
    if [ "${UK[$u]}" = E ]; then
      key=${ENT[$k]}
      k=$((k + 1))
      if [ -n "${STALESET[$key]+x}" ]; then
        [ "${UC[$u]}" = 0 ] || refuse "a range to delete holds a comment or blank line"
        matched[$key]=1
        rep+=("$key")
        continue
      fi
    fi
    outl+=("${UT[$u]}")
  done
  {
    [ "${#outl[@]}" -eq 0 ] || printf '%s\n' "${outl[@]}"
  } >"$out"
  {
    [ "${#rep[@]}" -eq 0 ] || printf '%s\n' "${rep[@]}"
    printf 'unmatched %s\n' "$((${#STALE_LINES[@]} - ${#matched[@]}))"
  } >"$report"
}

cmd_check() {
  [ "$#" -eq 2 ] || usage_error "usage: trivy-prune.sh check BEFORE AFTER"
  local before=$1 after=$2 f
  for f in "$before" "$after"; do
    { [ -f "$f" ] && [ -r "$f" ]; } || usage_error "cannot read a file"
  done
  parse_units "$before"
  local -a bk=("${UK[@]}") bt=("${UT[@]}") bc=("${UC[@]}")
  local bn=$NU
  parse_units "$after"
  local -a at=("${UT[@]}")
  local an=$NU
  local b=0 a=0 ord=0 idx=''
  for ((b = 0, a = 0; b < bn; b++)); do
    if [ "$a" -lt "$an" ] && [ "${bt[$b]}" = "${at[$a]}" ]; then
      a=$((a + 1))
      [ "${bk[$b]}" != E ] || ord=$((ord + 1))
      continue
    fi
    [ "${bk[$b]}" = E ] || refuse "a line outside the entries was changed or removed"
    [ "${bc[$b]}" = 0 ] || refuse "a deleted run holds a comment or blank line"
    idx+=",$ord"
    ord=$((ord + 1))
  done
  [ "$a" -eq "$an" ] || refuse "a line was added or changed"
  idx="$idx,"
  local want got
  want=$(IDX=$idx yq -o=json -I=0 '[(.vulnerabilities // []) | to_entries | .[] | select(.key as $k | strenv(IDX) | contains("," + ($k | tostring) + ",") | not) | .value]' "$before" 2>/dev/null) \
    || refuse "yq could not read the ignore file"
  got=$(yq -o=json -I=0 '.vulnerabilities // []' "$after" 2>/dev/null) || refuse "yq could not read the ignore file"
  [ "$want" = "$got" ] || refuse "the vulnerabilities of the result differ from the original's with the entries removed"
  want=$(yq -o=json -I=0 'del(.vulnerabilities)' "$before" 2>/dev/null) || refuse "yq could not read the ignore file"
  got=$(yq -o=json -I=0 'del(.vulnerabilities)' "$after" 2>/dev/null) || refuse "yq could not read the ignore file"
  [ "$want" = "$got" ] || refuse "another top-level key changed"
}

[ "$#" -ge 1 ] || usage_error "usage: trivy-prune.sh apply|check ..."
sub=$1
shift
case $sub in
  apply) cmd_apply "$@" ;;
  check) cmd_check "$@" ;;
  *) usage_error "unknown subcommand" ;;
esac
