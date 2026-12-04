# Implementation Plan: ODS/API CodeGen and Compile PR Check

Spec: [`SPEC.md`](../SPEC.md) · Jira: DATASTD-2737 · PR: #5 (draft)

Tasks are tracked in [`tasks/todo.md`](todo.md).

## Overview

Add a PR check that runs MetaEd, then ODS/API 7.3 CodeGen (NuGet tool
7.3.20183), then `dotnet build` of a new `EdFi.Ods.Extensions.EdFiX` project
against `Ed-Fi-ODS` `v7.3.2`. The CI job and local developers use the same
PowerShell script.

## Dependency Graph

```text
PR #4 (DATASTD-2736: metaed-config.json, .gitattributes) ── merged or rebased onto
    │
    T1  metaed-config.json → plugin tech version 7.3
    │       (MetaEdOutput now shaped for ODS/API 7.3)
    │
    T2  C# extension project + Directory.Packages.props + NuGet.Config + .gitignore
    │
    T3  eng/Invoke-ExtensionBuild.ps1 (copy/rename → CodeGen → dotnet build)
    │       ← first end-to-end proof, run locally
    │
    T4  workflow: metaed-build uploads MetaEdOutput artifact
    │
    T5  workflow: ods-codegen-build job (needs: metaed-build), calls T3 script
    │
    T6  negative tests in CI (throwaway commits, no files kept)
    │
    T7  README.md + AGENTS.md
    │
    T8  revisit interim NU1902/NU1903 decision (before Checkpoint C)
```

T7 depends only on T3's script interface and could run in parallel with
T4–T6. Everything else is sequential.

## Architecture Decisions

- **Project at repo root.** `EdFi.Ods.Extensions.EdFiX/` sits next to
  `package/`. CodeGen's `--extensionPaths` points at it directly, so we don't
  need Ed-Fi-ODS-Implementation.
- **`EdFiOdsPath` lives in `Directory.Packages.props`.** The SDK imports that
  file before the csproj body, and it needs the path to import Ed-Fi-ODS's
  central package versions. It defaults to `$(MSBuildThisFileDirectory)../Ed-Fi-ODS`.
  The csproj reuses the same property for its `ProjectReference`s.
- **Rename the API model during the copy.** At `v7.3.2`, CodeGen and the
  runtime look for the literal name `ApiModel-EXTENSION.json`. MetaEd writes
  `ApiModel-EdFiX.json`. The script renames it and fails unless there is
  exactly one `ApiModel-*.json`.
- **One script, thin workflow.** All build logic lives in
  `eng/Invoke-ExtensionBuild.ps1`. The workflow only checks out the code,
  moves the artifact, sets up .NET, caches packages and calls the script.
- **CodeGen tool installed to a repo-local, git-ignored folder** (`.tools/`)
  with `dotnet tool install --tool-path`, so it never touches global tools on
  a developer's machine.
- **The sparse checkout path must be named `Ed-Fi-ODS`.** CodeGen walks up
  from `-r` looking for a folder with that name.

## Task List

### Phase 1: Local end-to-end (highest risk first)

- [x] T1: Set MetaEd plugin tech version to 7.3
- [x] T2: Add the `EdFi.Ods.Extensions.EdFiX` project and package config
- [ ] T3: Add `eng/Invoke-ExtensionBuild.ps1`

### Checkpoint A: local proof

- [ ] `npm start` clean, then `pwsh ./eng/Invoke-ExtensionBuild.ps1` succeeds with a sibling `Ed-Fi-ODS` at `v7.3.2`
- [ ] `git status` clean after the run
- [ ] Human review before touching CI

### Phase 2: CI

- [x] T4: Upload `MetaEdOutput` as an artifact in `metaed-build`
- [x] T5: Add the `ods-codegen-build` job
- [x] T6: Run negative tests in CI

### Checkpoint B: CI proof

- [x] PR #5 checks green, artifact downloadable
- [x] Negative-test run links recorded in the PR description

### Phase 3: Docs

- [x] T7: Update README.md and AGENTS.md
- [x] T8: Revisit the interim NU1902/NU1903 (`WarningsNotAsErrors`) decision before merge (decided 2026-12-04: exemption removed, optional `-WarningsNotAsErrors` parameter; ADR 0001 Decision 9)

### Checkpoint C: complete

- [ ] All 9 spec success criteria met
- [ ] `/review-model-pr` run; PR #5 marked ready for review

## Risks and Mitigations

| Risk | Impact | Mitigation |
| --- | --- | --- |
| PR #4 and T1 both edit `metaed-config.json` | Med | Do T1 after PR #4 merges, or rebase onto it. Keep T1 a one-line change. |
| MetaEd output at tech version 7.3 differs from the 8.1 folder layout the spec assumes | Med | T1 checks the folder layout before T3 hard-codes the copy map. Update the spec if it differs. |
| CodeGen 7.3.20183 is a different build from the `v7.3.2` source (the ODS-Implementation pin is 7.3.20400) | Med | Positive run in T3 proves they are compatible. If it fails, ask about switching the pin (spec "Ask first"). |
| The CodeGen tool targets an older .NET runtime than 10 | Med | If the tool won't start, also install that runtime in CI (`setup-dotnet` with two versions) and document it, or set `DOTNET_ROLL_FORWARD=Major`. Decide in T3. |
| Ed-Fi-ODS `v7.3.2` dependencies fail NuGet audit (NU1903) under their own `TreatWarningsAsErrors` | High | Resolved 2026-12-04: pin moved to v7.3.2-patch1, exemption removed, optional `-WarningsNotAsErrors` parameter (ADR 0001 Decision 9). |
| `TreatWarningsAsErrors` trips on generated code | Med | Fix in generator inputs if possible. Suppressing a warning needs approval (spec "Ask first"). |
| Restoring Ed-Fi-ODS project references is slow in CI | Low | NuGet cache keyed on `Directory.Packages.props` + ODS SHA; sparse checkout. |
| This sandbox may lack `pwsh` / .NET 10 for local verification in T3 | Low | Install them via apt / dotnet-install if the network allows. Otherwise go to CI earlier and say so. |
| Action SHAs not on the Ed-Fi allowlist | Low | Use SHAs from the Ed-Fi action allowlist (`update-github-actions` skill) in T4/T5. |

## Open Questions

None blocking. The CodeGen/runtime compatibility risks above will be answered
by the first run in T3.
