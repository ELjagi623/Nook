[CmdletBinding()]
param([switch]$Test)

$ErrorActionPreference = 'Stop'
$compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path -LiteralPath $compiler)) {
    $compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe'
}
if (-not (Test-Path -LiteralPath $compiler)) { throw 'Windows .NET Framework 4.x C# compiler is required.' }

$root = Split-Path -Parent $PSScriptRoot
$assetCatalog = Join-Path $root 'macOS\Nook\Assets.xcassets'
$output = Join-Path $PSScriptRoot 'Release'
$exe = Join-Path $output 'Nook.exe'
$sources = @(Get-ChildItem -LiteralPath $PSScriptRoot -File -Filter '*.cs' | Sort-Object Name | ForEach-Object FullName)
$resources = @()
foreach ($set in (Get-ChildItem -LiteralPath $assetCatalog -Directory -Filter '*.imageset' | Sort-Object Name)) {
    $asset = Get-Content -LiteralPath (Join-Path $set.FullName 'Contents.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $files = @($asset.images | Where-Object filename | ForEach-Object filename)
    if ($files.Count -ne 1 -or [IO.Path]::GetFileName($files[0]) -ne $files[0] -or $files[0] -notlike '*.png') {
        throw "Expected one PNG in $($set.Name)"
    }
    $png = Join-Path $set.FullName $files[0]
    if (-not (Test-Path -LiteralPath $png -PathType Leaf)) { throw "Missing $png" }
    $resources += '/resource:' + $png + ',' + [IO.Path]::GetFileNameWithoutExtension($set.Name) + '.png'
}
if ($resources.Count -ne 49) { throw "Expected 49 production image sets, found $($resources.Count)" }

[void][IO.Directory]::CreateDirectory($output)
$flags = @('/nologo', '/langversion:5', '/codepage:65001', '/optimize+', '/platform:anycpu', '/warnaserror+',
    '/reference:System.dll', '/reference:System.Core.dll', '/reference:System.Drawing.dll', '/reference:System.Windows.Forms.dll')
if ($Test) {
    $testDirectory = Join-Path $PSScriptRoot '.test'
    [void][IO.Directory]::CreateDirectory($testDirectory)
    $checks = Join-Path $testDirectory 'NookChecks.exe'
    & $compiler @flags '/target:exe' "/out:$checks" @resources @sources
    if ($LASTEXITCODE -ne 0) { throw "Test compilation failed ($LASTEXITCODE)" }
    & $checks --self-test
    if ($LASTEXITCODE -ne 0) { throw "Regression checks failed ($LASTEXITCODE)" }
}
$appSources = @($sources | Where-Object { [IO.Path]::GetFileName($_) -ne 'SelfTests.cs' })
& $compiler @flags '/target:winexe' '/define:NO_TESTS' "/out:$exe" @resources @appSources
if ($LASTEXITCODE -ne 0) { throw "Application compilation failed ($LASTEXITCODE)" }
Get-Item -LiteralPath $exe
