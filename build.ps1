$ErrorActionPreference = 'Stop'
$project = Join-Path $PSScriptRoot 'src/HDRP_Mask_Map_Builder.csproj'
$out = Join-Path $PSScriptRoot 'dist'
dotnet publish $project -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true -o $out
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
Write-Host "Executable: $out/HDRP_Mask_Map_Builder.exe"
