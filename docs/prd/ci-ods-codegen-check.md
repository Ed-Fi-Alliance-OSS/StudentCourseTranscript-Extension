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
the pull request workflow only ran the MetaEd build. That shows the `.metaed`
model is valid, but not that the ODS/API can use it:

- ODS/API CodeGen can still reject the generated API model.
- The C# that CodeGen generates can still fail to compile.

These failures would surface only when someone later tried to use the
extension in an ODS/API. The pull request check described here closes that
gap by running MetaEd, then ODS/API 7.3 CodeGen, then a compile of the
generated extension, on every pull request.

## 2. Goals

1. Give model authors feedback before merge that the extension works in the
   ODS/API 7.3, not just in MetaEd.
2. Fail the check on any MetaEd error, CodeGen error, compiler error or build
   warning (including NuGet restore warnings). CI exempts no warning code.
3. Let developers reproduce the CI result locally with one script, after
   running the MetaEd build.
4. Let reviewers inspect the MetaEd output of a pull request.
5. Keep the check deterministic where practical, free of secrets, and run
   with read-only token permissions.

## 3. Non-goals

- Running the generated code in a live ODS/API, a database or any test suite.
- Validating the extension against ODS/API versions other than 7.3.
- Changing the `.metaed` model, or the pre-existing repository scan job.
- Publishing or releasing the extension assembly or MetaEd output.
- Building CodeGen from source.
- Exercising PostgreSQL: CodeGen is run for SQL Server only, and PostgreSQL
  output is checked for presence only.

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
  restore warnings, fails the build. CI exempts no warning code.
- **FR-8.** Warnings are errors by default. A developer can exempt named
  warning codes for temporary local triage, for example a new NuGet audit
  advisory in a dependency, and the exemption is visible in the log. The
  exemption applies to the whole build, including the Ed-Fi-ODS projects the
  extension references. CI exempts none.
- **FR-9.** The MetaEd output is downloadable from each workflow run for
  7 days. The MetaEd stage fails if there is no output to upload.

### Model configuration

- **FR-10.** The extension project declares its namespace (`EdFiX`) in the
  MetaEd configuration. Without it MetaEd produces an empty schema definition
  and CodeGen rejects the model.

### Local parity

- **FR-11.** CI and developers run the same build logic; CI-only steps are
  limited to checkout, artifact transfer, environment setup and caching. Local
  runs use the developer's own .NET SDK, which must be version 10 or later
  because the extension project targets .NET 10.
- **FR-12.** By default the script expects an `Ed-Fi-ODS` checkout as a
  sibling folder of this repository and the MetaEd output at the location the
  MetaEd build writes it. Both can be overridden, and the script works from
  any current directory.
- **FR-13.** Developer documentation describes the
  sibling-clone layout, the local command and what the check verifies.

### Clean working tree and repeatability

- **FR-14.** A local run leaves `git status` clean: generated and build output
  in this repository is git-ignored.
- **FR-15.** Re-running the script gives the same result, and stale generated
  files cannot hide a broken MetaEd output.

### Fail-fast inputs

- **FR-16.** Before changing anything, the script validates its inputs: the
  Ed-Fi-ODS folder exists, the MetaEd output exists, each MetaEd output folder
  it consumes is present and non-empty, and exactly one API model file is
  present. Each failure stops the script with a non-zero exit code and a
  message that names the problem, and the remedy where one exists. The
  Ed-Fi-ODS folder must be named exactly `Ed-Fi-ODS` (case-sensitive),
  because CodeGen requires it.
- **FR-17.** A failure of any external command the script runs (for example
  `dotnet` or CodeGen) stops the script with a non-zero exit code.

### Pinned versions, secrets and permissions

- **FR-18.** The Ed-Fi-ODS release (`v7.3.2-patch1`, pinned to an immutable
  commit) and the CodeGen version (7.3.20183) are each defined in one place.
  Other pins are listed in NFR-1.
- **FR-19.** Every third-party GitHub Action added by this check is pinned by
  full commit SHA. Known exception: the pre-existing repository scan job
  calls an Ed-Fi reusable workflow at `@main`. It predates this work and was
  left unchanged on purpose.
- **FR-20.** The workflow uses no secrets or credentials.
- **FR-21.** The workflow keeps read-only token permissions.

## 6. Non-functional requirements

| ID | Area | Requirement |
| --- | --- | --- |
| NFR-1 | Determinism | Pinned: the Ed-Fi-ODS commit, the CodeGen version, the MetaEd plugin tech version (7.3), and the SHA-pinned actions. Tool and dependency versions are pinned so results are reproducible, including the .NET 10 major version in CI (local runs use the developer's SDK, version 10 or later). The runner environment and NuGet packages resolved within Ed-Fi-ODS's central package versions may float within the pinned major versions. |
| NFR-2 | Security | Actions added by this check are pinned by SHA to versions on the Ed-Fi action allowlist. Token permissions are read-only. No secrets are used. Only public sources are used, for example nuget.org, the npm registry, GitHub Actions, the Ed-Fi Azure Artifacts feed and the public Ed-Fi-ODS repository. |
| NFR-3 | Performance | Repeat runs reuse previously restored NuGet packages, and retrieval of Ed-Fi-ODS source is limited to what the build needs. |
| NFR-4 | Maintainability | Build logic is kept in one place shared by CI and local runs. Failure messages are specific enough to act on without reading the build logic. |
| NFR-5 | Portability | The script is intended to run on Windows, macOS and Linux with PowerShell 7. Linux and Windows are the priority; macOS is not. |
| NFR-6 | Footprint | The check adds no tracked files to this repository beyond the project, script and configuration it needs, and does not pin the developer's local .NET SDK. Generated and build output in this repository is git-ignored. |

## 7. Acceptance criteria

| # | Criterion | Requirements |
| --- | --- | --- |
| AC-1 | The check passes on the current model. | FR-1, FR-2, FR-4 |
| AC-2 | A broken model reference fails the MetaEd stage. | FR-3 |
| AC-3 | A compiler warning fails the build. | FR-6, FR-7 |
| AC-4 | CodeGen and build failures exit non-zero. | FR-4, FR-17 |
| AC-5 | Zero generated output fails the check. | FR-5 |
| AC-6 | MetaEd output is downloadable from a workflow run for 7 days. | FR-9 |
| AC-7 | Bad inputs fail fast with a clear message: missing or wrongly named Ed-Fi-ODS folder, missing MetaEd output, zero or multiple API model files, and an empty MetaEd output folder. | FR-16 |
| AC-8 | With the namespace set, CodeGen accepts the MetaEd output. | FR-10 |
| AC-9 | Pins, action SHAs, read-only permissions and no secrets are as specified. | FR-18 to FR-21, NFR-1, NFR-2 |
| AC-10 | A repeat run reuses previously restored NuGet packages. | NFR-3 |
| AC-11 | A local run follows the same steps as CI (the SDK may differ) and leaves a clean tree. | FR-11, FR-12, FR-14 |
| AC-12 | Re-running the script gives the same result. | FR-15 |
| AC-13 | The script runs on Linux and Windows. macOS is not a priority. | NFR-5 |
| AC-14 | Developer documentation covers local setup, the local command and the PR checks. | FR-13 |
| AC-15 | The change adds no tracked files beyond the intended ones and does not pin the local SDK. | NFR-6 |

## 8. Constraints and required products

| Product | Constraint |
| --- | --- |
| Ed-Fi ODS/API | Version 7.3. The public Ed-Fi-ODS repository at release `v7.3.2-patch1` provides core model definitions for Data Standard 4.0.0, 5.2.0 and 6.1.0 only. |
| CodeGen | `EdFi.Suite3.Ods.CodeGen` 7.3.20183, from the Ed-Fi Azure Artifacts feed. |
| .NET SDK | Version 10 or later (the extension targets .NET 10). |
| MetaEd | Plugin tech version 7.3. |
| PowerShell | Version 7. |

Public package feeds only, with no credentials (NFR-2). How these are
obtained and wired together is in
[ADR 0001](../adr/0001-ci-ods-codegen-check.md).

## 9. Interim decisions and open items

### Data Standard 6.1 build target versus 6.2 goal

The extension targets Data Standard 6.2. Ed-Fi-ODS `v7.3.2-patch1` ships no
6.2.0 core model, so CodeGen cannot run against 6.2.0. As an interim measure
the build uses the published 6.1 model, so the check validates the extension
against 6.1, not 6.2. The product owner has stated the extension has no hard
requirement for 6.2, so documentation continues to say 6.2. Revisit when an
ODS/API release ships 6.2.0 (see ADR 0001, Decision 2).

## 10. Future work

- Move the build target to Data Standard 6.2 when an ODS/API release ships a
  6.2.0 core model, and drop the interim 6.1 configuration.
- Support ODS/API 8.x and DMS, which may need a different CodeGen path.
