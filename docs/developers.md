# Developer Documentation for the StudentCourseTranscript Extension

This page is for engineers working on this repository. For what the extension
is, see the [README](../README.md). For the CI design, see the
[PRD](prd/ci-ods-codegen-check.md) and
[ADR 0001](adr/0001-ci-ods-codegen-check.md).

## Repository layout

- `package/`: the MetaEd extension sources (namespace `EdFiX`), one folder per
  entity type.
- `metaed-config.json`: builds the Ed-Fi core model and this extension
  together.
- `EdFi.Ods.Extensions.EdFiX/`: the C# extension project that ODS/API CodeGen
  fills and that CI compiles.
- `Directory.Packages.props`: sets `EdFiOdsPath`, the path to the
  `Ed-Fi-ODS` checkout, and imports its central package versions.
- `NuGet.Config`: the NuGet sources (nuget.org and the Ed-Fi Azure Artifacts
  feed) used to install CodeGen and restore the project.
- `eng/Invoke-ExtensionBuild.ps1`: runs CodeGen and the compile, in CI and
  locally.

> **Data Standard version.** The extension targets Data Standard 6.2, but for
> now the build uses the published 6.1 model, because ODS/API 7.3 has no 6.2.0
> core model for CodeGen. See ADR 0001, Decision 2, for every file that holds
> 6.1.

## Editing the model

When editing in VS Code, open the `package` folder in a workspace along with
the `Ed-Fi-Model` folder, checked out at branch `DS-6.2-ME-3.x`. That is the
6.2 reference model for the editor; the command line build below uses the
packaged 6.1 model for now.

## Building the model with MetaEd

To check that your `.metaed` files build without errors or warnings, either
use the Build button in MetaEd, or run the command line build (requires
Node.js). The `@edfi` packages come from the Ed-Fi Azure Artifacts npm feed,
set in `.npmrc`.

```shell
npm ci       # install packages
npm start    # build; output is in package/MetaEdOutput/
```

`npm start` exits with a non-zero code when the build reports an error, so
use its exit code as the pass/fail check. The log is JSON lines, and each
`"level":"error"` line describes one problem. To list only those lines:

```shell
# bash or zsh (grep exits 1 when there are no errors to show)
npm start 2>&1 | grep '"level":"error"'
```

```powershell
# PowerShell
npm start 2>&1 | Select-String '"level":"error"'
```

## Generating and compiling the C# extension

CI runs ODS/API 7.3 CodeGen on the MetaEd output and compiles the result with
warnings as errors. To run the same steps locally you need:

- PowerShell 7 (`pwsh`)
- .NET SDK 10 or later (CI pins SDK 10)
- the `Ed-Fi-ODS` repository cloned next to this one, in a folder named exactly
  `Ed-Fi-ODS`, checked out at tag `v7.3.2-patch1`
  (`b490b0a260bd671b4dfde943efa22764c45aa579`) to match CI

```shell
git clone https://github.com/Ed-Fi-Alliance-OSS/Ed-Fi-ODS.git ../Ed-Fi-ODS
git -C ../Ed-Fi-ODS checkout b490b0a260bd671b4dfde943efa22764c45aa579
```

Then build the model and run the script from the repository root:

```shell
npm start
pwsh ./eng/Invoke-ExtensionBuild.ps1
```

Use `-EdFiOdsPath` and `-MetaEdOutput` to point at other locations. Generated
files (`Versions/`, `bin/`, `obj/`, `.tools/`) are git-ignored.

### Troubleshooting

- **Changes to `.metaed` files are not picked up.** The script does not run
  MetaEd; it only runs CodeGen and the compile. Run `npm start` after every
  change to the `.metaed` files.
- **CodeGen or the build fails on a different Ed-Fi-ODS version.** Check out
  `Ed-Fi-ODS` at `v7.3.2-patch1` (`b490b0a260bd671b4dfde943efa22764c45aa579`) to match
  CI.
- **The script stops before CodeGen.** It checks its inputs first: the
  `Ed-Fi-ODS` folder (exact, case-sensitive name), the MetaEd output folders,
  and exactly one API model file. The message names the problem.
- **A warning fails the build (for example NU1902 or NU1903 audit warnings).**
  Every warning is an error by default, and CI exempts none. To triage a new
  dependency advisory locally, pass the code with `-WarningsNotAsErrors`; the
  warning stays visible in the log:

  ```shell
  pwsh ./eng/Invoke-ExtensionBuild.ps1 -WarningsNotAsErrors NU1902,NU1903
  ```

  Each entry must be a warning code (letters then digits). The exemption is
  global, so it covers every project in the build graph. Use it for triage
  only and fix the cause (usually by moving the `Ed-Fi-ODS` pin); see ADR 0001,
  Decision 9.

## Pull request checks

The "On Pull Request" workflow runs for pull requests to `DS-*` branches,
and can also be run manually. Its jobs:

1. `scan-actions-bidi`: scans the repository for bidirectional-text (BIDI)
   attacks.
2. `metaed-build`: `npm ci` and `npm start`, then uploads the MetaEd output as
   an artifact (kept for 7 days).
3. `ods-codegen-build`: checks out `Ed-Fi-ODS` at `v7.3.2-patch1` and runs
   `eng/Invoke-ExtensionBuild.ps1` on that artifact.

A MetaEd error, a CodeGen failure or a compiler warning fails the check.
