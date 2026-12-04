param([Parameter(Mandatory)][string]$ProjectRoot, [Parameter(Mandatory)][string]$DossierTemporaire)

$ErrorActionPreference = 'Stop'
# Reproduit les chemins non ASCII et les espaces du dossier Téléchargements.
$copie = Join-Path $DossierTemporaire ('Copie de vérification ' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($copie)
foreach ($nom in 'assets', 'scripts', 'guides', 'tests', 'LuKZyR Optimisation.exe') {
  Copy-Item -LiteralPath (Join-Path $ProjectRoot $nom) -Destination $copie -Recurse
}
$entree = Join-Path $copie 'scripts/LuKZyR-Optimisation.ps1'
Move-Item -LiteralPath $entree -Destination (Join-Path $copie 'scripts/LuKZyR-Interface-Test.ps1')
# Ce script remplace l'entrée du lanceur dans la copie temporaire. L'application
# reste le script original du ZIP. Les deux événements restent ouverts jusqu'au
# retour de l'interface pour constater le relais, même si le lanceur est sorti.
$relais = @'
$ErrorActionPreference = 'Stop'
$base = Split-Path -Parent $PSScriptRoot
$statut = Join-Path $base 'verification-exe.json'
$rapport = [ordered]@{ Code = 255; PremierDessin = $false; FenetrePrete = $false; Erreur = '' }
[IO.File]::WriteAllText((Join-Path $base 'pid-interface.txt'), [string]$PID)
$avant = $null
$pret = $null
try {
  if ($env:LK_SPLASH_READY -notmatch '^[0-9a-f]{32}$') { throw 'Identifiant de relais absent.' }
  $avant = [Threading.EventWaitHandle]::OpenExisting("Local\LuKZyR-Chargement-$env:LK_SPLASH_READY")
  $pret = [Threading.EventWaitHandle]::OpenExisting("Local\LuKZyR-Pret-$env:LK_SPLASH_READY")
  if ($avant.WaitOne(0) -or $pret.WaitOne(0)) { throw "Le relais est signalé avant le démarrage de l'interface." }
  $global:LASTEXITCODE = 255
  & (Join-Path $PSScriptRoot 'LuKZyR-Interface-Test.ps1') -VerifierInterface
  $rapport.Code = $LASTEXITCODE
  $rapport.PremierDessin = $avant.WaitOne(0)
  $rapport.FenetrePrete = $pret.WaitOne(0)
} catch {
  $rapport.Erreur = $_.Exception.Message
} finally {
  if ($avant) { $avant.Dispose() }
  if ($pret) { $pret.Dispose() }
  [IO.File]::WriteAllText("$statut.tmp", ($rapport | ConvertTo-Json -Compress), [Text.UTF8Encoding]::new($false))
  [IO.File]::Move("$statut.tmp", $statut)
}
exit $rapport.Code
'@
[IO.File]::WriteAllText($entree, $relais, [Text.UTF8Encoding]::new($true))

function Tester-Natif($contexte) {
  $statut = Join-Path $copie 'verification-exe.json'
  $pidEnfant = Join-Path $copie 'pid-interface.txt'
  $info = [Diagnostics.ProcessStartInfo]::new((Join-Path $copie 'LuKZyR Optimisation.exe'))
  $info.WorkingDirectory = $copie
  $info.UseShellExecute = $false
  $info.EnvironmentVariables['ProgramData'] = Join-Path $DossierTemporaire "natif-$contexte"
  $lanceur = [Diagnostics.Process]::Start($info)
  $debut = $lanceur.StartTime
  $interface = $null
  $chrono = [Diagnostics.Stopwatch]::StartNew()
  try {
    while ($chrono.Elapsed.TotalSeconds -lt 90) {
      if (-not $interface -and [IO.File]::Exists($pidEnfant)) {
        $pidTexte = [IO.File]::ReadAllText($pidEnfant)
        if ($pidTexte -match '^\d+$') {
          try {
            $candidat = [Diagnostics.Process]::GetProcessById([int]$pidTexte)
            if ($candidat.ProcessName -eq 'powershell' -and $candidat.StartTime -ge $debut) {
              [void]$candidat.Handle
              $interface = $candidat
            } else { $candidat.Dispose() }
          } catch [ArgumentException] {}
            catch [InvalidOperationException] {}
        }
      }
      if ([IO.File]::Exists($statut) -and $lanceur.HasExited) { break }
      Start-Sleep -Milliseconds 150
    }
    if (-not [IO.File]::Exists($statut) -or -not $lanceur.HasExited) {
      throw "Le lanceur Windows ($contexte) n'a pas fini en 90 secondes."
    }
    $rapport = [IO.File]::ReadAllText($statut, [Text.Encoding]::UTF8) | ConvertFrom-Json
    if ($lanceur.ExitCode -ne 0 -or $rapport.Code -ne 0 -or -not $rapport.PremierDessin -or -not $rapport.FenetrePrete -or $rapport.Erreur) {
      throw "Relais du lanceur incorrect ($contexte), code $($lanceur.ExitCode) : $($rapport | ConvertTo-Json -Compress)"
    }
    $message = "PASS lanceur Windows ($contexte), signaux de premier rendu et de fenêtre prête"
    Write-Host $message
    if ($env:GITHUB_ACTIONS -eq 'true') { Write-Host "::notice title=Validation du lanceur Windows::$message" }
  } finally {
    if ($interface) {
      if (-not $interface.WaitForExit(5000)) { $interface.Kill(); [void]$interface.WaitForExit(5000) }
      $interface.Dispose()
    }
    if (-not $lanceur.HasExited) { $lanceur.Kill(); [void]$lanceur.WaitForExit(5000) }
    $lanceur.Dispose()
    foreach ($fichier in $statut, $pidEnfant) {
      if ([IO.File]::Exists($fichier)) { [IO.File]::Delete($fichier) }
    }
  }
}
Tester-Natif 'dll'
# Le comportement de secours est testé face à une DLL réellement manquante.
[IO.File]::Delete((Join-Path $copie 'scripts/LkChargement.dll'))
Tester-Natif 'secours'
