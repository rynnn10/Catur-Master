<#
.SYNOPSIS
  Kirim pembaruan: selalu di-push (GitHub merilis, aplikasi di HP lain menawarkan update).
  HP yang tercolok USB juga langsung dipasangi.
.EXAMPLE
  git commit -am "fix: suara"; .\rilis.ps1
#>
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot
function Assert-Ok($Langkah) { if ($LASTEXITCODE -ne 0) { throw "$Langkah gagal" } }

if (git status --porcelain) { throw "Masih ada perubahan belum di-commit. Commit dulu, lalu jalankan lagi." }

$hp = @() # emulator tidak dihitung
if (Get-Command adb -ErrorAction SilentlyContinue) {
    $hp = @(adb devices | Select-String "\sdevice$" | ForEach-Object { ($_ -split "\s+")[0] } | Where-Object { $_ -notlike "emulator-*" })
}
if ($hp) {
    $ErrorActionPreference = "Continue" # javac menulis catatan ke stderr
    & (Join-Path $env:ProgramFiles "Git\bin\bash.exe") build-apk.sh
    $ErrorActionPreference = "Stop"
    Assert-Ok "build dan pasang" # gagal di sini = tidak di-push
    Write-Host "Terpasang lewat USB di $($hp -join ', ')" -ForegroundColor Green
}
git push
Assert-Ok "git push"
Write-Host "Di-push. Rilis dibuat otomatis: https://github.com/rynnn10/Catur-Master/actions" -ForegroundColor Green
