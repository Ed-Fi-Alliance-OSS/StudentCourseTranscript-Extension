# Tasks: DATASTD-2737 ODS/API CodeGen and Compile PR Check

See [`plan.md`](plan.md) for the dependency graph and risks, and
[`../SPEC.md`](../SPEC.md) for the requirements.

## Phase 1: Local end-to-end

### Task 1: Set MetaEd plugin tech version to 7.3

**Description:** Change `defaultPluginTechVersion` in `metaed-config.json`
from `8.1` to `7.3`, so MetaEd generates ODS/API 7.3 artifacts. Do this after
PR #4 (DATASTD-2736) merges, or after rebasing onto it.

**Acceptance criteria:**

- [x] `metaed-config.json` has `"defaultPluginTechVersion": "7.3"` and no other changes
- [x] `package/MetaEdOutput/EdFiX/` (requires `namespaceName: "EdFiX"` in `metaed-config.json`) has `ApiMetadata/ApiModel-*.json`, `Database/SQLServer/ODS`, `Database/PostgreSQL/ODS`, `XSD` (if not, update the spec's copy map)

**Verification:**

- [x] `npm start 2>&1 | grep '"level":"error"'` prints nothing
- [x] Manual check: list `package/MetaEdOutput/EdFiX/` and compare with the spec's copy map

**Dependencies:** PR #4

**Files likely touched:** `metaed-config.json`

**Estimated scope:** XS

### Task 2: Add the `EdFi.Ods.Extensions.EdFiX` project and package config

**Description:** Create the extension project from the `Ed-Fi-ODS` `v7.3.2`
template (`Template_Project.csproj`, `assemblyMetadata.json`,
`Marker_EdFi_Ods_Extensions_ExtensionName.cs`). Set `StandardVersion=6.2.0` (since changed to 6.1.0, see SPEC Decisions "Data Standard"),
`ExtensionVersion=1.0.0`, `net10.0`, `TreatWarningsAsErrors=true`, and
`ProjectReference`s through `$(EdFiOdsPath)`. Add a repo-root
`Directory.Packages.props` (defines `EdFiOdsPath`, imports Ed-Fi-ODS's central
versions) and a `NuGet.Config` (nuget.org, plus `EdFi.*` sent to the Ed-Fi
feed). Ignore `Versions/`, `bin/`, `obj/` and `.tools/`. Drop the template's
`.nuspec` item, since we don't package it.

**Acceptance criteria:**

- [x] Folder and project are named `EdFi.Ods.Extensions.EdFiX`; the marker is `Marker_EdFi_Ods_Extensions_EdFiX`
- [x] `EdFiOdsPath` defaults to a sibling `../Ed-Fi-ODS` and can be overridden with `-p:EdFiOdsPath=...`
- [x] `dotnet restore -p:WarningsNotAsErrors=NU1902%3BNU1903 -p:RestoreConfigFile=<repo>/NuGet.Config` succeeds with a sibling `Ed-Fi-ODS` at `v7.3.2` (NU1902/NU1903 decision: see SPEC Decisions and T8; `RestoreConfigFile` added in T5 to avoid NU1100; proven by the restore inside the build in CI run 47030006470)

**Verification:**

- [x] `dotnet restore ./EdFi.Ods.Extensions.EdFiX -p:WarningsNotAsErrors=NU1902%3BNU1903 -p:RestoreConfigFile=<repo>/NuGet.Config` exits 0 (CI run 47030006470)
- [x] Manual check: `git status` shows no `bin/`, `obj/` or `Versions/`

**Dependencies:** None (can start in parallel with T1)

**Files likely touched:**

- `EdFi.Ods.Extensions.EdFiX/EdFi.Ods.Extensions.EdFiX.csproj`
- `EdFi.Ods.Extensions.EdFiX/assemblyMetadata.json`
- `EdFi.Ods.Extensions.EdFiX/Marker_EdFi_Ods_Extensions_EdFiX.cs`
- `Directory.Packages.props`, `NuGet.Config`, `.gitignore`

**Estimated scope:** M

### Task 3: Add `eng/Invoke-ExtensionBuild.ps1`

**Description:** One script for CI and local runs. Parameters: `-EdFiOdsPath`
(default `../Ed-Fi-ODS`), `-MetaEdOutput` (default
`package/MetaEdOutput`), `-CodeGenVersion` (default `7.3.20183`, defined
once). Steps: (1) clear and fill
`EdFi.Ods.Extensions.EdFiX/Versions/1.0.0/Standard/6.1.0/Artifacts/` using the
copy map, renaming the single `ApiModel-*.json` to `ApiModel-EXTENSION.json`;
(2) `dotnet tool install EdFi.Suite3.Ods.CodeGen --version <v> --tool-path .tools`
from the Ed-Fi feed (skip if already installed at that version); (3) run
CodeGen with `-r <EdFiOdsPath> -e SQLServer --standardVersion 6.1.0
--extensionVersion 1.0.0 --extensionPaths <project>`; (4) `dotnet build` the
project with `-p:WarningsNotAsErrors=NU1902%3BNU1903` (interim, see SPEC Decisions and
T8; define the flag once in the script; superseded 2026-12-04 by T8: no flag, optional `-WarningsNotAsErrors` parameter). Use `Set-StrictMode`, `$ErrorActionPreference='Stop'`, and a
`$LASTEXITCODE` check after every native call.

**Acceptance criteria:**

- [x] With `npm start` output and a sibling `Ed-Fi-ODS` at `v7.3.2`, the script exits 0 and the build has no warnings other than the accepted NU1902/NU1903 audit warnings (see T8)
- [x] The script exits non-zero with a clear message if: `Ed-Fi-ODS` is missing, MetaEd output is missing, there isn't exactly one `ApiModel-*.json`, CodeGen fails, or the build fails (Ed-Fi-ODS and ApiModel cases run locally; MetaEd output missing: CI run 47020795282; CodeGen failure: 47021440807; build failure: 47024171829)
- [x] Re-running is idempotent, and `git status` stays clean

**Verification:**

- [x] `pwsh ./eng/Invoke-ExtensionBuild.ps1` passes locally
- [x] `pwsh ./eng/Invoke-ExtensionBuild.ps1 -EdFiOdsPath /nonexistent` fails fast
- [x] Manual check: generated `.cs` / `.hbm.xml` exist under `Versions/`

**Dependencies:** T1, T2

**Files likely touched:** `eng/Invoke-ExtensionBuild.ps1`, possibly the csproj (fixes found on first run)

**Estimated scope:** S

## Checkpoint A: local proof

- [x] `npm start` clean, and the T3 script passes end-to-end
- [x] `git status` clean after the run
- [x] Human review before changing CI

## Phase 2: CI

### Task 4: Upload `MetaEdOutput` as an artifact in `metaed-build`

**Description:** Add an `actions/upload-artifact` step (pinned by SHA from the
Ed-Fi allowlist) after `npm start` that uploads `package/MetaEdOutput` as
artifact `MetaEdOutput`.

**Acceptance criteria:**

- [x] The artifact appears on the workflow run and can be downloaded
- [x] The step fails if the folder is missing (`if-no-files-found: error`)

**Verification:**

- [x] Push; the PR #5 run shows the `MetaEdOutput` artifact

**Dependencies:** T1

**Files likely touched:** `.github/workflows/on-pullrequest.yml`

**Estimated scope:** XS

### Task 5: Add the `ods-codegen-build` job

**Description:** New job with `needs: metaed-build`. Steps: check out this repo
into `StudentCourseTranscript-Extension/`; sparse-check-out
`Ed-Fi-Alliance-OSS/Ed-Fi-ODS` at `e489317ea77f245aff99d57374165c238848f9a0`
into `Ed-Fi-ODS/` (`Application/` + root props/config files); download the
`MetaEdOutput` artifact into `package/MetaEdOutput`; `actions/setup-dotnet`
10.0.x (plus any runtime the CodeGen tool needs, per T3); cache `~/.nuget/packages`;
run `pwsh ./eng/Invoke-ExtensionBuild.ps1`. All actions pinned by SHA; keep
`permissions: read-all`; no secrets.

**Acceptance criteria:**

- [x] The job is green on PR #5
- [x] It uses only SHA-pinned actions and no secrets

**Verification:**

- [x] PR #5 checks: `ods-codegen-build` passes
- [x] Manual check: the second run hits the NuGet cache

**Dependencies:** T3, T4

**Files likely touched:** `.github/workflows/on-pullrequest.yml`

**Estimated scope:** S

### Task 6: Run negative tests in CI

**Description:** Prove the job fails when it should. On throwaway commits
(reverted afterwards): (a) remove an entity or descriptor that
`StudentCourseTranscript` references, e.g. drop `CourseSequence` from the
Domain and its file, and confirm the job fails; (b) add a deliberate compiler
warning to the marker file, and confirm the build fails. Record the run links.

**Acceptance criteria:**

- [x] Both runs fail at the expected step
- [x] Both commits are reverted; the branch is green again
- [x] Run links are in the PR #5 description

**Verification:**

- [x] Workflow run pages show the failures; the latest run is green

**Dependencies:** T5

**Files likely touched:** none kept

**Estimated scope:** XS

## Checkpoint B: CI proof

- [x] PR #5 checks green; `MetaEdOutput` artifact downloadable
- [x] Negative-test links recorded

## Phase 3: Docs

### Task 7: Update README.md and AGENTS.md

**Description:** Document the sibling-clone layout (`Ed-Fi-ODS` at
`v7.3.2`), prerequisites (Node 24, .NET 10 SDK, PowerShell 7), the local
command sequence, and what the PR checks verify. In AGENTS.md, add the new
build command and a note that `Versions/` is generated.
Docs keep saying Data Standard 6.2 (the goal); the temporary 6.1 build target
is explained once, in the AGENTS.md note added at the top (product-owner
decision). Do not rewrite docs to say 6.1.

**Acceptance criteria:**

- [ ] A new developer can follow the README from clone to a passing local run
- [ ] AGENTS.md lists the new command and the generated paths not to edit

**Verification:**

- [ ] Manual check: follow the README steps verbatim
- [ ] markdownlint passes on both files

**Dependencies:** T3 (script interface)

**Files likely touched:** `README.md`, `AGENTS.md`

**Estimated scope:** S

### Task 8: Revisit the NU1902/NU1903 audit decision

**Description:** T2 found that restoring the Ed-Fi-ODS `v7.3.2` project
references fails with NU1903 (known high-severity advisories in `MessagePack`
3.1.4 via `EdFi.Ods.Common` and `Microsoft.OpenApi.Readers` 1.6.28 via
`EdFi.Ods.Api`), because those projects set `TreatWarningsAsErrors`. As an
interim choice, the build passed `-p:WarningsNotAsErrors=NU1902%3BNU1903`. Before
merging, decide whether to keep it, or switch to one of the alternatives:
`-p:NuGetAudit=false`; overriding the two package versions in
`Directory.Packages.props`; or moving the `Ed-Fi-ODS` pin to a release with
patched versions (spec "Ask first").

*Resolved 2026-12-04:* the pin moved to `v7.3.2-patch1`, the hard-coded
exemption was removed, and the script has an optional `-WarningsNotAsErrors`
parameter (empty by default) for local triage (ADR 0001, Decision 9).

**Acceptance criteria:**

- [x] A human has made the final decision, and it is recorded in ADR 0001
  Decision 9 (SPEC.md is not edited and still carries the "Interim" wording)
- [x] The script, workflow and docs match that decision (exemption removed;
  optional `-WarningsNotAsErrors` parameter, empty by default)

**Verification:**

- [x] `ods-codegen-build` is green on PR #5 with the final choice (runs 47353409443, 47353917183: 0 warnings, 0 errors)
- [x] Manual check: `grep -rn NU190` shows only the approved usage

**Dependencies:** T3, T5. Must be done before Checkpoint C.

**Files likely touched:** `SPEC.md`, `eng/Invoke-ExtensionBuild.ps1`,
possibly `Directory.Packages.props`, `README.md`

**Estimated scope:** XS (more if the pin or package versions change)

## Checkpoint C: complete

- [ ] All 9 spec success criteria met
- [x] T8 NU1902/NU1903 decision final
- [ ] `/review-model-pr` run
- [ ] PR #5 marked ready for review
