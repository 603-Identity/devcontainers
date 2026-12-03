# devcontainers — roadmap

This repo's own record: where the shared images stand, what comes next, and which decisions
bind them. The org-wide migration roadmap and the IAC-D decision log of record are in
[603-Identity/infrastructure-core `docs/iac_migration_roadmap.md`](https://github.com/603-Identity/infrastructure-core/blob/main/docs/iac_migration_roadmap.md).
This file points into that log and does not duplicate it.

## Status

The images (`base`, `tofu`, `node`, and since #442 the dev-App flavour, `devapp` and
`devapp-tofu`) are published to GHCR as public packages, each
with signed build provenance and an SBOM. They serve 603-Identity and glunk-works, and the
packages must stay public (DEVC-D3). Since #2 they are built on Ubuntu 26.04. The
`main-required-checks` ruleset and the `architect-review` gate protect `main`, and
`.ai/project.yml` records both.

P0: cross-org images (milestone 1) is done. Its last change merged as `6f63aec` (#174).

P1: pilot adoption (milestone 2) is done. Its last change merged as `00b6a2e` (#228, the
adoption runbook). The pilots, terraform-cloudflare-dns and terraform-microsoft365-entra, have
adopted the template (#10 closed). The waves (#26 to #28) were to follow `docs/adopting.md`; DEVC-D9 froze it first, and PR D (#392) rewrote it for the dev-App route. Org secret
scanning (#190) moved to milestone 4.

Repo hardening: review gate and CI (milestone 4) is done. Its last change merged as `344d625`
(#365, consumer pin provenance). The skill half of #278 moved to the way-of-working plugin
(glunk-works/claude-workbench#346).

Dev-App flavour and template (milestone 8, #418) is done. It shipped in v1.6 (DEVC-D9), and its last change merged as
`9ea6119` (#471, for #445). The images are built and published (#442), the
consumer-verification lint (PR C, #451) and the template (PR D, #392) are merged, v1.6 is tagged, and PR E moved the template's
pins to it. The leftovers closed after it: #470 recorded the `appPort` reach measurement in the threat model (#457) and corrected
two of its claims (#386, #387). The flaky consumer-workflows test (#446) moved to the backlog. The legacy PAT route is frozen:
the two pilots keep their copies until their cutover.

Image bumps: node 26 and betterleaks rc.6 (milestone 9) is done. Its last change merged as `0ea2b97` (#478, for #449).
#450 installed `libatomic1` in the node image. #436 bumped node from 24.22.2 to 26.13.0 (`df6523d`). #449 changed the
secret scan to pipe `git log -p` into `betterleaks stdin --git-diff`, moved the pin to rc.6, and replaced the rc.1 Trivy
exceptions with 26 rc.6 ones, so it superseded #438. Follow-ups: #479 (a smoke case for the README pre-commit hook) and
#480 (whether the scan should look inside committed archives).

Release workflow (milestone 10) is done. Its one task, #486, merged as `83c4f2c` (#579): a dispatched, reviewed
release workflow that tags as the App. v1.8 was the first release it cut.

Trivy renewal 2026-11 (milestone 5) is done. Its last change merged as `18d347e` (#608, for #329, the missing tofu
1.13.1 history entry). #484 renewed the `.trivyignore.yaml` exceptions to 2026-12-17 (`899e0c1`, #601), and #602 bumped
gh to 2.105.0 and retired its exception (`cce1ce6`, #606). #427 (staggering the expiries) closed as not planned,
superseded by #600 on milestone 11, which adds CI evidence for the next renewal.

## Next action

The next piece of work is set by the open milestone on this repo, since
`planning.kind: github_milestones`. With no open milestone, run
`/way-of-working:plan-sprint` to triage the open issues into one.

Two dates are fixed:
- The `.trivyignore.yaml` exceptions (betterleaks, tofu, tflint, yq, and npm's bundled tar) expire on 2026-12-17.
  Renew or retire them before then; each renewal extends at most 30 days. How: `docs/trivy-renewal.md`.
- GitHub's `ubuntu-latest` moves to 26.04 between 2026-10-19 and 2026-11-19. Until then CI
  runners (24.04) and the images (26.04) differ.

## Planning and backlog

- Devcontainer work, and planning for it, lives on this repo's issues, cited `#N`.
- Each sprint is one milestone on this repo, and its issues are the task list.
- **This repo is public.** An issue here must not quote a private repo's internals. Link to
  the private issue instead. Items that started in infrastructure-core's private tracker
  were restated here (#4, #5, #6), and their originals were closed with a link. #6 is
  superseded by DEVC-D9; its one remaining action, revoking the broad OAuth token, is #439.

## Decisions

A decision made for this repo alone is numbered `DEVC-D1`, `DEVC-D2`, and so on, and recorded
in full in this section. A decision that would make another repo change too, such as the
image and token model or a toolchain version, belongs in infrastructure-core's log as an
`IAC-D` entry instead (DEVC-D1, applying IAC-D48).

### DEVC-D decisions

#### DEVC-D1: Repo-local decisions use `DEVC-D`; shared and org-wide decisions stay `IAC-D`

**Resolved** 2026-09-29 by the repo owner, when this repo adopted the way-of-working v0.13.0
schema.

**Context.** The v0.13.0 schema needs a non-null `decisions.log`. IAC-D48 sets the org
pattern: each repo keeps a local series, and anything shared is `IAC-D`.

**Decision.**
- A decision that affects only this repo is numbered `DEVC-D<N>` and recorded in full here.
- A decision that affects more than one repo, or the whole org, is numbered `IAC-D<N>` and
  recorded in infrastructure-core's log. This file cites it in the table below.
- When a decision is unclear, ask whether any other repo would have to change because of
  it. Almost every change to what the images contain passes that test, because consuming
  repos pin CI to the same versions.

**Consequences.** Each series has a single numbering authority. IAC-D48 says a new repo adds
its prefix to that decision's series list; adding `DEVC-D` there is tracked in #12.

#### DEVC-D2: Git identity is chosen by the origin's org, from host files that declare their own orgs

**Resolved** 2026-09-30, in the design spec on #20.

**Context.** The host identity files gained a `[credential]` section whose helper is a host
path (`gh.exe`). Linking the whole file into the container's global git config let it
displace the image's `gh auth git-credential`, and every HTTPS fetch and push failed.

**Decision.**
- Identity is chosen by the org in `/workspace`'s `origin` URL. The host's `~/.gitconfig.d/`
  is mounted read-only, and each `*.gitconfig` file names the orgs it serves in
  `[devcontainer] org` keys. No account or org name goes into the public images.
- Projection is allowlist-only: `user.name`, `user.email`, `user.signingkey`,
  `commit.gpgsign` and `tag.gpgsign`. The host file is never included or linked.
- `includeIf "hasconfig:remote.*.url:..."` was rejected. Its patterns are case-sensitive
  (GitHub URLs are not), scp-style SSH remotes need separate patterns, cross-org forks fire
  both rules with last-wins precedence, and a relative `path=` resolves through the symlink.

**Why DEVC-D and not IAC-D.** Under DEVC-D1's own test, no other repo has to change *yet*,
because none has adopted the template. The image major version is 2 because a template
from before this change gets no identity from the new image.

**Consequences.** #12 must record the host-wide identity / per-repo credential split in
the `IAC-D` entry for the image and token model. A comment on #12 carries this when the
PR lands.

#### DEVC-D3: Org-neutral names, one publisher, VS Code only

**Resolved** 2026-09-30, in the design spec on #21 (which also folds #9).

*Amended 2026-11-02 by DEVC-D9:* from v1.6 the template on `main` drops VS Code entry, the
shared volume and the token-ledger bullet below. VS Code attach is unsupported for dev-App containers (DEVC-D9's
2026-11-02 amendment): a stated position, not an enforced one. The legacy template is unchanged. The host directory `glunk-identity`, named in the template's token mount, is a
named exception to the org-neutral names. The rest of this decision stands.

**Context.** The images become the shared devcontainer images for 603-Identity and
glunk-works. Several names assumed one org, and the cross-org move joins two orgs' supply
chains.

**Decision.**
- The org-named paths and volumes were renamed to the org-neutral token `devc`
  (`/opt/devc`, `/usr/local/share/devc`, `devc-cache`, `devc-trivy-cache`). The org stays
  only where it names the publisher: the source repo, `ghcr.io/603-identity/*`, the
  attestation signer and the OCI source label.
- One publisher, 603-Identity/devcontainers. The GHCR packages must stay public.
- The shared `devc-cache` volume mounts at `~/.cache/shared` and holds only the tofu
  provider cache, which `tofu init` verifies against the consuming repo's lock. pre-commit,
  pip and npm caches stay per container: none is verified on every use. (Superseded by
  #23: the shared volume is now `devc-tofu-plugins`, mounted at `~/.cache/tofu-plugins`
  only, and holds only the tofu provider cache; everything else, npm's cache included, is
  per repo in the `<repo>-home` volume.)
- Only `main` publishes. Consumers pin the signer workflow and `refs/heads/main` when
  they verify, on every new digest.
- The image MAJOR goes from 2 to 3, because paths moved. (#23 moved them again, so it
  goes to 4.) This overrides #21's "no MAJOR
  bump" line.
- VS Code is the only supported editor. Volume names keep keying on the checkout folder
  name, so folder-name uniqueness is a documented host rule, not prevented here (DEVC-D6
  detects a collision at start). The residual: a collision merges two repos' trust domains (up to five per-repo volumes; four
  after #23 folded `-gh` and `-claude` into `-home`).
- Prose names 603-Identity and glunk-works. Host rules say "every checkout on the host",
  which covers the other orgs there.
- Tokens are recorded in the owning org's credential ledger.

**Why DEVC-D and not IAC-D.** These are this repo's own obligations as publisher. What
consumers in every org must do is carried by #12's `IAC-D` entry.

**Consequences.** #12 carries the consumer obligations. A follow-up **detects** a
folder-name collision at container start (DEVC-D6); nothing prevents one. glunk-works has no credential ledger yet, a named gap in
the threat model.

#### DEVC-D4: No image ships the `claude` CLI; plugin repair uses the extension's own binary

**Resolved** 2026-10-01 by the repo owner, on #4.

*Superseded in part 2026-11-02 by DEVC-D9 (from v1.6):* the dev-App images do ship `claude`, at
`/usr/local/bin/claude`, from a binary verified against Anthropic's signed manifest, with its updater off and
its version pinned. `base`, `tofu` and `node` still ship no CLI, and the plugin repair below
is unchanged for them.

*Superseded in part by #503 (DEVC-D10):* a dev-App container installs and repairs pinned plugins
through `plugin-install.sh`, which uses only the CLI and never the internal state files. The legacy
recipe stands.

**Context.** A container kept loading an old way-of-working plugin version through two pin
bumps. The documented fix (refresh the marketplace, reinstall the plugin) needs the CLI, and
the container had none, so plugin state was repaired by hand-editing the CLI's internal
files. The VS Code extension turns out to carry a native `claude` binary
(`resources/native-binary/claude`, about 240 MB, no node or npm). The linux-x64 build of
2.1.286 was checked: it runs in the base image and has the `plugin` and `plugin marketplace`
commands the fix needs.

**Decision.**
- No image ships the CLI: not `base`, not `tofu`, not `node`.
- Plugin repair uses the extension's bundled binary, documented in the README under
  "Repairing Claude Code plugin state". It is the same release as the extension, so there is
  only one CLI version writing `~/.claude/plugins/`.
- Rejected:
  - *CLI in the `node` image only:* doesn't help `base` or `tofu` containers, and an
    image-pinned CLI drifts from the self-updating extension, bringing back the
    two-versions-of-plugin-state failure that caused the incident.
  - *CLI in `base`:* the same skew in every image, plus about 240 MB and a new pinned tool,
    with its CVE surface, in every repo of both orgs.
  - *No CLI and no documented repair:* leaves the next person hand-editing internal files.
  - *Scripting the manual repair:* hard-codes undocumented internals that break silently on
    an update.
- The plugin's `SessionStart` hook (`hooks/ai-cursor-banner.sh`) is stored as mode `100644`
  and run directly, so any install that doesn't set the executable bit leaves it failing
  silently. That's the plugin's defect, filed upstream as glunk-works/claude-workbench#214.

**Why DEVC-D and not IAC-D.** The images don't change, so no consuming repo has to.

**Consequences.** The README recipe depends on a path that's internal to the extension. If
the extension moves it, the recipe stops finding the binary, and this decision should be
revisited, not worked around by adding the CLI to an image without a new decision.

#### DEVC-D5: The template keeps the app user at uid 1000 on every host

**Resolved** 2026-10-01, on #75. The setting shipped in #71; this records it.

**Context.** On a Linux host the Dev Containers CLI rewrites the `remoteUser`'s uid to the
host user's uid by default, then chowns only `/home/app`. The dependency volumes
(`node_modules`, `.venv`) and the shared tofu-plugin cache stay owned by uid 1000, so the
container can't write them. Docker Desktop on macOS and Windows maps ownership itself, so
those hosts aren't affected either way.

**Decision.**
- `template/.devcontainer/devcontainer.json` sets `"updateRemoteUserUID": false`. The app
  user is uid 1000 on every host.
- Cost: on a Linux host whose own uid isn't 1000, the container can read the `/workspace`
  bind mount but not write it. The README's consuming instructions name this host rule, and
  `docs/threat_model.md` lists it under Known gaps.
- Rejected:
  - *The CLI's default:* every volume except the home volume becomes unwritable, on every
    Linux host whose uid isn't 1000. That breaks more than the bind mount does.
  - *Chowning the volumes at container start:* needs a root step on every start, which
    `--cap-drop=ALL` and `no-new-privileges` rule out by design.

**Why DEVC-D and not IAC-D.** No repo has adopted the template yet, so no other repo has
to change (the same test as DEVC-D2). The host rule it creates for consumers is carried by
#12's `IAC-D` entry, like DEVC-D3's.

**Consequences.** #12's `IAC-D` entry must include the Linux host rule (uid 1000, or no
write access to `/workspace`). A comment on #12 carries this when the PR lands. The
template proof doesn't exercise the trade-off, because its CI fixture is world-writable.

#### DEVC-D6: A start-up check warns on a folder-name collision; it detects, it doesn't prevent

**Resolved** 2026-10-01 by the repo owner, on #43. DEVC-D3 left folder-name uniqueness a
host rule and promised a follow-up; this is it.

**Context.** The template names every per-repo volume after the checkout folder. Two
checkouts of different repos on one host that share a folder name share `-home` (the gh
token), `-tmp`, `-node_modules` and `-venv`, which merges two trust domains. #23 folded `-gh`
and `-claude` into `-home`, so one marker there detects a collision on every volume under
the unmodified template.

**Decision.**
- `images/base/files/owner-check.sh` keeps `org/repo` (lowercase) of the first origin it
  sees in `~/.devc-owner` on the home volume. Later starts compare it with the current
  origin. A mismatch prints a banner naming both repos and the fix and leaves the marker
  alone.
- It **warns and never blocks**, and always exits 0, like `git-identity.sh` and
  `gpg-check.sh`. When `postStartCommand` runs, the token is already mounted, so blocking
  would protect nothing and would break the legitimate rename and transfer cases.
- It is an image script, called first in the template's `postStartCommand` (every start,
  because a collision often first appears when a second checkout starts against existing
  volumes). A fix to the script reaches every consumer through its digest bump. The new
  `postStartCommand` line is in the template, which a repo copies once, so a repo that
  adopted the template earlier must re-copy it (none has: #10). The image change is
  additive, so the MAJOR is unchanged. A new template on an older image just skips the
  missing script, since the chain ends in `gpg-check.sh`, which exits 0.
- It reads the origin with **the same anchored grammar as `git-identity.sh`**, and prints
  only the parsed `org/repo`, never the URL (it can carry a token). A rejected or missing
  origin yields no owner and writes nothing. A marker that is unreadable, not a regular
  file or off-grammar counts as a mismatch, is never echoed (code in the volume wrote it),
  and is replaced so the banner fires once. `tests/smoke.sh` runs one URL table through
  both scripts, so the shared regex cannot drift apart unnoticed. (One fail-safe difference:
  owner-check drops a trailing `.git`, so a repo segment of exactly `.git` yields no owner.)
- Tests: `tests/smoke.sh` covers match, mismatch, the edge cases and grammar agreement.
  `tests/template-proof.sh` covers the match case and a real two-checkout collision on one
  `-home` volume.
- Rejected:
  - *A host-side `initializeCommand`.* It runs before anything mounts, so it is the only
    place that could prevent a collision. But it runs in the host's shell, so it needs
    separate PowerShell, cmd and POSIX versions, and it cannot read a volume without
    starting a container.
  - *Folding the check into `git-identity.sh`.* That script owns identity and has its own
    reviewed failure model; the two concerns should fail independently.

**Why DEVC-D and not IAC-D.** No repo has adopted the template yet (#10), so no other repo
has to change (the same test as DEVC-D2). IAC-D49's consumer obligation and the README's host
rule are unchanged: this check backs them up and doesn't replace them.

**Consequences.** It catches accidental collisions under the unmodified template, after the
fact. A hostile `.devcontainer/` can mount any volume and skip the check (threat model
boundary 5). The threat model's Known gap now reads "detected at start, not prevented".

#### DEVC-D7: The review gate trusts human writers; the bump App is not trusted

**Resolved** 2026-10-05 by the repo owner, on #93 and #122 (milestone 4, build-order item 4).

*Superseded 2026-11-02 by DEVC-D9 (from v1.6):* this gate, with its #92, #94 and #278 checks,
governs this repo and the legacy template route only; DEVC-D9 carries those checks forward. A
dev-App repo runs the way-of-working plugin's gate. The "reviewer App first" bullet below is
withdrawn: #267 is superseded, and #139 is superseded by #396, which holds the preconditions
for turning auto-merge on.

*Amended 2026-11-20, #530 and #532:* since #530 and #532 this repo runs `.github/workflows/review-gate.yml`,
the way-of-working plugin's gate and the only workflow here that posts `architect-review`, and no longer
`architect-review-gate.yml`, so "this gate ... governs
this repo" above no longer holds. Of the checks DEVC-D9 carries forward, this repo's gate keeps only
the head-SHA binding (#92). It matches the declared reviewer App's numeric id in place of a human
`REVIEWER_IDS` list. It has no review-editor check (#94), no `Reviewed against head` check (#278) and
no re-run when a review is edited or dismissed (#315, #281): it triggers on `pull_request_review` of
type `submitted` only. The template gate, `template/.github/workflows/architect-review-gate.yml`, keeps
all of them for legacy-route consumers. The threat model's Known gaps record the residuals.

*Amended 2026-11-25, #573:* DEVC-D13 places the two Apps this split left out. The dev App is an
untrusted writer. `603id-admin[bot]` is placed with the owner inside a `docs/host-steps.md`
Procedure B run only; outside Procedure B it is an untrusted writer with none of the human-writer
acceptances above, and its same-repo-gate gap is a named residual of DEVC-D13 that is not accepted.

**Context.** `architect-review` is the only review control on `main`. Any writer can turn it
green without a review: a PR runs its own copy of the gate (#93), and a PR's own workflow can
post the status itself, because every `GITHUB_TOKEN` run posts as the same integration (F9b,
#122). Auto-merge is off, so a human reads and merges every PR. The writers are the owner's
two accounts, Dependabot, and, once #102 creates it, the bump-binaries App.

**Decision.**
- **Human writers are trusted by construction.** The gate does not defend against them. #93
  is accepted, not fixed, and stays a Known gap in the threat model.
- **The bump-binaries App is not a trusted writer.** It is an automated identity that parses
  untrusted upstream release data. Its permissions (`contents` and `pull-requests: write`,
  no `workflows` or `statuses`) already keep it from editing the gate or posting the status.
  Its remaining routes are #92 (a backdated commit passes against an older review) and #94
  (editing an owner's comment into a qualifying one). Both close by counting only formal
  reviews whose `commit_id` is the head SHA; comments stop counting. That fix ships in `v1.3`.
  *Amended 2026-10-05, when the fix was built:* #92 closes. #94 narrows rather than closes:
  a writer may be able to edit another user's formal review body into a qualifying one (needs
  an owner review already on the current head; unverified), so #94 stays open. A second gap,
  the review being bound to the head at the moment it is posted rather than the one the
  reviewer read, is tracked as #278. The threat model's Known gaps carry both.
  *Amended 2026-10-06, when #94 was verified and fixed:* a write-access account can edit another
  user's formal review body, leaving its author, state and `commit_id` unchanged (probed on a
  throwaway PR). The gate now also requires every editor in a matching review's edit history
  (GraphQL `userContentEdits`) to be an ID in `REVIEWER_IDS`; #94 closes. This ships in the next
  release, not `v1.3` (DEVC-D8: immutable). The App token's own ability to make the edit stays
  untested, and the gate does not re-run when a review is edited.
  *Amended 2026-10-06, #315 and #281:* the gate now also re-runs when a review is edited or dismissed
  (`pull_request_review` types `edited` and `dismissed`); the "does not re-run" clause above no longer holds
  for same-repo PRs. A fork PR's run still gets a read-only token (see the threat model's Known gaps).
  *Amended 2026-10-06, #278 (gate side):* a matching review must also carry the line
  `Reviewed against head <HEAD_SHA>` in its quote-stripped body, so a review stamped onto a head
  that moved during it fails closed. The skill side (posting with `commit_id` pinned) stays with the
  way-of-working plugin.
- **Auto-merge needs a reviewer App first.** Before `devc-automerge-on` is created (#139), the
  gate's result must come from a dedicated App's check run that the ruleset requires by
  integration id, with the key in a `main`-only Environment (#267). #126 and #132 (`disarm()`)
  move out of milestone 4 and stay #139 preconditions: that change re-copies the gate to every
  consumer anyway, so they ride along at no extra cost.
- Rejected:
  - *Moving the gate to `pull_request_target` now (#93's fix):* a writer can still post the
    status from another workflow (F9b), so it adds a dangerous trigger without closing the gap.
  - *A ruleset-required workflow (#122 option b):* needs GitHub Team, which glunk-works is not
    on, so the shared template could not use it.
  - *Trusting the App too:* #94's scenario is exactly an App with write access, and #92 lets it
    push a backdated commit after a review.

**Why DEVC-D and not IAC-D.** It decides what this repo's gate, and the template gate it
publishes, defends against. Consumers take the #92 fix in `v1.3` and the #94 fix in the next release, by re-copying
the gate, as they take any gate fix.

**Consequences.** Fork PRs on this repo and the orgs' other public repos need a collaborator
to open them and approval to run (set 2026-10-05), which narrows the fork gap #122 also
named. The threat model records the trust split, and #139 lists #267 among its
preconditions.

#### DEVC-D8: Each version ships as a signed tag with an immutable GitHub Release

**Resolved** 2026-10-06 by the repo owner, when cutting `v1.3`.

*Superseded in part 2026-11-17 by DEVC-D12 (#486):* DEVC-D12 replaces the signed-tag and
`--verify-tag` parts: a tag is now made unsigned by the release App, from the dispatched
`release.yml`, together with its Release. It also makes curated notes the norm rather than a
requirement: when `docs/releases/vX.Y.md` is absent the workflow publishes notes built from the
log, which neither lead with upgrade steps nor get a docs-consistency pass. Immutability
stands, and so do the curated-notes rules for a curated file.

**Context.** `v1.0`-`v1.2` were bare tags (`v1.0` and `v1.1` lightweight, `v1.2` signed and annotated),
with no release notes. Consumers copy the gate from a tag and pin the reusable workflows to its
SHA, so the upgrade steps for each version lived only in this roadmap. The `release-tags`
ruleset lets the Repository admin role bypass it, so an admin could still move or delete a tag
consumers had already pinned.

**Decision.**
- Each version is a signed, annotated `vX.Y` tag on a commit already on `main`, pushed by its
  full ref (`git push origin refs/tags/vX.Y`).
- Each tag is published as a GitHub Release, created with `gh release create vX.Y --verify-tag`
  so it never mints an unsigned tag. The notes lead with the consumer upgrade steps (re-copy,
  re-pin, re-lint), then the behaviour changes and the known gaps. A docs-consistency pass checks
  them against the code before they are published.
- Release immutability is on for the repo (set 2026-10-06). A published release's tag cannot be
  moved; it can be deleted only after deleting its release, and the name can never be reused.
  The setting is `enforced_by_owner: false`, so an admin can turn it off before a future release. A mistake ships as a new version, never as an edit.
- After each release, one PR re-points `template/`'s pins and this repo's own `decide` pin to
  the new SHA.
- Rejected: *staying with bare tags:* no place for upgrade steps that consumers see beside
  Dependabot's pin bump, and the admin bypass stays open.

**Why DEVC-D and not IAC-D.** It changes how this repo publishes. Consumers pin by SHA either
way, so no other repo has to change.

**Consequences.** `v1.3` is the first immutable release. `v1.0`-`v1.2` keep only the ruleset's
protection. The threat model's tag-ruleset entry records the change.

#### DEVC-D9: A dev-App flavour of the images, a template that reads its token from a host file, and a lint that holds both

**Resolved** 2026-11-02 by the repo owner, on #418 (the design of record is the v4 comment there)
and recorded through #393. **Shipped in v1.6** (tagged on `58d54dd`). The images are built and published (#442). The lint and the template
were PRs C and D (#392); PR E moved the self-pins to v1.6 and rotated the template snapshot.

**Context.** The PAT route gives a container a hand-made, long-lived token, and lets the host's
GPG agent sign for it. The org's identity rollout replaces that with a
per-repository dev App installation token that a host broker writes to a file. That needs an
image that reads only that file, a template that mounts it, and a verifier that stops a consuming
repo from editing around either.

**Decision.** This repo, as publisher, takes on these obligations:
- **The flavour.** Two images, `devcontainer-devapp` and `devcontainer-devapp-tofu`, built from
  one `images/devapp/Dockerfile` on `base`'s and `tofu`'s digests in the same run. Their GitHub
  identity is a dev App installation token and nothing else: `gh` and git's credential helper read
  only the token file and fail closed without it. They have no gpg (`gpgv` stays), so nothing
  signs. They ship `claude`, installed from a binary verified against Anthropic's signed manifest
  before anything is pushed, with its version pinned (a session can still fetch its own binary; the
  threat model states the limit). They swap Ubuntu 26.04's Rust coreutils for the GNU ones.
  `base`, `tofu` and `node` are unchanged.
- **The token-file contract is the image's input.** `/run/wow/dev-token`: the token on line 1,
  `expires_at` on line 2, LF line endings, replaced by atomic rename. The image refuses a
  missing, malformed, expired or nearly expired file, and reads no other file in that directory.
  The broker that writes it is the host's obligation, not decided here.
- **The template and the lint.** The template has four per-repo surfaces: the token mount's
  `tokens/<owner>/<repo>` name, the `FROM` (one of the two images, by tag and digest), the
  extras between the `FROM` and the final `USER 1000:1000` (and the files they copy), and an
  optional loopback-only `appPort`. Everything else is matched exactly. It is for Windows hosts
  only. `devc-verify` infers dev-App mode from the PR head, the PR base or the default
  branch's tip. In that mode the head must itself be dev-App and must equal the template at
  the pinned commit or the previous release's snapshot (the current template, plus one back).
  It also reads the default branch's rules and fails unless a pull-request rule requires at
  least one approval and code-owner review (an API error is red). Bypass actors are not visible
  to it, so "no bypass actors" stays a host procedure. The extras lint catches accidents, not
  attacks. Plain mode becomes an allowlist. `decide` exits 3 for any dev-App `FROM`.
- **Which review gate governs where.** This repo, and consumers on the legacy template route, run
  `architect-review-gate.yml`: human `REVIEWER_IDS`, the `Reviewed against head` line (#278), the
  head-SHA binding (#92) and the review-edit-history check (#94), all carried over from DEVC-D7.
  A dev-App repo runs the way-of-working plugin's `review.ci_gate`. That is cited as the dev-App
  repo's obligation and not decided here. Both post a commit status named `architect-review`: two
  gates, one name, a residual that PR C adds to the threat model.
  *Amended 2026-11-20, #530 and #532:* this repo no longer runs `architect-review-gate.yml`, because
  #532 removed the root copy. `.github/workflows/review-gate.yml` (the plugin's `review.ci_gate`) is the
  only workflow here that posts `architect-review`. The template gate posts it only in legacy-route
  consumers, so "two gates, one name" now describes a legacy-route consumer and a dev-App repo, and no
  longer this repo. `review-gate.yml` counts a review in state `COMMENTED` by the declared reviewer
  App's numeric id (`identities.reviewer_app.id`, read from the default branch's `.ai/project.yml`) on
  the head SHA, whose first and third lines equal the configured header and attestation. Of the latest
  such review, only a fifth line of exactly `Review verdict: pass` gives `success`. It keeps the
  head-SHA binding (#92) and has no review-editor check (#94), no `Reviewed against head` check (#278)
  and no re-run when a review is edited or dismissed (it triggers on `pull_request_review` of type
  `submitted` only). The threat model's Known gaps record the residuals.
- **Reviewed only here.** A consuming repo's PR changes a digest and reviews no image
  content. The review of that content happens in this repo alone. The trust is bounded by the
  `org.opencontainers.image.revision` label (with a documented command to diff two tags), by
  `verify`'s approval-rule check, and by the human approval.
- **The kill switch is kept.** A consumer is to arm an image bump only through `decide` and the
  `devc-automerge-on` tag, which nobody has created; #396 will make that, and the exclusion of
  `.devcontainer/` from any general Dependabot auto-arm pattern, a consumer requirement. Dev-App
  repos may not run an approvals-0 ruleset. #396 holds the remaining preconditions. Superseding
  #267 leaves #93 and F9b accepted at the root of the auto-merge chain, as the threat model says.
- **VS Code is unsupported for dev-App containers.** *Amended 2026-11-02 (#456), before the v1.6 tag.* The template
  sets no `customizations.vscode` settings: the four it first carried were unverified, and a
  setting nobody tests would be copied into every adopter as if it were a control. The only
  supported entry is the launcher (glunk-works/claude-workbench#1339); until it ships, the
  devcontainer CLI from PowerShell (`devcontainer up --skip-post-attach --workspace-folder <path>`, then `devcontainer exec --workspace-folder <path> claude`, run from outside the checkout). Attaching VS Code brings
  back the host's git config and credential helper, an askpass program and the host's VS Code
  GitHub session. The template keeps the `postStartCommand` `rm` of VS Code's helper scripts and
  the `postAttachCommand` warning as a notice of an attach, and `TestRealTemplateShape` fails if a
  `customizations` block returns.
- **The legacy route is frozen.** No new PAT-route adoptions. The two pilots keep their copies
  until their cutover, and the plain images keep publishing.
- **Supersessions.** DEVC-D4 and DEVC-D7 carry in-place notes, and so does DEVC-D3. #267 and #139
  are superseded into #396. #395 (a reviewer-App gate here) is superseded: the gate lives in the
  plugin. #6 is superseded; its one remaining action is #439.

**Why DEVC-D and not IAC-D.** Under DEVC-D1's test this records only what this repo publishes
and checks. The host and consumer obligations are IAC-D49's, and its rewrite is
infrastructure-core#593. This decision cites them and does not decide them:
- launcher-only entry;
- no host Dev Containers or git on a mounted checkout;
- the approval ruleset before the dev App;
- checkout folder names unique per host;
- the plugin gate.

**Consequences.** Every README and threat-model change lands with the PR that ships its
behaviour: B (#442), C and D. PR A changes only the passages already true at its merge.
Invariant 6 (this repo's own `main`) is unchanged. "Approvals are the merge control" belongs
to the consumer-verification section, which PR C writes. `docs/adopting.md` is frozen to the
legacy route until PR D rewrites it. The tag v1.6 closes #393.

#### DEVC-D10: The pinned Claude Code plugin is installed at the end of every start, and that one start step may fail

**Recorded** 2026-11-09 from the design of record on #503 (its spec comment; #504 shipped in the same PR).

**Context.** A dev-App repo pins a Claude Code plugin in its tracked `.claude/settings.json`
(`extraKnownMarketplaces` with a `ref`, and `enabledPlugins`), but Claude Code never installs it
from project settings without a folder-trust prompt, and a session started without it carries
no hooks or skills (#503). Running the CLI by hand against the workspace also rewrote the
tracked file: `marketplace remove` with no `--scope` emptied both keys (measured, claude
2.1.319).

**Decision.** An image script, `/usr/local/share/devc/plugin-install.sh` (devapp layer only),
installs every pinned plugin at user scope and the template's `postStartCommand` calls it
**last**.
- **At the end of postStart, not in postCreate, and it may fail the start.** The devcontainer
  CLI stops at the first non-zero hook. A failing postCreate would skip all of postStart (the
  forwarded-credential cleanup, owner-check, devapp-check, git-identity), and the CLI writes its
  markers before it runs each command, so a failed postCreate is never retried. At the tail of
  postStart every security step has already run, and a failure makes `up` exit non-zero. This is
  the **single exception** to the exit-0 rule of the other start-up scripts. DEVC-D6 gives
  owner-check's reason (by postStart the token is mounted, so blocking would protect nothing and
  would break the legitimate rename and transfer cases); `devapp-check.sh` and `gpg-check.sh`
  add in their comments that a failed postStartCommand buries its own message. Neither reason
  carries over: failing this step skips nothing, because it runs last, and on the supported entry (the devcontainer CLI or the launcher) `up`'s own log
  carries the postStart output. VS Code would bury it, but VS Code attach is unsupported (DEVC-D9).
- **User scope only (spec D4).** Every `claude` call that takes `--scope` gets `--scope user`, and the
  script never falls back to an unscoped call.
- **No `claude` call runs in the workspace (spec D5/D6).** Each runs from a fresh empty directory, with a
  fixed `PATH` and `TMPDIR`, `GIT_CONFIG_GLOBAL=/dev/null`, a git ceiling at `TMPDIR`, a short list of
  git and loader variables removed (the list is in `cl()`), and `CLAUDE_CONFIG_DIR` unset. The script refuses to run when `TMPDIR` holds a
  `.git` or `.claude`.
- **Detect, never restore (spec D7).** The script hashes the tracked file before and after, fails
  loudly on a mismatch and keeps a snapshot, and never writes the workspace.
- Unpinned user-scope plugins are reported, never removed (spec D10).

**Alternatives rejected.** postCreate (it skips postStart and is never retried); exit 0 with a
banner only (a session would start silently without the plugin, which is #503's failure);
restore-after (it would silently undo the user's own edit, and its write path into the
workspace is itself a symlink and TOCTOU surface).

**Consequences.**
- *Retry.* The postStart marker is keyed on the container's start time, so a second `up` on the
  still-running container does not re-run the step. A retry needs `docker stop` then `up`, or
  the recovery command run by hand (README, step 6 of Using an image). The launcher must treat a non-zero `up` as a failed start: that is an open
  dependency on glunk-works/claude-workbench#1339.
- *Older images fail.* Under an older image the start fails because `sh` cannot open the script.
  This deliberately differs from DEVC-D6's "a new template on an older image skips the missing
  script", which stands as history. The template change therefore ships in one consumer PR with
  the image bump and the verify-pin bump, after the next release.
- *Measured on 2.1.316.* A scoped `marketplace remove` also uninstalls the plugin, so a ref bump
  removes the plugin's saved options and data before the reinstall; the script's always-update
  step then has nothing to do. 2.1.319 was recorded as leaving the plugin installed; the end state is the
  same either way.
- `.ai/state.json` work stays with claude-workbench (#1370, #1349, #1377).

#### DEVC-D11: The base image's default Python is a pinned interpreter, not Ubuntu's apt Python

**Recorded** 2026-11-17 from the design of record on #556 (its spec comment). Status: decided; the image change ships with #556, and the release is cut by a maintainer after merge.

**Context.** The Python standard for consuming repos was Ubuntu 26.04's system Python 3.14, an apt package that the weekly `apt-get upgrade` rebuild keeps patched. Ubuntu 26.04 and GitHub's `ubuntu-latest` stay on 3.14, so a 3.15 standard cannot come from apt.

**Decision.** This records only what this repo's images ship and check.
- The base image's default `python3` and `python` are a pinned CPython (3.15, the `PYTHON_VERSION` ARG in `images/base/Dockerfile`) from astral-sh/python-build-standalone, installed under `/opt/devc/python` and pinned by version and sha256, the sha256 read from the release's own `SHA256SUMS`.
- pip is removed from it (Ubuntu's Python has none either) and a PEP 668 `EXTERNALLY-MANAGED` file is added. `/usr/local/bin/python3`, `python3.15` and `python` are root-owned symlinks to it.
- Ubuntu's 3.14 stays at its apt path for apt's own tools and for the tools venv, which cannot move yet: PyYAML 6.0.3, the release `uv.lock` resolves for pre-commit, publishes no CPython 3.15 wheel and the install refuses source builds.
- `tests/smoke.sh` pins the major.minor of both interpreters and the exact 3.15 patch. The interpreter is re-pinned deliberately, together with the smoke test's major.minor when the minor changes.
  *Amended 2026-11-17, #561:* within its pinned minor the weekly `bump-binaries.sh` run proposes the re-pin (a `bump/python-<version>-<build>` PR); only a move to another minor is a deliberate hand re-pin.

**Alternatives rejected.**
- Ubuntu's apt Python: 3.14 only on 26.04.
- `uv python install` at build time: its sha256 table lives inside the uv binary, so the interpreter pin would move with every uv bump instead of on its own line.
- Building CPython from source in the image: build time, and a compiler toolchain in the image.
- A run-time uv download: it sits outside the image and its build-time hash.

**Consequences.**
- The default interpreter and the libraries built into it are refreshed by no weekly rebuild and bumped by no automation (`bump-binaries.sh` and Dependabot do not know it). A security fix in CPython or its bundled libraries reaches the image only by a hand re-pin.
  *Amended 2026-11-17, #561:* `bump-binaries.sh` now proposes a re-pin of all three ARGs within the pinned minor every week (a newer python-build-standalone build of the same major.minor, a new build tag alone included), so the rule above holds only across minors. A minor change stays a hand re-pin together with the smoke test's major.minor.
- The image scan does not cover the interpreter. Trivy (the gate's pinned 0.74.0) identifies no component under `/opt/devc/python`: not CPython, not the OpenSSL python-build-standalone links into it, not its bundled ensurepip wheels (recorded on #557). The OpenSSL and Python packages the scan does list are Ubuntu's apt copies, which this interpreter does not load. So no gate here sees a vulnerability in it, and the image's SBOM does not list it. A fix reaches the image only by a hand re-pin.
  *Amended 2026-11-17, #561:* the weekly bump now prompts the re-pin within the minor (a PR, not a scan): Trivy still does not see the interpreter, so a fix is proposed because a newer build exists, not because a gate found a vulnerability.
- The tools venv stays on 3.14 until PyYAML ships a 3.15 wheel, and pre-commit's own Python hooks therefore run on 3.14 unless a repo sets `default_language_version`.
- A repo that already installed a 3.15 through uv keeps using that home-volume copy until it is uninstalled or the volume is wiped.
- A consumer obligation this entry cites but does not decide: consuming repos' CI is expected to use `actions/setup-python` at the same version. That rule belongs in an IAC-D entry in infrastructure-core's log, pending, with each repo's move tracked on #556.

**Why DEVC-D and not IAC-D.** Under DEVC-D1's test, and following DEVC-D9's pattern, this records only what this repo publishes and checks. What consuming repos must do is cited, not decided, and is left to the pending IAC-D entry, as DEVC-D1 requires for a toolchain version other repos follow.

#### DEVC-D12: A release is an App-created, unsigned tag made by a dispatched, reviewed workflow

**Resolved** 2026-11-17 by the repo owner, on #486 (the design of record is its spec comment).

**Context.** Each `vX.Y` tag was made by hand by an admin with a GPG key (DEVC-D8). The `release-tags`
ruleset and release immutability already stop a published tag from moving, but the rest depended
on the admin's discipline: release only from `main`, never go backwards, and write the Release.
The ruleset also let the Repository admin role bypass it, so an admin could still delete or
re-create a tag consumers had pinned.

**Decision.**
- A release is made by `.github/workflows/release.yml`, dispatched by hand (`workflow_dispatch`
  only) with `bump` (`minor` or `major`) and `dry_run` (on by default), and no tag name. Its
  read-only `verify` job refuses a dispatch off the default branch and a commit whose producing
  PR, required checks or push runs on `main` are not all green, and shows the plan and the exact
  notes in its step summary. Its `release` job runs behind the `release` environment (deployments
  from `main` only, the maintainer as required reviewer, admin bypass off), repeats the
  branch assert and every tag refusal, and has the release App create the tag and the published Release in one
  `gh release create --target` call. Every run waits for the approval, dry runs included.
- Tags are unsigned and created by that App. Provenance moves from the admin's key to a reviewed
  environment run on `main`. That is safe because consumers pin commit SHAs and
  `tools/check-self-pins.sh` already checks that a tag peels to its commit, lightweight or
  annotated.
- The dedicated release App `603id-devcontainers-release` (Contents read/write, Metadata read) is
  installed on this repo only and is the `release-tags` ruleset's only bypass actor. The
  Repository admin role's bypass is removed. This repo's release App is never installed on another
  repo: each repo gets its own.
- Break-glass is a recorded ruleset edit: temporarily disable the rule the operation needs (the
  creation rule to create a tag, the deletion rule to delete one), do it by hand, restore the
  rule, record the edit. It is never a standing bypass. The `devc-automerge-*` tags, the
  auto-merge kill switch among them, are set and cleared the same way; the workflow has no input
  for them.
- Rejected: *a separate no-bypass ruleset for `devc-automerge-*`:* it would take the release
  credential out of the kill switch's reach, at the cost of splitting the `release-tags` entry in
  `.ai/project.yml` in two. Named as the alternative the owner may take later.
- Rejected: *a temporary bypass entry for the Repository admin role as the break-glass form:* it
  would confine the break-glass window to admins. Named as the narrower alternative the owner may
  take later; it is not chosen because the owner's decision names disabling the rule.
- Rejected: *keeping the signed, hand-made tag:* the rules above would stay a matter of the
  admin's care, and the admin-role bypass would stay open.

**Why DEVC-D and not IAC-D.** Only this repo's ruleset and release flow change. Consuming repos
keep pinning commit SHAs and need no change. The one-App-per-repo rule is stated here only for
this repo; any wider rule belongs in an IAC-D entry.

**Consequences.**
- Residual: the release credential can create the `devc-automerge-on` kill switch, because one
  ruleset covers both tag patterns. That would arm auto-merge for every legacy-route consumer. The
  `release` environment and its reviewer bound it.
- Residual: while a break-glass rule is disabled, every writer can perform that operation on both
  patterns: any account with write access, the bump-binaries App token, the dev App,
  `603id-admin[bot]` while an elevated window is open, and any workflow's `GITHUB_TOKEN` with
  `contents: write`. The window is kept as short as the operation.
- Residual: the `release` environment's protection, `release-tags` and `release.yml` can
  themselves be changed by the owner's admin login and by `603id-admin[bot]` (which holds
  Administration, Environments, Actions and Workflows write, `docs/host-steps.md`), which could
  then dispatch a release with no approval. The plugin's readback of the declared environment and
  ruleset detects such a change after the fact; it does not prevent it. `.ai/project.yml`
  declares both.
- Tags `v1.0`-`v1.2` have no immutable Release, so the release credential could move them.
- Releases made by the workflow without a `docs/releases/vX.Y.md` carry log-built notes (see
  DEVC-D8's supersede line). Phases 2 and 3 (a script that prepares the pin-bump PR, and the
  workflow that opens it) are separate work.

#### DEVC-D13: The dev App is not a trusted writer; the elevated window is placed with the owner only inside Procedure B

**Resolved** 2026-11-25 by the repo owner, on #573.

**Context.** DEVC-D7 splits the writers on this repo into trusted human writers, whom the review
gate does not defend against, and the untrusted bump-binaries App, which its permissions and
`main-approval` bound. Two other non-human writers now act here. The dev App (`603id-dev[bot]`) is
driven by a model session that reads untrusted text. The elevated window (`603id-admin[bot]`) holds
Administration, Environments, Actions and Workflows write and is the route for changes under
`.github/workflows/`. The threat model's passages on both said their placement was pending; this
entry places them.

**Decision.**
- **The dev App is not a trusted writer.** DEVC-D7's acceptances for human writers do not extend to
  it, on the same ground as the bump-binaries App: it is an automated identity that acts on
  untrusted input. What bounds it is what the threat model's dev-token row records: it lacks the
  Workflows permission, so it cannot change any file under `.github/workflows/`, `review-gate.yml`
  included; it cannot push `main`; and `main-approval` refuses the merge of any PR without the code
  owner's current approval of its last push, so the owner's read of the diff stands before every
  merge it can make.
- **`603id-admin[bot]` is placed with the owner inside a Procedure B run only; outside one it is
  an untrusted writer.** DEVC-D7's acceptances for human writers extend to it only as
  `docs/host-steps.md`'s Procedure B uses it: the owner mints it on the host for a single task, only
  `wow-publish` and `wow-admin` read it, in the owner's own shell and never a Claude session, and
  the owner revokes it afterwards. Any other use of the App, an elevated window minted with
  `wow-admin` directly included (with or without `--perms`), gets none of DEVC-D7's human-writer
  acceptances: it is an untrusted writer, and the same-repo-gate Known gap for that window is a
  named residual of this entry that is not accepted. Outside Procedure B none of the Procedure B
  controls below applies (step 2.4's mint check, step 2.5's revoke rule, the owner's snapshot read),
  and `main-approval` does not bound the window (the threat model's elevated-token row), so every
  residual of such a window is unaccepted, the same-repo-gate gap among them. The recorded controls
  inside Procedure B:
  - the per-task mint and revoke (step 2.5's revoke rule, under which after a failed revoke every
    admin token is treated as live for an hour);
  - step 2.4 of `docs/host-steps.md`: the mint matches only when its `granted:` line lists
    contents, pull_requests and workflows write and metadata read and no other permission, so a
    `granted:` line that lists any permission beyond those (or no matching line, or any error line)
    is a failed mint and makes the run a failed run under step 2.5's revoke rule;
  - a PR its pushes reach still merges only with the code owner's approval of its last push, which
    `main-approval` requires;
  - the owner's read of `wow-publish`'s snapshot, and of GitHub's compare when `expect` is not
    `new`, before the mint and push (step 2.2).
- Rejected: *trusting the dev App as a human writer:* a model session that reads untrusted text
  drives it, which is the ground on which DEVC-D7 left the bump-binaries App untrusted.
- Rejected: *treating `603id-admin[bot]` as untrusted inside Procedure B pushes:* the owner's read
  of `wow-publish`'s snapshot before the mint is the control there, so the human-writer acceptance
  holds for the bytes `wow-publish` pushes.

**Why DEVC-D and not IAC-D.** It decides what this repo's gate and threat model defend against.

**Consequences.**
- Residual (dev App): it can merge a PR that already has a current code-owner approval and green
  required checks, and it arms auto-merge on its own PRs, so on those the code owner's approval is
  the merge (the threat model's Boundary 6 and the dev-token row).
- Residual (dev App): it may be able to edit a review body, the reviewer App's verdict line
  included (assumed, not tested, per the dev-token row), and this repo's gate has no review-editor
  check (the Known gap on `review-gate.yml`).
- Residual (dev App): its later pushes to a Procedure B branch run that branch's workflows before
  any review (the *Later dev-App pushes* bullet of `docs/host-steps.md`'s Known limits).
- Residual (`603id-admin[bot]`, inside Procedure B): nothing checks, during Procedure B, the ban on
  any container that binds the identity home, which covers the token's `admin/` folder,
  `wow-publish`'s snapshot folder and the `bin/` that holds the `wow-admin` the owner runs (the
  elevated-token row, and the threat model's Exception for a host that holds a token directory);
  that identity home is outside every container but not outside the host (`docs/host-steps.md`
  Known limits). Nothing checks the revoke rule, which is the owner's (step 2.5). Where the App's
  key is held is outside this repo's record (the elevated-token row).
- Residual (`603id-admin[bot]`, inside Procedure B): the App holds Administration, Environments,
  Actions and Workflows write, `wow-admin` mints Administration and Workflows write when `--perms`
  names them, and the elevated-token row records that `main-approval` does not bound the App and
  that it can edit or disable any ruleset, add a bypass actor and change an environment's
  protection rules (with DEVC-D12's residual for the `release` environment, `release-tags` and
  `release.yml`).
- Residual (`603id-admin[bot]`, inside Procedure B): the bytes it pushes were written in a container
  by a model session, so the owner's read is the only control on them before the pushed workflows
  run on their own events, with the reach the elevated-token row lists for such runs; that read
  does not cover the dev App's later pushes to the same branch.
- Residual (`603id-admin[bot]`, outside Procedure B): every residual of the window is unaccepted,
  the same-repo-gate gap among them.

### Org-wide IAC-D decisions that bind this repo

Each of these is recorded in full in infrastructure-core's log. They are cited here only.

| Id | Summary | Where it shows up here |
|----|---------|------------------------|
| IAC-D14 | Work branches live on the org repo, not a personal fork, because fork PRs silently ran no CI. The same "absent-check trap" is why required-check names are read from each workflow's `name:` field and never typed from memory. | Branches on `603-Identity/devcontainers`; `ruleset.required_checks` |
| IAC-D48 | Each repo numbers its own decisions in a local series; shared and org-wide decisions stay `IAC-D`. Repos that plan sprints as milestones keep a README-only `sprints/`. | DEVC-D1; `decisions` and `sprints_dir` in `.ai/project.yml`; `sprints/` |
| IAC-D49 | **Rewrite pending (infrastructure-core#593).** As logged: every repo in 603-Identity and glunk-works gets its devcontainer from shared, digest-pinned images that only this repo publishes, from `main`. Each container carries a per-repo, tiered fine-grained token. Consumers pin and verify every digest, keep checkout folder names unique, and on Linux run as uid 1000. Adds `DEVC-D` to IAC-D48's series. | DEVC-D2, DEVC-D3, DEVC-D5, DEVC-D9; README's *Credentials* section; `build.yml`'s `MAJOR`; #12 |
