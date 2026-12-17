# Autoriser la Ruche (les agents de PC-NVIDIA) à LIRE Job Hunter.
# Le fondateur tape son PIN une fois ici. Job Hunter donne alors un jeton d'appareil (comme quand un téléphone
# tape le PIN), et ce jeton est copié sur PC-NVIDIA à côté de l'outil de lecture des agents (kit-lab\jobhunter_lire.py).
# Les agents pourront lire les pages ; aucune candidature ne pourra partir sans ton PIN, qu'ils ne connaissent pas.
# Pour retirer l'accès : supprimer C:\Users\AI\kit-lab\jobhunter.cookie sur PC-NVIDIA.
$ErrorActionPreference = 'Stop'
Write-Host ""
Write-Host "  Autoriser la Ruche à lire Job Hunter" -ForegroundColor Cyan
Write-Host "  Les agents pourront voir les pages de Job Hunter (offres, candidatures, profil)."
Write-Host "  Ils ne pourront rien envoyer : chaque envoi demande toujours ton PIN."
Write-Host ""
$s = Read-Host "  Ton PIN de Job Hunter" -AsSecureString
$pin = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($s))
try {
    $r = Invoke-WebRequest -Uri 'http://127.0.0.1:8000/appareil' -Method Post -Body @{ pin = $pin } `
        -MaximumRedirection 0 -SkipHttpErrorCheck -UseBasicParsing -TimeoutSec 20
} catch {
    Write-Host "  Job Hunter ne répond pas sur ce PC. Lance-le (raccourci Job Hunter) puis recommence." -ForegroundColor Red
    Read-Host "  Entrée pour fermer"; exit 1
}
$pin = $null
$cookie = ($r.Headers['Set-Cookie'] | Out-String)
if ($cookie -notmatch 'jh_appareil=([^;\s]+)') {
    $lieu = [uri]::UnescapeDataString((($r.Headers['Location'] | Out-String) -replace '.*erreur=', '').Trim())
    Write-Host "  Refusé par Job Hunter : $lieu" -ForegroundColor Red
    Read-Host "  Entrée pour fermer"; exit 1
}
$jeton = $Matches[1]
$tmp = Join-Path $env:TEMP ("jh-" + [guid]::NewGuid().ToString('N') + ".txt")
try {
    [IO.File]::WriteAllText($tmp, $jeton)
    scp -q $tmp 'pc-nvidia:C:/Users/AI/kit-lab/jobhunter.cookie' 2>$null
    if ($LASTEXITCODE -ne 0) { throw "copie vers PC-NVIDIA impossible" }
} finally {
    Remove-Item $tmp -Force -ErrorAction SilentlyContinue
}
$essai = ssh pc-nvidia 'py C:\Users\AI\kit-lab\jobhunter_lire.py / 2>&1 | Select-Object -First 3' 2>$null
Write-Host ""
Write-Host "  C'est fait : la Ruche peut lire Job Hunter." -ForegroundColor Green
Write-Host "  Essai depuis PC-NVIDIA :" ; $essai | ForEach-Object { Write-Host "    $_" }
Write-Host ""
Read-Host "  Entrée pour fermer"
