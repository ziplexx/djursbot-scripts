$ErrorActionPreference = "Stop"

$root = $PSScriptRoot

# Zelfde installatie als build.ps1: de launcher gebruikt LOCALAPPDATA.
$botRoot = Join-Path $env:LOCALAPPDATA "DjuRSBot\bot"
if (!(Test-Path $botRoot)) {
    $botRoot = Join-Path $root "..\bot"
}

$api = Join-Path $botRoot "java\djurs-api.jar"
$scripts = Join-Path $botRoot "scripts"
$src = Join-Path $root "src"
$build = Join-Path $root "build"
$classes = Join-Path $build "highalch-classes"
$stage = Join-Path $build "highalch-jar"
$ecj = Join-Path $env:TEMP "opencode\ecj.jar"
$java = "C:\Users\svenn\AppData\Local\RuneLite\jre\bin\java.exe"

if (!(Test-Path $java)) {
    $java = "java"
}
if (!(Test-Path $api)) {
    throw "djurs-api.jar niet gevonden: $api"
}
if (!(Test-Path $ecj)) {
    throw "ECJ-compiler niet gevonden: $ecj"
}

Remove-Item $classes -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item $stage -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $classes | Out-Null

$sources = @(
    (Join-Path $src "custom\magic\HighAlchV01.java")
)
foreach ($source in $sources) {
    if (!(Test-Path $source)) {
        throw "Bron niet gevonden: $source"
    }
}

Write-Host "Compileren..."
$argFile = Join-Path $build "ecj-highalch.args"
$argLines = @(
    "-source", "17",
    "-target", "17",
    "-cp", "`"$api`"",
    "-d", "`"$classes`""
)
foreach ($source in $sources) {
    $argLines += "`"$source`""
}
[System.IO.File]::WriteAllLines($argFile, $argLines)

& $java -jar $ecj "@$argFile"
if ($LASTEXITCODE -ne 0) {
    throw "Compilatie mislukt (exit $LASTEXITCODE)"
}

New-Item -ItemType Directory -Force -Path $stage | Out-Null
Copy-Item (Join-Path $classes "*") $stage -Recurse -Force
$manifestDir = Join-Path $stage "META-INF"
New-Item -ItemType Directory -Force -Path $manifestDir | Out-Null
[System.IO.File]::WriteAllText(
    (Join-Path $manifestDir "MANIFEST.MF"),
    "Manifest-Version: 1.0`r`nCreated-By: DjuRSBot`r`n`r`n"
)

$jar = Join-Path $build "HighAlch-v01.jar"
Remove-Item $jar -Force -ErrorAction SilentlyContinue
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$archive = [System.IO.Compression.ZipFile]::Open($jar, [System.IO.Compression.ZipArchiveMode]::Create)
try {
    Get-ChildItem $stage -Recurse -File | ForEach-Object {
        $relative = $_.FullName.Substring($stage.Length + 1).Replace("\", "/")
        $entry = $archive.CreateEntry($relative, [System.IO.Compression.CompressionLevel]::Optimal)
        $output = $entry.Open()
        $input = [System.IO.File]::OpenRead($_.FullName)
        try {
            $input.CopyTo($output)
        }
        finally {
            $input.Dispose()
            $output.Dispose()
        }
    }
}
finally {
    $archive.Dispose()
}

New-Item -ItemType Directory -Force -Path $scripts | Out-Null
$target = Join-Path $scripts "HighAlch-v01.jar"
Copy-Item $jar $target -Force
Write-Host "Klaar: $target"
