# Run before publishing to catch broken ADF references, mismatched SQL and unsafe
# defaults. This checks the files locally; connection tests and pipeline runs
# are still needed to verify the deployed setup.
param(
    [string]$AdfRoot = (Join-Path $PSScriptRoot "..")
)

$ErrorActionPreference = "Stop"
$root = (Resolve-Path -LiteralPath $AdfRoot).Path
$resources = @{}

foreach ($file in Get-ChildItem -LiteralPath $root -Filter '*.json' -File -Recurse) {
    if ([IO.Path]::GetRelativePath($root, $file.FullName) -match '^environments[\\/]') { continue }
    $resource = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json -AsHashtable
    if (-not $resource.name -or $resource.properties -isnot [System.Collections.IDictionary]) { throw "Invalid ADF resource: $($file.Name)" }
    if ($resources.ContainsKey($resource.name)) { throw "Duplicate resource: $($resource.name)" }
    if ($file.BaseName -cne $resource.name) { throw "Filename differs from resource name: $($file.Name)" }
    $resources[$resource.name] = $resource
}
if ($resources.Count -eq 0) { throw 'No ADF resources found.' }

function Test-Node($Node, [string]$ResourceName) {
    if ($Node -is [System.Collections.IDictionary]) {
        if ($Node.ContainsKey('encryptedCredential')) { throw "Exported credential in $ResourceName" }
        if ($Node.password -is [System.Collections.IDictionary] -and $Node.password.value) {
            $password = [string]$Node.password.value
            if ($password -notmatch '(?i)REPLACE|CONFIGURE|PLACEHOLDER|^SET_IN_ADF$|^\*+$') {
                throw "Non-template password in $ResourceName"
            }
        }
        if ($Node.type -eq 'Expression') {
            if ($Node.value -isnot [string] -or -not $Node.value.StartsWith('@') -or $Node.value.Length -gt 8192) {
                throw "Invalid or oversized ADF expression in $ResourceName"
            }
        }
        if ($Node.referenceName -and -not $resources.ContainsKey($Node.referenceName)) {
            throw "Missing reference in ${ResourceName}: $($Node.referenceName)"
        }
        foreach ($value in $Node.Values) { Test-Node $value $ResourceName }
    }
    elseif ($Node -is [System.Collections.IEnumerable] -and $Node -isnot [string]) {
        foreach ($value in $Node) { Test-Node $value $ResourceName }
    }
}
foreach ($resource in $resources.Values) { Test-Node $resource $resource.name }

$worker = $resources['BauToGias2_IncrementalWorker']
foreach ($pair in @(
    @('EstablishmentSelectSql', 'gias2-readmodel/incremental/establishments-rowversion.sql'),
    @('ReferenceSelectSql', 'gias2-readmodel/queries/references-bau.sql')
)) {
    $embedded = $worker.properties.variables[$pair[0]].defaultValue
    $source = [IO.File]::ReadAllText((Join-Path $root $pair[1]))
    if (($embedded -replace "`r`n", "`n").Trim() -cne ($source -replace "`r`n", "`n").Trim()) {
        throw "Embedded SQL differs from $($pair[1])"
    }
}

$full = $resources['BauToGias2_FullRefresh']
foreach ($pair in @(
    @('Stage establishment snapshot', 'gias2-readmodel/queries/establishments-bau.sql'),
    @('Stage reference data', 'gias2-readmodel/queries/references-bau.sql')
)) {
    $copy = @($full.properties.activities | Where-Object name -eq $pair[0])
    $source = [IO.File]::ReadAllText((Join-Path $root $pair[1]))
    if ($copy.Count -ne 1 -or
        ($copy[0].typeProperties.source.sqlReaderQuery -replace "`r`n", "`n").Trim() -cne ($source -replace "`r`n", "`n").Trim()) {
        throw "Full-refresh SQL differs from $($pair[1])"
    }
}
$capture = @($worker.properties.activities | Where-Object name -eq 'Capture incremental window')
$captureSql = [IO.File]::ReadAllText((Join-Path $root 'gias2-readmodel/incremental/capture-window.sql'))
if (($capture[0].typeProperties.source.sqlReaderQuery -replace "`r`n", "`n").Trim() -cne ($captureSql -replace "`r`n", "`n").Trim() -or
    -not $captureSql.Contains($worker.properties.variables.ReferenceFingerprintSql.defaultValue)) {
    throw 'Incremental capture or fingerprint SQL differs from its source file'
}

$tactical = $resources['BauToReadModel_FullRefresh']
$copies = @($tactical.properties.activities | Where-Object type -eq 'Copy')
if ($copies.Count -ne 1) { throw 'Tactical load must use one Copy activity.' }
$query = [IO.File]::ReadAllText((Join-Path $root 'tactical/queries/establishments-bau.sql'))
if (($copies[0].typeProperties.source.sqlReaderQuery -replace "`r`n", "`n").Trim() -cne ($query -replace "`r`n", "`n").Trim()) {
    throw 'Tactical embedded SELECT differs from tactical/queries/establishments-bau.sql'
}
if ($tactical.properties.parameters.DestinationConnectionConfigured.defaultValue -cne $false) {
    throw 'Tactical load must default to disabled.'
}

foreach ($name in @('BauToGias2_Incremental', 'BauToGias2_IncrementalWorker', 'BauToGias2_FullRefresh')) {
    foreach ($flag in @('EnableLoad', 'BauMappingVerified', 'ProjectionMappingReviewed')) {
        if ($resources[$name].properties.parameters[$flag].defaultValue -cne $false) {
            throw "${name}: $flag must default to false"
        }
    }
}

# Every tactical database activity must receive the same target, including failure logging.
$targetBindings = @{
    Server = '@pipeline().parameters.TargetServer'
    Database = '@pipeline().parameters.TargetDatabase'
}
foreach ($activity in $tactical.properties.activities) {
    $connections = @()
    if ($activity.linkedServiceName.referenceName -eq 'ReadReplicaPostgresVmTest') {
        $connections += $activity.linkedServiceName
    }
    $connections += @($activity.outputs | Where-Object referenceName -eq 'ReadReplicaStageVmTest')
    foreach ($connection in $connections) {
        foreach ($key in $targetBindings.Keys) {
            if ($connection.parameters[$key].value -cne $targetBindings[$key]) {
                throw "Tactical target binding missing: $($activity.name) / $key"
            }
        }
    }
}
$stage = $resources['ReadReplicaStageVmTest']
$service = $resources['ReadReplicaPostgresVmTest']
foreach ($key in @('Server', 'Database')) {
    if ($stage.properties.linkedServiceName.parameters[$key].value -cne "@dataset().$key") {
        throw "Tactical dataset binding missing: $key"
    }
    if ($service.properties.typeProperties[$key.ToLowerInvariant()].value -cne "@linkedService().$key") {
        throw "Tactical linked-service binding missing: $key"
    }
}

$fullRefresh = $resources['BauToGias2_FullRefresh']
if ($fullRefresh.properties.variables.FullRefreshVerified.type -cne 'String' -or
    $fullRefresh.properties.variables.FullRefreshVerified.defaultValue -cne 'false') {
    throw 'Full-refresh completion flag must use the runtime-tested String default.'
}

$parseErrors = @()
foreach ($file in Get-ChildItem -LiteralPath $root -Filter '*.ps1' -File -Recurse) {
    $tokens = $null
    $errors = $null
    $null = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$errors)
    $parseErrors += $errors
}
if ($parseErrors.Count) { throw ($parseErrors | Out-String) }
Write-Host "Validated $($resources.Count) ADF resources, embedded SELECTs and PowerShell syntax. No connections were made."
