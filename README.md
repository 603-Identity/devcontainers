# 603-Identity devcontainers

These are the shared devcontainer images for 603-Identity and glunk-works repositories. Every repo gets its
**own container**, built from **shared, digest-pinned images**. Isolation between repos
costs almost no disk, because the image layers are stored once per machine.

| Image | Contents |
|---|---|
| `ghcr.io/603-identity/devcontainer-base` | Ubuntu, non-root `app` (uid 1000), git, gh, jq, yq, Python 3.15 (pinned), uv, pre-commit, betterleaks, zizmor |
| `ghcr.io/603-identity/devcontainer-tofu` | base + OpenTofu + tflint |
| `ghcr.io/603-identity/devcontainer-node` | base + Node.js + npm |
| `ghcr.io/603-identity/devcontainer-devapp` | base + the dev-App identity layer (below) + `claude` |
| `ghcr.io/603-identity/devcontainer-devapp-tofu` | tofu + the same layer + `claude` |

**The dev-App flavour** (`devcontainer-devapp`, `devcontainer-devapp-tofu`; DEVC-D9, recorded through #393; #418) is
base or tofu with a different GitHub identity: a per-repository dev App installation token, and
nothing else. `gh` is a wrapper and git's credential helper is `dev-token`; both read only
`/run/wow/dev-token` (a host-mounted file, `token` on line 1, `expires_at` on line 2) and
refuse when it is absent, malformed, expired or within 60 s of expiring, so the flavour **fails closed without
`/run/wow`**. It never reads `admin-token`, or any other file in that directory. There is no
gpg, gpg-agent, gpgconf, gpg-connect-agent or gpgsm (`gpgv` stays), so nothing can sign:
`git-identity.sh` projects `commit.gpgsign=false` and `tag.gpgsign=false`, and a repo-local
`commit.gpgsign=true` makes commits fail. `claude` is installed at `/usr/local/bin/claude`, root-owned, from a
binary verified against Anthropic's signed manifest before anything is pushed; root-owned managed
settings turn its updater off and pin its version. The GNU coreutils replace Ubuntu 26.04's
Rust ones on `PATH`. `base`, `tofu` and `node` are unchanged, and the pilots' legacy copies of the
plain template keep working on them. [Git identity](#git-identity) and the
[threat model](docs/threat_model.md) say what this changes. No repo outside this one consumes the
flavour yet. The verifier's dev-App mode is in `tools/devc-verify`, and
[`template/.devcontainer/`](template/.devcontainer/) is the dev-App template (#392): both are
released with v1.6. The **legacy PAT route is frozen** and takes no new adoptions; its
README is the one at commit
[`9af5b4c`](https://github.com/603-Identity/devcontainers/blob/9af5b4c/README.md), the last commit before the template became dev-App only.

Exact versions live in one place each, not here: the Dockerfile `ARG`s for the downloaded
binaries and [`images/base/tools/uv.lock`](images/base/tools/uv.lock) for the Python tools.

The images are **linux/amd64 only**: every downloaded binary is amd64, so the base
image's first build step fails with a clear message on any other architecture.

The pilots (terraform-cloudflare-dns and terraform-microsoft365-entra, #10) have adopted
them, on the legacy PAT route, and keep their copies until their cutover.
[`docs/adopting.md`](docs/adopting.md) is the adoption procedure for the dev-App template that
replaced it (DEVC-D9). The waves are tracked in #26 to #28.

Local sizes measured on 2026-11-02 (`docker images`): base 589 MB, tofu 812 MB, node 899 MB,
devapp 1.13 GB, devapp-tofu 1.35 GB. Shared layers are stored only once, so all five together
take about 2.2 GB. The devapp images add the `claude` binary (about 330 MB, the bulk of the
difference) and the GNU coreutils to base or tofu.

Work on these images is planned on this repo's issues and milestones. See
[`docs/roadmap.md`](docs/roadmap.md) for status, next action and decisions. This repo has a
dev-App devcontainer of its own ([`.devcontainer/`](.devcontainer/)): the dev-App template plus
shellcheck and Go. All authoring happens in it, git and gh for this checkout included (through
the dev token, which the host broker serves for this repo). The steps of the local gate
(`gates.green` in [`.ai/project.yml`](.ai/project.yml)) that need Docker (hadolint, Trivy, zizmor,
the image builds and smoke tests, the template proof) or gpg (the claude-fetch gate suite) cannot
run in the container, and run in CI's required checks, so a change made in the container ships with
them named as pending in its PR. A change under `.github/workflows/` is pushed from the elevated
window (`603id-admin[bot]`), because the dev token lacks the Workflows permission, and the owner
approves and merges it: `main-approval` requires approval of the last push from a code owner other
than the pusher (but `main-approval` does not bound the elevated window itself: see the threat model's elevated-token row). The release tag and the Release now come from the dispatched `release.yml`, whose `release`
environment deployment the owner approves; ruleset changes, the break-glass edit included, stay
steps for the owner's login. The Credentials section below (its Workflows paragraphs) and
[`docs/adopting.md`](docs/adopting.md) keep workflow pushes off a container's token too, but name
the host login as the pusher; on this repo it is the elevated window instead.

Repos that get no container from these images (glunk-works/loop-orchestrator, org profile,
archived and demo repos) are listed under [Exceptions](docs/threat_model.md#exceptions) in the
threat model, which also records this repo's partial exception for the Docker- and gpg-dependent
gate steps.

## Using an image in a repo

The ordered adoption procedure, with its rollback, is [`docs/adopting.md`](docs/adopting.md).
This section and the ones after it hold the detail it links to. It describes the **dev-App
route** (DEVC-D9). The legacy PAT route is frozen: for a pilot that still runs it, the
procedure is the README at
[`9af5b4c`](https://github.com/603-Identity/devcontainers/blob/9af5b4c/README.md#using-an-image-in-a-repo).

**Windows hosts only.** The host broker writes each repo's dev token under
`%USERPROFILE%\.config\glunk-identity\tokens\<owner>\<repo>\`, and the template mounts that
directory read-only at `/run/wow`. The checkout folder name must be unique on the host
(see [Consuming from another org](#consuming-from-another-org)). Open the repo through the
launcher only (planned, tracked at glunk-works/claude-workbench#1339). Until it ships, the interim
entry is the devcontainer CLI from PowerShell: `devcontainer up --skip-post-attach --workspace-folder <absolute path>`, then
`devcontainer exec --workspace-folder <absolute path> claude`. **Run them from a directory outside the checkout,
in PowerShell (never `cmd.exe` or `devcontainer.cmd`)**: the checkout is writable by the container, and a `node.bat` planted in
it would run on the host when `cmd.exe` resolves `node` from the current directory (reproduced), and a prompt that shows git
status would run host git there. These commands are untested by this repo (the launcher
replaces them); a cutover repo's first `up` can restart its legacy container, so remove that first. **VS Code attach is unsupported** in a dev-App
container: it brings back what the template is built to keep out (the host's git config and
credential helper, an askpass program, and the host's VS Code GitHub session, which reaches every
repo its owner can), and the template sets no VS Code settings to stop it. A local edit to
`.devcontainer/` (or a root `.devcontainer.json`) runs on the host on any `up` or rebuild (the threat
model's Known gaps). Since the first `up` makes the checkout a written-to one, **stop the container, then inspect `.devcontainer/`
(and that no root `.devcontainer.json` took over), then `up`**: a running container can rewrite the file between
your look and the CLI's read. `exec --workspace-folder` re-reads the file and substitutes the host's
environment into it, so run the CLI from a PowerShell whose environment holds no secrets (`Get-ChildItem env:`
in that window lists what it inherits).
Do not run the host's Dev Containers extension or git on the mounted checkout, and do not open the folder in host VS Code: it
runs the git extension and honours workspace tasks, which is itself the exposure. Open only a
fresh clone of the default branch that no container has run on, never a checkout a container has
written to (a clone becomes one the moment a container mounts it). To use a written-to checkout
anyway, inspect it first, without host git or VS Code: `.devcontainer/`, `.devcontainer.json`,
`.vscode/`, `.git/config` and `.git/hooks`, and every nested `.git` directory and `.git/modules/*`
(the threat model's Known gaps).

1. **The repo's approval ruleset comes first,** before the dev App is installed: at least 1
   approving review, code-owner review required, a `CODEOWNERS` file, and no bypass actors
   (see [What the consuming repo needs](#what-the-consuming-repo-needs)). `verify / verify`
   reads the first two and fails without them.
2. Copy [`template/.devcontainer/`](template/.devcontainer/) into the repo, **and**
   [`template/.gitattributes`](template/.gitattributes) to the repo root (or merge it into an
   existing `.gitattributes`). A consumer can take the `.gitattributes` at any time: unlike the
   `devcontainer.json` change, it does not depend on a release. Change **only**
   two things in the `.devcontainer/` copy: `OWNER/REPO` in the token mount of `devcontainer.json` (the repo's
   `github.repository`, in GitHub's case), and the `FROM` line of the `Dockerfile`. An optional
   third, a loopback-only `appPort`, is below. Everything else in `devcontainer.json` must stay
   as it is: `verify / verify` compares that file with the template exactly (the Dockerfile is
   held to rules instead, step 3). That includes the volume
   mounts the repo does not use (`node_modules`, `.venv`): leave them, an unused named volume
   is empty and costs nothing.
   **Release order (#503).** The `postStartCommand` in the template ends with
   `plugin-install.sh`. A consumer can take that `devcontainer.json` change **only once its own
   `devcontainer-image.yml` pin is on v1.7 or later** (v1.7 is the first release cut after #503
   merged): on an older pin `verify / verify` compares the file with the v1.6 template or
   snapshot and fails it. It also needs a devapp image built
   after that change (the script must exist in the image). Take the image bump, the verify-pin
   bump and the template change in **one** consumer PR: under an older image the start fails
   because `sh` cannot open the script. `template/.gitattributes` has none of these limits.
3. In the `Dockerfile`, set `FROM` to `devcontainer-devapp` or `devcontainer-devapp-tofu`, by
   tag **and** digest. Take both from the latest *Build images* run summary. CI verifies every
   digest on every pull request (step 4), so a bad one fails the PR. To check one by hand first:
   ```sh
   gh attestation verify oci://ghcr.io/603-identity/devcontainer-devapp-tofu@sha256:<digest> \
     --repo 603-Identity/devcontainers \
     --cert-identity https://github.com/603-Identity/devcontainers/.github/workflows/build.yml@refs/heads/main \
     --cert-oidc-issuer https://token.actions.githubusercontent.com \
     --source-ref refs/heads/main --deny-self-hosted-runners
   ```
   Repo-specific tools go between the `FROM` and the final `USER 1000:1000` (the Dockerfile's
   header lists the rules). To publish a port from the container, add one `appPort` to
   `devcontainer.json`: a string or a list of up to 5 strings, each
   `127.0.0.1:<host>:<container>` with both ports from 1024 to 65535.
4. Wire up CI (the full list is in [What the consuming repo needs](#what-the-consuming-repo-needs)):
   - Copy **only two files** into `.github/workflows/`:
     [`devcontainer-image.yml`](template/.github/workflows/devcontainer-image.yml), which runs
     this repo's verifier as the check `verify / verify` on every pull request (copy it
     unchanged), and [`secret-scan.yml`](template/.github/workflows/secret-scan.yml), which runs
     the org secret scan as the check `secrets / scan` (unchanged too; follow [Secret
     scanning](#secret-scanning-190), which sets the order for requiring it).
   - **Do not copy `architect-review-gate.yml`.** A dev-App repo's review gate comes from the
     way-of-working plugin (`review.ci_gate`), which posts the same check name,
     `architect-review`. The template gate serves the legacy route only (this repo runs
     `.github/workflows/review-gate.yml`, the plugin's gate), and
     `tools/check-consumer-workflows.sh` fails a dev-App repo that carries its jobs.
   - Add `.devcontainer` to `.github/dependabot.yml` under the `docker` ecosystem, and
     configure the `github-actions` ecosystem too. Image bumps and verify-pin bumps then
     arrive as pull requests. **A dev-App image bump is never exempt from review**: the dev-App
     lint fails a repo that carries the `decide` job (and `decide` itself exits 3 for a dev-App
     image), so nothing auto-merges it; a human approves and merges it.
   - Run `tools/check-consumer-workflows.sh` from a checkout of this repo, against the
     consuming repo's `.github/workflows`, before opening the adoption PR. It detects the
     dev-App repo from its `.devcontainer/` and applies the dev-App profile.
5. Repo-side housekeeping the pilot of terraform-cloudflare-dns turned up:
   - **Force LF checkouts.** On a Windows host with `core.autocrlf=true`, every file in the
     bind mount is CRLF, so the container's git (no `autocrlf`) reports the whole tree as
     modified and a gate that reads the git index fails. Three parts:
     1. Ship [`template/.gitattributes`](template/.gitattributes). The `.devcontainer/**`-only
        rule is no longer an accepted alternative: every other file then follows the host's
        `core.autocrlf`, and the container's git shows them as modified (#504).
     2. **Renormalise once, as the adoption PR's first commit, with nothing else in it:**
        `git add --renormalize . && git commit -m "chore: normalise line endings to LF"`. Before
        it, `git ls-files --eol | grep -c 'i/crlf'` counts the files stored as CRLF. After it,
        that count must be `0`.
     3. **Restore an existing Windows checkout**, once that commit is on the branch it follows
        and with the tree clean: `git rm --cached -r -q . && git reset --hard`. Then
        `git ls-files --eol | grep -c 'w/crlf'` must print `0` (a repo that deliberately pins some paths to CRLF, such as `*.cmd`, expects the number of those files instead).
   - **Ignore `.terraform-devcontainer/`** in tofu repos. The tofu image sets
     `TF_DATA_DIR=.terraform-devcontainer` so the container's `tofu init` stays apart from
     the host's `.terraform`, and it lands untracked in the workspace.
   - **Scan secrets with `secrets / scan`, not detect-secrets** (see "Secret scanning"). The
     image no longer ships detect-secrets (#191). Its baseline allowlists each pinned digest
     by hash, so every image bump fails it (#189); Betterleaks does not flag the digests.
   - **`tofu init` in the container rewrites the lock file** (it adds the `linux_amd64` hash
     and its header comment). Commit that as its own change or discard it; do not let it
     ride along in the adoption PR.
6. Start the container from the launcher (until it ships, see the interim entry above). There is no `gh auth login` step: the dev token is
   already at `/run/wow/dev-token`, and `gh` and git read it from there (see
   [Credentials](#credentials)). Without it they refuse.
   **Every start ends with `plugin-install.sh`.** It installs the repo's pinned Claude Code
   plugins (the ones `extraKnownMarketplaces` pins by `ref` and `enabledPlugins` turns on) at
   user scope, in the home volume, and fails the start (`up` exits non-zero) when it cannot.
   Once the pins are installed, a start **needs no network**; offline, a start fails only while
   a pin is missing or its `ref` moved. After a failure, a second `up` on the still-running
   container does not re-run the step (the CLI keys postStart on the container's start time):
   stop the container and `up` again, or run `sh /usr/local/share/devc/plugin-install.sh` in
   it from the workspace root, then start a fresh `claude` session. The launcher must treat a non-zero `up` as a failed
   start (open dependency: glunk-works/claude-workbench#1339).

### Checking a container

What a healthy container looks like (from the terraform-cloudflare-dns pilot):

- `grep -E 'CapEff|NoNewPrivs' /proc/self/status` prints `CapEff: 0000000000000000` and
  `NoNewPrivs: 1`; `id -un` is `app`; `touch /usr/local/x` fails with "Read-only file system".
- `/home/app` is owned by `app`. `/tmp` is the volume's
  root-owned directory, mode 1777, which is normal: `app` writes there through the sticky bit.
- `~/.vscode-server` does not exist on a fresh home volume (the CLI entry never creates it; VS Code does). The template
  installs no extension, but the VS Code server loads whatever a reused home volume still holds, and a host
  user setting `dev.containers.defaultExtensions` installs into every container.
- `/run/wow` is a read-only mount holding `dev-token` (`touch /run/wow/x` fails), `gpg` is not
  on `PATH`, and `gh auth status` reports a login only while the token is fresh. A start with
  no token directory either fails to start (Docker Desktop: "bind source path does not exist")
  or starts with an empty `/run/wow`, in which case `gh` and git refuse.
- **`docker diff` is not literally empty.** Expect `C /usr/sbin` and `A /usr/sbin/docker-init` (the init binary Docker
  injects for `"init": true`). The pilot also showed `A /vscode`, the mount point the Dev Containers
  extension adds when it creates a container; the CLI entry is expected to drop it (unmeasured). Anything else
  is a write the container should not be making, and it stayed that way after a full working session
  in the pilot (editor, git, tofu, tflint, pre-commit, Claude Code, `gh`). `docker diff` does not show a VS Code
  attach to a running container.
- **Commits made in a dev-App container are unsigned** (`commit.gpgsign=false`; the image has
  no gpg), whatever the host identity file says. `git log --format=%G?` prints `N` for them.
  (A legacy PAT-route container signs through VS Code's forwarded agent; see
  [Host signing policy](#host-signing-policy).)
- **`tofu init` dirties the tree.** It adds a `linux_amd64` hash and its own header comment to
  `.terraform.lock.hcl`. Before committing, run `git checkout -- .terraform.lock.hcl`. A lock committed without the
  `linux_amd64` hash makes `tofu validate` and `tofu test` fail until `tofu init` has run;
  record the Linux hash in the repo's lock (`tofu providers lock -platform=linux_amd64 ...`)
  as its own reviewed change.
- **Run `tofu init` before `tofu test`, and restore the lock last.** Restoring first drops the
  `linux_amd64` hash and the cached provider no longer matches. `tofu test` also runs every
  `*.tftest.hcl`, including ones that need real credentials (CI runs those only on merge): use
  `tofu test -filter=<mocked file>.tftest.hcl` for the mocked run.
- **`pre-commit run --all-files` rewrites the lock too.** A `terraform_validate` hook runs
  init. Restore it; never commit it.
- **A Windows checkout from before `.gitattributes` forced LF stays CRLF** in the working tree
  (`git ls-files --eol` shows `i/lf w/crlf`), and `git status` hides it. Re-checkout it:
  `git rm --cached -r -q . && git reset --hard`, with the tree clean first, and after the
  renormalisation commit ([Using an image](#using-an-image-in-a-repo), step 5) is on the branch.
- **The pinned plugin is installed at user scope.** `claude plugin list --json` shows each
  pinned plugin with `"scope": "user"` and `"enabled": true`, and
  `git status --porcelain .claude/settings.json` is empty.
- **The dev token cannot do admin work.** Check it from inside the container:
  `gh api repos/<owner>/<repo>/branches/main/protection` must return 403 (it needs
  `administration=read`, which the dev App is not granted). Do not use `GET .../rulesets` (any token with `metadata=read` gets a
  200) or `.permissions` on `GET /repos/<owner>/<repo>` (it shows your role, not the token's scope).

### Comparing two tags

The devapp images carry an `org.opencontainers.image.revision` label with the commit they
were built from. The commit is what the build compiled, so it is what to diff when asking what
changed between two tags (base, tofu and node carry no such label; their tags map to commits
through the attestation). Resolve each tag's digest first, then read the label:

```sh
rev() { docker buildx imagetools inspect "ghcr.io/603-identity/devcontainer-devapp:$1" --format '{{json .Image}}' |
          jq -r '.config.Labels["org.opencontainers.image.revision"]'; }
git diff "$(rev <older tag>)" "$(rev <newer tag>)" -- images/ tests/ .github/scripts/
```

A local build (`build-and-test.sh local`) carries the local `HEAD`, possibly with uncommitted
edits on top, or `unknown` if git cannot say; only a commit that CI built is a published image.

### What the consuming repo needs

[`devcontainer-image.yml`](template/.github/workflows/devcontainer-image.yml) and the review
gate (the way-of-working plugin's for a dev-App repo; for the legacy route the
[template gate](template/.github/workflows/architect-review-gate.yml)) only mean something with
these in place. `tools/check-consumer-workflows.sh` lints the workflow shapes named below. (The gate rules in
it, and the `code_paths` spot check against the gate's `case` block, apply to the legacy template gate; a dev-App
repo's profile skips them, fails the template gate's jobs, and exempts the plugin gate's one status writer if it is
shaped like the plugin's.) It checks (the caller, write
permissions, `uses:` in the gate's `resolve` and `post`, the gate's triggers, the `.github/` rule, the pin shapes, and that each pin is on this repo's `main` and its tag points at it, which needs network access). When
`.ai/project.yml` sits next to `.github/`, it also runs each `code_paths` entry through the gate's
CONSUMER `case` block (a dir `x/` as a few sample paths under it, a glob as a few paths that match
it: a spot check, not a proof of full coverage) and fails
on any that reads `touches=0` (a glob it cannot build a matching sample for, a `[...]` class say,
is skipped with a warning). It only warns on the reverse, a `case` pattern that matches none of
the entries, and it rejects any line in the block other than a blank, a `#` comment or a literal
`<glob>[|<glob>...]) touches=1 ;;` arm. It runs
when you run it, at adoption and from the pilots; nothing re-runs it in the repo's CI. The rest is
settings the adoption PR records, and review.

- **Required checks, pinned.** The ruleset requires `architect-review`, `verify / verify` and,
  once the repo has adopted [secret scanning](#secret-scanning-190), `secrets / scan`,
  each with `integration_id: 15368` (GitHub Actions). Both gates post the one check name,
  `architect-review`. Unpinned, a status posted by a user
  with push access satisfies the requirement. Read the ruleset back through the API after
  creating it, and attach the result to the adoption PR. The pin on `verify / verify` blocked
  a merge on the pilots (#10): a PR that dropped the digest went red and was `BLOCKED`.
- **What `verify / verify` rejects.** It fails the PR unless `.devcontainer/Dockerfile` is the template's shape (the
  header comment in the template Dockerfile lists the rules: one plain `FROM`, ASCII with LF endings, the
  `# syntax=` line, no `COPY --from` or `ONBUILD`) and `devcontainer.json` has no top-level `image`,
  `features`, `dockerComposeFile`, `dockerfile` or `context` key (any letter case), a `build` holding only
  `dockerfile: "Dockerfile"` and, optionally, `context: "."`, and no second `devcontainer.json` anywhere in the
  repo (a symlink or a case-variant path also fails), and no `LABEL devcontainer.metadata` in the
  Dockerfile, and no `--unset` or `--reset` flag on any instruction. A
  repo that needs Dev Container Features, or keeps a fixture `devcontainer.json`, cannot adopt the
  template as it stands. An image built by a re-run of `build.yml` (attempt 2) fails too: use a digest from
  a first-attempt run. From v1.6 (#418) it also reads the repo's **mode**: dev-App when the PR
  head, the PR base or the default branch's tip is (the base and tip are read leniently, as raw
  bytes, so a broken base never wedges its repair; an API error is red).
  - **Plain mode** (the legacy template) is an allowlist: `runArgs`, `workspaceFolder` and
    `workspaceMount` exactly the legacy template's; each mount a legacy mount or a per-repo
    `${localWorkspaceFolderBasename}-<name>` volume; no `${localEnv:`, `${env:` or
    `${localWorkspaceFolder}` outside those exact strings (`containerEnv` and `remoteEnv`
    included); and no `appPort`, `privileged`, `capAdd`, `securityOpt` or `initializeCommand`.
    So no host bind, `~/.aws` included, can be added.
  - **Dev-App mode** compares `devcontainer.json` exactly with the template at the pin (or the
    previous release's snapshot) outside four per-repo surfaces, two in each file: the token
    mount's `tokens/<owner>/<repo>`, which must equal the repository's own name in GitHub's case,
    and an optional loopback-only `appPort`; the Dockerfile's `FROM` (`devcontainer-devapp` or
    `devcontainer-devapp-tofu`, not older than the base's) and its extras between `FROM` and a
    final `USER 1000:1000`, with a filter that catches accidents, not attacks (no `ENV` of
    `GIT_*`, a proxy or `ANTHROPIC_BASE_URL`, nothing that names or writes the identity layer's
    paths, no local `ADD`). A plain repo's `Dockerfile` and `devcontainer.json` must name none of the dev-App
    markers, comments included. It also reads the default branch's
    rules and fails unless a `pull_request` rule requires at least 1 approval and code-owner
    review. `decide` never exempts a dev-App image bump. The full list is in
    [`tools/devc-verify/README.md`](tools/devc-verify/README.md).
- **The caller stays unfiltered.** `pull_request` with no `paths:` or `branches:` filter, one
  job `verify` with no `name:` or `if:` and no key besides `permissions:` and `uses:`. A filtered required check never reports and blocks
  every other PR.
- **Both pins are `@<sha> # vX.Y`.** A full commit SHA plus a version comment, never a bare tag:
  the verifier fails unless its own pin is a SHA. The caller's pin and (legacy route) the gate's
  `decide` pin name the same release (the lint only warns when they differ). Dependabot's `github-actions` ecosystem bumps them. A bump edits only
  `.github/`, which is always in the gate's review scope whatever its `case` block says, so it
  always needs a review.
- **Legacy route only: the gate's per-consumer values**, marked in the file, and nothing else: the `case` block
  (this repo's `code_paths`; the `.github/` rule above it is not editable), `REVIEWER_IDS`,
  `HEADER` and `ATTESTATION`, and the `decide` pin.
- **Write tokens only where the gate needs them (legacy template gate; a dev-App repo's plugin gate is held to
  the status-writer shape instead).** No job other than the gate's `post` holds
  `statuses`, `contents`, `pull-requests`, `checks` or `actions: write` on a trigger that
  Dependabot's own branch can run (a PR event, including `issue_comment` and `pull_request_target`, which the lint treats alike; `create`; and a `push` whose
  filter is not `tags:` alone or a list of literal branch names; no `branches-ignore:` counts, because Dependabot's branch name is configurable (`pull-request-branch-name.separator`)). A job on such a trigger with no
  `permissions:` block (the repo default token applies) or `write-all` counts too, so give every job
  on those triggers an explicit block. `resolve` and `post` contain no `uses:`, `container:` or
  `services:`, run on a GitHub-hosted runner, and `post` holds only `statuses`, `contents` and `pull-requests: write` (the lint still tolerates `issues: read`, for a consumer on an older gate pin). That keeps upstream action code, which
  Dependabot bumps, off the runner that holds the status token.
- **Settings.** **Dev-App repos: a ruleset requiring at least 1 approving review and code-owner
  review (with a `CODEOWNERS` file), set before the dev App is installed, and no bypass
  actors.** `verify / verify` fails without the first two; it cannot see bypass actors, a
  missing `CODEOWNERS` file or whether stale approvals are dismissed, so those stay a host
  procedure. "Allow auto-merge" is for the legacy route only, with its approval count of 0: a
  dev-App repo may not use approvals-0. The `docker`
  and `github-actions` Dependabot ecosystems both configured. **Private repos:** "Send write
  tokens to workflows from fork pull requests" stays **off**.
- **Private repos: the push ruleset that blocks secret-bearing files.** Apply
  [`rulesets/block-secret-bearing-files.json`](rulesets/block-secret-bearing-files.json) with
  `gh api -X POST repos/<org>/<repo>/rulesets --input rulesets/block-secret-bearing-files.json`.
  GitHub then rejects, server-side, any push containing a `*.tfstate*`, `*.tfvars` or
  `*.tfvars.json` file (`*.example.tfvars` and `*.example.tfvars.json` are exempt) or a `.pfx`,
  `.p12`, `.pem` or `.key` file. `git push --no-verify` doesn't get past it, the owner gets no
  bypass, and every commit in the push is checked, so a file added and then deleted is still
  rejected. Rulesets are set per repo (organisation-level rulesets need Enterprise), and they
  check new pushes only, so files already in history are left to the CI secret scan (#190).
  Before applying it, list the repo's tracked files that match and decide each exception: a
  fixture that must stay goes in that repo's `ignored_file_paths`, recorded in the adoption PR.
  Tested on the Team plan in #192. GitHub offers push rulesets for private repos only.
- **A caller that fails to start fails closed.** No `verify / verify` check is reported, so the
  required check blocks the PR.

**Auto-merge is off.** The gate can merge a verified, same-MAJOR Dependabot image bump on its
own, but only while the tag `devc-automerge-on` exists in *this* repo, and nobody has created
it. Until the owner does (a separate decision with preconditions, tracked in #396), every bump
takes the review path and a human merges it. Image bumps are armed only through `decide`
and that kill switch, and a dev-App image bump is never armed (`decide` exits 3). The tags `v*` and `devc-automerge-*` are
protected by the `release-tags` ruleset here, and its only bypass actor is the release App
(DEVC-D12). `release.yml` never creates a `devc-automerge-*` tag, though its credential could
(bounded by the `release` environment and its reviewer). The owner sets and clears the kill
switch through the recorded ruleset edit described under "Cutting a release", so clearing it
now means disabling the deletion rule first. A `post` run that holds a write token disables auto-merge on the armed PR it acts on (the
candidate PR when the head is a candidate, otherwise the PR that triggered the run), whoever
armed it, except a verified candidate it arms itself. On a fork PR only an allowlisted comment
run can, since its other runs have a read-only token. So on a legacy-route repo a writer arms
auto-merge only once `architect-review` is green on the PR's final head.

**If the tag ever exists, and is then removed,** that stops later *arming* only. It does not
disarm a pull request that is already armed: that merges whenever its remaining checks go
green, possibly hours later. To close the window, post a comment as an allowlisted reviewer on
each armed PR (that re-runs the gate's `post` job, which disarms it), or run
`gh pr merge --disable-auto` on each.

### Secret scanning (#190)

Every 603 repo is scanned for committed secrets on every pull request by
[Betterleaks](https://github.com/betterleaks/betterleaks), through a reusable workflow in this repo.
This repo owns the scanner version and the org rule set; a consuming repo owns almost nothing.
It replaces the per-repo bc-detect-secrets baseline (which ties every repo to one exact version).
The design, the fail-open cases it closes and the acceptance results are in #190; the trust
model is in [`docs/threat_model.md`](docs/threat_model.md#org-secret-scanning-190).

**What the check does.** `secrets / scan` scans the **full history** of the PR head (merge
commits included, `-diff` attributes ignored), with `images/base/files/secret-scan/org.toml` and the scanner pinned
by the `BETTERLEAKS_*` ARGs in `images/base/Dockerfile`, both read at the commit your caller pins.
It reads the repo's `betterleaks.toml` and `.betterleaksignore` from the PR's **base** commit,
never the PR's own, so a PR cannot switch off its own scan. A scan that errors or does not
complete is red, never green. `betterleaks:allow` comments and credential validation are off.

**A red `secrets / scan` means rotate the secret.** Never rewrite history and re-push: the
commit is already visible to everything that fetched it. The finding names the rule, file and
line, not the value.

#### Adopting it in a repo

Do these in order, so the repo is never covered by neither scanner:

1. **Run the one-off full-history scan first**, before any allowlist exists, from a checkout
   with every ref fetched (`git fetch origin '+refs/pull/*/head:refs/remotes/origin/pull/*'`).
   `org.toml` is in this repo at the commit you will pin:
   ```sh
   git --no-replace-objects log -p --root --diff-merges=separate --text --no-renames --no-ext-diff \
       --no-textconv --no-color --no-show-signature --no-abbrev-commit --no-decorate --no-notes \
       --no-relative --date=default --encoding=UTF-8 --pretty=medium --src-prefix=a/ --dst-prefix=b/ --all \
     | betterleaks stdin --git-diff -c <path to org.toml> --ignore-file /dev/null --no-allow-signatures \
       --redact --jsonl > scan.jsonl
   [ "${PIPESTATUS[0]}" -eq 0 ] || echo "git failed: this sweep proves nothing, do not go on" >&2   # bash; in zsh read ${pipestatus[1]}
   jq -c 'select(.scan).scan.state' scan.jsonl     # must print "complete"
   jq -c 'select(.finding).finding | {rule_id, path: .location.path, line: .location.start_line, fp: .match.fingerprint}' scan.jsonl
   ```
   Rotate anything real. A scan that does not say `"complete"` proves nothing: run it again.
   A made-up token in a test PR stays in `refs/pull/<n>/head`, and `--all` scans it, so run
   negative tests (a deliberate bad secret) in a throwaway repo, or expect to ignore that finding.
2. **Add the ignore file for reviewed false positives only.** Copy the `fingerprint` of each
   one into `.betterleaksignore` with a comment saying why. A fingerprint is a hash of the secret
   *value*, so the entry suppresses that value everywhere in the repo. A false-positive *shape*
   that recurs gets a rule fix in `images/base/files/secret-scan/org.toml` here instead.
   - A finding from a **path rule** (a committed `*.tfstate`, `*.tfvars`, `*.pem` and so on) has
     no value and cannot be ignored this way. If history really holds a reviewed file, the only
     way to accept it is a commit-bound `filter` on that org rule (`attributes["git.sha"]`),
     reviewed in this repo with a link to the assessment beside each SHA.
3. **Add the caller beside the old scanner.** Copy
   [`template/.github/workflows/secret-scan.yml`](template/.github/workflows/secret-scan.yml)
   unchanged into `.github/workflows/`, and make sure Dependabot's `github-actions` ecosystem
   is configured so the pin is bumped as a reviewed PR. Run `tools/check-consumer-workflows.sh`
   against the repo's `.github/workflows` before opening the PR.
4. **Require the new check, then drop the old one.** Once the caller is merged to the default
   branch and `secrets / scan` has reported on a PR opened after that merge, add it to the ruleset's required checks
   with `integration_id: 15368`, and read the ruleset back through the API to confirm the
   pin. (Required earlier, it blocks every PR whose base lacks the caller.) Then, if the
   repo has an old scanner, drop its required context from the ruleset and only then merge
   the PR that deletes its job.

**The cost to know about.** The config is read from the base commit, so a PR that adds its own
false positive is red until the ignore entry (or rule change) is merged first. Merge that as
its own small PR.

**A repo's own `betterleaks.toml`** is optional, and may only `extend` the org config and add
rules whose ids start with `repo-`. `tools/secret-scan-lint.sh` rejects anything else (`useDefault`,
`filter`, `disabledRules`, overriding a rule, unknown keys), because a repo file must not be able
to weaken the org rules.

**Pre-commit hook (a convenience, not the control).** In a repo that uses the shared image,
(the base image ships the binary at `/usr/local/bin/betterleaks`), add this to
`.pre-commit-config.yaml`. The absolute path matters: `~/.local/bin` leads `PATH`.
```yaml
default_install_hook_types: [pre-commit]
repos:
  - repo: local
    hooks:
      - id: betterleaks
        name: betterleaks (staged changes)
        language: system
        entry: >-
          /bin/bash -o pipefail -c '/usr/bin/git --no-replace-objects diff --staged -p --text --no-renames --no-ext-diff
          --no-textconv --no-color --no-relative --src-prefix=a/ --dst-prefix=b/
          | /usr/local/bin/betterleaks stdin --git-diff -c /usr/local/share/devc/secret-scan/org.toml
          --ignore-file .betterleaksignore --no-allow-signatures --redact --no-banner'
        pass_filenames: false
        always_run: true
```
Two things the hook needs that are easy to miss (the second was found piloting terraform-cloudflare-dns, #10):
- **Betterleaks 2.0.0-rc.3 and later dropped `--staged` and `--log-opts`**, so `betterleaks git . --staged`
  (the earlier form of this hook) is gone: git writes the staged diff and `stdin --git-diff` parses it.
  `pipefail` makes a failing `git diff` fail the commit instead of passing an empty stream. Plain `git`
  honours the system-level `safe.directory` the image sets, so the `env ... safe.directory` prefix the old
  form needed on Docker Desktop is no longer used.
- **`.betterleaksignore` must exist.** A missing `--ignore-file` is fatal (`unable to load ignore
  file`), so commit one (a comment line is enough) before turning the hook on. CI does not need the file; this is
  the hook's requirement, on top of step 2's "reviewed false positives only" for what goes in it.

To test that the hook catches something, stage a file holding a made-up GitHub token (`ghp_` plus
36 random characters), not an AWS `…EXAMPLE` key: the rules treat those as documentation and skip them.

Hooks can be skipped, and edits made on github.com or outside the container are not scanned
until CI, so CI is what you rely on. To make the obvious skip a denied command for an
agent, add `Bash(git commit --no-verify:*)`, `Bash(git commit -n:*)` and
`Bash(git push --no-verify:*)` (and the `PowerShell(...)` forms) to the repo's
`.claude/settings.json` `permissions.deny`, as this repo does for force-push. These are
prefix matches: they only catch the flag right after the subcommand. For example
`git commit -m msg -n`, `git commit -am msg --no-verify`, `git push origin HEAD --no-verify`,
`SKIP=betterleaks git commit ...` and `git -c core.hooksPath=/dev/null commit ...` all get
past them, and so does a force-push with the flag last or as `+refspec`. They stop a
careless skip, not a determined one; `secrets / scan` is the control.

### Toolchain versions must match CI

A container that validates with a different tool version than CI reports a result CI
doesn't share. The OpenTofu and Node versions here are the ones every consuming repo's
workflows pin, in every org. **For OpenTofu, the consumer moves the pin**: a consuming repo
changes `tofu_version` in its setup-opentofu step in the same PR that takes the new image
digest, so the two never differ for long. **For Node, bump the image and every repo's
workflow pin together**, never one without the other. The one known exception is npm: the
image ships npm 12 ahead of CI's bundled npm 11 until each repo takes it (#27).

This concerns this repo's own pins and asks nothing of a consuming repo. The zizmor container
this repo pins, in CI's `lint.yml` job and in the local green gate entry of `.ai/project.yml`,
runs the version `images/base/tools/uv.lock` gives the image, by digest, and
`tools/check-zizmor-pin.sh`, run by the gate suites, fails when either pin's tag differs from
that version or the two pins differ. The check cannot see a tag edited without its digest, so
whenever the pin moves, the new digest is read from the registry for the new tag as the
multi-platform index (not one platform's manifest), the PR body records that read and the digest
it returned, and the owner confirms it with their own registry read before merging. That the tag
names the pinned digest rests on those reads, not on the check.

### Consuming from another org

1. Every org pulls `ghcr.io/603-identity/devcontainer-*` and verifies it against this
   repo's `build.yml` on `main`: the `verify / verify` check does it on every PR, and step 3 of Using an image has the
   command to run by hand. There is no per-org
   image or fork: this repo is the single publisher.
2. **The GHCR packages must stay public.** Package visibility is set per package, separately
   from the repo's visibility. A private package fails the next pull or rebuild of every
   container outside 603-Identity, and every Dependabot bump there. It changes
   availability, not security.
3. **Checkout folder names must be unique across every checkout on the host, in every
   org**, including forks, reference clones of third-party repos, and a second clone of the
   same repo. Each per-repo volume is named `<folder>-<suffix>`. Two checkouts with one
   folder name share every one they both mount, up to all four: `-home` (Claude sessions and
   Claude Code's own login and settings hooks, and on the legacy route the gh token, usable
   from both), `-tmp`, `-node_modules` and `-venv` (each repo runs the other's dependency
   trees). **A collision merges two repos
   into one trust domain.** Rename the second folder. Docker volume names are
   case-sensitive and Windows folders are not, so `Foo` and `foo` get separate volumes.
   That fails safe, but it orphans a credential volume. A start-up check warns, after the
   fact, when a container starts against a home volume first used by another repo: it
   prints a banner naming both repos and the fix (rename the folder, then
   `docker volume rm <folder>-home <folder>-tmp <folder>-node_modules <folder>-venv`; for a
   repo that was only renamed or transferred, `rm ~/.devc-owner`). It detects and never
   blocks, so the rule stands.
4. Tokens stay per repo, inside the repo's own org: a dev-App repo's token directory is
   `tokens/<owner>/<repo>`, one per repository, as in [Credentials](#credentials). A token
   never covers another org's repos.
5. Identity takes one `~/.gitconfig.d` file per account, listing every org it serves; see
   [Git identity](#git-identity).

## Security model

[`docs/threat_model.md`](docs/threat_model.md) is the record of reference: what the images
take in, what they publish, who holds which credential, the boundaries meant to hold, and
the known gaps. In short:

- Everything is pinned and verified: the base image by digest, each binary by version and
  a sha256 from its release's own checksum file, and the Python tools by hash lock.
- Nothing is published until the smoke test and a Trivy scan pass. The only way past the
  scan is an entry in [`.trivyignore.yaml`](.trivyignore.yaml), and every entry expires
  within 30 days.
- Every published digest carries signed build provenance and an SBOM.
- Consumer CI re-verifies every image digest on every pull request, and a verified Dependabot image
  bump can be auto-merged only while a kill-switch tag exists that nobody has created (see
  [What the consuming repo needs](#what-the-consuming-repo-needs)).
- The container runs as non-root, with no Linux capabilities and no way to gain privileges.

## License

This repository is licensed under the [Apache License 2.0](LICENSE), copyright 2026 Jared Groves. It covers
this repo's Dockerfiles, scripts, templates and tools. The third-party binaries baked into the images
(`tofu`, `tflint`, Trivy, betterleaks and the rest) are not covered by it and keep their own licenses.

## Disk, speed and volumes

Code stays in the Windows checkout, bind-mounted at `/workspace`. **Nothing grows in the
container's own filesystem**, and that is enforced rather than left to convention: the root
filesystem is **read-only** (`--read-only` in `runArgs`), so every write outside the mounts
below fails with `EROFS` and names the next disk hog instead of hiding it.

| Mount | Kind | Holds |
|---|---|---|
| `/workspace` | bind (host checkout) | the repo |
| `/workspace/.venv`, `/workspace/node_modules` | per-repo volumes `<repo>-venv`, `<repo>-node_modules` | the uv project environment and npm dependencies (many small files are the slowest thing across the Windows bind mount) |
| `/run/wow` | bind, read-only (dev-App template) | the repo's dev token directory from the host broker, `%USERPROFILE%\.config\glunk-identity\tokens\<owner>\<repo>`; `dev-token` is the only file `gh` and git read |
| `/home/app/.gitconfig.d` | bind, read-only | the host's git identity files (see [Git identity](#git-identity)) |
| `/home/app` | per-repo volume `<repo>-home` | everything user-scoped: (legacy route only) the gh credential, Claude Code sessions and memory, the VS Code server and extensions, uv's managed interpreters and cache (`UV_CACHE_DIR=~/.local/uv-cache`), `PRE_COMMIT_HOME=~/.local/pre-commit`, `TFLINT_PLUGIN_DIR=~/.local/tflint-plugins` (tofu image), `NPM_CONFIG_CACHE=~/.local/npm-cache` and `NPM_CONFIG_PREFIX=~/.local` (node image), (legacy route only) the forwarded GPG agent socket in `~/.gnupg`. `XDG_CACHE_HOME=~/.local/cache` moves every other XDG-aware cache here too. |
| `/home/app/.cache/tofu-plugins` | **legacy route only:** shared volume `devc-tofu-plugins`, nested in the home volume (the dev-App template has no shared volume) | **only** `TF_PLUGIN_CACHE_DIR`, the tofu provider cache, which `tofu init` checks against the consuming repo's `.terraform.lock.hcl`. It is mounted at that one directory, not over `~/.cache`, so a tool that hard-codes `~/.cache` stays in the per-repo home volume. npm's cache is per repo too, because `npx` runs packages from it without a check |
| `/tmp` | per-repo volume `<repo>-tmp` | scratch and task output |
| `/var/tmp`, `/dev/shm` | tmpfs | scratch that is gone when the container stops. `/run` is tmpfs too, but root-owned, so only root-run tooling writes there |
| everything else | **read-only** | the image |

`"init": true` gives the container a real PID 1 that reaps the zombies VS Code and Claude
Code leave behind. The base image sets `UV_LINK_MODE=copy`, because uv's cache and the
project environment are separate mounts and hardlinks between them fail with `EXDEV`.
`postCreateCommand`'s `pre-commit install` writes `/workspace/.git/hooks`, which is the
bind mount, so it still works.

**Wiping a repo's state:** `docker volume rm <repo>-home <repo>-tmp <repo>-venv <repo>-node_modules`.
On the legacy route that also removes the repo's GitHub credential, so run `gh auth login --with-token`
again. A dev-App container keeps its token on the host, so nothing needs re-entering.

**The home volume is frozen at first mount.** Docker copies the image's `/home/app` into an
empty volume once and never again, so image-owned configuration must not live in the home
directory. The `~/.gitconfig` include stub is therefore written by `git-identity.sh` at
every start, not shipped in the image; system git settings stay in `/etc/gitconfig`, and
scripts in `/usr/local/share`. Each home, cache and dependency volume mount point above is pre-created app-owned in the
image (`tests/smoke.sh` asserts it), because Docker copies the image path's ownership into
an empty volume and a missing path comes up root-owned and unwritable as uid 1000.

**Migrating from the old layout (legacy PAT route only; a dev-App container deletes the copied `hosts.yml` at start and mounts no shared cache).** Needed only by a container that already holds the
template's earlier `<repo>-gh` and `<repo>-claude` volumes. With the container stopped
and before rebuilding it, copy the credential and sessions once into the new home volume
(substitute the old volumes' actual names):

```sh
docker run --rm --user 0 --network none \
  --cap-drop ALL --cap-add CHOWN --cap-add DAC_OVERRIDE --cap-add FOWNER \
  -v <repo>-gh:/from-gh:ro \
  -v <repo>-claude:/from-claude:ro \
  -v <repo>-home:/to \
  ghcr.io/603-identity/devcontainer-base:<tag>@sha256:<digest> \
  sh -c 'mkdir -p /to/.config/gh /to/.claude && cp -a /from-gh/. /to/.config/gh/ && cp -a /from-claude/. /to/.claude/ \
    && cp -a /home/app/. /to/ && chown -R 1000:1000 /to'
```

Check `gh auth status` in the rebuilt container. Keep the old volumes until the adoption
has merged and settled (a rollback needs them), then remove them with `docker volume rm`.
The old shared `devc-cache` volume is unused on the new layout (the
tofu cache is now `devc-tofu-plugins`) and can be removed once no container on the host
still runs the old template. The copy runs as root and ends with a `chown`, because a home volume
that is not empty at first mount is not seeded from the image: its root directory would
otherwise stay root-owned and unwritable as uid 1000. Run it before the first container
start on the new layout, never after.

**Why this matters:** the previous single devcontainer grew to **331 GB**. Claude Code
sessions installed dependencies into `/tmp`, which sat in the container's own filesystem
where nothing ever cleaned it up, and several repos had been cloned into one container.
The layout above makes growth visible (`docker system df -v`) and disposable, for everything
in a volume, and the read-only root stops anything else from accumulating. The
one-container-per-repo rule keeps each repo's credentials and data apart. Only the host's git
identity files (see [Git identity](#git-identity)) are shared by every container, read-only; the
legacy route also shared a tofu provider cache.

**Getting disk space back on Windows:** Docker Desktop keeps everything in
`%LOCALAPPDATA%\Docker\wsl\disk\docker_data.vhdx`. Deleting data frees space inside that
file, but Windows gets it back only when the file is compacted, or automatically if the
file is marked sparse (`fsutil sparse setflag`, run with Docker stopped). Check that it
still works after Docker Desktop updates.

Microsoft's WSL docs describe `sparseVhd` under `[experimental]` in `.wslconfig` as: "When
set to `true`, any newly created VHD will be set to sparse automatically." It applies to
newly created VHDs, so it does not by itself keep an existing `docker_data.vhdx` sparse.
To have new VHDs sparse from the start, add to `%USERPROFILE%\.wslconfig`:

```ini
[experimental]
sparseVhd=true
```

The monthly prune routine is tracked in #31.

## Credentials

**A dev-App container carries no personal access token.** Its GitHub identity is a
per-repository dev App installation token, which the host broker writes to
`%USERPROFILE%\.config\glunk-identity\tokens\<owner>\<repo>\dev-token` (token on line 1,
`expires_at` on line 2) and the template mounts read-only at `/run/wow`. `gh` and git read only
that file, and refuse when it is absent or stale, so there is nothing to log in with and nothing
to leave in the home volume (`devapp-check.sh` deletes a leftover `hosts.yml` and
`.git-credentials` at every start). Reviewer tokens never enter a dev container. Any other
file in the token directory is read by none of the image's tools, but the directory is mounted
whole, so any process in a running container of that repo can open it for as long as it exists
(threat model, Credential holders). `wow-admin` no longer writes the elevated token there: it sits
under its identity home's `admin/` folder, which no container mounts. The
host broker, `wow-admin`'s elevated-token window and the launcher are not in this repo; the threat model
lists what they must hold.

The rest of this section is the **legacy PAT route** (frozen, DEVC-D9). Each legacy container
carries a **fine-grained personal access token**, tiered by what that repo needs:

- **Satellite repos:** a token covering **only that repo**.
- **infrastructure-core (the hub):** a token covering infrastructure-core **and** the repos
  it coordinates. Its wider reach is deliberate, because coordinating is its job.
- **Admin work** (rulesets, repo settings, applying `tenants/*/github*`): **never** done
  with a container token. It happens from the host's org login, or in CI, when needed.

A token that covers one repo is created with the resource owner set to the org (the personal
account's picker only offers public or all repositories). A working set for a pilot is Contents,
Issues and Pull requests at read and write; Actions, Commit statuses and Metadata read-only;
and nothing else. The two read-only CI grants let the container see whether CI passed: Actions
for `gh run list` and run logs, Commit statuses for the `architect-review` status. Neither can
re-run, cancel or post anything, or read a secret. Leave out **Workflows**: with it, anything
that reads the token in the container could push a workflow change. Push
`.github/workflows/` changes from the host login instead.

A fine-grained token **cannot read check runs**, whatever it is granted: GitHub offers no
Checks permission for one. So `GET /commits/{ref}/check-runs` and `gh pr checks` return 403
("Resource not accessible by personal access token") in the container (found in the #10
pilot). In the container, read a PR's CI like this instead:

```sh
sha=$(gh pr view <N> --json headRefOid -q .headRefOid)
gh run list --commit "$sha"     # every Actions workflow
gh api "repos/{owner}/{repo}/commits/$sha/status" \
  --jq '.statuses[] | "\(.context) \(.state)"'   # architect-review
```

For a merge-ready verdict (`gh pr checks`, `/way-of-working:pr-checks`), use the host login.

The first push of an adoption PR changes `.github/workflows/`, which a token without
**Workflows** rejects. Push that one from the host login, as above, rather than adding the
permission to the container token. Confirm the token cannot do admin work (see
[Checking a container](#checking-a-container)).

Tokens expire after 90 days at most. Record each one in the owning org's credential
ledger (603-Identity: infrastructure-core's).

## Git identity

Identity (who commits) is **host-wide**. The GitHub credential (what may push) is **per
repo**, see [Credentials](#credentials). Every container mounts the same host directory
`~/.gitconfig.d/` (on Windows, `%USERPROFILE%\.gitconfig.d\`) read-only. It holds one
git-config file per GitHub account, named `<anything>.gitconfig`, and each file lists the
orgs it serves in a key host git ignores:

```ini
[user]
	name = Jane Doe
	email = jane@example.com
	signingkey = ABCDEF0123456789
[commit]
	gpgsign = true
[devcontainer]
	org = 603-identity
	org = jrg-consulting
```

At every container start `git-identity.sh` reads `/workspace`'s `origin`, takes the org from
a `github.com` URL (case-insensitive, https or ssh), finds the **one** file that claims it,
and copies only `user.name`, `user.email`, `user.signingkey`, `commit.gpgsign` and
`tag.gpgsign` into `~/.gitconfig-identity`. Nothing else is copied: no `[credential]`
section, no `include`, no `gpg.*`. A host credential helper in an identity file that points at `gh.exe` can
therefore never reach the container's effective credential helper. When nothing matches (no origin, a non-GitHub or
lookalike URL, no file or several files claiming the org, an unreadable file, an empty
directory), the script prints a loud banner naming the reason, commits have no identity,
and the container still starts.

- The directory is mounted into **every** container, so it holds these files and nothing
  else: no backups, no credential stores, and no secret of any kind inside the files (no
  token in a URL, no `http.extraHeader`), because any container can read them.
- **Prerequisite:** `~/.gitconfig.d` must exist on the host. The devcontainer CLI's
  `--mount` fails on a missing source with `bind source path does not exist`.
- **Windows:** the dev-App template reads `USERPROFILE` only, so a shell that exports `HOME`
  too (Git Bash) cannot double the path. The legacy template read `HOME` and `USERPROFILE`
  together; there, start from PowerShell or cmd, or `unset HOME` first.
- Edits to the host files apply on the **next container start**.
- Legacy route: signing goes through VS Code's forwarded GPG agent. SSH signing is out of scope. See
  [Host signing policy](#host-signing-policy) for the host cache TTL.
- **The dev-App flavour has no signing.** `devcontainer-devapp` and `devcontainer-devapp-tofu`
  ship no gpg (`gpgv`, which only verifies, stays) and mark themselves with
  `/usr/local/share/devc/unsigned`. There `git-identity.sh` still projects `user.name` and
  `user.email`, but never `user.signingkey`, and projects `commit.gpgsign=false` and
  `tag.gpgsign=false` whatever the host file says. A repo-local `commit.gpgsign=true` then makes
  commits fail ("cannot run gpg"), which fails closed; remove the setting, don't install gpg.
  `gpg-check.sh` is removed from that layer only: base keeps it, because the v1.5 pilots'
  `postStartCommand` still calls it from base.

## Host signing policy

**Legacy PAT route only.** A dev-App container has no gpg and signs nothing.

Signing uses the passphrase cache of the **host's** gpg-agent, reached through VS Code's
forwarded socket. No image component warms or extends that cache, and nothing in one can
raise the host's TTL. When it expires mid-session, the host agent raises a pinentry prompt on
the host, where nobody is watching, and the container's commit fails with
`gpg: signing failed: Timeout`. A retry signs immediately once the prompt is answered. The
cause is a cache shorter than the session, so set it to cover a working day (8 hours). In
the host's `gpg-agent.conf` (Gpg4win: `%APPDATA%\gnupg\gpg-agent.conf`; elsewhere
`~/.gnupg/gpg-agent.conf`):

```
default-cache-ttl 28800
max-cache-ttl 28800
```

Apply it with `gpgconf --reload gpg-agent`, which also clears the cache, so the next
signature prompts once. The cost of fewer prompts: any container attached to the host agent
can sign without a prompt for up to 8 hours (see the identity-selection gap in the
[threat model](docs/threat_model.md#known-gaps)). Re-prompting as a deliberate presence check
was considered and declined (#5).

**The forwarded agent exposes both the personal and the org keys, on purpose.** It is one
host agent, so a container for either org can ask it to sign with any key it holds. The
owner accepted that in #10: the agent is the signing boundary, and identity files only choose
which key a repo uses.

## Repairing Claude Code plugin state

`base`, `tofu` and `node` ship no `claude` CLI (DEVC-D4); the devapp images do, at
`/usr/local/bin/claude` (see the table at the top), and the dev-App template installs no
editor extension. In a dev-App container, run `sh /usr/local/share/devc/plugin-install.sh`
from the workspace root instead: it re-points the marketplace at user scope after a `ref` bump (the CLI's scoped
`marketplace remove` also uninstalls the plugin, measured on 2.1.316, so a ref bump deletes the
plugin's saved options and data before the reinstall) and updates the plugin.
**Never run `claude plugin marketplace remove` without `--scope user`.** It also deletes the
declaration from the tracked `.claude/settings.json` (measured on 2.1.319). In a legacy container, when it keeps loading an old plugin
version, the documented fix (refresh the marketplace, then reinstall the plugin) still
works: the Claude Code extension the legacy template installs carries its own native `claude`
binary, the same release as the extension, with no node or npm needed. Close the Claude
panel first, so the extension isn't writing plugin state at the same time, then run it from
a terminal in the container:

```sh
claude=$(ls -d ~/.vscode-server/extensions/anthropic.claude-code-*-linux-x64/resources/native-binary/claude | sort -V | tail -1)
"$claude" plugin marketplace update <marketplace>
"$claude" plugin uninstall <plugin>@<marketplace>
"$claude" plugin install <plugin>@<marketplace>
```

Reload the window afterwards. Don't hand-edit the files under `~/.claude/plugins/`: their
format is internal and changes between releases. The `resources/native-binary/` path is
internal to the extension too (checked against 2.1.286). If `ls` finds nothing, the
extension has moved it; look for the binary under the extension directory before reaching
for the state files.

## Updating a pinned tool

`bump-binaries.yml` runs weekly, and on manual dispatch, for gh, yq, uv, tofu, tflint,
node, npm, betterleaks and python. **`claude` is not covered yet** (`images/devapp/Dockerfile`): bump it by hand,
see "Bumping `claude`" below. It needs a GitHub App (the private key is a secret of the `bump-binaries`
Environment, restricted to `main`; docs/threat_model.md). Until the repo-level variable
`BUMP_BINARIES_CLIENT_ID` (the App's Client ID) is set, the job is skipped (#87), and the fallback
below is how to bump a tool. Set the variable last, after the Environment secret: with the variable
set and the secret missing, the job runs and fails at the token step.
The workflow resolves each tool's newest release (node: the current LTS line; npm:
the newest release the current node pin supports; python: the newest python-build-standalone build of the pinned major.minor), takes the sha256 from that release's
own published checksum file (npm: the registry's `integrity` field) -- never from
hashing the download -- and opens one grouped PR per run (#715), on `bump/weekly-<YYYYMMDD>` (the run's UTC date), with one commit per tool that moved, plus a last commit that removes the `.trivyignore.yaml` entries the daily Trivy job reported stale (it deletes whole entries and touches only that file), and each release page and the URL its checksum was read from linked in the body (not a diff -- see step 1 below). To drop a tool from the PR, revert its commit (npm's commit may depend on node's in the same PR, since npm resolved against the new node pin). A tool that fails does not stop the others: the body names it and the step that failed, and the run ends red. A run where nothing moved and nothing was removed opens nothing. A new weekly PR closes the older open weekly PRs its App opened, with a comment naming the new one, even one a human pushed to or approved, so a fix pushed to a weekly PR (the swap-block removal, say) or a bump only the older PR carries is lost unless that PR merges first; its branch stays, so it can be reopened. To decline a version, push a branch named `bump/<tool>-<version>` (python's is `bump/python-<version>-<build>`) to origin at any commit and leave it: the next run skips that tool's version with a warning, whatever the state of any PR on it (#86), and deleting the branch proposes the version again. Every run lists its declines in the job summary, and the PR body names them. Closing a weekly PR unmerged declines nothing, and the next run proposes again. A second run on the same day that has something to propose fails and opens nothing while that day's weekly branch exists. **betterleaks is the exception** (#190): while its pin is a release candidate (`X.Y.Z-rc.N`) it
takes the highest-versioned release among any GA release and the release candidates of its own `X.Y.Z` (never a later line's rc, #304), and once the pin is on a GA
release it takes stable releases only, like every other tool (#208). It takes the sha256 only after `cosign verify-blob` accepts the
release's sigstore bundle for `checksums.txt` against the signer identity for that exact tag
(`betterleaks/betterleaks` `release.yml` at `refs/tags/v<version>`, issuer GitHub Actions). A
failed or missing verification fails the job, never falls back. The cosign binary is pinned
by version and sha256 in `bump-binaries.yml`; nothing bumps it, so re-pin it by hand from
its own `cosign_checksums.txt` when you move it. Tofu's checksum file is verified the same way, with the same pinned cosign: `tofu_<version>_SHA256SUMS` against its `.sig` and `.pem`, the release workflow's identity on the version's `vMAJOR.MINOR` branch and the tag's commit (#717). `tests/smoke.sh` reads the expected
version from the same `ARG` lines the workflow rewrites, so there is nothing else to
edit there. (The Python tools are not `ARG`s: they live in
`images/base/tools/pyproject.toml` and `uv.lock`, and Dependabot bumps those on its own
schedule. A Dependabot `uv` PR that moves zizmor fails `tools/check-zizmor-pin.sh`: the move
must land together with both container pins (the `lint.yml` step and the green gate entry)
moved to the new version by digest. How such a move lands through the elevated push is a
separate task.)

A human still has to:

1. Read the linked release notes and the diff since the current tag (not linked -- open
   it yourself from the release page or the tags comparison on GitHub).
2. Check the Dockerfile's own prose for anything tied to the specific version being
   replaced -- the node image's npm-bundled-CVE override block (the bundled-package swap
   block, absent since #510; when the image carries one, the npm bump PR body names the
   swapped packages and the removal to push if the build fails) and the npm block's comment
   (the npm major it installs and its drop condition's npm and undici versions, which a
   node or npm bump can make stale) -- and update or remove what the new version
   makes stale. The tofu block's history paragraphs are not updated: a bump adds none. The
   tofu bump's signature evidence is cosign's verify output in the `bump-binaries.yml` run's
   job log. The workflow only ever touches the `ARG`
   lines themselves, except that the removal commit touches only `.trivyignore.yaml`.
3. For Node, open the matching CI-pin PRs in every consuming repo. For OpenTofu there is
   nothing to open here: each consumer moves `tofu_version` in the PR that takes the new
   image digest (see "Toolchain versions must match CI").
4. The bump removes an entry the Trivy scan no longer needs by itself, in its removal commit,
   once the daily job reports it stale; reverting that commit keeps the entry.
5. Merge -- the workflow never does.
6. For betterleaks, accepting the bump also means cutting a `vX.Y` tag of this repo on the
   merge commit (see "Secret scanning" and "Cutting a release"): consuming repos' `secrets / scan` pins take the
   scanner version and the org rules from the commit they pin, so the new scanner reaches
   them through the Dependabot pin bump, not before. The image and CI use one version: the
   same `BETTERLEAKS_*` ARGs.

**Bumping `claude`.** Its two `ARG`s, `CLAUDE_VERSION` and `CLAUDE_SHA256` in
`images/devapp/Dockerfile`, move together, and the new release must be newer: this is a manual
review until `bump-binaries.sh` gains the same check plus a downgrade refusal. Read the release
notes, then take the sha256 from the release's **signed** manifest, never from hashing a download
(`claude-fetch.sh` refuses a pin the manifest does not carry, but a pin read from the wrong place
fails only later):

```sh
v=<new version>
base=https://downloads.claude.ai/claude-code-releases
curl -fsSL "$base/$v/manifest.json" -o manifest.json
curl -fsSL "$base/$v/manifest.json.sig" -o manifest.json.sig
gpg --dearmor < images/devapp/files/claude-release.asc > claude-release.gpg   # gpgv needs a real file, not a pipe
gpgv --keyring ./claude-release.gpg manifest.json.sig manifest.json
jq -r '.version, .platforms["linux-x64"].checksum' manifest.json
```

The key in `images/devapp/files/claude-release.asc` is Anthropic's release key, fingerprint
`31DDDE24DDFAB679F42D7BD2BAA929FF1A7ECACE` as published in the Claude Code setup docs. Replacing
the file changes what the build trusts, so a PR that touches it needs the fingerprint re-checked
against that page by a human. The next build proves the new pin end to end, and the managed
settings, which pin `requiredMinimumVersion` and `requiredMaximumVersion` to the same version, are
generated from `CLAUDE_VERSION`.

To bump a tool the workflow doesn't cover, or while it's down, do the same by hand: read
the release notes, take the sha256 from the release's own checksum file (never
`sha256sum` a download and paste the result), and change the Dockerfile's `ARG`s. For tofu, a hand bump also runs the repeat command in
`images/tofu/Dockerfile` and records its result and the resolved sha in its PR, because only
the automated bump verifies the signature.

The `# syntax=docker/dockerfile:...@sha256:...` line on line 1 of all five Dockerfiles is
pinned by digest but no bot bumps it (Dependabot's docker updater reads only `FROM`
lines). Take the digest from `docker buildx imagetools inspect docker/dockerfile:<tag>`, and
move it together with devc-verify's `CurrentSyntax` and vendored BuildKit
(`tools/devc-verify/README.md`). The four image Dockerfiles move in that PR. The template's
copy can move in that PR too, but `template self-pins match their release` then fails until
the template pins a release whose verifier allows the new value, so the usual order is: the
images and devc-verify first, then a release, then the template's line with the pin bump
(see "Cutting a release"). This repo's own `.devcontainer/Dockerfile` line 1 is now checked by
this repo's own `verify / verify` too, so it must stay one of the two values the verifier at the
caller's pinned release allows, and moves no later than a caller bump to a release whose allowed
pair drops its value.

Dependabot handles the base image digest, the GitHub Actions pins, and the Python tool lock (`uv` ecosystem on `images/base/tools`).
The Python interpreter's three ARGs in `images/base/Dockerfile` (`PYTHON_VERSION`, `PYTHON_BUILD`, `PYTHON_SHA256`) are not moved by Dependabot. `bump-binaries.yml` re-pins all three within the pinned major.minor (a new build tag alone counts as a bump, #561). A change of minor is still a hand re-pin from the release's `SHA256SUMS`, together with the smoke test's major.minor check (DEVC-D11).

## Cutting a release

A release is a `vX.Y` tag on a `main` commit. Consuming repos pin this repo's reusable
workflows (verify, decide, secret-scan) by that commit's SHA, with the tag as a
`# vX.Y` comment. Cut one when a change consumers run has landed: devc-verify, the
reusable workflows, the gate template, or the org secret-scan rules and scanner pin.

1. **Dispatch `release.yml` from `main`** (DEVC-D12). The workflow makes the `vX.Y` tag and its
   GitHub Release in one call; nobody tags by hand. It takes `bump` (`minor` or `major`) and
   `dry_run` (on by default), and no tag name: it counts from the newest `vX.Y` tag reachable
   from the dispatched commit.
   - **Notes first.** Curated notes go in `docs/releases/vX.Y.md`, through a reviewed docs PR
     merged before the dispatch (no gate requires review for `docs/`, so ask for a fresh
     session). Dispatch only once that merge commit's push runs on `main` have finished:
     `verify` refuses a push run still in progress, as it refuses a failed one. Lead with the
     consumer upgrade steps (re-copy, re-pin, re-lint), then the behaviour changes, image
     changes and known gaps; check each claim against the code at the commit. The workflow
     builds notes from the commit log only when that file is absent; those neither lead with
     upgrade steps nor get a docs-consistency pass.
   - **Dry run first.** Dispatch from `main` with `dry_run` on. The read-only `verify` job refuses
     a dispatch off the default branch, a commit that did not come from exactly one merged PR, a
     required check (the `main-required-checks` list in `.ai/project.yml`) that was not green on
     that PR, and a push run on `main` that did not succeed. It also refuses a range where
     nothing a consumer pins has changed since the last tag; a dry run only warns about that.
     It then shows the plan and the exact notes in its step summary. Read it, and check its
     `mode:` line reads `dry`: a dispatch with `dry_run` unticked is a real release, and its
     approval creates the tag. Then approve the `release` environment's deployment (every run
     waits for that approval, dry runs included, for up to 30 days: a run sitting in *Waiting*
     has not hung, and one dispatched on the wrong commit is cancelled, never approved), and
     check the dry run's result. It creates nothing.
   - **Then dispatch for real,** and approve only after `verify`'s summary for that run shows the
     same commit and tag as the dry run, and `mode: real`. The `release` job repeats the branch
     assert and every tag refusal, then the release App creates the tag and the published
     Release at that commit.
   - **A red or cancelled push run blocks the release.** A `lint.yml` or `verify-selftest.yml`
     run may be re-run. A `build.yml` push run is never re-run (a re-run is attempt 2, and an
     image it publishes fails every consumer's `verify / verify`, as above), so release a later
     `main` commit instead. A commit that already carries a `v*` tag is refused, so a repeat
     dispatch at the same commit does nothing.

   Tags are unsigned and created by the release App: provenance is the reviewed `release`
   environment run on `main`, not an admin's key. That is safe because consumers pin commit SHAs
   and `tools/check-self-pins.sh` checks that a tag peels to its commit, lightweight or
   annotated. Tags matching `v*` sit under the `release-tags` ruleset, whose only bypass actor
   is the release App `603id-devcontainers-release` (installed on this repo only). Never move a
   published tag: consumers' pins name the commit, and the lint checks that the tag still peels
   to it. Release immutability is on (its tag can never move), and by DEVC-D8 a mistake ships as
   the next version, never as an edit.

   **Break-glass** (a tag by hand, or a deletion): only through a recorded ruleset edit. Disable
   the one rule the operation needs in `release-tags` (the creation rule to create a tag, the
   deletion rule to delete one), do it, publish the Release if the tag is a version, restore the
   rule, and record the edit. While a rule is disabled every writer can perform that operation on
   both `v*` and `devc-automerge-*`: any account with write access, the bump-binaries App token,
   the dev App, `603id-admin[bot]` while an elevated window is open, and any
   workflow's `GITHUB_TOKEN` with `contents: write`. Keep the window as short as the operation.
   It is never a standing bypass.
2. **Bump this repo's own pins to it, in one PR.** Dependabot never bumps these, because the four
   pins sit outside the repository root's `.github/workflows/`, which the `github-actions` entry of
   `.github/dependabot.yml` reads (#125). There are four copies of one pin:
   `tools/gate-template.yml.in` (the gate skeleton's `decide`), the gate rendered from it
   (`template/.github/workflows/architect-review-gate.yml`, regenerate it with
   `tools/render-gate.sh`; `render-gate-test.sh` checks it against the skeleton), and
   `template/.github/workflows/devcontainer-image.yml` and `secret-scan.yml`. All four become
   `@<sha> # vX.Y`. If the release changed
   `CurrentSyntax`, move `template/.devcontainer/Dockerfile`'s line 1 in this PR too.
   **Rotate the template snapshot in the same PR** (#418 owner decision 5): copy the template
   the new pin names, `git show vX.Y:template/.devcontainer/devcontainer.json >
   tools/devc-verify/templates/previous.devcontainer.json`. The next release embeds it, so its
   verifier accepts a dev-App consumer on either its own template or this one (release N
   accepts N and N-1). **Who may skip it:** the release maintainer, for a security release
   whose point is that the previous template must stop verifying. Then delete the snapshot
   instead of rotating it, and say so in the PR; the next release accepts only its own template.
   This repo's own caller, `.github/workflows/devcontainer-image.yml`, also pins
   `verify-devcontainer-image.yml`. It is not one of the pins this PR moves, because it is a
   workflow file: it sits in `.github/workflows/`, so Dependabot's `github-actions` entry may
   propose its bump (in the grouped weekly `actions` PR, which draws the caller-differs warning
   until this PR lands), and otherwise it moves by its own PR through the elevated push of
   `docs/host-steps.md`.
3. **CI checks it.** `template self-pins match their release` (in `verify-selftest.yml`,
   `tools/check-self-pins.sh`) fails when the four pins step 2 lists disagree, when a pin is not on
   `main`'s first-parent line or its tag does not peel to it, when the template's
   `# syntax=` line is not allowed by the verifier at the pinned release, or when the snapshot
   is there but is not, byte for byte, the template at the pinned release. A newer tag than the
   one pinned only warns, because a commit cannot pin its own release: between the tag and the
   bump PR every branch pins the previous one. It also only warns when the snapshot is missing
   (expected through v1.6, and after a skipped rotation), and while the checked-out template
   (`main`'s, on a push to `main`) differs from the pinned release's: an adopter copying it now
   may get a template the pinned verifier rejects. The same script holds the caller to its fixed
   shape, checks that the caller's pin is on `main`'s first-parent line and that its tag peels to
   it, and only warns when the caller's pin differs from those four or a newer tag exists.
4. **Tell the adopters.** Adopters copy `template/` from `main`, so they get the new pins from
   the next copy. Existing consumers move by their own Dependabot `github-actions` bump. A dev-App
   consumer's `devcontainer.json` must equal the template of the verifier it pins, or of the
   release before (the snapshot), outside its four surfaces: a template change reaches it only
   as a PR in that repo, and a repo two releases behind fails `verify / verify` until it
   catches up. The legacy pilots keep their plain copies until their cutover.
