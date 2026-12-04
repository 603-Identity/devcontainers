# Next steps

**Now:** Milestone 6, Internal hardening, in `implementing`. Driver session; no lane is building.

**Just done:**
- The publish block is fixed: #765 (`ca21d0b`) excepts npm's bundled tar 7.5.22, path-scoped, and
  build run 47205155424 published all five images. #764 re-pinned node to 26.14.0.
- #767 (`95a9a1b`) closes #763: `trivy-daily.yml` reports stale `.trivyignore.yaml` entries and
  uploads the `trivy-stale` list, and the weekly bump removes them. Its two workflow files went
  in by Procedure B (`4bfbc37`, `d2b8647`). The review's two non-blocking findings are filed as
  #769.
- #738 (zizmor 1.33.1) merged with the `.ai/project.yml` pin; #761 holds the v1.11 notes.
- #768 filed and specced (7395384912, maintainer reacted): drop the `gh pr merge` deny so the ship
  skill can arm auto-merge.

**Next:** task #768 — Driver, on **opus** (architect): prep the lane
(`/way-of-working:lanes start 768 6 chore/768-drop-merge-deny architect,security-critic,docs-consistency`),
hand over the `wowl -Issue 768` line, then review the lane PR. Clean up lane #763 once its session
has exited.

**HITL Gate: NONE OPEN** — next gate: the maintainer starts the 768 lane and approves its PR

**Open for the owner (non-blocking):**
- #672 ("let agents arm auto-merge on their own PRs") overlaps #768; close it as superseded or
  fold it in before the #768 lane ships.
- Watch the first `trivy-daily` run on `95a9a1b` (stale section, `trivy-stale` artifact) and the
  Monday 2026-12-07 weekly bump. #769 finding 1 adds a junk `unmatched 0` bullet to any removal
  PR body until fixed.
- #724 (record `verify / verify` as required): the branch rule already lists it; check and close.
- The Trivy exceptions expire 2026-12-17. Renew per `docs/trivy-renewal.md`. Cut v1.11 with #761.
- #594 still needs a spec freshness check before its lane.

**Pointers:** [docs/roadmap.md](../docs/roadmap.md) · sprint plan:
https://github.com/603-Identity/devcontainers/milestone/6 · host steps: [docs/host-steps.md](../docs/host-steps.md)
