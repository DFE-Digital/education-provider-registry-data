# Copy environment targets into the checked-in ADF defaults; this does not publish or run anything.
param(
    [string]$EnvironmentFile = (Join-Path $PSScriptRoot '../environments/development.json'),
    [string]$AdfRoot = (Join-Path $PSScriptRoot '..')
)

$ErrorActionPreference = 'Stop'
$settings = Get-Content -LiteralPath $EnvironmentFile -Raw | ConvertFrom-Json -AsHashtable
foreach ($route in @('FullE2E', 'Tactical')) {
    $keys = @('TargetServer', 'TargetDatabase')
    if ($route -eq 'FullE2E') { $keys += @('ReadModelServer', 'ReadModelDatabase') }
    foreach ($key in $keys) {
        if ($settings[$route][$key] -isnot [string] -or [string]::IsNullOrWhiteSpace($settings[$route][$key])) {
            throw "Missing target: $route.$key"
        }
    }
}
$full = $settings.FullE2E
$tactical = $settings.Tactical
if ($full.TargetServer -ieq $full.ReadModelServer -and $full.TargetDatabase -ceq $full.ReadModelDatabase) {
    throw 'The E2E primary and subscriber must be different databases.'
}
if ($tactical.TargetServer -ieq $full.ReadModelServer -and $tactical.TargetDatabase -ceq $full.ReadModelDatabase) {
    throw 'Tactical and E2E must use separate read-model databases.'
}

$files = [ordered]@{
    'gias2-readmodel/pipeline/BauToGias2_Incremental.json' = $full
    'gias2-readmodel/pipeline/BauToGias2_IncrementalWorker.json' = $full
    'gias2-readmodel/pipeline/BauToGias2_FullRefresh.json' = $full
    'tactical/pipeline/BauToReadModel_FullRefresh.json' = $tactical
    'gias2-readmodel/linkedService/Gias2Postgres.json' = @{ Server=$full.TargetServer; Database=$full.TargetDatabase }
    'gias2-readmodel/linkedService/Gias2ReadModelPostgres.json' = @{ Server=$full.ReadModelServer; Database=$full.ReadModelDatabase }
    'tactical/linkedService/ReadReplicaPostgresVmTest.json' = @{ Server=$tactical.TargetServer; Database=$tactical.TargetDatabase }
}
$updates = @()
foreach ($file in $files.Keys) {
    $path = Join-Path $AdfRoot $file
    $resource = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json -AsHashtable
    foreach ($key in $files[$file].Keys) {
        if (-not $resource.properties.parameters.ContainsKey($key)) { throw "Missing parameter: $file / $key" }
        $resource.properties.parameters[$key].defaultValue = $files[$file][$key]
    }
    $updates += @{ Path=$path; Json=($resource | ConvertTo-Json -Depth 100) }
}
foreach ($update in $updates) {
    [IO.File]::WriteAllText($update.Path, $update.Json + "`n", [Text.UTF8Encoding]::new($false))
}
Write-Host "Updated targets in $($updates.Count) ADF files. Validate and publish when ready; credentials are unchanged."
