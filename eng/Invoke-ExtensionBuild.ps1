<#
.SYNOPSIS
    Copies MetaEd output and the project's hand-authored Artifacts/ files into
    the extension project, runs ODS/API CodeGen, and compiles the project.
    Used by CI and for local runs.

.PARAMETER EdFiOdsPath
    Path to an Ed-Fi-ODS checkout (v7.3.2-patch1). The folder must be named
    'Ed-Fi-ODS' because CodeGen walks up from it looking for that name.
    Default: ../Ed-Fi-ODS relative to the repo root. A relative value that you
    pass is resolved against the current directory.

.PARAMETER MetaEdOutput
    MetaEd output folder (contains EdFiX/). Default: package/MetaEdOutput
    relative to the repo root. A relative value that you pass is resolved
    against the current directory.

.PARAMETER CodeGenVersion
    Version of the EdFi.Suite3.Ods.CodeGen tool. Pinned; change it here only.

.PARAMETER WarningsNotAsErrors
    Optional. Warning codes (for example NU1902) that should not fail the
    build. For temporary local triage only, such as a new NuGet audit
    advisory in a dependency; never commit a change that depends on it.
    Each code is letters followed by digits. Pass several as a
    comma-separated list (commas also work under 'pwsh -File'). The codes
    are passed to 'dotnet build' as a global property, so they apply to
    restore and compile for every project in the build graph, including the
    Ed-Fi-ODS references.
    Default: none, so every warning is an error. CI passes none.
    Example: -WarningsNotAsErrors NU1902,NU1903
#>
[CmdletBinding()]
param(
    [string] $EdFiOdsPath,
    [string] $MetaEdOutput,
    [string] $CodeGenVersion = '7.3.20424',
    [string[]] $WarningsNotAsErrors = @()
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ---- Constants (each defined once) ----------------------------------------
$CodeGenPackage   = 'EdFi.Suite3.Ods.CodeGen'
$CodeGenCommand   = 'EdFi.Ods.CodeGen'
$StandardVersion  = '6.2.0'
$ExtensionVersion = '1.0.0'
$ExtensionName    = 'EdFiX'
$ProjectName      = 'EdFi.Ods.Extensions.EdFiX'

# ---- Paths: derived from the script location, never from the cwd ----------
$RepoRoot    = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$ProjectDir  = Join-Path $RepoRoot $ProjectName
$ToolPath    = Join-Path $RepoRoot '.tools'
$NuGetConfig = Join-Path $RepoRoot 'NuGet.Config'

function Resolve-InputPath([string] $Value, [string] $DefaultRelativeToRepo) {
    if ([string]::IsNullOrWhiteSpace($Value)) {
        $Value = Join-Path $RepoRoot $DefaultRelativeToRepo
    }
    # GetFullPath resolves relative values against the current directory.
    # PowerShell's location can differ from the process cwd, so anchor on it.
    $full = [System.IO.Path]::GetFullPath($Value, (Get-Location -PSProvider FileSystem).ProviderPath)
    return $full.TrimEnd([char[]]@('/', '\'))
}

function Invoke-Native([string] $Description, [string] $Exe, [string[]] $Arguments) {
    & $Exe @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "$Description failed with exit code $LASTEXITCODE."
    }
}

function Write-Step([string] $Message) {
    Write-Host ''
    Write-Host "=== $Message ==="
}

# ---- Step 0: validate inputs before touching anything ---------------------
Write-Step 'Step 0/4: Validate inputs'

$EdFiOdsPath  = Resolve-InputPath $EdFiOdsPath '../Ed-Fi-ODS'
$MetaEdOutput = Resolve-InputPath $MetaEdOutput 'package/MetaEdOutput'

# 'pwsh -File' passes 'A,B' as one string, so accept commas as separators too.
# Trim entries and drop empty ones (so '', a trailing comma and 'A, B' work).
$WarningsNotAsErrors = @($WarningsNotAsErrors |
    ForEach-Object { $_ -split ',' } |
    ForEach-Object { $_.Trim() } |
    Where-Object { $_ })
# Strict pattern: nothing else can be injected into the MSBuild argument.
foreach ($code in $WarningsNotAsErrors) {
    # \A and \z: '$' would also match before a trailing newline.
    if ($code -notmatch '\A[A-Za-z]+[0-9]+\z') {
        throw "Invalid -WarningsNotAsErrors entry '$code'. Each entry must be a warning code such as NU1902 (letters followed by digits). Pass several as a comma-separated list."
    }
}

if (-not (Test-Path -LiteralPath $EdFiOdsPath -PathType Container)) {
    throw "Ed-Fi-ODS checkout not found at '$EdFiOdsPath'. Clone Ed-Fi-ODS (tag v7.3.2-patch1) next to this repo or pass -EdFiOdsPath."
}
if ((Split-Path $EdFiOdsPath -Leaf) -cne 'Ed-Fi-ODS') {
    throw "EdFiOdsPath '$EdFiOdsPath' must be a folder named 'Ed-Fi-ODS'; CodeGen walks up from it looking for that name."
}

$MetaEdExt = Join-Path $MetaEdOutput $ExtensionName
$Sources = [ordered]@{
    Metadata = Join-Path $MetaEdExt 'ApiMetadata'
    MsSql    = Join-Path $MetaEdExt 'Database/SQLServer/ODS'
    PgSql    = Join-Path $MetaEdExt 'Database/PostgreSQL/ODS'
    Schemas  = Join-Path $MetaEdExt 'XSD'
}
if (-not (Test-Path -LiteralPath $MetaEdOutput -PathType Container)) {
    throw "MetaEd output not found at '$MetaEdOutput'. Run 'npm start' first or pass -MetaEdOutput."
}
foreach ($entry in $Sources.GetEnumerator()) {
    if (-not (Test-Path -LiteralPath $entry.Value -PathType Container)) {
        throw "Expected MetaEd output folder '$($entry.Value)' is missing (needed for Artifacts/$($entry.Key))."
    }
    if (-not (Get-ChildItem -LiteralPath $entry.Value -Force -File -Recurse | Select-Object -First 1)) {
        throw "MetaEd output folder '$($entry.Value)' contains no files (needed for Artifacts/$($entry.Key))."
    }
}

$apiModels = @(Get-ChildItem -LiteralPath $Sources.Metadata -Filter 'ApiModel-*.json' -File)
if ($apiModels.Count -ne 1) {
    $found = if ($apiModels.Count) { ($apiModels.Name -join ', ') } else { 'none' }
    throw "Expected exactly one ApiModel-*.json in '$($Sources.Metadata)' but found $($apiModels.Count) ($found)."
}

Write-Host "Repo root:    $RepoRoot"
Write-Host "Ed-Fi-ODS:    $EdFiOdsPath"
Write-Host "MetaEdOutput: $MetaEdOutput"
if ($WarningsNotAsErrors.Count -gt 0) {
    Write-Host "Exempt codes: $($WarningsNotAsErrors -join ', ') (triage only)"
}

# ---- Step 1: copy MetaEd output and Artifacts/ into the project -----------
Write-Step 'Step 1/4: Copy MetaEd output and Artifacts/ into Versions/'

$VersionsDir  = Join-Path $ProjectDir 'Versions'
$ArtifactsDir = Join-Path $VersionsDir "$ExtensionVersion/Standard/$StandardVersion/Artifacts"

# Clear everything under Versions/ so stale files never mask a broken output.
if (Test-Path -LiteralPath $VersionsDir) {
    Remove-Item -LiteralPath $VersionsDir -Recurse -Force
}

$Targets = [ordered]@{
    Metadata = Join-Path $ArtifactsDir 'Metadata'
    MsSql    = Join-Path $ArtifactsDir 'MsSql'
    PgSql    = Join-Path $ArtifactsDir 'PgSql'
    Schemas  = Join-Path $ArtifactsDir 'Schemas'
}
foreach ($key in $Targets.Keys) {
    New-Item -ItemType Directory -Path $Targets[$key] -Force | Out-Null
    # -LiteralPath so that [ ] in paths are not treated as wildcards.
    foreach ($item in Get-ChildItem -LiteralPath $Sources[$key] -Force) {
        Copy-Item -LiteralPath $item.FullName -Destination $Targets[$key] -Recurse -Force
    }
}

# Hand-authored artifacts (such as the security resource claims SQL) live in
# the project's Artifacts/ folder, because Versions/ is git-ignored and was
# cleared above. Copy each file to the same relative path under $ArtifactsDir,
# and fail rather than overwrite a file that MetaEd generated at that path.
$HandAuthoredArtifactsDir = Join-Path $ProjectDir 'Artifacts'
foreach ($file in Get-ChildItem -LiteralPath $HandAuthoredArtifactsDir -File -Recurse -Force) {
    $relativePath = [System.IO.Path]::GetRelativePath($HandAuthoredArtifactsDir, $file.FullName)
    $destination  = Join-Path $ArtifactsDir $relativePath
    if (Test-Path -LiteralPath $destination) {
        throw "Hand-authored artifact '$relativePath' would overwrite MetaEd output at '$destination'. Rename or move one of them."
    }
    New-Item -ItemType Directory -Path (Split-Path -Parent $destination) -Force | Out-Null
    Copy-Item -LiteralPath $file.FullName -Destination $destination
}

# 'ApiModel-EXTENSION.json' is a literal name that Ed-Fi-ODS v7.3.x requires
# (CodeGen and the runtime look for it); it is not a placeholder.
Rename-Item -LiteralPath (Join-Path $Targets.Metadata $apiModels[0].Name) -NewName 'ApiModel-EXTENSION.json'
Write-Host "Copied artifacts to $ArtifactsDir"

# ---- Step 2: install CodeGen ----------------------------------------------
Write-Step "Step 2/4: Install $CodeGenPackage $CodeGenVersion"

$installed = $false
if (Test-Path -LiteralPath $ToolPath) {
    $list = & dotnet tool list --tool-path $ToolPath
    if ($LASTEXITCODE -ne 0) { throw "'dotnet tool list' failed with exit code $LASTEXITCODE." }
    $installed = [bool]($list | Where-Object { $_ -match "^$([regex]::Escape($CodeGenPackage))\s+$([regex]::Escape($CodeGenVersion))\s" })
}
if ($installed) {
    Write-Host "$CodeGenPackage $CodeGenVersion already installed in $ToolPath"
}
else {
    if (Test-Path -LiteralPath $ToolPath) {
        # A different version may be present; remove it so install is clean.
        $stale = & dotnet tool list --tool-path $ToolPath
        if ($LASTEXITCODE -ne 0) { throw "'dotnet tool list' failed with exit code $LASTEXITCODE." }
        if ($stale | Where-Object { $_ -match "^$([regex]::Escape($CodeGenPackage))\s" }) {
            Invoke-Native "Uninstalling previous $CodeGenPackage" 'dotnet' @(
                'tool', 'uninstall', $CodeGenPackage, '--tool-path', $ToolPath)
        }
    }
    # --configfile pins the sources to the repo's NuGet.Config (nuget.org and
    # the Ed-Fi feed, with source mapping) regardless of the current directory.
    Invoke-Native "Installing $CodeGenPackage $CodeGenVersion" 'dotnet' @(
        'tool', 'install', $CodeGenPackage,
        '--version', $CodeGenVersion,
        '--tool-path', $ToolPath,
        '--configfile', $NuGetConfig)
}

# ---- Step 3: run CodeGen ---------------------------------------------------
Write-Step 'Step 3/4: Run CodeGen'

$codeGenExe = @($CodeGenCommand, "$CodeGenCommand.exe") |
    ForEach-Object { Join-Path $ToolPath $_ } |
    Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } |
    Select-Object -First 1
if (-not $codeGenExe) {
    $actual = @(Get-ChildItem -LiteralPath $ToolPath -Force -ErrorAction SilentlyContinue | ForEach-Object Name) -join ', '
    throw "CodeGen executable '$CodeGenCommand' not found in '$ToolPath' after install. Files present: $actual. Update `$CodeGenCommand in this script to the tool's real command name."
}

# CodeGen 7.3.20183 may target an older .NET runtime than the one on the
# machine (CI installs only .NET 10), so allow roll-forward for this process
# only and restore the caller's value afterwards.
$previousRollForward = $env:DOTNET_ROLL_FORWARD
$env:DOTNET_ROLL_FORWARD = 'Major'
try {
    Invoke-Native 'CodeGen' $codeGenExe @(
        '-r', $EdFiOdsPath,
        '-e', 'SQLServer',
        '--standardVersion', $StandardVersion,
        '--extensionVersion', $ExtensionVersion,
        '--extensionPaths', $ProjectDir)
}
finally {
    if ($null -eq $previousRollForward) {
        Remove-Item Env:DOTNET_ROLL_FORWARD -ErrorAction SilentlyContinue
    }
    else {
        $env:DOTNET_ROLL_FORWARD = $previousRollForward
    }
}

# CodeGen writes .cs and .generated.hbm.xml under Versions/<ext>/Standard/<std>
# (outside Artifacts/). The csproj globs them, so an empty result would still
# compile cleanly; assert that output exists instead.
$GeneratedRoot = Join-Path $VersionsDir "$ExtensionVersion/Standard/$StandardVersion"
$generatedCs = @(Get-ChildItem -LiteralPath $GeneratedRoot -Recurse -File -Filter '*.cs' |
    Where-Object { $_.FullName -notlike (Join-Path $ArtifactsDir '*') })
$generatedHbm = @(Get-ChildItem -LiteralPath $GeneratedRoot -Recurse -File -Filter '*.generated.hbm.xml')
if ($generatedCs.Count -eq 0) {
    throw "CodeGen exited 0 but produced no *.cs files under '$GeneratedRoot' (outside Artifacts/)."
}
if ($generatedHbm.Count -eq 0) {
    throw "CodeGen exited 0 but produced no *.generated.hbm.xml files under '$GeneratedRoot'."
}
Write-Host "CodeGen produced $($generatedCs.Count) .cs and $($generatedHbm.Count) .generated.hbm.xml files."

# ---- Step 4: build ---------------------------------------------------------
Write-Step "Step 4/4: Build $ProjectName"

Write-Host "dotnet SDK: $(& dotnet --version)"
$warningArgs = @()
if ($WarningsNotAsErrors.Count -gt 0) {
    # %3B is MSBuild's escape for ';' inside a -p: value.
    $warningArgs = @("-p:WarningsNotAsErrors=$($WarningsNotAsErrors -join '%3B')")
    Write-Host "Warnings exempt from TreatWarningsAsErrors (triage only): $($WarningsNotAsErrors -join ', ')"
}
# RestoreConfigFile makes every project in the graph (this one and the
# Ed-Fi-ODS ones, which have their own NuGet.Config) restore with the same
# sources and source mapping; mixed settings caused NU1100 for this project.
$buildArgs = @('build', $ProjectDir) + $warningArgs + @(
    "-p:RestoreConfigFile=$NuGetConfig",
    "-p:EdFiOdsPath=$EdFiOdsPath")
Invoke-Native "Build of $ProjectName" 'dotnet' $buildArgs

Write-Host ''
Write-Host 'Extension build succeeded.'
