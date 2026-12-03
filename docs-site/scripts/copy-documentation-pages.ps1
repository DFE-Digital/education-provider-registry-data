param(
    [string]$DocumentationPath = (Join-Path $PSScriptRoot "../../documentation"),
    [string]$OutputRoot = (Join-Path $PSScriptRoot "../content"),
    [string]$BasePath = "/education-provider-registry-data",
    [string]$RepositoryUrl = "https://github.com/DFE-Digital/education-provider-registry-data/blob/main"
)

$ErrorActionPreference = "Stop"
$sourceRoot = (Resolve-Path -LiteralPath $DocumentationPath).Path
$repositoryRoot = Split-Path $sourceRoot -Parent
$outputPath = [IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath($OutputRoot))
if ($outputPath -eq [IO.Path]::GetPathRoot($outputPath) -or $outputPath -eq $sourceRoot -or
    $outputPath.StartsWith($sourceRoot + [IO.Path]::DirectorySeparatorChar) -or
    $sourceRoot.StartsWith($outputPath + [IO.Path]::DirectorySeparatorChar)) {
    throw "Documentation output must be outside the source folder."
}

$files = @(Get-ChildItem -LiteralPath $sourceRoot -Filter "*.md" -File -Recurse | Sort-Object FullName)
if ($files.Count -eq 0) { throw "No documentation pages found." }

$pageNames = @{}
foreach ($file in $files) {
    $relative = [IO.Path]::GetRelativePath($sourceRoot, $file.FullName).Replace('\', '/')
    if ($file.Name -ieq "readme.md" -and -not (Test-Path -LiteralPath (Join-Path $file.DirectoryName "index.md"))) {
        $relative = $relative -replace '(?i)readme\.md$', 'index.md'
    }
    $pageNames[$file.FullName] = $relative
}

$pages = foreach ($file in $files) {
    $text = [IO.File]::ReadAllText($file.FullName)
    $converted = [regex]::Replace($text, '\]\(([^)\s]+)\)', {
        param($match)
        $link = $match.Groups[1].Value
        if ($link -match '^(?:[a-zA-Z][a-zA-Z0-9+.-]*:|#|/)') { return $match.Value }
        $parts = $link -split '#', 2
        $target = [IO.Path]::GetFullPath((Join-Path $file.DirectoryName $parts[0]))
        $fragment = if ($parts.Count -eq 2) { '#' + $parts[1] } else { '' }
        if (-not (Test-Path -LiteralPath $target)) { throw "Broken link in $($file.Name): $link" }

        if ($pageNames.ContainsKey($target)) {
            $route = $pageNames[$target] -replace '(?i)index\.md$', '' -replace '(?i)\.md$', '/'
            return '](' + $BasePath.TrimEnd('/') + '/' + $route + $fragment + ')'
        }

        $relative = [IO.Path]::GetRelativePath($repositoryRoot, $target).Replace('\', '/')
        if ($relative -eq '..' -or $relative.StartsWith('../')) { throw "Link leaves repository: $link" }
        $encoded = (($relative -split '/') | ForEach-Object { [Uri]::EscapeDataString($_) }) -join '/'
        $url = if (Test-Path -LiteralPath $target -PathType Container) {
            $RepositoryUrl -replace '/blob/', '/tree/'
        } else { $RepositoryUrl }
        return '](' + $url.TrimEnd('/') + '/' + $encoded + $fragment + ')'
    })
    [pscustomobject]@{ Name = $pageNames[$file.FullName]; Text = $converted }
}

# Validate links before replacing the previous build input.
$null = New-Item -ItemType Directory -Force -Path $outputPath
Get-ChildItem -LiteralPath $outputPath -Filter "*.md" -File -Recurse | Remove-Item -Force
foreach ($page in $pages) {
    $destination = Join-Path $outputPath $page.Name
    $null = New-Item -ItemType Directory -Force -Path (Split-Path $destination -Parent)
    [IO.File]::WriteAllText($destination, $page.Text, [Text.UTF8Encoding]::new($false))
}
Write-Host "Copied $($pages.Count) documentation pages."
