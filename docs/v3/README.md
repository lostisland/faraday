# Faraday 3.0 plan

> **Status: draft (2026-12-06).** This is a proposal for the maintainers to review. Nothing here is agreed until
> the pull request that adds it is merged.

Faraday 3.0 is the next major release. It is the opportunity to make the backwards incompatible changes that
2.x could not. This folder is where we plan it:

| File | Content |
|------|---------|
| `README.md` (this file) | The goals, the workstreams and how we work together. |
| [`decisions.md`](decisions.md) | Every decision to make, its options and its outcome. |
| [`breaking-changes.md`](breaking-changes.md) | Every candidate breaking change and whether it is in or out. |

## Goals

1. **Specifications.** Faraday gets written specs in [OpenSpec](https://github.com/Fission-AI/OpenSpec) format,
   with the HTTP RFCs as the source of truth for behaviour:
   - *Faraday Core*, for the internals and core development.
   - *Faraday Adapter*, the contract that adapters follow.
   - *Faraday Middleware*, the contract that middleware follows.
2. **HTTP/2 and streaming are first-class citizens.**
3. **All the backwards incompatible changes we want happen now**, not in 4.0.
4. **Strict type checking**, with RBI and RBS signatures.
5. **Upgrading is easy**, with AI skills or plugins that do most of it.
6. **Projects that depend on Faraday get an upgrade pull request** opened for them.

## Workstreams

Each workstream has one tracking issue, which lists its tasks, and one lead, who keeps it moving.

| ID | Workstream | Covers | Tracking issue | Lead |
|----|------------|--------|----------------|------|
| S | Specs | Goal 1 | to be opened | — |
| H | HTTP/2 and streaming | Goal 2 | to be opened | — |
| B | Breaking changes | Goal 3, [`breaking-changes.md`](breaking-changes.md) | to be opened | — |
| T | Types | Goal 4 | #1759 (started in 2.x, on the `typecheck` branch) | — |
| U | Upgrade tooling | Goal 5 | to be opened | — |
| P | Pull requests to dependents | Goal 6, and the gems of the `lostisland` organization | to be opened | — |
| R | Release | Branches, supported Ruby versions, pre-releases, support for 2.x | to be opened | — |

They depend on each other in this order:

1. **R** first: the branching model and the deprecation policy decide where every other pull request goes.
2. **S** and **B** next. The adapter and middleware specs are the contracts that **H** changes, and the list of
   breaking changes is the input of the upgrade guide.
3. **H** and **T** build on the specs. Signatures are easier to tighten once the API has stopped moving.
4. **U** needs the upgrade guide, and **P** needs **U** and a release candidate.

## How we work

### Where things live

| What | Where |
|------|-------|
| The plan and its scope | This folder, changed by pull request. |
| A decision under discussion | One GitHub issue, with the `decision` label and the `v3.0` milestone. |
| A decision that is made | Its row in [`decisions.md`](decisions.md). Then the place where it stays true: a spec, `UPGRADING.md` or the code. |
| A breaking change | Its row in [`breaking-changes.md`](breaking-changes.md), then the "Faraday 3.0" section of `UPGRADING.md`. |
| The work | Issues in the `v3.0` milestone, listed in the tracking issue of their workstream. |

The repository holds what we agreed. GitHub issues hold the conversation. Nobody should have to read a long
thread to learn what was decided.

### Decisions

1. **Open.** Anyone adds a row to [`decisions.md`](decisions.md) with the question and the options, and opens the
   issue. Small related questions can share one issue.
2. **Discuss** on the issue. Whoever has a preference writes a proposal there and says why.
3. **Decide.** A decision marked ★ changes the public API, the adapter or middleware contract, or what we promise
   to users. It needs the agreement of every core maintainer. Any other decision is made when one other
   maintainer agrees, or when nobody objects for 7 days after a proposal.
4. **Record.** Whoever closes the issue updates the row in the same week: the status, the outcome in one
   sentence, and the issue number. A decision that changes a spec or the upgrade guide is not done until that
   file is changed too.
5. **Reopen** with a new row that names the one it replaces. Rows are not rewritten.

Statuses: `Open`, `Proposed` (a proposal is on the issue), `Accepted`, `Rejected`, `Deferred` (not for 3.0).

### Execution

- **One issue per pull request sized task**, in the `v3.0` milestone and in the task list of its tracking issue.
  This is how #1647 and #1759 already work.
- **Assign yourself before you start**, also when an AI agent does the work for you. The assignee is how we avoid
  doing the same task twice.
- **A task that is blocked by an open decision says so**, with the decision ID, and carries the `blocked` label.
- **Pull requests go to the branch that decision R1 names.** Until R1 is made, nothing that breaks compatibility
  is merged into `main`.
- **A pull request that breaks compatibility** also updates its row in
  [`breaking-changes.md`](breaking-changes.md), adds an entry to the "Faraday 3.0" section of `UPGRADING.md`, and
  (if decision R5 says so) comes after a pull request that deprecates the old behaviour in 2.x.
- **A pull request that changes specified behaviour** changes the spec in the same pull request.

### AI agents

Agents working on Faraday 3.0 read this folder first. They do not make a decision that is `Open` or `Proposed`:
they stop and point at its ID. They may open a decision, write a proposal on its issue, and do any task that is
not blocked.
