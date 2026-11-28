<#
.SYNOPSIS
    Generates an incremental (.df) file by comparing a manual remote .df (in remote_df\)
    against a configured environment.

.DESCRIPTION
    Reads settings (dbName, stFileName, pfDir, dlcDir, maxIndexesPerFile, environments)
    from tools\config.json.
    STRICT SAFETY RULE:
    - Never modifies or loads anything into configured shared environments.
    - Connects to the selected environment ONLY to dump its current schema (.df).
    - All database creation and comparison happen strictly in local temporary folders.
    - Outputs the incremental .df (and splits ADD INDEX blocks into smaller batches if
      there are many indexes) into incremental_out\ for manual upload.

.EXAMPLE
    .\Generate-IncrementalDf.ps1
    .\Generate-IncrementalDf.ps1 -RemoteDf test.df -Env dev -MaxIndexesPerFile 10 -Yes
#>
[CmdletBinding()]
param(
    [string]$RemoteDf,

    [string]$Env,

    [string]$TargetDf,

    [string]$TargetPf,

    [string]$DbDir,

    [string]$DbName,

    [string]$StFile,

    [string]$OutDir,

    [int]$MaxIndexesPerFile = 0,

    [switch]$Clean,

    [switch]$Yes
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Write-Step {
    param([string]$Message)
    Write-Host ""
    Write-Host "==> $Message" -ForegroundColor Cyan
}

function Fail-WithMessage {
    param([string]$Message, [string]$BuildDirToKeep)
    Write-Host ""
    Write-Host "FAILED: $Message" -ForegroundColor Red
    if ($BuildDirToKeep -and (Test-Path $BuildDirToKeep)) {
        Write-Host "Staging folder preserved for inspection: $BuildDirToKeep" -ForegroundColor Yellow
    }
    exit 1
}

# --- Load configuration from config.json (optional when explicit params are provided) ---
$RootDbDir  = Split-Path $PSScriptRoot -Parent
$ConfigPath = Join-Path $PSScriptRoot "config.json"
$Config     = $null
if (Test-Path $ConfigPath) {
    $Config = Get-Content $ConfigPath -Raw | ConvertFrom-Json
}
elseif (-not ($DbDir -and $DbName -and $RemoteDf)) {
    Fail-WithMessage "Configuration file not found: $ConfigPath. Copy 'config.example.json' to 'config.json' and customize it."
}

if (-not $DbDir) {
    $candDbDir = Join-Path $RootDbDir "database\db"
    if (Test-Path $candDbDir) { $DbDir = $candDbDir } else { $DbDir = $RootDbDir }
}
if (-not $DbName) { $DbName = [string]$Config.dbName }
$StFileName = if ($Config -and $Config.stFileName) { [string]$Config.stFileName } else { "$DbName.st" }
$RawPfDir   = if ($Config -and $Config.pfDir) { [string]$Config.pfDir } else { "..\database\pf" }
$PfDir      = if ([System.IO.Path]::IsPathRooted($RawPfDir)) { $RawPfDir } else { [System.IO.Path]::GetFullPath((Join-Path $RootDbDir $RawPfDir)) }

if ($MaxIndexesPerFile -le 0) {
    $MaxIndexesPerFile = if ($Config -and $Config.maxIndexesPerFile) { [int]$Config.maxIndexesPerFile } else { 10 }
}

$DlcDir = if ($env:DLC) { $env:DLC } elseif ($Config -and $Config.dlcDir) { [string]$Config.dlcDir } else { "" }
if (-not $DlcDir) {
    Fail-WithMessage "OpenEdge DLC path is not set. Set `$env:DLC or configure 'dlcDir' in config.json."
}

$EnvMap = [ordered]@{}
if ($Config -and $Config.environments) {
    foreach ($prop in $Config.environments.PSObject.Properties) {
        $EnvMap[$prop.Name.ToLower()] = [string]$prop.Value
    }
}
if ($EnvMap.Count -eq 0 -and -not $TargetDf -and -not $TargetPf) {
    Fail-WithMessage "No environments configured in 'config.json'."
}

$RefDir = Join-Path $RootDbDir "ref"
if ($StFile) {
    if (-not [System.IO.Path]::IsPathRooted($StFile)) {
        $StFile = [System.IO.Path]::GetFullPath((Join-Path $RootDbDir $StFile))
    }
    if (Test-Path $StFile -PathType Container) {
        $StFile = Join-Path $StFile $StFileName
    }
}
elseif ($Config -and $Config.PSObject.Properties["stFile"] -and $Config.stFile) {
    $rawSt  = [string]$Config.stFile
    $StFile = if ([System.IO.Path]::IsPathRooted($rawSt)) { $rawSt } else { [System.IO.Path]::GetFullPath((Join-Path $RootDbDir $rawSt)) }
    if (Test-Path $StFile -PathType Container) {
        $StFile = Join-Path $StFile $StFileName
    }
}
else {
    $dbSt   = Join-Path $RootDbDir "database\st\$StFileName"
    $refSt  = Join-Path $RefDir $StFileName
    $rootSt = Join-Path $DbDir $StFileName
    $StFile = if (Test-Path $dbSt) { $dbSt } elseif (Test-Path $refSt) { $refSt } elseif (Test-Path $rootSt) { $rootSt } else { $refSt }
}
$candDfDir     = Join-Path $RootDbDir "database\df"
$RemoteDfDir   = if (Test-Path $candDfDir) { $candDfDir } else { Join-Path $RootDbDir "remote_df" }
$DownloadedDir = Join-Path $RootDbDir "database\df\downloaded_df"
$OutBaseDir    = if ($OutDir) { $OutDir } else { Join-Path $RootDbDir "database\df\incremental_out" }
$ScriptDir    = Join-Path $PSScriptRoot "scripts"
$DumpProc     = Join-Path $ScriptDir "dump_schema.p"
$LoadProc     = Join-Path $ScriptDir "load_schema.p"
$IncProc      = Join-Path $ScriptDir "dump_incremental.p"

$ProgresExe   = Join-Path $DlcDir "bin\_progres.exe"
$ProstrctBat  = Join-Path $DlcDir "bin\prostrct.bat"
$ProdbExe     = Join-Path $DlcDir "bin\prodb.exe"
$EmptyDb      = Join-Path $DlcDir "empty"

function Write-RewrittenStFile {
    param(
        [string]$SourceStPath,
        [string]$DestStPath,
        [string]$TargetDir
    )
    $stLines = Get-Content $SourceStPath
    $rewrittenLines = foreach ($line in $stLines) {
        if ($line -match '^(\s*[bd]\s+(?:"[^"]+"\S*\s+)?)(\S+)\s*$') {
            $prefix = $Matches[1]
            $fileName = Split-Path $Matches[2] -Leaf
            "$prefix$TargetDir\$fileName"
        }
        else {
            $line
        }
    }
    Set-Content -Path $DestStPath -Value $rewrittenLines -Encoding ASCII
}

function New-LocalLoadedDb {
    param(
        [string]$SubDir,
        [string]$DfPath,
        [string]$Label
    )
    New-Item -ItemType Directory -Path $SubDir -Force | Out-Null
    $localSt = Join-Path $SubDir $StFileName
    Write-RewrittenStFile -SourceStPath $StFile -DestStPath $localSt -TargetDir $SubDir

    Push-Location $SubDir
    try {
        & $ProstrctBat create $DbName $localSt | Out-Null
        if ($LASTEXITCODE -ne 0) {
            throw "prostrct create failed for $Label (exit code $LASTEXITCODE)."
        }

        & $ProdbExe $DbName $EmptyDb | Out-Null
        if ($LASTEXITCODE -ne 0) {
            throw "prodb failed for $Label (exit code $LASTEXITCODE)."
        }

        & $ProgresExe -b -db (Join-Path $SubDir $DbName) -1 -p $LoadProc -param "$DfPath|$SubDir"
        $exitCode = $LASTEXITCODE
    }
    finally {
        Pop-Location
    }

    $loadOk  = Join-Path $SubDir "load_ok.flag"
    $loadErr = Join-Path $SubDir "load_err.txt"
    if ($exitCode -ne 0 -or -not (Test-Path $loadOk)) {
        $detail = if (Test-Path $loadErr) { (Get-Content $loadErr -Raw).Trim() } else { "Exit code $exitCode" }
        throw "Failed loading $Label .df: $detail"
    }
}

function Write-DfWithFooter {
    param(
        [string]$Path,
        [string[]]$Blocks,
        [string]$CpStream = "ISO8859-1"
    )
    $body = ($Blocks -join "`r`n`r`n").TrimEnd()
    if ($body.Length -gt 0) {
        $body += "`r`n`r`n"
    }
    $byteLen = [System.Text.Encoding]::GetEncoding(28591).GetByteCount($body)
    $footer = ".`r`nPSC`r`ncpstream=$CpStream`r`n.`r`n{0:D10}`r`n" -f $byteLen
    [System.IO.File]::WriteAllText($Path, ($body + $footer), [System.Text.Encoding]::GetEncoding(28591))
}

function Split-IncrementalDf {
    param(
        [string]$DeltaDfPath,
        [string]$OutputDir,
        [int]$MaxIndexes
    )
    $raw = [System.IO.File]::ReadAllText($DeltaDfPath, [System.Text.Encoding]::GetEncoding(28591))

    $cpStream = "ISO8859-1"
    if ($raw -match 'cpstream=([^\r\n]+)') {
        $cpStream = $Matches[1].Trim()
    }

    $bodyText = $raw -replace '(?s)\r?\n\.\r?\nPSC\r?\ncpstream=[^\r\n]+\r?\n\.\r?\n\d*\s*$', ''
    $bodyText = $bodyText.Trim()

    if ([string]::IsNullOrWhiteSpace($bodyText)) {
        return @{
            TotalBlocks  = 0
            IndexBlocks  = 0
            SplitApplied = $false
            OutputFiles  = @()
        }
    }

    $lines = $bodyText -split "\r?\n"
    $blocks = [System.Collections.Generic.List[string]]::new()
    $current = [System.Collections.Generic.List[string]]::new()
    $topLevelPattern = '^(ADD|UPDATE|DROP|RENAME)\s+(SEQUENCE|TABLE|FIELD|INDEX|DATABASE)\b'

    foreach ($line in $lines) {
        if ($line -match $topLevelPattern -and $current.Count -gt 0) {
            $blocks.Add(($current -join "`r`n").TrimEnd())
            $current.Clear()
        }
        if ($current.Count -gt 0 -or -not [string]::IsNullOrWhiteSpace($line)) {
            $current.Add($line)
        }
    }
    if ($current.Count -gt 0) {
        $blocks.Add(($current -join "`r`n").TrimEnd())
    }

    $nonIndexBlocks = [System.Collections.Generic.List[string]]::new()
    $addIndexBlocks = [System.Collections.Generic.List[string]]::new()

    foreach ($b in $blocks) {
        if ($b -match '^ADD\s+INDEX\b') {
            $addIndexBlocks.Add($b)
        }
        else {
            $nonIndexBlocks.Add($b)
        }
    }

    $fullCopy = Join-Path $OutputDir "delta_full.df"
    Copy-Item -Path $DeltaDfPath -Destination $fullCopy -Force
    $outFiles = @($fullCopy)

    if ($addIndexBlocks.Count -le $MaxIndexes) {
        return @{
            TotalBlocks  = $blocks.Count
            IndexBlocks  = $addIndexBlocks.Count
            SplitApplied = $false
            OutputFiles  = $outFiles
        }
    }

    $partNum = 1
    if ($nonIndexBlocks.Count -gt 0) {
        $nonIdxFile = Join-Path $OutputDir ("{0:D2}_schema_non_index.df" -f $partNum)
        Write-DfWithFooter -Path $nonIdxFile -Blocks $nonIndexBlocks.ToArray() -CpStream $cpStream
        $outFiles += $nonIdxFile
        $partNum++
    }

    for ($i = 0; $i -lt $addIndexBlocks.Count; $i += $MaxIndexes) {
        $end = [math]::Min($i + $MaxIndexes - 1, $addIndexBlocks.Count - 1)
        $chunk = $addIndexBlocks.GetRange($i, ($end - $i + 1)).ToArray()
        $idxBatchNum = [int]([math]::Floor($i / $MaxIndexes) + 1)
        $idxFile = Join-Path $OutputDir ("{0:D2}_indexes_part_{1:D2}.df" -f $partNum, $idxBatchNum)
        Write-DfWithFooter -Path $idxFile -Blocks $chunk -CpStream $cpStream
        $outFiles += $idxFile
        $partNum++
    }

    return @{
        TotalBlocks  = $blocks.Count
        IndexBlocks  = $addIndexBlocks.Count
        SplitApplied = $true
        OutputFiles  = $outFiles
    }
}

# --- Validate prerequisites ---
$reqPaths = @($StFile, $DumpProc, $LoadProc, $IncProc, $ProgresExe, $ProstrctBat, $ProdbExe)
if (-not $TargetDf -and -not $TargetPf) { $reqPaths += $PfDir }
if (-not $RemoteDf) { $reqPaths += $RemoteDfDir }
foreach ($requiredPath in $reqPaths) {
    if (-not (Test-Path $requiredPath)) {
        Fail-WithMessage "Required file or directory not found: $requiredPath"
    }
}
New-Item -ItemType Directory -Path $OutBaseDir -Force | Out-Null

# --- Select remote .df ---
if (-not $RemoteDf) {
    $availableDfs = @(Get-ChildItem -Path $RemoteDfDir -Filter *.df -File | Sort-Object Name)
    if ($availableDfs.Count -eq 0) {
        Fail-WithMessage "No .df files found in '$RemoteDfDir'. Place your remote .df file there first."
    }
    Write-Host "Select remote .df file (from $RemoteDfDir):" -ForegroundColor White
    for ($i = 0; $i -lt $availableDfs.Count; $i++) {
        $sizeMB = [math]::Round($availableDfs[$i].Length / 1MB, 2)
        Write-Host ("  [{0}] {1} ({2} MB)" -f ($i + 1), $availableDfs[$i].Name, $sizeMB)
    }
    $dfChoice = (Read-Host "Enter number (1-$($availableDfs.Count)) or filename").Trim()
    if ($dfChoice -match '^\d+$') {
        $idx = [int]$dfChoice - 1
        if ($idx -lt 0 -or $idx -ge $availableDfs.Count) {
            Fail-WithMessage "Invalid selection '$dfChoice'."
        }
        $RemoteDfPath = $availableDfs[$idx].FullName
    }
    else {
        $RemoteDfPath = Join-Path $RemoteDfDir $dfChoice
    }
}
else {
    $RemoteDfPath = if ([System.IO.Path]::IsPathRooted($RemoteDf)) { $RemoteDf } else { Join-Path $RemoteDfDir $RemoteDf }
}

if (-not (Test-Path $RemoteDfPath)) {
    Fail-WithMessage "Remote .df file not found: $RemoteDfPath"
}

# --- Select target environment (READ-ONLY dump) or explicit .df/.pf ---
$ManualTargetDfPath = $null
if ($TargetDf) {
    $ManualTargetDfPath = if ([System.IO.Path]::IsPathRooted($TargetDf)) { $TargetDf } else { Join-Path $DbDir $TargetDf }
    if (-not (Test-Path $ManualTargetDfPath)) {
        Fail-WithMessage "Provided target .df file not found: $ManualTargetDfPath"
    }
    if (-not $Env) {
        $Env = [System.IO.Path]::GetFileNameWithoutExtension($ManualTargetDfPath)
    }
    $PfFile = $null
}
elseif ($TargetPf) {
    $PfFile = if ([System.IO.Path]::IsPathRooted($TargetPf)) { $TargetPf } else { Join-Path $PfDir $TargetPf }
    if (-not (Test-Path $PfFile)) {
        Fail-WithMessage "Provided target .pf file not found: $PfFile"
    }
    if (-not $Env) {
        $Env = [System.IO.Path]::GetFileNameWithoutExtension($PfFile)
    }
}
elseif (-not $Env) {
    Write-Host ""
    Write-Host "Select target environment to compare against (READ-ONLY schema dump):" -ForegroundColor White
    $keys = @($EnvMap.Keys)
    for ($i = 0; $i -lt $keys.Count; $i++) {
        $k = $keys[$i]
        Write-Host ("  [{0}] {1,-15} ({2})" -f ($i + 1), $k, $EnvMap[$k])
    }
    $choice = (Read-Host "Enter number (1-$($keys.Count)) or environment name").Trim().ToLower()
    if ($choice -match '^\d+$') {
        $idx = [int]$choice - 1
        if ($idx -lt 0 -or $idx -ge $keys.Count) {
            Fail-WithMessage "Invalid selection '$choice'."
        }
        $Env = $keys[$idx]
    }
    elseif ($EnvMap.Contains($choice)) {
        $Env = $choice
    }
    else {
        Fail-WithMessage "Unknown environment '$choice'."
    }
    $PfFile = Join-Path $PfDir $EnvMap[$Env]
    if (-not (Test-Path $PfFile)) {
        Fail-WithMessage "Parameter file not found: $PfFile"
    }
}
else {
    $Env = $Env.Trim().ToLower()
    if (-not $EnvMap.Contains($Env)) {
        Fail-WithMessage "Unknown environment '$Env'. Configured environments: $($EnvMap.Keys -join ', ')"
    }
    $PfFile = Join-Path $PfDir $EnvMap[$Env]
    if (-not (Test-Path $PfFile)) {
        Fail-WithMessage "Parameter file not found: $PfFile"
    }
}

$RemoteBaseName = [System.IO.Path]::GetFileNameWithoutExtension($RemoteDfPath)
$Timestamp      = Get-Date -Format "yyyyMMdd_HHmmss"
$OutputDir      = Join-Path $OutBaseDir "${RemoteBaseName}_to_${Env}_${Timestamp}"
$BuildDir       = Join-Path $DbDir "_inc_build_${Env}_${Timestamp}"

Write-Host ""
Write-Host "Remote .df  : $RemoteDfPath" -ForegroundColor Green
if ($ManualTargetDfPath) {
    Write-Host "Target .df  : $ManualTargetDfPath (manual; skipping download)" -ForegroundColor Green
}
else {
    Write-Host "Target Env  : $Env (READ-ONLY dump; will NOT be modified)" -ForegroundColor Green
}
Write-Host "Max Indexes : $MaxIndexesPerFile per split file" -ForegroundColor Green
Write-Host "Output Dir  : $OutputDir" -ForegroundColor Green

if (-not $Yes) {
    $confirm = Read-Host "Proceed? (Y/N)"
    if ($confirm.Trim().ToUpper() -ne "Y") {
        Write-Host "Cancelled by user." -ForegroundColor Yellow
        exit 0
    }
}

New-Item -ItemType Directory -Path $BuildDir -Force | Out-Null

try {
    $TargetDfPath = Join-Path $BuildDir "target_${Env}.df"
    if ($ManualTargetDfPath) {
        Write-Step "Using provided target .df (skipping download): $ManualTargetDfPath"
        Copy-Item -Path $ManualTargetDfPath -Destination $TargetDfPath -Force
    }
    else {
        Write-Step "Dumping schema (.df) from '$Env' (read-only)..."

        Push-Location $BuildDir
        try {
            & $ProgresExe -b -pf $PfFile -p $DumpProc -param "$TargetDfPath|$BuildDir"
            $exitCode = $LASTEXITCODE
        }
        finally {
            Pop-Location
        }

        $DumpOkFlag = Join-Path $BuildDir "dump_ok.flag"
        $DumpErrTxt = Join-Path $BuildDir "dump_err.txt"
        if ($exitCode -ne 0 -or -not (Test-Path $DumpOkFlag) -or -not (Test-Path $TargetDfPath)) {
            $errDetail = if (Test-Path $DumpErrTxt) { (Get-Content $DumpErrTxt -Raw).Trim() } else { "Exit code $exitCode" }
            Fail-WithMessage "Target schema dump failed ($errDetail). Check VPN/network and '$PfFile'." $BuildDir
        }

        # Preserve downloaded .df in downloaded_df\ (deleted only via cleanup)
        New-Item -ItemType Directory -Path $DownloadedDir -Force | Out-Null
        $savedDf = Join-Path $DownloadedDir "${DbName}_${Env}_${Timestamp}.df"
        Copy-Item -Path $TargetDfPath -Destination $savedDf -Force
        Write-Host "Saved downloaded .df to: $savedDf" -ForegroundColor DarkGray
    }

    $TargetDbDir = Join-Path $BuildDir "target"
    $RemoteDbDir = Join-Path $BuildDir "remote"

    Write-Step "Creating local empty DB #1 and loading '$Env' schema..."
    New-LocalLoadedDb -SubDir $TargetDbDir -DfPath $TargetDfPath -Label "target ($Env)"

    Write-Step "Creating local empty DB #2 and loading remote schema ($RemoteBaseName)..."
    New-LocalLoadedDb -SubDir $RemoteDbDir -DfPath $RemoteDfPath -Label "remote ($RemoteBaseName)"

    Write-Step "Generating incremental .df (target=$Env -> remote=$RemoteBaseName)..."
    Push-Location $BuildDir
    try {
        & $ProgresExe -b `
            -db (Join-Path $TargetDbDir $DbName) -ld targetdb -1 `
            -db (Join-Path $RemoteDbDir $DbName) -ld remotedb -1 `
            -p $IncProc -param $BuildDir
        $exitCode = $LASTEXITCODE
    }
    finally {
        Pop-Location
    }

    $IncOkFlag = Join-Path $BuildDir "inc_ok.flag"
    $IncErrTxt = Join-Path $BuildDir "inc_err.txt"
    $DeltaDf   = Join-Path $BuildDir "delta.df"
    if ($exitCode -ne 0 -or -not (Test-Path $IncOkFlag) -or -not (Test-Path $DeltaDf)) {
        $errDetail = if (Test-Path $IncErrTxt) { (Get-Content $IncErrTxt -Raw).Trim() } else { "Exit code $exitCode" }
        Fail-WithMessage "Incremental .df generation failed: $errDetail" $BuildDir
    }

    Write-Step "Processing incremental .df and checking index count..."
    New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
    $splitResult = Split-IncrementalDf -DeltaDfPath $DeltaDf -OutputDir $OutputDir -MaxIndexes $MaxIndexesPerFile

    if ($Clean) {
        Remove-Item -Path $BuildDir -Recurse -Force
    }
    else {
        Write-Host "Comparison DBs kept for inspection: $BuildDir" -ForegroundColor Yellow
    }

    Write-Host ""
    if ($splitResult.TotalBlocks -eq 0) {
        Write-Host "No schema differences found between '$Env' and '$RemoteBaseName'." -ForegroundColor Green
    }
    else {
        Write-Host "SUCCESS: Incremental .df generated at '$OutputDir'" -ForegroundColor Green
        Write-Host "  Total statements : $($splitResult.TotalBlocks)" -ForegroundColor White
        Write-Host "  ADD INDEX count  : $($splitResult.IndexBlocks)" -ForegroundColor White
        if ($splitResult.SplitApplied) {
            Write-Host "  Split applied    : YES (max $MaxIndexesPerFile indexes per file). Load in numbered order:" -ForegroundColor Yellow
            foreach ($f in ($splitResult.OutputFiles | Where-Object { (Split-Path $_ -Leaf) -ne "delta_full.df" })) {
                Write-Host "    -> $(Split-Path $f -Leaf)" -ForegroundColor Cyan
            }
            Write-Host "  (Full unsplit file also saved as delta_full.df for reference.)" -ForegroundColor DarkGray
        }
        else {
            Write-Host "  Split applied    : NO (upload delta_full.df)" -ForegroundColor Green
        }
    }
}
catch {
    Fail-WithMessage $_.Exception.Message $BuildDir
}
