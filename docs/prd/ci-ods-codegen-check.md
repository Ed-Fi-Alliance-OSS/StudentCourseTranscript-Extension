# PRD: ODS/API CodeGen and compile check on pull requests

- **Status:** Draft
- **Jira:** [DATASTD-2737](https://edfi.atlassian.net/browse/DATASTD-2737)
  (parent epic DATASTD-2688)
- **Date:** 2026-12-03
- **Note:** AI assisted in drafting this document. A human must review it
  before it is relied on.

## 1. Problem and background

This repository is a MetaEd extension (namespace `EdFiX`) to Ed-Fi Data
Standard 6.2 that adds a `StudentCourseTranscript` entity. Before this work,
the pull request workflow only ran the MetaEd build (`npm start`). That shows
the `.metaed` model is valid, but not that the ODS/API can use it:

- ODS/API CodeGen can still reject the generated API model.
- The C# that CodeGen generates can still fail to compile.

These failures would surface only when someone later tried to use the
extension in an ODS/API. The pull request check described here closes that
gap by running MetaEd, then ODS/API 7.3 CodeGen, then a compile of an
`EdFi.Ods.Extensions.EdFiX` project, on every pull request.

## 2. Goals

1. Give model authors feedback before merge that the extension works in the
   ODS/API 7.3, not just in MetaEd.
2. Fail the check on any MetaEd error, CodeGen error, compiler error or
   compiler warning.
3. Let developers reproduce the CI result locally with one script.
4. Make reviewers able to inspect the MetaEd output of a pull request.
5. Keep the check deterministic, free of secrets and least-privilege.

## 3. Non-goals

- Running the generated code in a live ODS/API, a database or any test suite.
- Validating the extension against ODS/API versions other than 7.3.
- Changing the `.metaed` model, or the `scan-actions-bidi` job.
- Publishing or releasing the extension assembly or MetaEd output.
- Building CodeGen from source.

## 4. Users and use cases

| User | Use case |
| --- | --- |
| Model author | Opens a PR that changes `.metaed` files and learns before merge whether CodeGen and the compiler accept the result. |
| Developer | Runs MetaEd and the build script locally, with the same steps and result as CI, to debug a failing check. |
| Reviewer | Reads the check status, and downloads the MetaEd output artifact from the workflow run to inspect what MetaEd produced. |

## 5. Functional requirements

### Triggers and structure

- **FR-1.** The check runs on every pull request into `DS-*` branches (this
  repository has no `main` branch) and on manual dispatch.
- **FR-2.** The check has two dependent stages. The MetaEd build runs first.
  The CodeGen and compile stage runs only if the MetaEd build succeeds.

### What must fail the check

- **FR-3.** A MetaEd error (for example a broken model reference) fails the
  MetaEd stage, and the CodeGen and compile stage does not run.
- **FR-4.** A non-zero exit from CodeGen fails the check.
- **FR-5.** If CodeGen exits 0 but produces no generated `.cs` files, or no
  `.generated.hbm.xml` files, the check fails.
- **FR-6.** A compiler error fails the check.
- **FR-7.** A compiler warning fails the check, except the NuGet audit
  warnings in FR-8.
- **FR-8.** (Interim, see section 9.) NuGet audit warnings NU1902 and NU1903
  raised by Ed-Fi-ODS v7.3.2 dependencies do not fail the check. No other
  warning is exempt.

### Artifacts

- **FR-9.** The MetaEd stage uploads the MetaEd output folder
  (`package/MetaEdOutput`) as a workflow artifact named `MetaEdOutput`. The
  upload fails the stage if the folder is empty or missing.
- **FR-10.** The artifact is retained for 7 days.
- **FR-11.** The CodeGen and compile stage uses that artifact, not a second
  MetaEd run, as its input.

### Local parity

- **FR-12.** One script, `eng/Invoke-ExtensionBuild.ps1`, performs input
  validation, copying of MetaEd output, CodeGen, output assertion and compile.
  CI calls the same script that developers run. CI-only logic is limited to
  checkout, artifact transfer, SDK setup and caching.
- **FR-13.** The script defaults to the layout where an `Ed-Fi-ODS` checkout
  is a sibling folder of this repository and the MetaEd output is
  `package/MetaEdOutput`. Both locations can be overridden with parameters.
- **FR-14.** The script resolves its own paths from its location, so it works
  from any current directory.
- **FR-15.** `README.md` and `AGENTS.md` describe the sibling-clone layout,
  the local command and what the check verifies.

### Clean working tree

- **FR-16.** Generated and build output (`Versions/`, `bin/`, `obj/`, the
  local CodeGen tool folder and MetaEd output) is git-ignored, so a local run
  leaves `git status` clean.
- **FR-17.** The script clears the generated `Versions/` folder before copying
  MetaEd output, so stale files cannot hide a broken MetaEd output.

### Fail-fast inputs

- **FR-18.** Before changing anything, the script verifies that the
  Ed-Fi-ODS folder exists and is named `Ed-Fi-ODS`, that the MetaEd output
  exists with non-empty ApiMetadata, SQL Server, PostgreSQL and XSD folders,
  and that exactly one `ApiModel-*.json` is present. Each failure stops the
  script with a message that names the problem and how to fix it.
- **FR-19.** Every external command (`dotnet`, CodeGen) is checked, and a
  non-zero exit stops the script with a non-zero exit code.

### Pinned versions, secrets and permissions

- **FR-20.** The following are pinned and each is defined in one place:
  Ed-Fi-ODS (tag v7.3.2, by commit SHA in the workflow), the CodeGen version
  (7.3.20183, in the script), and the .NET SDK major version (10, in the
  workflow).
- **FR-21.** Every third-party GitHub Action is pinned by full commit SHA.
- **FR-22.** The workflow uses no secrets or credentials.
- **FR-23.** The workflow keeps `permissions: read-all`.
- **FR-24.** The MetaEd project configuration for the extension sets
  `namespaceName: "EdFiX"`. Without it MetaEd emits an empty schema definition
  and CodeGen fails.

## 6. Non-functional requirements

| ID | Area | Requirement |
| --- | --- | --- |
| NFR-1 | Determinism | Two runs of the same commit use the same Ed-Fi-ODS ref, CodeGen version, MetaEd plugin tech version (7.3) and .NET major version. Unpinned upgrades must not change the result. |
| NFR-2 | Security | Actions are pinned by SHA to versions on the Ed-Fi action allowlist. Permissions are `read-all`. No secrets are used. Only public sources are used: nuget.org, the Ed-Fi Azure Artifacts feed and the public Ed-Fi-ODS repository. |
| NFR-3 | Performance | NuGet packages are cached, keyed on the central package file and the Ed-Fi-ODS ref. Ed-Fi-ODS is checked out sparsely. |
| NFR-4 | Maintainability | Build logic lives in one script. Versions and names are defined once. Failure messages are specific enough to act on without reading the script. |
| NFR-5 | Portability | The script runs on PowerShell 7 on Windows, macOS and Linux. |
| NFR-6 | Isolation | The check adds nothing to the Ed-Fi-ODS checkout, and CI pins the .NET SDK without adding a `global.json` to either repository. |

## 7. Acceptance criteria and verification

| # | Criterion | Requirements | Verification |
| --- | --- | --- | --- |
| AC-1 | The check is green on the current model. | FR-1, FR-2, FR-4 to FR-6, FR-11 | [Green run 47032236606](https://github.com/Ed-Fi-Alliance-OSS/StudentCourseTranscript-Extension/actions/runs/47032236606). Final build reported 0 errors and only NU1902/NU1903 warnings. |
| AC-2 | A broken model reference fails the MetaEd stage. | FR-3 | Negative test: run 47031659076 failed in `metaed-build`. |
| AC-3 | A compiler warning fails the build. | FR-7 | Negative test: run 47031797238 failed on warning CS0219. |
| AC-4 | MetaEd output is downloadable for 7 days. | FR-9, FR-10 | The `MetaEdOutput` artifact is present on the green run. Retention is set in the workflow. |
| AC-5 | Actions are SHA-pinned, permissions are `read-all`, no secrets. | FR-21 to FR-23 | Review of `.github/workflows/on-pullrequest.yml`. |
| AC-6 | Bad inputs fail fast with a clear message. | FR-18, FR-19 | Review of the script. Running it with a bad `-EdFiOdsPath` should exit non-zero. This was not run as a recorded test. |
| AC-7 | A developer can reproduce CI locally and the tree stays clean. | FR-12 to FR-17 | **Not yet verified.** See section 9. |
| AC-8 | Re-running the script is idempotent. | FR-16, FR-17 | **Not yet verified.** See section 9. |
| AC-9 | `README.md` and `AGENTS.md` document the check. | FR-15 | Documentation review before merge. At the time of writing, `AGENTS.md` has a note about the 6.1 build target, and `README.md` does not yet describe the new check. |

## 8. Constraints and dependencies

| Dependency | Version or detail | Notes |
| --- | --- | --- |
| Ed-Fi-ODS | tag v7.3.2 (commit `e489317ea77f245aff99d57374165c238848f9a0`) | Public repository. Provides core model definitions for Data Standard 4.0.0, 5.2.0 and 6.1.0 only. Requires the literal API model file name `ApiModel-EXTENSION.json`. |
| CodeGen | `EdFi.Suite3.Ods.CodeGen` 7.3.20183 | Installed as a .NET tool from the Ed-Fi Azure Artifacts feed. |
| Package feeds | nuget.org and the Ed-Fi Azure Artifacts feed | `EdFi.*` packages are mapped to the Ed-Fi feed in `NuGet.Config`. |
| .NET SDK | 10 | The extension project targets `net10.0`. |
| Node.js | 24 | Runs the MetaEd console. |
| MetaEd | console ^4.9, plugin tech version 7.3 | Set in `metaed-config.json`. |
| PowerShell | 7 | Runs the build script. |
| Folder layout | `Ed-Fi-ODS` folder next to this repository | CodeGen walks up from the Ed-Fi-ODS path looking for that folder name. The extension project folder name must start with `EdFi.Ods.Extensions`. |

## 9. Interim decisions and open items

### Data Standard 6.1 build target versus 6.2 goal

The extension targets Data Standard 6.2. Ed-Fi-ODS v7.3.2 ships no 6.2.0 core
model, so CodeGen cannot run against 6.2.0. As an interim measure the MetaEd
build, `package.json` and the C# project use the published 6.1 model. The
product owner has stated the extension has no hard requirement for 6.2, so
documentation continues to say 6.2. Revisit when an ODS/API release ships
6.2.0.

### NuGet audit warnings NU1902 and NU1903 (decide before merge)

Dependencies of Ed-Fi-ODS v7.3.2 (MessagePack 3.1.4 and
Microsoft.OpenApi.Readers 1.6.28) raise NuGet audit warnings that would fail
a build with warnings as errors. The check currently exempts only these two
codes (FR-8). This decision is open (task T8) and must be settled before the
pull request merges. Options are to keep the exemption, drop it, or remove it
when a newer ODS/API release updates the dependencies. The exemption does not
cover warnings from the extension's own generated code.

### Local end-to-end verification pending

A developer has not yet run the script locally end to end, because the
authoring environment could not reach the Ed-Fi feed. The idempotent re-run
of the script is also unverified. AC-7 and AC-8 stay open until both are
done.

## 10. Out of scope and future work

- Move the build target to Data Standard 6.2 when an ODS/API release ships
  a 6.2.0 core model, and drop the interim 6.1 configuration.
- Support ODS/API 8.x and DMS, which may need a different CodeGen path.
- Reassess the CodeGen pin if a newer 7.3 build becomes the supported one.
- Running the generated artifacts against a database or a live ODS/API.
