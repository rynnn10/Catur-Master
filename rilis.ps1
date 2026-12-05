<#
.SYNOPSIS
  Kirim pembaruan. Ada HP tercolok USB: dibangun lalu langsung dipasang ke HP.
  Tidak ada: di-push, GitHub Actions membangun dan merilis, aplikasi di HP menawarkan update.
.EXAMPLE
  git commit -am "fix: suara"; .\rilis.ps1
#>
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot
function Assert-Ok($Langkah) { if ($LASTEXITCODE -ne 0) { throw "$Langkah gagal" } }

$hp = @() # emulator tidak dihitung
if (Get-Command adb -ErrorAction SilentlyContinue) {
    $hp = @(adb devices | Select-String "\sdevice$" | ForEach-Object { ($_ -split "\s+")[0] } | Where-Object { $_ -notlike "emulator-*" })
}
if ($hp) {
    $ErrorActionPreference = "Continue" # javac menulis catatan ke stderr
    & (Join-Path $env:ProgramFiles "Git\bin\bash.exe") build-apk.sh
    Assert-Ok "build dan pasang"
    Write-Host "Terpasang lewat USB di $($hp -join ', ')" -ForegroundColor Green
} else {
    if (git status --porcelain) { throw "Masih ada perubahan belum di-commit. Commit dulu, lalu jalankan lagi." }
    git push
    Assert-Ok "git push"
    Write-Host "Di-push. Rilis dibuat otomatis: https://github.com/rynnn10/Catur-Master/actions" -ForegroundColor Green
}
