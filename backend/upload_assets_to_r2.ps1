# Upload seluruh file MP3 dari assets/audio/ ke Cloudflare R2 bucket `audico-soundpacks`
# Menjalankan dari folder C:\Project\AudiCo\backend:
#   powershell -ExecutionPolicy Bypass -File .\upload_assets_to_r2.ps1

$ErrorActionPreference = "Stop"
$Bucket = "audico-soundpacks"
$ProjectRoot = (Resolve-Path "$PSScriptRoot\..").Path
$AudioRoot = Join-Path $ProjectRoot "assets\audio"

$Files = Get-ChildItem -Path $AudioRoot -Recurse -Filter "*.mp3"
$Total = $Files.Count
$Index = 0

Write-Host "Mengunggah $Total file MP3 ke Cloudflare R2 bucket '$Bucket'..." -ForegroundColor Cyan

foreach ($f in $Files) {
    $Index++
    $RelPath = $f.FullName.Substring($ProjectRoot.Length + 1).Replace("\", "/")
    Write-Host "[$Index/$Total] $RelPath" -ForegroundColor Yellow
    npx --yes wrangler r2 object put "$Bucket/$RelPath" --file "$($f.FullName)" --content-type "audio/mpeg" --remote
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Gagal mengunggah $RelPath" -ForegroundColor Red
        exit $LASTEXITCODE
    }
}

Write-Host "`nSelesai! Seluruh $Total file MP3 sudah tersedia di Cloudflare R2 ($Bucket)." -ForegroundColor Green
