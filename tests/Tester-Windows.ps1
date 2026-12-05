param([string]$BuildAttendu, [switch]$ScriptsSeulement, [string]$ProjectRoot = (Split-Path -Parent $PSScriptRoot))

$ErrorActionPreference = 'Stop'
$racine = (Resolve-Path -LiteralPath $ProjectRoot).Path
$principal = Join-Path $racine 'scripts/LuKZyR-Optimisation.ps1'
if (-not $BuildAttendu) {
  $correspondance = Select-String -LiteralPath $principal -Pattern '^\$VersionInterne\s*=\s*"([^"]+)"' | Select-Object -First 1
  if (-not $correspondance) { throw 'Build introuvable dans le script principal.' }
  $BuildAttendu = $correspondance.Matches[0].Groups[1].Value
}
foreach ($repertoire in @((Join-Path $racine 'scripts'), $PSScriptRoot)) {
  foreach ($fichier in Get-ChildItem -LiteralPath $repertoire -Filter '*.ps1' -File) {
    $erreurs = $null
    [void][Management.Automation.Language.Parser]::ParseFile($fichier.FullName, [ref]$null, [ref]$erreurs)
    if ($erreurs) { throw ($erreurs -join "`n") }
  }
}
Write-Host 'PASS syntaxe des scripts distribués et des tests'
& (Join-Path $PSScriptRoot 'Tester-MisesAJour.ps1') -ProjectRoot $racine -BuildAttendu $BuildAttendu
& (Join-Path $PSScriptRoot 'Tester-TelechargementMaj.ps1') -ProjectRoot $racine
& (Join-Path $PSScriptRoot 'Tester-Restauration.ps1') -ProjectRoot $racine -BuildAttendu $BuildAttendu
& (Join-Path $PSScriptRoot 'Tester-ApercuReglages.ps1') -ProjectRoot $racine
& (Join-Path $PSScriptRoot 'Tester-NettoyageTemp.ps1') -ProjectRoot $racine
if ($ScriptsSeulement) { return }
if ($env:OS -ne 'Windows_NT') { throw 'Les tests graphiques requièrent Windows.' }

$ps = Join-Path $env:SystemRoot 'System32/WindowsPowerShell/v1.0/powershell.exe'
$dossier = Join-Path ([IO.Path]::GetTempPath()) ('lukzyr-verification-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($dossier)
$contenu = @{}
foreach ($nom in 'ProgramData', 'LOCALAPPDATA', 'LK_TEST', 'LK_SIMU_RAPIDE', 'LK_CHARGEMENT_PS', 'LK_SPLASH_READY', 'LK_SPLASH_POSITION', 'LK_SPLASH_DEBUT') {
  $contenu[$nom] = [Environment]::GetEnvironmentVariable($nom, 'Process')
}
try {
  $env:ProgramData = Join-Path $dossier 'donnees'
  $env:LOCALAPPDATA = Join-Path $dossier 'profil'
  foreach ($variable in $contenu.Keys | Where-Object { $_ -like 'LK_*' }) {
    [Environment]::SetEnvironmentVariable($variable, $null, 'Process')
  }
  & (Join-Path $PSScriptRoot 'Tester-Chargement.ps1') -ProjectRoot $racine
  & (Join-Path $PSScriptRoot 'Tester-Animations.ps1') -ProjectRoot $racine
  $sortie = Join-Path $dossier 'interface.txt'
  $erreur = Join-Path $dossier 'erreurs.txt'
  $processus = Start-Process -FilePath $ps -ArgumentList "-NoProfile -NonInteractive -STA -ExecutionPolicy Bypass -File `"$principal`" -VerifierInterface -DossierTests `"$PSScriptRoot`"" -PassThru -RedirectStandardOutput $sortie -RedirectStandardError $erreur
  try {
    [void]$processus.Handle
    if (-not $processus.WaitForExit(90000)) {
      $processus.Kill()
      [void]$processus.WaitForExit(5000)
      throw 'Test de la fenêtre interrompu après 90 secondes.'
    }
    $texte = Get-Content -LiteralPath $sortie -Raw -Encoding UTF8
    if ($texte) { Write-Host $texte }
    if ($processus.ExitCode -ne 0 -or $texte -notmatch 'PASS interface Windows') {
      $detail = Get-Content -LiteralPath $erreur -Raw -Encoding UTF8
      $journaux = @(Get-ChildItem -LiteralPath $env:ProgramData -Filter '*.txt' -Recurse -ErrorAction SilentlyContinue)
      foreach ($journal in $journaux) { Write-Host (Get-Content -LiteralPath $journal.FullName -Tail 15) }
      throw "Le test de la fenêtre a échoué (code $($processus.ExitCode)). $detail"
    }
  } finally { $processus.Dispose() }

  $identite = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
  if ($identite.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    & (Join-Path $PSScriptRoot 'Tester-Lanceur.ps1') -ProjectRoot $racine -DossierTemporaire $dossier
  } else {
    $message = 'Le test du lanceur EXE requiert une console ouverte en administrateur.'
    Write-Host $message
    if ($env:GITHUB_ACTIONS -eq 'true') { Write-Host "::notice title=Lanceur EXE non testé::$message" }
  }
} finally {
  foreach ($nom in $contenu.Keys) { [Environment]::SetEnvironmentVariable($nom, $contenu[$nom], 'Process') }
  Remove-Item -LiteralPath $dossier -Recurse -Force -ErrorAction SilentlyContinue
}
