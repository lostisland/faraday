---
name: openspec-validate
description: Check that the current implementation still matches the main specs in openspec/specs/ and report any drift. Use when the user wants to validate code against the living specs, look for spec drift or regressions, or says "openspec validate" or "opsx validate" about the implementation (not the spec format).
allowed-tools: Bash(openspec:*), Bash(git:*)
license: MIT
compatibility: Requires openspec CLI and git.
metadata:
  author: faraday
  version: "1.0"
---

Check the current implementation against the main specs in `openspec/specs/`.

This is the counterpart of `openspec-verify-change` (proposed upstream in Fission-AI/OpenSpec#880): verify checks code against an active change, this skill checks code against the living specs, with or without a change. Use it after small fixes that edited a main spec directly, and as a regression check for work done outside OpenSpec.

It checks **correctness** only: main specs have no tasks and no design, so there is nothing to measure completeness or coherence against.

This skill is advisory and read-only. Do not edit code or specs while validating. Offer fixes at the end and make them only when the user asks.

Do not confuse it with the `openspec validate` CLI command, which only checks the format of spec and change files. Run that command too (step 2), but it is not the drift check.

**Input**: Optionally, one or more capability names (folders under `openspec/specs/`), `all`, or a git ref to compare with (default `origin/main`).

**Steps**

1. **Select the scope**

   - Capability names given: validate those.
   - `all` given: validate every spec from `openspec list --specs --json`.
   - Otherwise, validate the capabilities the current branch touches. Run `git diff --name-only $(git merge-base <base> HEAD)` (this includes uncommitted work) and map the changed files under `lib/` to capabilities through each spec's `<!-- covers: ... -->` line (`Foo` owns Foo's own methods; `Foo::*` owns Foo and everything nested in it; the most specific entry wins). Also include every capability whose `spec.md` changed. If nothing under `lib/` or `openspec/specs/` changed, say so and ask whether to validate `all`.

   Announce: "Validating: <capabilities> (against <base>)" and how to override (e.g., `openspec-validate all`).

2. **Check the spec format**

   ```bash
   openspec validate --specs --strict --no-interactive
   ```

   Report format errors as CRITICAL issues under **Format** and continue with the specs that parse.

3. **Load the specs**

   For each capability:
   ```bash
   openspec show <capability> --type spec --json
   ```
   Collect each requirement (name, SHALL text) and its scenarios (WHEN/THEN), plus the `covers:` line from `overview`.

4. **Check each requirement against the code**

   For each requirement:
   - Find the implementation: start from the classes in the `covers:` line, then search `lib/` for the methods, options, constants and errors the requirement names.
   - Read the code path, not only the names: defaults, the values an option accepts, the errors raised, the return values.
   - Decide one of:
     - **Holds**: the code does what the requirement says. Note `file:line` as evidence.
     - **Contradicted**: the code does something the requirement says it must not do, or no longer does what it says it SHALL do. Add a CRITICAL issue: "Implementation contradicts requirement: <name>", with the requirement line and `file:line`.
     - **Not found**: no code delivers it. Add a CRITICAL issue: "Requirement not implemented: <name>".
     - **Unclear**: the requirement is too vague to check, or the evidence is mixed. Add a WARNING with what is missing.

   For each scenario:
   - Check that the code handles the WHEN condition and produces the THEN outcome.
   - Look for a test in `spec/` that exercises it. A scenario that holds but has no test is a SUGGESTION: "Scenario not tested: <name>".
   - A scenario the code contradicts is CRITICAL, as above.

   When a test exists, you may run just that test (`bundle exec rspec <file>:<line>`) to confirm. Do not run the whole suite.

5. **Check the public interface for drift**

   Specs describe the public interface only, so also look the other way, from code to specs:
   - Public classes, modules and methods (public visibility, not tagged `@api private`) in the selected scope that no `covers:` line owns: WARNING "Public API not owned by any spec: <name>".
   - When comparing with a base ref: public classes, methods, options, defaults or errors added, removed or changed since `<base>` (`git diff <merge-base> -- lib/`) that the owning spec does not describe and whose `spec.md` did not change: WARNING "User-visible change not in spec: <what>", with a draft requirement or scenario the user can paste (`### Requirement:` with SHALL, `#### Scenario:` with WHEN/THEN).
   - Internal changes (private methods, refactors, performance, tests) need nothing. Do not report them.

6. **Generate the report**

   ```markdown
   ## Spec Validation: <capabilities>

   | Capability | Requirements | Scenarios | Issues |
   |------------|--------------|-----------|--------|
   | <name>     | M/N hold     | X/Y hold, Z untested | C critical, W warnings |

   ### CRITICAL
   - <issue> — <spec line> vs <file:line>. Recommendation: <fix the code, or update the spec if the change is intended>

   ### WARNING
   - ...

   ### SUGGESTION
   - ...
   ```

   Never count a requirement you could not check as holding: list it as "Not verified (<reason>)". For every CRITICAL issue, say which side is likely wrong: a regression in the code, or an intended change whose spec was not updated. If the change is intended, the spec must be updated in the same pull request.

   End with one line: "No drift found" or "<n> critical, <m> warnings", and offer to draft the spec edits or the code fixes.

**Guardrails**
- Evidence first: every issue names the spec line and the `file:line` it relates to. If you are not confident a problem is real, make it a WARNING, or leave it out.
- Read the code; do not run code from untrusted sources to check it.
- Change proposals under `openspec/changes/` are optional in this project. Do not ask for one; a direct edit to `openspec/specs/` is enough.
