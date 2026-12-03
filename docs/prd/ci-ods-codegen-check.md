# PRD: ODS/API CodeGen and compile check on pull requests

- **Status:** Draft
- **Jira:** [DATASTD-2737](https://edfi.atlassian.net/browse/DATASTD-2737)
  (parent epic DATASTD-2688)
- **Date:** 2026-12-03
- **Note:** AI assisted in drafting this document. A human must review it
  before it is relied on.
- **Design rationale:** see
  [ADR 0001](../adr/0001-ci-ods-codegen-check.md). This PRD states what the
  check must do and why, not how it does it.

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
2. Fail the check on any MetaEd error, CodeGen error, compiler error or build
   warning (including NuGet restore warnings), apart from the interim
   exemption in FR-8.
3. Let developers reproduce the CI result locally with one script, after
   running `npm start`.
4. Let reviewers inspect the MetaEd output of a pull request.
5. Keep the check deterministic where practical, free of secrets, and run
   with read-only token permissions (`permissions: read-all`).

## 3. Non-goals

- Running the generated code in a live ODS/API, a database or any test suite.
- Validating the extension against ODS/API versions other than 7.3.
- Changing the `.metaed` model, or the pre-existing `scan-actions-bidi` job.
- Publishing or releasing the extension assembly or MetaEd output.
- Building CodeGen from source.
- Exercising PostgreSQL: PostgreSQL output is copied and checked for presence
  only. CodeGen runs for SQL Server, and the build validates the generated C#.

## 4. Users and use cases

| User | Use case |
| --- | --- |
| Model author | Opens a PR that changes `.metaed` files and learns before merge whether CodeGen and the compiler accept the result. |
| Developer | Runs MetaEd and the build script locally, with the same steps as CI, to debug a failing check. |
| Reviewer | Reads the check status, and downloads the MetaEd output from the workflow run to inspect what MetaEd produced. |

## 5. Functional requirements

### Triggers and structure

- **FR-1.** The check runs on every pull request into `DS-*` branches (this
  repository's base branches are `DS-*`) and on manual dispatch.
- **FR-2.** The check has two dependent stages. The MetaEd build runs first.
  The CodeGen and compile stage runs only if the MetaEd build succeeds, and
  consumes the MetaEd output of that same run.

### What must fail the check

- **FR-3.** A MetaEd error (for example a broken model reference) fails the
  MetaEd stage, and the CodeGen and compile stage does not run.
- **FR-4.** A non-zero exit from CodeGen fails the check.
- **FR-5.** If CodeGen exits 0 but produces no generated C# files or no
  generated NHibernate mapping files, the check fails.
- **FR-6.** A compiler error fails the check.
- **FR-7.** Any build warning in the extension project, including NuGet
  restore warnings, fails the build, except the interim exemption in FR-8.
  The Ed-Fi-ODS projects that the extension references also set
  warnings-as-errors, so their warnings would fail the build too (inferred
  from their project files at v7.3.2, not observed in CI). This
  is why the current exemption in FR-8 is global; whether it can be
  narrowed is open (see section 9).
- **FR-8.** (Interim, see section 9.) The build is run with the global
  property `-p:WarningsNotAsErrors=NU1902;NU1903` (the script escapes the
  semicolon as `%3B`). Those two NuGet audit
  codes are therefore not errors for any project in the build graph,
  whichever package raises them. Today they come from MessagePack 3.1.4,
  Microsoft.OpenApi.Readers 1.6.28 and System.Security.Cryptography.Pkcs
  9.0.4 through the Ed-Fi-ODS v7.3.2 projects. At v7.3.2-patch1 these
  packages are updated, and run 47223125142 shows no NU1902/NU1903 warnings.
  NU1902 first appeared in the extension project's own restore of those
  transitive packages. No other warning code is exempt.

### Artifacts

- **FR-9.** The MetaEd output is downloadable from each workflow run for
  7 days. The MetaEd stage fails if there is no output to upload.

### Model configuration

- **FR-10.** The extension project in `metaed-config.json` sets
  `namespaceName: "EdFiX"`. Without it MetaEd emits an empty schema
  definition and CodeGen fails with a "logicalName must be a non-empty
  string" error.

### Local parity

- **FR-11.** One script, `eng/Invoke-ExtensionBuild.ps1`, performs all
  CodeGen and compile steps. CI runs the same script that developers run.
  CI-only logic is limited to checkout, artifact transfer, SDK setup and
  caching. Local runs use the developer's own .NET SDK, which must be
  version 10 or later because the project targets `net10.0`.
- **FR-12.** The script defaults to a layout where an `Ed-Fi-ODS` checkout is
  a sibling folder of this repository and the MetaEd output is
  `package/MetaEdOutput`. Both can be overridden with parameters, and the
  script works from any current directory.
- **FR-13.** `README.md` and `AGENTS.md` describe the sibling-clone layout,
  the local command and what the check verifies.

### Clean working tree and repeatability

- **FR-14.** A local run leaves `git status` clean: generated and build output
  in this repository is git-ignored.
- **FR-15.** Re-running the script gives the same result, and stale generated
  files cannot hide a broken MetaEd output.

### Fail-fast inputs

- **FR-16.** Before changing anything, the script checks its inputs: that
  the Ed-Fi-ODS folder exists (its contents are not checked), the MetaEd
  output, each MetaEd output folder it copies (present and non-empty), and
  that exactly one API model file is present.
  Each failure stops the script with a non-zero exit code and a message that
  names the problem, and the remedy where one exists. The Ed-Fi-ODS folder
  name must be exactly `Ed-Fi-ODS` (the check is case-sensitive).
- **FR-17.** Every external command (`dotnet`, CodeGen) is checked, and a
  non-zero exit stops the script with a non-zero exit code.

### Pinned versions, secrets and permissions

- **FR-18.** The Ed-Fi-ODS ref (v7.3.2-patch1, by commit SHA) and the CodeGen
  version (7.3.20183) are each defined in one place. Other pins are listed
  in NFR-1.
- **FR-19.** Every third-party GitHub Action added by this check is pinned by
  full commit SHA. Known exception: the pre-existing `scan-actions-bidi` job
  calls the Ed-Fi reusable workflow
  `ed-fi-alliance-oss/ed-fi-actions/.github/workflows/repository-scanner.yml@main`.
  It predates this work and was left unchanged on purpose.
- **FR-20.** The workflow uses no secrets or credentials.
- **FR-21.** The workflow keeps `permissions: read-all`.

## 6. Non-functional requirements

| ID | Area | Requirement |
| --- | --- | --- |
| NFR-1 | Determinism | Pinned: the Ed-Fi-ODS commit, the CodeGen version, the MetaEd plugin tech version (7.3), the npm lockfile, the SHA-pinned actions and the .NET 10 SDK major version (in CI only; local runs use the developer's SDK, version 10 or later). May float: the runner image, the SDK feature band and patch, and NuGet packages resolved within Ed-Fi-ODS's central package versions. |
| NFR-2 | Security | Actions added by this check are pinned by SHA to versions on the Ed-Fi action allowlist. Permissions are `read-all`. No secrets are used. Only public sources are used, for example nuget.org, the npm registry, GitHub Actions, the Ed-Fi Azure Artifacts feed and the public Ed-Fi-ODS repository. |
| NFR-3 | Performance | NuGet packages are cached between runs, and only the part of Ed-Fi-ODS that the build needs is checked out. |
| NFR-4 | Maintainability | Build logic lives in one script. Failure messages are specific enough to act on without reading the script. |
| NFR-5 | Portability | The script is intended to run on Windows, macOS and Linux with PowerShell 7. Only Linux (CI) has been verified. |
| NFR-6 | Footprint | The check adds no tracked files to this repository beyond the project, script and configuration it needs, and no `global.json` to either repository. Generated and build output in this repository is git-ignored. |

## 7. Acceptance criteria and verification

Runs are in
[Ed-Fi-Alliance-OSS/StudentCourseTranscript-Extension](https://github.com/Ed-Fi-Alliance-OSS/StudentCourseTranscript-Extension/actions).

| # | Criterion | Requirements | Verification |
| --- | --- | --- | --- |
| AC-1 | The check is green on the current model. | FR-1, FR-2, FR-4 | [Run 47032236606](https://github.com/Ed-Fi-Alliance-OSS/StudentCourseTranscript-Extension/actions/runs/47032236606): final build 0 errors, only NU1902/NU1903 warnings. |
| AC-2 | A broken model reference fails the MetaEd stage. | FR-3 | Negative test, run 47031659076 failed in `metaed-build`. |
| AC-3 | A compiler warning fails the build. | FR-6, FR-7 | Negative test, run 47031797238 failed on warning CS0219. |
| AC-4 | CodeGen and build failures exit non-zero. | FR-4, FR-17 | Run 47021440807: CodeGen exited 1 ("Unable to find version 6.2.0 model definitions"), which covers FR-4. Run 47024171829: `dotnet build` failed with a restore error (NU1100). FR-6 is covered only by AC-3 (CS0219 treated as an error). There is no dedicated compiler-error negative test. |
| AC-5 | Zero generated output fails the check. | FR-5 | Exercised locally with a fake CodeGen that exits 0 and writes nothing. The green run logs "CodeGen produced 9 .cs and 2 .generated.hbm.xml files". |
| AC-6 | MetaEd output is downloadable for 7 days. | FR-9 | The `MetaEdOutput` artifact is present on the green run. Retention is set in the workflow. |
| AC-7 | Bad inputs fail fast with a clear message. | FR-16 | Run locally with pwsh, each exiting 1 with a clear message: missing Ed-Fi-ODS (`-EdFiOdsPath /nonexistent`), wrongly named Ed-Fi-ODS folder (including lowercase `ed-fi-ods`), missing MetaEd output, zero and two `ApiModel-*.json` files, and an empty source folder. In CI, a missing MetaEd output layout failed at the script's validation step, [run 47020795282](https://github.com/Ed-Fi-Alliance-OSS/StudentCourseTranscript-Extension/actions/runs/47020795282). |
| AC-8 | `namespaceName` is set and CodeGen succeeds. | FR-10 | Green run 47032236606. The failure without it is recorded in repository history (commit a56ba03). |
| AC-9 | Pins, action SHAs, `read-all` and no secrets. | FR-18 to FR-21, NFR-1, NFR-2 | Review of `.github/workflows/on-pullrequest.yml` and the script. |
| AC-10 | NuGet cache is used. | NFR-3 | Run 47028984239 and later runs logged a NuGet cache hit. |
| AC-11 | Local run follows the same steps as CI (SDK may differ) and leaves a clean tree. | FR-11, FR-12, FR-14 | **Not yet verified.** See section 9. |
| AC-12 | Re-running the script is idempotent. | FR-15 | **Not yet verified.** See section 9. |
| AC-13 | Runs on Windows and macOS. | NFR-5 | **Not verified.** Only Linux (CI) has run it. |
| AC-14 | `README.md` and `AGENTS.md` document the check. | FR-13 | **Open.** `AGENTS.md` has a note about the 6.1 build target. `README.md` does not yet describe the new check. |
| AC-15 | No tracked-file or `global.json` footprint beyond the intended files. | NFR-6 | Review of the pull request diff. |

NFR-4 is verified by review only.

## 8. Constraints and dependencies

| Dependency | Version or detail | Notes |
| --- | --- | --- |
| Ed-Fi-ODS | tag v7.3.2-patch1 (commit `b490b0a260bd671b4dfde943efa22764c45aa579`) | Public repository. Provides core model definitions for Data Standard 4.0.0, 5.2.0 and 6.1.0 only (verified at tags v7.3.2 and v7.3.2-patch1). |
| CodeGen | `EdFi.Suite3.Ods.CodeGen` 7.3.20183 | .NET tool from the Ed-Fi Azure Artifacts feed. |
| Package feeds | nuget.org and the Ed-Fi Azure Artifacts feed | Public, no credentials. |
| .NET SDK | 10 | The extension project targets `net10.0`. |
| Node.js | 24 | Runs the MetaEd console. |
| MetaEd | console ^4.9, plugin tech version 7.3 | Set in `metaed-config.json`. |
| PowerShell | 7 | Runs the build script. |
| Folder layout | `Ed-Fi-ODS` folder next to this repository | Required by CodeGen. |

Mechanics (checkout, SDK pinning, caching, file renaming, restore
configuration) are in [ADR 0001](../adr/0001-ci-ods-codegen-check.md).

## 9. Interim decisions and open items

### Data Standard 6.1 build target versus 6.2 goal

The extension targets Data Standard 6.2. Ed-Fi-ODS v7.3.2 and v7.3.2-patch1
ship no 6.2.0 core model, so CodeGen cannot run against 6.2.0. As an interim
measure the MetaEd build (`metaed-config.json`), `package.json`,
`package-lock.json`, the C# project's `StandardVersion` default and
`$StandardVersion` in `eng/Invoke-ExtensionBuild.ps1` use the published 6.1
model.
The product owner has stated the extension has no hard requirement for 6.2,
so documentation continues to say 6.2. Revisit when an ODS/API release ships
6.2.0.

### NuGet audit warnings NU1902 and NU1903

To be decided before this PR merges (DATASTD-2737). The current exemption is
global (FR-8): it applies to every project in the build graph and to any
package that raises those codes, not only the two packages named today.
Narrowing its scope is part of the open decision, as is whether to keep it
at all. It does not exempt any other warning. Since the pin moved to
v7.3.2-patch1, run 47223125142 built with no NU1902/NU1903 warnings, so the
exemption currently suppresses nothing.

### Local end-to-end verification pending

Fail-fast input checks have been run locally (AC-7). Still pending: a full
local end-to-end run by a developer, and the idempotent re-run (AC-11,
AC-12).

### Documentation and portability pending

`README.md` and `AGENTS.md` do not yet describe the check (AC-14). Windows
and macOS are unverified (AC-13).

## 10. Future work

- Move the build target to Data Standard 6.2 when an ODS/API release ships a
  6.2.0 core model, and drop the interim 6.1 configuration.
- Support ODS/API 8.x and DMS, which may need a different CodeGen path.
