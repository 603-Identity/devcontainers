# Renewing and adding Trivy exceptions

This is the one place the renewal and exception rules are written. A renewal spec cites the rules
below, and an exception spec cites [Adding an exception](#adding-an-exception), instead of
restating them. The file is in `code_paths` (`.ai/project.yml`), so an edit to the rules goes
through the review gate, as an edit to [`.trivyignore.yaml`](../.trivyignore.yaml) does.

A renewal is an ordinary lane. The evidence comes from CI, not from a host session: on every
scheduled and manually dispatched run on `main`, `build.yml`'s `publish` job runs
`.github/scripts/trivy-evidence.sh` over the five images it just built (no ignore file) and uploads
the results as the `trivy-evidence` workflow artifact. The file has the format
`tools/host/trivy-rescan.sh` writes, plus a Published digests section: Base commit, Pins, Images,
Published digests, Trivy, one Findings section per image, then Binaries. Published digests lists the
registry digest of each pushed image, which the script checked against the local image's
RepoDigests, so a renewal can match them to the published, attested images; the host re-scan's file
does not carry the section, and matching them is informational, not a condition for which run
qualifies.

## Early warning

`trivy-expiry.yml` lists every entry that expires within 10 days (already-expired ones too) and
fails when there are any. It runs on pull requests and on scheduled and dispatched runs on `main`.
It is **not** a required check and must not be added to the `main-required-checks` ruleset. It is a
separate workflow so that its red run never changes a `build.yml` run's conclusion.

`trivy-daily.yml` is the earlier warning for a new finding, and it also finds entries that are no
longer needed. It does four things, and it is **not** a required check and must not be added to the
`main-required-checks` ruleset.

- **The no-ignore scan.** Every day it scans the newest published image of each flavor twice. The
  first scan (library packages only, with `.trivyignore.yaml` and the build gate's severity
  settings) opens one issue per vulnerability id, titled `Trivy daily scan: <id> in the published
  images`, or comments on the open one when its findings change. The issue carries what an
  exception needs: image, path, package, installed and fixed versions, the pinned version and
  whether upstream has a newer release. The second scan uses no ignore file and the build gate's
  flags (HIGH and CRITICAL, unfixed findings ignored, every package type), so an entry for a
  finding that is not a library package is judged too. An entry is stale when no finding in any
  flavour has its id and one of its paths as a Target or PkgPath. An entry it cannot judge (a
  glob in its paths, or missing or malformed `paths`) is skipped and counted, never reported.
- **Stale-exception issues.** It opens one issue per stale entry, titled `Trivy daily scan: stale
  exception <id> (<key>)`, where the key is a hash of the entry's id and paths, so the title pins
  the entry. An open one is left as it is. When the entry is no longer stale, the job closes the
  issue with a comment. It also uploads the stale list as the `trivy-stale` artifact (14 days).
- **Closing its own per-CVE issues.** It closes an open per-CVE issue it authored (bot author, exact
  title) when its id is no longer among the findings, with a comment and the reason completed. An
  issue by another author, or with a title that only shares the prefix, is never touched.
- **The weekly removal leg.** The weekly bump (`bump-binaries.yml`) reads the `trivy-stale` artifact
  of the newest scheduled `main` run of the daily job whose head commit is an ancestor of (or is)
  the bump's commit, and deletes those entries from `.trivyignore.yaml` as its own commit on the
  weekly branch, named in the PR body. The leg only deletes whole entries: `trivy-prune.sh check`
  refuses any other change, and the PR's differential Trivy gate is the backstop, since a wrongly
  removed entry's finding shows as `added` and turns the PR red. An entry leaves only when that PR
  merges with the code owner's approval; reverting the removal commit keeps the entries.

## Which run qualifies

The evidence is the `trivy-evidence` artifact of a `build.yml` run that meets all of these:

- its event is `schedule` or `workflow_dispatch`;
- its `headBranch` is `main`;
- its job `Build, test, push and attest` concluded success;
- it carries an artifact named `trivy-evidence` (a failed evidence step leaves none);
- its head commit equals the artifact's Base commit line, and is the renewal lane's base or an
  ancestor of it;
- the artifact's `Vulnerability DB UpdatedAt` value (in its Trivy section) is a date at most 7 days
  before the renewal date (UTC), the date the shared `expired_at` is counted from under
  [The rules](#the-rules).

The ancestry check is the one that carries the weight. A run on a tag named `main` also reports
`headBranch` `main`, so the branch field alone proves nothing.

The lane uses the newest run, by creation time, that meets every condition. The age bound exists
because an old vulnerability database can miss a CVE published since, so an old run cannot back a
fresh 30-day expiry.

Fetch it with `gh run download <run id> --name trivy-evidence`, by run id and artifact name, and
check the run with `gh run view <run id>` (event, `headBranch`, `headSha`, job conclusion). The
renewal PR cites the run id, the artifact digest (the build run's step summary shows both) and the
`Vulnerability DB UpdatedAt` value.

Both commands need Actions read on the lane's token (the dev-token row of
[`threat_model.md`](threat_model.md)'s *Credential holders* table records what is observed: reads
of this repo's runs, jobs and job logs; it records no artifact download). When either is refused,
the lane stops and reports, opens no PR, and the renewal goes to [Fallback](#fallback).

## The rules

- The Pins section equals the `ARG` values at the lane's base.
- Never add an id or a path. An entry whose id and path no longer appear in the evidence's findings
  is removed. The normal way an entry leaves is the weekly bump's removal leg (see Early warning);
  this rule is the backstop at a renewal.
- Every remaining entry gets one shared `expired_at`, at most 30 days after the renewal date, and a
  refreshed statement.
- A CVE-2026-78661 entry is renewed only when the evidence's Binaries section shows the parser
  symbols (`html.Parse`, `html.(*parser)`, `html.fosterParent`) absent for that entry's path.
  Otherwise the lane stops and escalates.
- A bundled-package entry (the kind admitted under [Adding an exception](#adding-an-exception)) is
  renewed only when both conditions below hold at the renewal; when either fails, or any read
  either needs fails or cannot be parsed, the lane stops and escalates, as it does for the
  CVE-2026-78661 condition. Condition one: the admission check still holds, with `NODE_VERSION`
  and `NPM_VERSION` read from `images/node/Dockerfile` at the renewal's base (the evidence's Pins
  section carries neither). Condition two: the fixed-version comparison is made again. Each
  entry's id, with the fixed version the evidence's findings report for that path, is compared
  against the declared range re-read from the registry document at the pinned `NPM_VERSION`; an id
  with a fixed version inside that range passes only when its statement at the renewal's base
  cites a recorded maintainer decline and names the npm version that decline was recorded for,
  and that version equals the pinned `NPM_VERSION`. A decline recorded for another npm version
  does not carry over: a fresh decline must be recorded in an approved spec for a task that
  re-admits the entry, so the renewal lane stops and escalates.

## Adding an exception

An exception is an entry for a finding in one of two cases. Prong one: no release of the tool
fixes the finding (the pin is the latest release, which the latest-release check below stands in
for), and, for a package bundled in the pinned npm release, no version inside that release's
declared range fixes it either. Prong two, for a package bundled in the pinned npm release only:
the pin passes the admission check below, a version inside the declared range fixes the finding,
and a maintainer declined that in-place swap in a decision recorded in the task's approved spec
(the gated rule below). For a binary in the script's table it is an ordinary lane that runs
[`tools/trivy-except.sh`](../tools/trivy-except.sh), which writes the entry from a failing `main`
build run; a maintainer posts [`docs/trivy-exception-spec.md`](trivy-exception-spec.md), filled in,
as the task's spec comment, so the lane needs no spec drafting. A bundled-package entry is written
by hand from a drafted spec instead. Such a spec names `NODE_VERSION`, `NPM_VERSION`, the
package's declared range at that npm version and the shared `expired_at` it was drafted on, which
the drift stop and the range stop below compare against; its base commit is the one its spec
marker names. Any change to image contents still goes through the normal spec flow. A renewal
never adds an id or a path (see The rules).

- **The trigger and the input.** A new finding usually first appears as a `trivy-daily.yml` issue.
  The input is the run id of a failing `build.yml` run on `main` (a push, schedule or dispatch
  run), and the finding: image flavour, path and CVE id. A pull-request run is not an input: the
  script refuses it. When no such `main` run exists yet, a maintainer dispatches `build.yml` on
  `main`.
  A `main` run's head commit must be reachable from `main`: checked against the main ref's commit (`origin/main` unless the test override `TRIVY_EXCEPT_MAIN_REF` names another; never fetched by the script), which the script prints for the code owner to confirm.
  The event and branch check only filters: a run on a tag named `main` (which `release-tags` does
  not cover) also reports `head_branch` `main`, as [Which run qualifies](#which-run-qualifies)
  says, so the ancestry check carries the weight, and that check relies on squash-only merges, as
  the `GITHUB_TOKEN` row of [`threat_model.md`](threat_model.md) words it: with merge commits a PR
  branch's unreviewed commits would be ancestors too. Unlike Which run qualifies: the job must
  have failed, no `trivy-evidence` artifact or Base commit check is used, push runs are accepted,
  and the ancestry check is against the main ref rather than the lane's base. Before running the
  script, the operator brings `origin/main` up to date (a fetch of `main`), so a run newer than
  the checkout's last fetch is not refused as a commit the checkout does not have. The flavour is
  the one whose scan failed: in `push` mode, which the `main` runs the script reads use,
  `build-and-test.sh` runs under `set -euo pipefail`, so the first failing scan ends the run and
  later flavours are never scanned.
- **Who runs it.** The exception lane, with the dev token, which reads this repo's Actions runs,
  jobs and job logs. When any `gh` call the script makes is refused, or the script exits non-zero
  for any other reason, the lane stops and reports, and opens no PR. The lane also stops when the
  main-ref commit the script prints differs from its spec's base commit (a renewal or re-pin
  merged since the spec was posted would otherwise give a second `expired_at` or a different pin),
  and the maintainer re-posts the spec on the new base.
- **A CVE in more than one flavour group.** Because the first failing flavour ends a `push`-mode
  run, a `main` run names one group's path, and the lane ships with the PR's build check pending
  (the lane-proceeds rule in `CLAUDE.md`). The exception PR's own pull-request build runs in
  `local` mode, whose Trivy gate is differential: it no longer fails on a flavour group whose
  finding the published image of that flavour also has. It scans every flavour before it ends and
  lists every flavour's findings, each marked `added` or `published`, so the extra entries for the
  later groups are taken from that listing (the `published` lines included), in one fix round on
  the same PR, written by hand under this section's rules (the script refuses the PR's own
  pull-request run), with that PR build run's id in the PR description.
- **When an entry is allowed.** Only for a pinned upstream release binary whose pin is the latest
  upstream release (the release `bump-binaries.sh` resolves for that tool), or for a package
  bundled in the pinned npm release, under the bullets below. For a binary, that check stands in
  for "no release with the fix exists", checked against the pin rather than asserted. A pin behind
  the latest release is not an exception case: re-pinning is its own task. A bump PR to the latest
  release whose own build is red is not covered by this route either (main's pin is behind); the
  maintainer decides it as its own task. "Latest" means the release `bump-binaries.sh` resolves for
  the tool (for node and npm, the line it resolves them on), so a binary `bump-binaries.sh` does
  not resolve (claude, the Python tools from `uv.lock`, or anything else outside its tool list) is
  not admitted by this procedure, by script or by hand; it is its own task.
- **A second admitted kind: a package bundled in the pinned npm release.** Limited to npm: a
  package bundled inside the pinned npm release, whose entry's `paths` name exactly one in-image
  path of the form `usr/local/lib/node_modules/npm/node_modules/PKG/package.json` (never a
  directory, a glob, another tool's tree or npm as a whole). A package bundled in any other tool's
  release (node's own tarball, the Python interpreter, any other resolved tool) is not admitted;
  admitting one is its own reviewed rule change. A package the image installs itself, an apt
  package and the Python tools stay outside the procedure.
- **The admission check for a bundled package,** in two parts, both at the lane's base, with
  "latest" read as this section already defines it for node and npm (the line `bump-binaries.sh`
  resolves them on). `NODE_VERSION` in `images/node/Dockerfile` equals the release `resolve_node`
  resolves, read the way it reads it: from `https://nodejs.org/dist/index.json`, the newest
  release whose `lts` is not false, on the highest major that has such a release. `NPM_VERSION`
  equals the newest npm release that accepts that `NODE_VERSION`, read the way `resolve_npm` reads
  it: the registry document `https://registry.npmjs.org/npm`, the newest version with no `-` in
  it whose `engines.node` accepts `NODE_VERSION`. Both are read by hand, never by running
  `bump-binaries.sh`, which pushes a branch and opens a PR. A read that fails or cannot be parsed
  (a refused or unreachable source, invalid JSON, an `engines.node` range that cannot be
  evaluated) fails the check: the lane stops and reports, and opens no PR. A node pin behind that
  release fails the check: re-pinning is its own task, as for a binary. For a bundled package this
  check stands in for "no npm release bundling a fixed version exists", as the binary check stands
  in for "no release with the fix exists". A fixed version inside the pinned release's declared
  range is a separate case, handled only by the gated rule below.
- **The admission record.** The lane records the pinned release's declared range for the package
  (`.versions` at the pin, `dependencies.PKG`, in the same registry document), the bundled version
  Trivy reports, and, for each id, the fixed versions the failing run's flavour group reports. The
  record shows the vulnerable copy is the one the release itself declares and which ids have a fix
  inside that range; it is not a proof that no fixed version can ship, which the latest-release
  check stands in for. The bundled version Trivy reports must satisfy the recorded declared range,
  and the range must be the one the spec names; otherwise the lane stops and reports, and opens
  no PR.
- **The gated rule for an in-range fix.** When an id's reported fixed versions include one inside
  the pinned release's declared range, its entry is admitted only when the task's spec records a
  maintainer's decision declining the in-place swap for that id, and the entry's statement cites
  that record and names the npm version it was recorded for. Otherwise the lane stops and reports,
  opens no PR, and the swap is its own task.
- **The path.** It is the in-image path Trivy reports as the package's `PkgPath` (the local-mode
  listing `trivy-diff.sh` prints shows it; the push-mode log's table may not).
  `.trivyignore.yaml` is shared by every flavour, so the entry applies wherever that path exists
  (today only the node image carries npm).
- **The statement for a bundled-package entry,** word for word (package, versions and range
  adapted for another package): `HIGH in tar 7.5.22 bundled in upstream npm 12.2.3, the newest npm
  release that accepts the NODE_VERSION pin, which declares tar ^7.5.22; no tar inside that range
  fixes this id (it is fixed only in tar 8), and that release bundles no fixed tar
  (npm/cli#10404).` For an id admitted under the gated rule on a recorded decline (CVE-2026-140242,
  #762): `HIGH in tar 7.5.22 bundled in upstream npm 12.2.3, the newest npm release that accepts
  the NODE_VERSION pin, which declares tar ^7.5.22; tar 7.5.24, inside that range, fixes this id,
  but the maintainer declined swapping npm 12.2.3's bundled tar to 7.5.24 in a decision recorded in
  #762's approved spec, so this entry is a choice, not a missing fix.` No reachability claim, as
  the *Reachability* bullet below says.
- **The removal trigger for npm's tar.** When a bump PR moves `NPM_VERSION` to a release whose
  declared tar range admits no version below 8.0.5 (the lowest tar with every advisory known when
  npm/cli#10404 was filed fixed; a later advisory against tar 8 is not covered by that figure),
  each tar entry is removed by the removal leg in a weekly bump after the daily job reports that
  entry stale (a published node image no longer reports its id at its path). The shared expiry is
  the backstop, whose renewal removes an entry no longer in the evidence's findings.
- **Apt packages are not admitted.** The gate runs Trivy with `--ignore-unfixed`, so an apt finding
  with no fixed build never fails it; one that does fail has a fixed version, which the image
  build's `apt-get upgrade` installs once the archive ships it to the pinned series. A fixed
  version the archive does not ship to that series is filed as its own task, since an entry for a
  package (not a path) is something the header rules, the threat model and the renewal rules do not
  allow today.
- **What the entry must be.** For a bundled npm package: one id, one literal path of the form
  `usr/local/lib/node_modules/npm/node_modules/PKG/package.json`, the statement given in the
  bundled-package statement bullet, and the shared `expired_at`. For a binary: one id; `paths` scoped to the one binary, listing each in-image path
  that binary has. Only gh has two: its binary is at `usr/local/bin/gh` in the base, tofu and node
  flavours and at `usr/local/libexec/gh-real` in the dev-App flavours (where `usr/local/bin/gh` is
  a wrapper script), as the retired gh entries listed. uv and uvx are two separate binaries, each
  with its own entry and one path. A finding that fails more than one table path in the same
  flavour group (a CVE in code both uv and uvx carry, for example) takes one script run and one
  entry per path, all in the same PR, which is still one exception. A statement in the existing
  style ("HIGH or CRITICAL in MODULE VERSION compiled into upstream TOOL PIN; no fixed upstream
  release."); and the shared `expired_at` the other entries carry, so the next renewal handles it
  with the rest, or 30 days after the script's run date (UTC) when the file has no entries. A
  shared `expired_at` of today or earlier would make the new entry lapse at once, so the script
  refuses it; a lapsed file plus a new finding is the maintainer's decision, as its own task. A
  shared date inside the 10-day early-warning window is taken as it is, and the next renewal
  renews the new entry with the rest.
- **Reachability.** A new entry's statement makes no reachability claim. The only reachability
  evidence the repo produces is the Binaries section of the `trivy-evidence` artifact and of
  Procedure A results, which covers a fixed set of paths and symbols; extending it is its own task.
- **The lines that change with an entry.** Only the `.trivyignore.yaml` entry itself: the header and
  the roadmap name no entry. Everything the script
  prints after the entry (the run id, event, head commit, job, and the main ref with its resolved
  commit) goes in the PR description, as a renewal cites its run.
- **What the script's checks are worth.** The script runs in the lane's own container, which
  controls its environment, its PATH and its checkout, and its output reaches the PR only as text
  the lane pastes, so the script's checks are self-attested by the lane. The control of record is
  the code owner's check on GitHub before approving (the `main-approval` ruleset), made from run
  RUN_ID itself: its workflow is `build.yml`, its event is push, schedule or dispatch, its
  `head_branch` is `main` and its head commit and the printed main-ref commit are on `main`; its
  *Build, test, push and attest* job failed; the CVE row sits under the target line in the
  flavour's group of that job's log; and the pin equals the tool's latest upstream release.
  For a bundled-package entry the code owner makes five checks instead: the node and npm pins
  checked against nodejs.org's index and the registry document as in the admission check; the
  run's node-flavour group carrying each excepted id against the package at its bundled version;
  the fixed-version comparison, from that same group: each id's reported fixed versions checked
  against the declared range, and any id with a fix inside the range admitted only under the gated
  rule (for #762: no id other than CVE-2026-140242 lists a fix inside `^7.5.22`, and that id's
  fixed versions include 7.5.24); the PR's own build listing no longer showing any excepted id (an
  entry whose path is not the `PkgPath` Trivy reports leaves its row in that listing); and a
  breadth check beside the listing check, since a broader path would clear the listing just as
  well: each entry's `paths` holds exactly one literal path of the form
  `usr/local/lib/node_modules/npm/node_modules/PKG/package.json`, with no `*`, `?`, `[` or `{` in
  it and no second path.
- **An exception PR changes nothing else.** Removing a package, re-pinning a tool, or editing or
  removing another entry is its own task. A renewal still never adds an id or a path.
- **The script,** `tools/trivy-except.sh [--dry-run] RUN_ID FLAVOUR CVE PATH`:
  A `main` run's head commit must be reachable from `main`: checked against the main ref's commit (`origin/main` unless the test override `TRIVY_EXCEPT_MAIN_REF` names another; never fetched by the script), which the script prints for the code owner to confirm.
  It refuses every run that is not a `main` run. It reads this repo's Actions runs, jobs and job
  logs, and the tools' upstream releases, which the dev token has (it passes
  `--allow-escape-sequences` for the log, because `gh` refuses a log holding terminal escapes).
  Ids other than CVE ids (GHSA or GO ids) and binaries outside its table (gh, yq, uv, uvx, tofu and
  tflint) are written by hand under the same rules, with the same checks shown in the PR
  description. So are the bundled-package entries: `tools/trivy-except.sh` has no table row for
  them. Their hand route has its own drift stop: the lane stops and reports, with no PR, when at
  its base `NODE_VERSION` or `NPM_VERSION` differs from its spec's, or the shared `expired_at`
  differs from its spec's, as the script route stops when the main-ref commit differs from its
  spec's base. The suite is `tools/tests/trivy-except-test.sh`.
- **The spec template,** [`docs/trivy-exception-spec.md`](trivy-exception-spec.md): a maintainer
  posts it, filled in, as the task's spec comment and reacts.

## Fallback

When no qualifying run exists (CI unavailable, the evidence step failed, a lapsed entry already
failed the build, the newest run's database is older than the bound, or the lane's token is refused
the run read or the artifact download), use Procedure A of [`docs/host-steps.md`](host-steps.md)
with `tools/host/trivy-rescan.sh`. The renewal rules above apply to its results file unchanged. The
same bound applies to it: its `Vulnerability DB UpdatedAt` date (`tools/host/trivy-rescan.sh` writes
that line) is at most 7 days before the renewal date, and a results file older than that backs no
renewal.
