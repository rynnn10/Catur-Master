<#
.SYNOPSIS
  Kirim pembaruan: tes + build APK Godot, pasang ke HP yang tercolok USB, push, lalu terbitkan
  rilis GitHub (aplikasi di HP lain menampilkan popup update). Dijalankan dari laptop ini.
.EXAMPLE
  git commit -am "fix: suara"; .\rilis.ps1
#>
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot
function Assert-Ok($Langkah) { if ($LASTEXITCODE -ne 0) { throw "$Langkah gagal" } }

if (git status --porcelain) { throw "Masih ada perubahan belum di-commit. Commit dulu, lalu jalankan lagi." }
gh auth status 2>$null | Out-Null
Assert-Ok "login gh"

$ErrorActionPreference = "Continue" # Godot menulis peringatan ke stderr
& (Join-Path $env:ProgramFiles "Git\bin\bash.exe") godot/bangun.sh
$ErrorActionPreference = "Stop"
Assert-Ok "tes dan build" # gagal di sini = tidak di-push

if (Get-Command adb -ErrorAction SilentlyContinue) {
    # emulator tidak dihitung
    foreach ($hp in @(adb devices | Select-String "\sdevice$" | ForEach-Object { ($_ -split "\s+")[0] } | Where-Object { $_ -notlike "emulator-*" })) {
        adb -s $hp install -r godot/build/CaturMaster.apk
        Assert-Ok "pasang ke $hp"
        adb -s $hp shell monkey -p com.riyan.caturmaster -c android.intent.category.LAUNCHER 1 | Out-Null
    }
}

git push
Assert-Ok "git push"

$v = (Get-Content godot/build/versi.txt -Raw).Trim()
if (@(gh release list -L 100 --json tagName -q ".[].tagName") -contains "v$v") {
    Write-Host "v$v sudah pernah dirilis; tidak ada perubahan aplikasi." -ForegroundColor Yellow
    return
}
# CaturMaster.apk (nama tetap) dipakai kode QR: .../releases/latest/download/CaturMaster.apk
Copy-Item godot/build/CaturMaster.apk "godot/build/CaturMaster-v$v.apk" -Force
gh release create "v$v" "godot/build/CaturMaster-v$v.apk" godot/build/CaturMaster.apk godot/build/catatan.txt godot/build/riwayat.txt --title "Catur Master $v" --notes-file godot/build/catatan.txt --target (git rev-parse HEAD) --latest
Assert-Ok "terbitkan rilis"
