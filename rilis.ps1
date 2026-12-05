<#
.SYNOPSIS
  Rilis sekali jalan: naikkan versi, catat riwayat, build APK, terbitkan di GitHub Releases.
  Ada HP tersambung USB (adb): APK hanya dipasang ke HP itu, tidak diunggah.
  Tidak ada HP, atau pakai -KeRilis: diunggah, lalu aplikasi di semua HP menawarkan update.
  Butuh `gh auth login` sekali.
.EXAMPLE
  .\rilis.ps1 patch "perbaiki suara" -KeRilis
.EXAMPLE
  .\rilis.ps1 minor "mode baru" -TanpaUnggah
#>
param(
    [Parameter(Mandatory)][ValidateSet("patch", "minor", "major")][string]$Tingkat,
    [Parameter(Mandatory)][string]$Catatan,
    [switch]$TanpaUnggah,
    [switch]$KeRilis
)
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot
$repo = "rynnn10/Catur-Master"
$utf8 = New-Object Text.UTF8Encoding $false

function Assert-Ok($Langkah) { if ($LASTEXITCODE -ne 0) { throw "$Langkah gagal" } }

$hp = @() # semua HP yang tercolok USB; emulator tidak dihitung
if (-not $TanpaUnggah -and -not $KeRilis -and (Get-Command adb -ErrorAction SilentlyContinue)) {
    $hp = @(adb devices | Select-String "\sdevice$" | ForEach-Object { ($_ -split "\s+")[0] } | Where-Object { $_ -notlike "emulator-*" })
}
if (-not $TanpaUnggah -and -not $hp) {
    gh auth status *> $null
    Assert-Ok "cek login (jalankan: gh auth login)"
}
if (-not (Test-Path "android\catur.keystore")) { Write-Warning "android\catur.keystore tidak ada. Kalau sudah pernah rilis, pulihkan cadangannya dulu." }

# versi: naikkan versionName + versionCode di manifest
$manifest = Join-Path $PSScriptRoot "android\AndroidManifest.xml"
$riwayat = Join-Path $PSScriptRoot "android\res\raw\riwayat.txt"
$lama = [IO.File]::ReadAllText($manifest)
$riwayatLama = [IO.File]::ReadAllText($riwayat)
$kode = [int][regex]::Match($lama, 'versionCode="(\d+)"').Groups[1].Value + 1
$a, $b, $c = (([regex]::Match($lama, 'versionName="([\d.]+)"').Groups[1].Value + ".0.0").Split(".") | Select-Object -First 3) | ForEach-Object { [int]$_ }
if ($Tingkat -eq "major") { $a++; $b = 0; $c = 0 } elseif ($Tingkat -eq "minor") { $b++; $c = 0 } else { $c++ }
$versi = "$a.$b.$c"

try {
    $baru = $lama -replace 'versionCode="\d+"', "versionCode=`"$kode`"" -replace 'versionName="[\d.]+"', "versionName=`"$versi`""
    [IO.File]::WriteAllText($manifest, $baru, $utf8)
    $entri = "## $versi ($(Get-Date -Format yyyy-MM-dd))`n" + [char]0x2022 + " $Catatan`n`n"
    [IO.File]::WriteAllText($riwayat, $entri + $riwayatLama, $utf8)

    $bash = Join-Path $env:ProgramFiles "Git\bin\bash.exe"
    $env:NO_INSTALL = "1"
    $ErrorActionPreference = "Continue" # javac menulis catatan ke stderr
    & $bash build-apk.sh
    $ErrorActionPreference = "Stop"
    Assert-Ok "build"
    New-Item -ItemType Directory -Force rilis | Out-Null
    $apk = "rilis\CaturMaster-v$versi.apk"
    Copy-Item CaturMaster.apk $apk -Force

    if ($TanpaUnggah) { Write-Host "APK siap: $apk (belum diunggah)"; return }
    if ($hp) {
        foreach ($serial in $hp) {
            adb -s $serial install -r $apk
            Assert-Ok "pasang lewat USB ke $serial"
        }
        Write-Host "Terpasang lewat USB di $($hp -join ', ') (versi $versi). Tidak diunggah." -ForegroundColor Green
        return
    }
    gh release create "v$versi" $apk --repo $repo --title "Catur Master $versi" --notes $Catatan
    Assert-Ok "unggah rilis"
    Write-Host "Terbit: https://github.com/$repo/releases/tag/v$versi" -ForegroundColor Green
} catch {
    [IO.File]::WriteAllText($manifest, $lama, $utf8) # gagal: versi dikembalikan
    [IO.File]::WriteAllText($riwayat, $riwayatLama, $utf8)
    throw
} finally {
    $env:NO_INSTALL = $null
}
