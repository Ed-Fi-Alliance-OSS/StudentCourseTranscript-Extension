# Spec: ODS/API CodeGen and Extension Compile on Every Pull Request

Jira: [DATASTD-2737](https://edfi.atlassian.net/browse/DATASTD-2737) (parent
epic DATASTD-2688)

Status: **Ready for approval**

## Objective

Today the pull request workflow (`.github/workflows/on-pullrequest.yml`) only
runs the MetaEd build (`npm start`). That proves the `.metaed` model is valid,
but it does not prove the ODS/API can use the extension. CodeGen can still fail
on the generated API model, and the generated C# can still fail to compile.

We will add a PR check that runs **MetaEd → ODS/API 7.3 CodeGen →
`dotnet build`** of an `EdFi.Ods.Extensions.EdFiX` project, and fails if any
step fails or the compiler reports a warning.

Users:

- **Model authors** (Data Standards team) get feedback on a PR before merge
  that the extension works in the ODS/API, not just in MetaEd.
- **Developers** can run the same steps locally with one script.

## Decisions

| Topic | Decision |
| --- | --- |
| Data Standard | **6.1.0** (changed from 6.2.0). Ed-Fi-ODS `v7.3.2` ships core model definitions only for Data Standard 4.0.0, 5.2.0 and 6.1.0, so CodeGen fails with `--standardVersion 6.2.0`. The extension has no hard requirement for 6.2, so MetaEd builds it against the published `@edfi/ed-fi-model-6.1` and the C# project targets `StandardVersion` 6.1.0. |
| Target ODS/API | **7.3**. Change `defaultPluginTechVersion` in `metaed-config.json` from `8.1` to `7.3`. |
| Extension name | **`EdFiX`**. The C# project is `EdFi.Ods.Extensions.EdFiX`. The separate open PR sets the MetaEd project name. |
| API model file | MetaEd writes `ApiMetadata/ApiModel-<extension name>.json`, but at `v7.3.2` CodeGen (`DomainModelDefinitionProvidersProvider.cs`) and the ODS/API runtime look for the literal name `Artifacts/Metadata/ApiModel-EXTENSION.json`. The build script **renames it while copying**, and fails if there isn't exactly one `ApiModel-*.json`. |
| CodeGen | NuGet tool `EdFi.Suite3.Ods.CodeGen` from the public Ed-Fi Azure Artifacts feed, pinned to **7.3.20183**. |
| Database engines | One CodeGen run. Nothing special is needed to get both SQL Server and PostgreSQL output. |
| `Ed-Fi-ODS` ref | Tag **`v7.3.2`**, pinned in the workflow by commit `e489317ea77f245aff99d57374165c238848f9a0`. |
| `metaed-config.json` | The tech version change is a task in this work, not part of the separate open PR. |
| PR trigger | Unchanged: PRs into `DS-*` branches (this repo has no `main` branch). |
| MetaEd output | The `metaed-build` job uploads `package/MetaEdOutput` as a workflow artifact, kept for 7 days (`retention-days: 7`). Reviewers can download it, and the `ods-codegen-build` job uses it. |
| NuGet audit (NU1902, NU1903) | **Interim, to be revisited before merge (T8).** NU1902 (moderate) was added after CI showed `MessagePack` 3.1.4 moderate advisories failing the extension project's restore under its `TreatWarningsAsErrors`. `%3B` is MSBuild's escape for `;` in a command-line property value. At `v7.3.2`, `EdFi.Ods.Common` (`MessagePack` 3.1.4) and `EdFi.Ods.Api` (`Microsoft.OpenApi.Readers` 1.6.28) have known high-severity advisories. Those projects set `TreatWarningsAsErrors`, so NuGet's NU1903 audit warning fails restore. Every `dotnet restore` / `dotnet build` passes `-p:WarningsNotAsErrors=NU1902%3BNU1903`. The global property flows to the Ed-Fi-ODS project references, and the advisories stay visible as warnings in the log. No Ed-Fi-ODS project sets `WarningsNotAsErrors`, so nothing is overridden. |

## Assumptions

1. The extension name `EdFiX` comes from the separate open PR that fixes
   `package/package.json` and `metaed-config.json`. This work rebases onto
   that PR. Changing `defaultPluginTechVersion` to `7.3` is our own task.
2. The C# project lives at the repo root (`EdFi.Ods.Extensions.EdFiX/`).
   `EdFiOdsPath` is defined in the repo-root `Directory.Packages.props`,
   defaulting to `$(MSBuildThisFileDirectory)../Ed-Fi-ODS`, a sibling clone.
   It has to live there, not in the csproj, because the SDK imports
   `Directory.Packages.props` before the csproj body, and that file needs the
   path to import Ed-Fi-ODS's central package versions.
3. The build script is PowerShell 7 (`pwsh`), which is preinstalled on GitHub
   runners and works on Windows, macOS and Linux for local developers.
4. No secrets are needed. The Ed-Fi Azure Artifacts feed and the `Ed-Fi-ODS`
   repo are public.
5. .NET 10: at `v7.3.2`, `Template_Project.csproj` targets `net10.0`
   (verified). `Ed-Fi-ODS` has no `global.json` at that ref, so the workflow
   sets up the latest .NET 10 SDK.
6. The template defaults `StandardVersion` to `6.1.0`. Our csproj sets it to
   `6.1.0` (and `ExtensionVersion` to `1.0.0`). It is set explicitly, not inherited.

## Tech Stack

| Component | Version | Notes |
| --- | --- | --- |
| Node.js / MetaEd console | 24 / `@edfi/metaed-console` ^4.9 | existing |
| MetaEd plugin tech version | 7.3 | changed from 8.1 |
| Ed-Fi Data Standard | 6.1.0 | `@edfi/ed-fi-model-6.1` (changed from 6.2; see Decisions) |
| ODS/API target | 7.3 | |
| `EdFi.Suite3.Ods.CodeGen` | 7.3.20183 | pinned, Ed-Fi Azure Artifacts feed |
| `Ed-Fi-ODS` ref | `v7.3.2` (`e489317ea77f245aff99d57374165c238848f9a0`) | pinned by SHA in the workflow |
| .NET SDK | 10.x (`net10.0`) | matches the `v7.3.2` extension template |
| PowerShell | 7.x | build script |

## Commands

```shell
# Existing MetaEd build (output in package/MetaEdOutput/)
npm ci
npm start

# New: CodeGen + compile, with Ed-Fi-ODS cloned next to this repo
#   <parent>/Ed-Fi-ODS                     (checked out at tag v7.3.2)
#   <parent>/StudentCourseTranscript-Extension
pwsh ./eng/Invoke-ExtensionBuild.ps1

# Overrides (parameter names to be finalized in implementation)
pwsh ./eng/Invoke-ExtensionBuild.ps1 -EdFiOdsPath /path/to/Ed-Fi-ODS -MetaEdOutput ./package/MetaEdOutput

# Compile only, after CodeGen has run
# RestoreConfigFile: the extension and the Ed-Fi-ODS projects must restore with one config, otherwise NU1100
dotnet build ./EdFi.Ods.Extensions.EdFiX -p:WarningsNotAsErrors=NU1902%3BNU1903 -p:RestoreConfigFile="$PWD/NuGet.Config"     # or add -p:EdFiOdsPath=/abs/path/to/Ed-Fi-ODS
```

The script runs CodeGen as:

```shell
EdFi.Ods.CodeGen -r <Ed-Fi-ODS> -e SQLServer --standardVersion 6.1.0 --extensionVersion 1.0.0 --extensionPaths <repo>/EdFi.Ods.Extensions.EdFiX
```

## Project Structure

```text
.github/workflows/on-pullrequest.yml   → upload MetaEdOutput artifact + new ods-codegen-build job
metaed-config.json                     → defaultPluginTechVersion 8.1 → 7.3
eng/Invoke-ExtensionBuild.ps1          → shared CI/local build script (new)
Directory.Packages.props               → imports Ed-Fi-ODS central package versions (new)
NuGet.Config                           → maps EdFi.* packages to the Ed-Fi feed (new)
EdFi.Ods.Extensions.EdFiX/             (new)
  EdFi.Ods.Extensions.EdFiX.csproj
  assemblyMetadata.json
  Marker_EdFi_Ods_Extensions_EdFiX.cs
  Versions/1.0.0/Standard/6.1.0/Artifacts/   → generated by the script, git-ignored
    Metadata/   ← MetaEdOutput/EdFiX/ApiMetadata (ApiModel-EdFiX.json renamed to ApiModel-EXTENSION.json)
    MsSql/      ← MetaEdOutput/EdFiX/Database/SQLServer/ODS
    PgSql/      ← MetaEdOutput/EdFiX/Database/PostgreSQL/ODS
    Schemas/    ← MetaEdOutput/EdFiX/XSD
.gitignore                             → add Versions/, bin/, obj/, local tool path
README.md, AGENTS.md                   → document the check and local run
```

The C# project is based on
`Ed-Fi-ODS/Utilities/VisualStudioProjectTemplates/EdFi.ProjectTemplates.Extensions/`
(`Template_Project.csproj`, `assemblyMetadata.json`, marker class) at tag
`v7.3.2`. The folder name must start with `EdFi.Ods.Extensions` or
CodeGen will not find it.

## Code Style

### Directory.Packages.props (repo root)

```xml
<Project>
  <PropertyGroup>
    <EdFiOdsPath Condition="'$(EdFiOdsPath)' == ''">$(MSBuildThisFileDirectory)../Ed-Fi-ODS</EdFiOdsPath>
  </PropertyGroup>
  <Import Project="$(EdFiOdsPath)/Directory.Packages.props" />
</Project>
```

### csproj essentials

```xml
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <StandardVersion Condition="'$(StandardVersion)' == ''">6.1.0</StandardVersion>
    <ExtensionVersion Condition="'$(ExtensionVersion)' == ''">1.0.0</ExtensionVersion>
    <TargetFramework>net10.0</TargetFramework>
    <TreatWarningsAsErrors>true</TreatWarningsAsErrors>
    <!-- Remaining properties and items copied from the v7.3.2 Template_Project.csproj -->
  </PropertyGroup>
  <ItemGroup>
    <ProjectReference Include="$(EdFiOdsPath)/Application/EdFi.Ods.Api/EdFi.Ods.Api.csproj" />
    <ProjectReference Include="$(EdFiOdsPath)/Application/EdFi.Ods.Common/EdFi.Ods.Common.csproj" />
    <ProjectReference Include="$(EdFiOdsPath)/Application/EdFi.Ods.Standard/EdFi.Ods.Standard.csproj" />
  </ItemGroup>
</Project>
```

### Build script conventions

- `Set-StrictMode -Version Latest` and `$ErrorActionPreference = 'Stop'`.
- Check `$LASTEXITCODE` after every native command (`dotnet`, CodeGen) and
  `throw` on non-zero.
- Parameters with defaults that match the sibling layout. No hard-coded
  absolute paths.
- Clear the `Versions/` target folder before copying, so stale artifacts never
  mask a broken MetaEd output.
- The CodeGen version (`7.3.20183`) is defined in one place.

### Workflow conventions

- Pin every third-party action by full commit SHA with a version comment.
- Keep `permissions: read-all`. No secrets.
- Sparse-checkout `Ed-Fi-ODS` (`Application/` plus root props/config files) at
  `e489317ea77f245aff99d57374165c238848f9a0` (`v7.3.2`) into a sibling
  `path:`.
- Cache NuGet packages keyed on `Directory.Packages.props` and the
  `Ed-Fi-ODS` ref.

## Testing Strategy

This repo has no unit test suite. The CI job is the test. We verify it with:

| Level | Check | How |
| --- | --- | --- |
| Positive | Job is green on the current model | Open the PR; `ods-codegen-build` passes |
| Artifact | MetaEd output is attached | `MetaEdOutput` artifact is downloadable from the workflow run |
| Negative: model | Broken metadata fails the job | Throwaway commit removes an entity another entity references (or a descriptor it uses); job fails at CodeGen or compile. Revert. |
| Negative: compile warning | Warnings fail the job | Confirm `TreatWarningsAsErrors` is honored, e.g. by building with a deliberately introduced warning locally |
| Local parity | Script works outside CI | Run `pwsh ./eng/Invoke-ExtensionBuild.ps1` with a sibling `Ed-Fi-ODS` clone; same result as CI |
| Fail-fast | Each step stops on error | Point `-EdFiOdsPath` at a bad path; script exits non-zero with a clear message |
| Tech version | MetaEd still builds at 7.3 | `npm start` reports no errors after the `metaed-config.json` change |

Record the negative-test run links in the PR description.

## Boundaries

- **Always:**
  - Pin action SHAs, the CodeGen version and the `Ed-Fi-ODS` ref.
  - Keep `TreatWarningsAsErrors=true`.
  - Use the same script in CI and locally. No CI-only build logic beyond
    checkout, artifact transfer, SDK setup and caching.
  - Run `npm start` and confirm there are no errors before pushing.
- **Ask first:**
  - Changing the target ODS/API version, CodeGen version or `Ed-Fi-ODS` ref.
  - Switching CodeGen from NuGet to building it from source.
  - Changing the PR trigger branches.
  - Adding any dependency or feed beyond the Ed-Fi Azure Artifacts feed and
    nuget.org.
  - Suppressing a compiler warning in the generated code.
    (Approved exception, interim: `-p:WarningsNotAsErrors=NU1902%3BNU1903` for the
    Ed-Fi-ODS NuGet audit errors. See Decisions. Revisit before merge in T8.)
- **Never:**
  - Add secrets or credentials to the workflow.
  - Commit generated `Versions/`, `bin/`, `obj/` or `MetaEdOutput/` content.
  - Edit `.metaed` model files as part of this work. Name fixes belong to the
    separate open PR.
  - Change the `scan-actions-bidi` job.

## Success Criteria

1. `metaed-config.json` sets `defaultPluginTechVersion` to `7.3`, and
   `npm start` reports no errors.
2. The `metaed-build` job uploads `package/MetaEdOutput` as a workflow
   artifact.
3. A new `ods-codegen-build` job (`needs: metaed-build`) downloads that
   artifact and runs CodeGen 7.3.20183 and `dotnet build` through
   `eng/Invoke-ExtensionBuild.ps1`. It is green for the current model.
4. The job fails on any CodeGen error, compiler error or compiler warning.
5. A negative test (broken entity reference) has been run and the job failed.
   The PR links to that run.
6. A developer with `Ed-Fi-ODS` cloned next to this repo can run
   `npm start` then `pwsh ./eng/Invoke-ExtensionBuild.ps1` and get the same
   result as CI.
7. The workflow uses `permissions: read-all`, SHA-pinned actions and no
   secrets.
8. `README.md` and `AGENTS.md` describe the sibling-clone layout, the local
   command, and what the new PR check verifies.
9. `git status` is clean after a local run (generated files are ignored).

## Open Questions

None. All questions from the earlier drafts are resolved in **Decisions**.
