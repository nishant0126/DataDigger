<#
.SYNOPSIS
    Refreshes the local empty OpenEdge database from a configured environment,
    or deploys an already-built staging database (-DeployOnly).

.DESCRIPTION
    Reads settings (dbName, stFileName, pfDir, dlcDir, environments) from tools\config.json.
    1. Prompts for (or accepts) the target environment or -DeployOnly to deploy an existing staged build.
    2. Creates a new staging folder under the database root directory.
    3. Connects to the confirmed environment using its .pf file and dumps the full schema (.df).
    4. Creates an empty database in the staging folder using ref\<stFileName>.
    5. Loads the downloaded .df file into the new empty database.
    6. Stops any running local AppServers and the local database (via dbman/proshut),
       deletes the old database files, moves the new database files in, repairs the .db
       control area with <stFileName>, and restarts the local database and any stopped AppServers.

.EXAMPLE
    .\Refresh-LocalDb.ps1
    .\Refresh-LocalDb.ps1 -Env dev
    .\Refresh-LocalDb.ps1 -Env dev -Yes
    .\Refresh-LocalDb.ps1 -DeployOnly
#>
[CmdletBinding()]
param(
    [string]$Env,

    [string]$DfFile,

    [switch]$DeployOnly,

    [string]$BuildDir,

    [string]$DbDir,

    [string]$DbName,

    [string]$StFile,

    [string]$PfFile,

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
    param([string]$Message, [string]$BuildDirToKeep, [string]$TargetDbDir)
    Write-Host ""
    Write-Host "FAILED: $Message" -ForegroundColor Red
    if ($BuildDirToKeep -and (Test-Path $BuildDirToKeep)) {
        Write-Host "Staging folder preserved for inspection: $BuildDirToKeep" -ForegroundColor Yellow
    }
    if ($TargetDbDir) {
        Write-Host "Existing database in '$TargetDbDir' was NOT modified." -ForegroundColor Yellow
    }
    exit 1
}

# --- Load configuration from config.json (optional when -DbDir and -DbName are provided) ---
$RootDbDir  = Split-Path $PSScriptRoot -Parent
$ConfigPath = Join-Path $PSScriptRoot "config.json"
$Config     = $null
if (Test-Path $ConfigPath) {
    $Config = Get-Content $ConfigPath -Raw | ConvertFrom-Json
}
elseif (-not ($DbDir -and $DbName)) {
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
if ($EnvMap.Count -eq 0 -and -not $PfFile -and -not $DfFile -and -not $DeployOnly) {
    Fail-WithMessage "No environments configured in 'config.json'."
}

$RefDir        = Join-Path $RootDbDir "ref"
$DownloadedDir = Join-Path $RootDbDir "database\df\downloaded_df"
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
$ScriptDir   = Join-Path $PSScriptRoot "scripts"
$DumpProc    = Join-Path $ScriptDir "dump_schema.p"
$LoadProc    = Join-Path $ScriptDir "load_schema.p"

$ProgresExe  = Join-Path $DlcDir "bin\_progres.exe"
$ProstrctBat = Join-Path $DlcDir "bin\prostrct.bat"
$ProdbExe    = Join-Path $DlcDir "bin\prodb.exe"
$ProutilBat  = Join-Path $DlcDir "bin\proutil.bat"
$ProshutBat  = Join-Path $DlcDir "bin\proshut.bat"
$DbmanBat    = Join-Path $DlcDir "bin\dbman.bat"
$AsbmanBat   = Join-Path $DlcDir "bin\asbman.bat"
$UbrokerProp = Join-Path $DlcDir "properties\ubroker.properties"
$EmptyDb     = Join-Path $DlcDir "empty"

$DbFilePattern    = '^' + [regex]::Escape($DbName) + '(_\d+)?\.(db|b\d+|d\d+|lg|lic)$'
$OldDbFilePattern = '^' + [regex]::Escape($DbName) + '(_\d+)?\.(db|b\d+|d\d+|lg|lic|lk)$'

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

function Get-ReadyStagingDirs {
    Get-ChildItem -Path $DbDir -Directory -Filter "_build_*" -ErrorAction SilentlyContinue |
        Where-Object {
            (Test-Path (Join-Path $_.FullName "load_ok.flag")) -and
            (Test-Path (Join-Path $_.FullName "$DbName.db"))
        } |
        Sort-Object LastWriteTime -Descending
}

function Get-RunningAppServers {
    $running = @()
    if (-not (Test-Path $UbrokerProp) -or -not (Test-Path $AsbmanBat)) {
        return $running
    }
    $asNames = Select-String -Path $UbrokerProp -Pattern '^\[UBroker\.AS\.([^\]]+)\]' |
        ForEach-Object { $_.Matches[0].Groups[1].Value }
    foreach ($asName in $asNames) {
        $qOut = (& $AsbmanBat -i $asName -q 2>&1) -join "`n"
        if ($qOut -match 'Broker\s+Status\s*:\s*ACTIVE' -or ($qOut -notmatch 'not running' -and $qOut -match 'ACTIVE')) {
            $running += $asName
        }
    }
    return $running
}

function Stop-LocalDbIfLocked {
    param([string]$BuildDirToKeep)

    $state = @{
        StoppedAppServers = @()
        DbManagedByDbman  = $false
        WasDbRunning      = $false
    }

    $localDbPath = Join-Path $DbDir $DbName
    if (-not (Test-Path "$localDbPath.db")) {
        return $state
    }

    # Check if this specific DB in $DbDir is actually locked/in use
    & $ProutilBat $localDbPath -C holder 2>&1 | Out-Null
    if ($LASTEXITCODE -eq 0) {
        # Not locked — no need to stop dbman or AppServers
        return $state
    }

    Write-Host "Local database '$localDbPath' is in use. Stopping connections..." -ForegroundColor Yellow

    # Check if dbman manages THIS exact database path before stopping it
    if (Test-Path $DbmanBat) {
        $dbmanOut = (& $DbmanBat -database $DbName -q 2>&1) -join "`n"
        if ($LASTEXITCODE -eq 0 -and $dbmanOut -match 'database path:\s*(.+)') {
            $managedPath = $Matches[1].Trim().TrimEnd('\')
            $expectedPath = $localDbPath.TrimEnd('\')
            if ($managedPath -ieq $expectedPath) {
                $state.DbManagedByDbman = $true
                if ($dbmanOut -match 'database is running:\s*Running') {
                    $runningAs = @(Get-RunningAppServers)
                    foreach ($asName in $runningAs) {
                        Write-Host "Stopping AppServer '$asName'..." -ForegroundColor Yellow
                        & $AsbmanBat -i $asName -stop | Out-Null
                        if ($LASTEXITCODE -ne 0) {
                            Fail-WithMessage "Failed to stop AppServer '$asName' (exit code $LASTEXITCODE)." $BuildDirToKeep $DbDir
                        }
                        $state.StoppedAppServers += $asName
                    }

                    $state.WasDbRunning = $true
                    Write-Host "Stopping local database '$DbName' via dbman..." -ForegroundColor Yellow
                    & $DbmanBat -database $DbName -stop | Out-Null
                }
            }
            else {
                Write-Host "dbman '$DbName' points to '$managedPath' (different folder); leaving it running." -ForegroundColor DarkGray
            }
        }
    }

    # Fallback to proshut -by if still locked
    & $ProutilBat $localDbPath -C holder 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Running proshut -by on '$localDbPath'..." -ForegroundColor Yellow
        & $ProshutBat $localDbPath -by 2>&1 | Out-Null
    }

    $maxWaitSec = 30
    $elapsed = 0
    while ($elapsed -lt $maxWaitSec) {
        & $ProutilBat $localDbPath -C holder 2>&1 | Out-Null
        if ($LASTEXITCODE -eq 0) {
            break
        }
        Start-Sleep -Seconds 2
        $elapsed += 2
    }

    & $ProutilBat $localDbPath -C holder 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Fail-WithMessage "Local database '$localDbPath' is still in use after ${maxWaitSec}s. Stop all clients/servers manually and retry with -DeployOnly." $BuildDirToKeep $DbDir
    }

    return $state
}

function Start-LocalDbAndAppServers {
    param([hashtable]$State)

    if ($State.DbManagedByDbman -or $State.WasDbRunning) {
        Write-Host "Starting local database '$DbName' via dbman..." -ForegroundColor Yellow
        & $DbmanBat -database $DbName -start
        if ($LASTEXITCODE -ne 0) {
            Write-Host "WARNING: dbman -database $DbName -start exited with code $LASTEXITCODE." -ForegroundColor Red
        }
        else {
            Write-Host "Local database '$DbName' started." -ForegroundColor Green
        }
    }

    foreach ($asName in $State.StoppedAppServers) {
        Write-Host "Starting AppServer '$asName'..." -ForegroundColor Yellow
        & $AsbmanBat -i $asName -start
        if ($LASTEXITCODE -ne 0) {
            Write-Host "WARNING: Failed to start AppServer '$asName' (exit code $LASTEXITCODE)." -ForegroundColor Red
        }
        else {
            Write-Host "AppServer '$asName' started." -ForegroundColor Green
        }
    }
}

# --- Validate prerequisites ---
$reqPaths = @($StFile, $DumpProc, $LoadProc, $ProgresExe, $ProstrctBat, $ProdbExe, $ProutilBat, $ProshutBat)
if (-not $PfFile) { $reqPaths += $PfDir }
foreach ($requiredPath in $reqPaths) {
    if (-not (Test-Path $requiredPath)) {
        Fail-WithMessage "Required file or directory not found: $requiredPath"
    }
}

# --- Determine mode: Full build vs DeployOnly ---
$readyBuilds = @(Get-ReadyStagingDirs)

if (-not $DeployOnly -and -not $Env -and -not $DfFile -and -not $PfFile) {
    Write-Host "Select target environment:" -ForegroundColor White
    $keys = @($EnvMap.Keys)
    for ($i = 0; $i -lt $keys.Count; $i++) {
        $k = $keys[$i]
        Write-Host ("  [{0}] {1,-15} ({2})" -f ($i + 1), $k, $EnvMap[$k])
    }
    if ($readyBuilds.Count -gt 0) {
        Write-Host ("  [D] Deploy existing staged DB ({0})" -f $readyBuilds[0].Name) -ForegroundColor Yellow
    }

    $promptText = if ($readyBuilds.Count -gt 0) { "Enter number (1-$($keys.Count)), environment name, or D" } else { "Enter number (1-$($keys.Count)) or environment name" }
    $choice = (Read-Host $promptText).Trim().ToLower()

    if ($choice -eq "d" -and $readyBuilds.Count -gt 0) {
        $DeployOnly = $true
    }
    elseif ($choice -match '^\d+$') {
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
        Fail-WithMessage "Unknown selection '$choice'."
    }
}

if ($DeployOnly) {
    if ($BuildDir) {
        if (-not [System.IO.Path]::IsPathRooted($BuildDir)) {
            $BuildDir = Join-Path $DbDir $BuildDir
        }
    }
    else {
        if ($readyBuilds.Count -eq 0) {
            Fail-WithMessage "No ready staging folder (_build_* with load_ok.flag and $DbName.db) found in '$DbDir'."
        }
        $BuildDir = $readyBuilds[0].FullName
    }

    if (-not (Test-Path (Join-Path $BuildDir "load_ok.flag")) -or -not (Test-Path (Join-Path $BuildDir "$DbName.db"))) {
        Fail-WithMessage "Staging folder '$BuildDir' does not contain a completed build (missing load_ok.flag or $DbName.db)."
    }

    Write-Host ""
    Write-Host "Mode        : Deploy existing staged DB (skipping dump/create/load)" -ForegroundColor Green
    Write-Host "Staging Dir : $BuildDir" -ForegroundColor Green
    Write-Host "ST File     : $StFile" -ForegroundColor Green
    Write-Host "Target DB   : $DbDir\$DbName.db" -ForegroundColor Green

    if (-not $Yes) {
        $confirm = Read-Host "Proceed with deployment? (Y/N)"
        if ($confirm.Trim().ToUpper() -ne "Y") {
            Write-Host "Cancelled by user." -ForegroundColor Yellow
            exit 0
        }
    }
}
else {
    $ManualDfPath = $null
    if ($DfFile) {
        $ManualDfPath = if ([System.IO.Path]::IsPathRooted($DfFile)) { $DfFile } else { Join-Path $DbDir $DfFile }
        if (-not (Test-Path $ManualDfPath)) {
            Fail-WithMessage "Provided .df file not found: $ManualDfPath"
        }
        if (-not $Env) { $Env = "manual" }
    }
    elseif ($PfFile) {
        if (-not [System.IO.Path]::IsPathRooted($PfFile)) {
            $PfFile = Join-Path $PfDir $PfFile
        }
        if (-not (Test-Path $PfFile)) {
            Fail-WithMessage "Parameter file not found: $PfFile"
        }
        if (-not $Env) { $Env = [System.IO.Path]::GetFileNameWithoutExtension($PfFile) }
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

    Write-Host ""
    if ($ManualDfPath) {
        Write-Host "Source .df  : $ManualDfPath (manual; skipping download)" -ForegroundColor Green
    }
    else {
        Write-Host "Environment : $Env" -ForegroundColor Green
        Write-Host "PF File     : $PfFile" -ForegroundColor Green
    }
    Write-Host "ST File     : $StFile" -ForegroundColor Green
    Write-Host "Target DB   : $DbDir\$DbName.db" -ForegroundColor Green

    if (-not $Yes) {
        $confirm = Read-Host "Proceed? (Y/N)"
        if ($confirm.Trim().ToUpper() -ne "Y") {
            Write-Host "Cancelled by user." -ForegroundColor Yellow
            exit 0
        }
    }

    $Timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
    $BuildDir  = Join-Path $DbDir "_build_${Env}_${Timestamp}"
    Write-Step "Creating staging folder: $BuildDir"
    New-Item -ItemType Directory -Path $BuildDir -Force | Out-Null
}

try {
    if (-not $DeployOnly) {
        $WorkDfFile = Join-Path $BuildDir "$DbName.df"
        if ($ManualDfPath) {
            Write-Step "Using provided .df file (skipping download): $ManualDfPath"
            Copy-Item -Path $ManualDfPath -Destination $WorkDfFile -Force
        }
        else {
            Write-Step "Downloading schema (.df) from '$Env'..."

            Push-Location $BuildDir
            try {
                & $ProgresExe -b -pf $PfFile -p $DumpProc -param "$WorkDfFile|$BuildDir"
                $exitCode = $LASTEXITCODE
            }
            finally {
                Pop-Location
            }

            $DumpOkFlag = Join-Path $BuildDir "dump_ok.flag"
            $DumpErrTxt = Join-Path $BuildDir "dump_err.txt"
            if ($exitCode -ne 0 -or -not (Test-Path $DumpOkFlag) -or -not (Test-Path $WorkDfFile)) {
                $errDetail = if (Test-Path $DumpErrTxt) { (Get-Content $DumpErrTxt -Raw).Trim() } else { "Exit code $exitCode" }
                Fail-WithMessage "Schema dump failed ($errDetail). Check VPN/network and '$PfFile'." $BuildDir $DbDir
            }
            $dfSizeMB = [math]::Round((Get-Item $WorkDfFile).Length / 1MB, 2)
            Write-Host "Schema downloaded: $WorkDfFile ($dfSizeMB MB)" -ForegroundColor Green

            # Preserve downloaded .df in downloaded_df\ (deleted only via cleanup)
            New-Item -ItemType Directory -Path $DownloadedDir -Force | Out-Null
            $savedDf = Join-Path $DownloadedDir "${DbName}_${Env}_${Timestamp}.df"
            Copy-Item -Path $WorkDfFile -Destination $savedDf -Force
            Write-Host "Saved downloaded .df to: $savedDf" -ForegroundColor DarkGray
        }

        Write-Step "Creating empty database in staging folder..."
        $BuildStFile = Join-Path $BuildDir $StFileName
        Write-RewrittenStFile -SourceStPath $StFile -DestStPath $BuildStFile -TargetDir $BuildDir

        Push-Location $BuildDir
        try {
            & $ProstrctBat create $DbName $BuildStFile
            if ($LASTEXITCODE -ne 0) {
                Fail-WithMessage "prostrct create failed with exit code $LASTEXITCODE." $BuildDir $DbDir
            }

            & $ProdbExe $DbName $EmptyDb
            if ($LASTEXITCODE -ne 0) {
                Fail-WithMessage "prodb failed with exit code $LASTEXITCODE." $BuildDir $DbDir
            }
        }
        finally {
            Pop-Location
        }
        Write-Host "Empty database created in $BuildDir." -ForegroundColor Green

        Write-Step "Loading schema (.df) into new empty database..."
        Push-Location $BuildDir
        try {
            & $ProgresExe -b -db (Join-Path $BuildDir $DbName) -1 -p $LoadProc -param "$WorkDfFile|$BuildDir"
            $exitCode = $LASTEXITCODE
        }
        finally {
            Pop-Location
        }

        $LoadOkFlag = Join-Path $BuildDir "load_ok.flag"
        $LoadErrTxt = Join-Path $BuildDir "load_err.txt"
        $LoadEFile  = Join-Path $BuildDir "$DbName.e"
        if ($exitCode -ne 0 -or -not (Test-Path $LoadOkFlag)) {
            $errDetail = if (Test-Path $LoadErrTxt) { (Get-Content $LoadErrTxt -Raw).Trim() } else { "Exit code $exitCode" }
            if (Test-Path $LoadEFile) {
                $errDetail += "`n" + (Get-Content $LoadEFile -Raw).Trim()
            }
            Fail-WithMessage "Schema load failed: $errDetail" $BuildDir $DbDir
        }
        Write-Host "Schema loaded successfully." -ForegroundColor Green
    }

    Write-Step "Replacing current database in '$DbDir'..."
    $serviceState = Stop-LocalDbIfLocked -BuildDirToKeep $BuildDir

    $oldDbFiles = Get-ChildItem -Path $DbDir -File | Where-Object { $_.Name -match $OldDbFilePattern }
    foreach ($f in $oldDbFiles) {
        Remove-Item -Path $f.FullName -Force
    }

    $newDbFiles = Get-ChildItem -Path $BuildDir -File | Where-Object { $_.Name -match $DbFilePattern }
    foreach ($f in $newDbFiles) {
        Move-Item -Path $f.FullName -Destination (Join-Path $DbDir $f.Name) -Force
    }

    $FinalStFile = Join-Path $DbDir $StFileName
    Write-RewrittenStFile -SourceStPath $StFile -DestStPath $FinalStFile -TargetDir $DbDir
    Push-Location $DbDir
    try {
        & $ProstrctBat repair $DbName $FinalStFile
        if ($LASTEXITCODE -ne 0) {
            Fail-WithMessage "prostrct repair failed with exit code $LASTEXITCODE." $BuildDir $DbDir
        }
    }
    finally {
        Pop-Location
    }

    Write-Step "Restarting local database / AppServer..."
    Start-LocalDbAndAppServers -State $serviceState

    Remove-Item -Path $BuildDir -Recurse -Force

    Write-Host ""
    Write-Host "SUCCESS: Local empty database deployed at '$DbDir\$DbName.db'." -ForegroundColor Green
}
catch {
    Fail-WithMessage $_.Exception.Message $BuildDir $DbDir
}
