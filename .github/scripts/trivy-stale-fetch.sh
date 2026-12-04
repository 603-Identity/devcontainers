#!/usr/bin/env bash
# Selects and downloads the stale-exception list the daily Trivy job (trivy-daily.yml) uploads as the
# `trivy-stale` artifact, for the weekly bump job (bump-binaries.yml), which feeds it to the
# trivyignore leg of bump-binaries.sh.
#
# Usage: bash .github/scripts/trivy-stale-fetch.sh OUTDIR
#
#   OUTDIR must not exist. The script creates it and, on success, leaves only OUTDIR/stale.tsv in it.
#   GH_TOKEN, GITHUB_REPOSITORY and GITHUB_SHA must be set; GITHUB_STEP_SUMMARY is written when set.
#
# The first scheduled, successful run of trivy-daily.yml among the newest 20 (one `gh api` listing,
# newest first) is used when it comes from this repository, runs that workflow file, has a numeric id
# and a 40-hex head, has a head that is the bump's commit or an ancestor of it (the compare API's
# status is ahead or identical), and carries a non-expired `trivy-stale` artifact. Every other run is
# skipped. A scheduled run only runs on the default branch, so a run on a tag named main, or a
# dispatch from another ref, is never taken.
#
# The artifact zip is fetched into OUTDIR (cap 1 MiB); its member list must be exactly the one
# member `stale.tsv`; only that member's bytes are extracted (cap 64 KiB) and the zip is removed.
#
# Exit status: 0 on success and on every stop (a stop prints one fixed ::warning:: line naming the
# check, never an API value, and leaves nothing in OUTDIR, so the bump still runs its tool legs);
# 2 usage error (argument count, OUTDIR exists, a missing or malformed environment value); 1 an
# unexpected local failure (a failed mkdir or mktemp, say), which also leaves no OUTDIR. A missing
# gh, jq or unzip is caught as a stop (exit 0), not as this failure.
# The output of gh, jq and unzip goes to files in a scratch directory, never the log.
set -Eeuo pipefail
export LC_ALL=C

WORKFLOW=.github/workflows/trivy-daily.yml
MAX_RUNS=20
ZIP_CAP=1048576
MEMBER_CAP=65536

usage_error() { echo "trivy-stale-fetch: $1" >&2; exit 2; }

[ "$#" -eq 1 ] || usage_error "usage: trivy-stale-fetch.sh OUTDIR"
OUT=$1
[ -n "$OUT" ] || usage_error "OUTDIR is empty"
[ ! -e "$OUT" ] && [ ! -L "$OUT" ] || usage_error "OUTDIR already exists"
[ -n "${GH_TOKEN-}" ] || usage_error "GH_TOKEN is not set"
[[ ${GITHUB_REPOSITORY-} =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ ]] || usage_error "GITHUB_REPOSITORY is not owner/name"
[[ ${GITHUB_SHA-} =~ ^[0-9a-f]{40}$ ]] || usage_error "GITHUB_SHA is not 40 hex characters"
export GH_TOKEN

WORK=$(mktemp -d)
DONE=0
cleanup() {
  rm -rf "$WORK"
  [ "$DONE" = 1 ] || rm -rf "$OUT"
}
trap cleanup EXIT

mkdir -p "$(dirname "$OUT")"
mkdir "$OUT"

stop() { # stop <fixed text>: one fixed warning, nothing kept, exit 0
  echo "::warning::trivy-stale-fetch: $1; no stale exceptions are removed"
  rm -rf "$OUT"
  exit 0
}

# --- listing ---------------------------------------------------------------------------------
gh api "repos/$GITHUB_REPOSITORY/actions/workflows/trivy-daily.yml/runs?event=schedule&status=success&per_page=30" \
  >"$WORK/runs.json" 2>"$WORK/gh.err" || stop "the run listing failed"
# Only runs passing every per-run check that needs no further call come out: id<TAB>head_sha.
jq -r --arg repo "$GITHUB_REPOSITORY" --arg wf "$WORKFLOW" --argjson n "$MAX_RUNS" '
  .workflow_runs[:$n][]
  | select(.event == "schedule" and .conclusion == "success"
           and .head_repository.full_name == $repo and .path == $wf
           and ((.id | tostring) | test("^[0-9]+$"))
           and (.head_sha | type == "string" and test("^[0-9a-f]{40}$")))
  | "\(.id)\t\(.head_sha)"' "$WORK/runs.json" >"$WORK/cand.tsv" 2>"$WORK/jq.err" || stop "the run listing was unreadable"

[ -s "$WORK/cand.tsv" ] || stop "no qualifying daily run among the newest $MAX_RUNS"

run_id='' artifact_id=''
while IFS=$'\t' read -r id sha; do
  gh api "repos/$GITHUB_REPOSITORY/compare/$sha...$GITHUB_SHA" --jq .status \
    >"$WORK/status" 2>"$WORK/gh.err" || stop "the compare call failed"
  case $(cat "$WORK/status") in ahead | identical) ;; *) continue ;; esac
  gh api "repos/$GITHUB_REPOSITORY/actions/runs/$id/artifacts?name=trivy-stale&per_page=100" \
    >"$WORK/arts.json" 2>"$WORK/gh.err" || stop "the artifact listing failed"
  aid=$(jq -r '[.artifacts[] | select(.name == "trivy-stale" and .expired == false)
                | .id | tostring | select(test("^[0-9]+$"))][0] // ""' "$WORK/arts.json" 2>"$WORK/jq.err") \
    || stop "the artifact listing was unreadable"
  [ -n "$aid" ] || continue
  run_id=$id artifact_id=$aid
  break
done <"$WORK/cand.tsv"
[ -n "$run_id" ] || stop "no qualifying daily run among the newest $MAX_RUNS"

# --- download --------------------------------------------------------------------------------
zip="$OUT/artifact.zip"
rcs=0
{ gh api "repos/$GITHUB_REPOSITORY/actions/artifacts/$artifact_id/zip" 2>"$WORK/gh.err" || echo "$?" >"$WORK/gh.rc"; } \
  | head -c $((ZIP_CAP + 1)) >"$zip" || rcs=$?
size=$(wc -c <"$zip" | tr -d ' ')
[ "$size" -le "$ZIP_CAP" ] || stop "the artifact zip is over the size cap"
{ [ "$rcs" = 0 ] && [ ! -e "$WORK/gh.rc" ]; } || stop "the artifact download failed"

unzip -Z1 "$zip" >"$WORK/members" 2>"$WORK/unzip.err" || stop "the artifact zip is unreadable"
{ [ "$(wc -l <"$WORK/members" | tr -d ' ')" = 1 ] && [ "$(cat "$WORK/members")" = stale.tsv ]; } \
  || stop "the artifact zip does not hold exactly one member named stale.tsv"
rcs=0
{ unzip -p "$zip" stale.tsv 2>"$WORK/unzip.err" || true; } | head -c $((MEMBER_CAP + 1)) >"$OUT/stale.tsv" || rcs=$?
[ "$rcs" = 0 ] || stop "the member could not be extracted"
size=$(wc -c <"$OUT/stale.tsv" | tr -d ' ')
[ "$size" -le "$MEMBER_CAP" ] || stop "the stale member is over the size cap"
rm -f "$zip"

DONE=1
printf 'Stale Trivy exceptions read from daily run %s.\n' "$run_id" >>"${GITHUB_STEP_SUMMARY:-/dev/null}"
