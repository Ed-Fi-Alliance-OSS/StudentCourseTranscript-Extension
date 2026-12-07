# ADR 0001: Run ODS/API CodeGen and compile the extension on every pull request

- Status: Accepted. Decision 9 (NU1902/NU1903 audit warnings) was decided on
  2026-12-04.
- Date: 2026-12-03
- Jira: [DATASTD-2737](https://edfi.atlassian.net/browse/DATASTD-2737)
- Requirements: `docs/prd/ci-ods-codegen-check.md`

> AI assisted in drafting this ADR. A human must review it before it is relied
> on.

## Context

The pull request workflow (`.github/workflows/on-pullrequest.yml`) used to run
only the MetaEd build (`npm start`). That proves the `.metaed` model is valid,
but not that the Ed-Fi ODS/API can use the extension: CodeGen can still reject
the generated API model, and the generated C# can still fail to compile.

We added a check that runs MetaEd, then ODS/API 7.3 CodeGen, then `dotnet
build` of a new `EdFi.Ods.Extensions.EdFiX` project, and fails if any step
fails or the compiler reports a warning. Model authors get feedback before
merge. Developers can run the same CodeGen and compile steps locally with one
script.

This ADR records the decisions that shaped the check and the facts that forced
several of them. Where the implementation had to depart from what we first
assumed, the implementation is described.

## Decision drivers

- The check must fail on anything that would break the extension in the ODS/API
  (CodeGen errors, compiler errors, compiler warnings).
- CI and local runs should use the same logic, so that "works on my machine"
  and "works in CI" are meant to mean the same thing.
- Inputs must be reproducible: pinned tools, pinned Ed-Fi-ODS source, pinned
  actions.
- No secrets, public feeds only, read-only token permissions
  (`permissions: read-all`). Every action added by this check is SHA-pinned.
- Do not constrain developers' local .NET setup beyond what is needed.
- Fail loudly: no false greens from empty globs or stale generated files.

## Decisions

The alternatives and rejection reasons are the authors' rationale, not a
record of formally evaluated options.

### 1. Target ODS/API 7.3 with a pinned Ed-Fi-ODS and a pinned CodeGen

**Decision.** Target ODS/API 7.3. Set MetaEd `defaultPluginTechVersion` to
`7.3` in `metaed-config.json`. Pin Ed-Fi-ODS to tag `v7.3.2-patch1`,
referenced in the workflow by commit
`b490b0a260bd671b4dfde943efa22764c45aa579`. Use the NuGet tool
`EdFi.Suite3.Ods.CodeGen` pinned to `7.3.20183` from the Ed-Fi Azure Artifacts
feed. The CodeGen version is defined once, in the build script.

*Update 2026-12-03.* The pin moved from tag `v7.3.2` (commit
`e489317ea77f245aff99d57374165c238848f9a0`) to `v7.3.2-patch1` (commit
`b490b0a260bd671b4dfde943efa22764c45aa579`) at the product owner's request,
because the patch updates the dependencies behind the NU1902/NU1903 warnings.
See Decision 9: the exemption for those warnings was removed on 2026-12-04.

**Rationale.** MetaEd output, CodeGen, the Ed-Fi-ODS project references and the
runtime naming conventions have to agree with one ODS/API line. Pinning the
commit (not just the tag) and the tool version makes runs reproducible, and
changing any pin is a deliberate, reviewable edit.

**Alternatives considered.** Floating tool or branch references (rejected: a
new upstream release could break PRs unrelated to the model). Building CodeGen
from source (rejected: more moving parts than installing the published tool).

**Consequences.** Moving to a different ODS/API line means changing four
coupled things together: the tech version, the Ed-Fi-ODS pin, the CodeGen
version and the target framework.

### 2. One PowerShell 7 script for CI and local runs; thin workflow

**Decision.** All CodeGen and compile logic lives in
`eng/Invoke-ExtensionBuild.ps1` (PowerShell 7). MetaEd (`npm start`) is a
separate, earlier stage; local runs must run `npm start` first. The workflow
only does checkout, artifact transfer, SDK setup, caching, and calling the
script.

**Rationale.** A single script is the most direct way to keep CI and local
runs aligned. PowerShell 7 is preinstalled on GitHub runners and runs on
Windows, macOS and Linux. The script derives paths from its own location, not
the current directory, and exposes `-EdFiOdsPath`, `-MetaEdOutput` and
`-CodeGenVersion` overrides.

**Alternatives considered.** Bash (weaker on Windows, which some developers
use). Inline workflow steps (cannot be run locally, drift from local
practice).

**Consequences.** Developers need `pwsh` and a .NET SDK locally (the project
targets `net10.0`, so SDK 10 or later). Workflow
logic stays minimal, but cannot be reused from another CI system without
calling the script.

### 3. Script hygiene: fail fast, no false greens

**Decision.** The script validates all inputs before deleting anything
(Ed-Fi-ODS folder exists and is named `Ed-Fi-ODS`; each expected MetaEd output
folder exists and has files; exactly one `ApiModel-*.json`). It then clears
`Versions/` on each run, checks `$LASTEXITCODE` after every native call that
affects the result, and, after CodeGen, asserts that generated `.cs` files
(outside `Artifacts/`) and
`.generated.hbm.xml` files exist.

**Rationale.** The csproj includes generated files by glob, and an empty glob
compiles cleanly, which would be a false green. Clearing `Versions/` stops
stale files from masking a broken MetaEd output. Validating first means a bad
input never destroys state.

**Alternatives considered.** Relying on the compiler alone (misses the empty
glob case). Not clearing `Versions/` (stale-file risk).

CodeGen runs with `-e SQLServer` only. The PgSql artifacts are copied MetaEd
output, checked for presence, not CodeGen output.

**Consequences.** Each run does a full copy and CodeGen. The script is longer
than a minimal one, but failures name the cause.

### 4. C# project at the repo root; `EdFiOdsPath` in Directory.Packages.props

**Decision.** The project `EdFi.Ods.Extensions.EdFiX` sits at the repo root
next to `package/`, derived from the v7.3.2 extension template. The folder
name must start with `EdFi.Ods.Extensions`. `EdFiOdsPath` is defined in the
repo-root `Directory.Packages.props`, defaulting to the sibling `../Ed-Fi-ODS`
and overridable. That file imports Ed-Fi-ODS's central package versions and has
a target that raises a clear error when Ed-Fi-ODS is missing. The csproj reuses
the property for its `ProjectReference`s.

**Rationale.** CodeGen takes `--extensionPaths` pointing at the project
directly, so Ed-Fi-ODS-Implementation is not needed. The SDK imports
`Directory.Packages.props` before the csproj body, and that file needs the path
to import the Ed-Fi-ODS package versions, so the property cannot live in the
csproj.

**Alternatives considered.** Defining the path in the csproj (too late for the
import). Using Ed-Fi-ODS-Implementation (extra repository for no benefit).

**Consequences.** Local runs expect a sibling `Ed-Fi-ODS` folder unless
overridden. Generated content under `Versions/`, plus `bin/`, `obj/` and
`.tools/`, is git-ignored.

### 5. Sparse checkout of Ed-Fi-ODS as a sibling folder named `Ed-Fi-ODS`

**Decision.** CI checks out Ed-Fi-ODS (only `Application/` in sparse cone mode,
plus root files) at the pinned SHA into a folder named `Ed-Fi-ODS`, next to the
extension checkout.

**Rationale.** CodeGen walks up from `-r` looking for a folder with that name,
so the name is mandatory. Sparse checkout keeps the clone small.

**Alternatives considered.** A full clone (slower, nothing gained).

**Consequences.** The extension checkout moves into a subfolder
(`StudentCourseTranscript-Extension`) in the ods-codegen-build job.

### 6. Rename the API model file to the literal `ApiModel-EXTENSION.json`

**Decision.** MetaEd writes `ApiModel-<extension>.json` (here
`ApiModel-EdFiX.json`). The script copies it into
`Artifacts/Metadata/` as `ApiModel-EXTENSION.json` and fails unless there is
exactly one `ApiModel-*.json` in the source.

**Rationale.** ODS/API 7.3 looks for the literal name, which is not a
placeholder. At v7.3.2, for example,
`Application/EdFi.Ods.Api/Helpers/AssemblyLoaderHelper.cs` searches for
`ApiModel-EXTENSION.json`, and
`Application/EdFi.Ods.Common/Models/DomainModelDefinitionsJsonEmbeddedResourceProvider.cs`
and `Application/EdFi.Ods.Common/Models/Validation/IsExtensionPluginValidator.cs`
use the same name. The csproj embeds the renamed
file with a fixed logical name.

**Alternatives considered.** Letting MetaEd name it (it cannot; the name
derives from the extension). Patching Ed-Fi-ODS (violates the pinned-source
rule).

**Consequences.** The script owns this mapping. If a later ODS version changes
the expected name, this is one place to update.

### 7. Set `namespaceName` on the extension project

**Decision.** The extension project in `metaed-config.json` sets
`"namespaceName": "EdFiX"`.

**Rationale.** Without it MetaEd emitted an empty `schemaDefinition` and wrote
the extension output at the `MetaEdOutput` root, and CodeGen rejected the model
because `logicalName` must be non-empty. CodeGen therefore requires
`namespaceName`, so it must not be removed. With it, MetaEd writes the output
under `MetaEdOutput/EdFiX/`, which is the layout the script's copy map reads.

**Alternatives considered.** Adapting the script to the root layout (rejected:
it works around the missing namespace instead of fixing it).

**Consequences.** Model authors must keep `namespaceName` set; the script's
validation reports a missing `EdFiX/` output folder.

### 8. Warnings as errors; no exemption in CI

**Decision.** Keep `TreatWarningsAsErrors` on the extension project, and
exempt no warning codes in CI. The build script has an optional
`-WarningsNotAsErrors` parameter (an array of warning codes, each matching
`\A[A-Za-z]+[0-9]+\z`), empty by default, for temporary local triage of
future dependency advisories. When codes are given, the script logs them and
passes them to `dotnet build` as the MSBuild global property
`WarningsNotAsErrors` (joined with the `%3B` escape for `;`). Because it is a
global property, it applies to every project in the build graph, including the
Ed-Fi-ODS project references, and to any package that raises those codes.
Decided 2026-12-04.

**Rationale.** Ed-Fi-ODS `v7.3.2-patch1` updates the dependencies behind the
NU1902/NU1903 NuGet audit warnings, so no exemption is needed. A hard-coded
exemption would be global and would also cover our own dependencies.

**Alternatives considered.**

- A permanent exemption of NU1902 and NU1903: not needed with
  `v7.3.2-patch1`, and global in scope.
- Disable NuGet audit (`NuGetAudit=false`): quieter, but hides new advisories
  entirely, including in our own dependencies.
- Override the vulnerable package versions: needs central-version overrides
  that diverge from the pinned ODS and may break it.

**Consequences.** Every warning fails the build in CI, including NuGet audit
warnings (NU1901 to NU1904) and compiler warnings in generated code. A new
advisory in a dependency will fail the check until the dependency is updated
or, for local triage only, exempted with `-WarningsNotAsErrors`.

### 9. NuGet restore with a single repo `NuGet.Config`

**Decision.** The repo-root `NuGet.Config` clears sources and defines two:
nuget.org and the Ed-Fi Azure Artifacts feed, with `packageSourceMapping`
sending `EdFi.*` to the Ed-Fi feed and everything else to nuget.org. The script
passes `-p:RestoreConfigFile=<repo>/NuGet.Config` to the build and
`--configfile` to the tool install.

**Rationale.** The extension and the Ed-Fi-ODS project references (which have
their own `NuGet.Config`) must restore with one set of sources and one source
mapping, so the script passes the repo's config explicitly. The SDK pin in
Decision 11 exists for determinism, not for restore.

**Alternatives considered.** Relying on ambient NuGet configuration (not
chosen: non-reproducible).

**Consequences.** Only public feeds are used. Adding a feed requires editing
this one file.

### 10. .NET SDK handling: CI-scoped `global.json`, scoped roll-forward

**Decision.**

- In CI, `setup-dotnet` installs .NET 10.0.x, and the workflow writes a
  `global.json` (`10.0.100`, `rollForward: latestFeature`) into
  `$GITHUB_WORKSPACE`, the parent of both checkouts. It is not in the repo.
- The script sets `DOTNET_ROLL_FORWARD=Major` only for the CodeGen process and
  restores the previous value afterward.

**Rationale.** The runner image's default SDK may differ from 10, and
installing 10.0.x with `setup-dotnet` alone does not change which SDK runs.
The pin is for determinism: CI should not follow whatever SDK the runner image
preinstalls, and it should match the project's .NET 10 target (`net10.0`). It
is not a restore fix (see Decision 10). The file is written to the workspace
root, outside both checkouts, so nothing is added to either repository and
developers are not constrained to one SDK. CodeGen 7.3.20183 may
target an older runtime than the .NET 10 that CI has, so roll-forward is
needed for it, but it is kept narrow so it does not affect the build.

**Alternatives considered.** A `global.json` in the repo (rejected: it would
constrain developers' local SDK). Installing the older runtime in CI (not
chosen: more setup). Global `DOTNET_ROLL_FORWARD` (not chosen: it would change
build behavior).

**Consequences.** The pin is CI-only. Local runs need SDK 10 or later and
otherwise use whatever SDK the developer has.

### 11. Workflow shape: artifact hand-off, caching, security

**Decision.**

- `metaed-build` uploads `package/MetaEdOutput` as artifact `MetaEdOutput`
  (`if-no-files-found: error`, `retention-days: 7`). `ods-codegen-build`
  (`needs: metaed-build`) downloads it, so the check consumes exactly the
  validated MetaEd output.
- The NuGet package cache is keyed on `Directory.Packages.props` and the
  Ed-Fi-ODS SHA.
- Every action added by this check is pinned by full commit SHA with a version
  comment, as the Ed-Fi action allowlist job requires. The pre-existing
  `scan-actions-bidi` job calls the Ed-Fi reusable workflow at `@main`; it
  predates this work and was left unchanged. Token permissions are read-only
  (`permissions: read-all`). No secrets. Public feeds only.
- The PR trigger is unchanged (PRs into `DS-*` branches).

**Rationale.** Passing the artifact avoids rebuilding the model, and lets
reviewers download the output (7 days, requested by the product owner). The
cache key changes when either source of package versions changes. SHA pinning
and read-only permissions limit supply-chain and token risk.

**Alternatives considered.** Running MetaEd again inside the second job (extra
work, risk of divergence). Tag-pinned actions (not used: the allowlist
check expects full SHAs).

**Consequences.** Action updates need new SHAs. Artifacts expire after 7
days.

## Consequences (overall)

### Positive

- PRs now prove that the extension works through CodeGen and compiles against
  the ODS/API, not only in MetaEd.
- One script for CI and local runs, so they behave alike.
- Pinned inputs and a secret-free workflow with read-only token permissions.
- Failures are explicit; empty or stale output cannot pass.

### Negative

- Longer PR feedback time (restore of the Ed-Fi-ODS project graph, mitigated by
  the cache and sparse checkout).
- Local setup needs `pwsh`, .NET SDK 10 or later and a sibling `Ed-Fi-ODS`
  clone.
- Several behaviors encode ODS 7.3 specifics (literal file name, folder names)
  that must be revisited on upgrades.

### Risks

- Triage use of `-WarningsNotAsErrors` could hide vulnerable dependencies if
  it were left in a committed command; CI passes no codes (Decision 9).
- Version drift: CodeGen `7.3.20183` is a separate build from the
  `v7.3.2-patch1` source, and the roll-forward setting hides a runtime mismatch.
- Runner image changes (default SDK) can break the SDK pin.

## Revisit when

- An Ed-Fi-ODS release includes Data Standard 6.2.0 core model definitions:
  switch back to 6.2 in `metaed-config.json`, `package.json`,
  `package-lock.json`, the csproj `StandardVersion` default and
  `$StandardVersion` in the script (Decision 2).
- CodeGen or Ed-Fi-ODS versions are bumped, including the ODS/API target,
  tech version, target framework, and the literal `ApiModel-EXTENSION.json`
  assumption.
- The runner image's default or preinstalled .NET SDK changes, or
  `setup-dotnet` behavior changes.

## References

- Requirements: `docs/prd/ci-ods-codegen-check.md`
- Jira: [DATASTD-2737](https://edfi.atlassian.net/browse/DATASTD-2737)
- [Ed-Fi-ODS v7.3.2-patch1](https://github.com/Ed-Fi-Alliance-OSS/Ed-Fi-ODS/tree/v7.3.2-patch1)
- Implementation: `.github/workflows/on-pullrequest.yml`,
  `eng/Invoke-ExtensionBuild.ps1`, `EdFi.Ods.Extensions.EdFiX/`,
  `Directory.Packages.props`, `NuGet.Config`, `metaed-config.json`
