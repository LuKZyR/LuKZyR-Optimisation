param([string]$ProjectRoot = (Split-Path -Parent $PSScriptRoot))
$ErrorActionPreference = 'Stop'
$ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $ProjectRoot 'scripts/Optimisation-PC.ps1'), [ref]$null, [ref]$null)
$fixture = Join-Path ([IO.Path]::GetTempPath()) ('lukzyr-temp-' + [guid]::NewGuid().ToString('N'))
$ancienTemp = $env:TEMP
try {
  foreach ($nom in 'LocalApplicationData/Temp','Windows/Temp','Documents') {
    $rep = [IO.Directory]::CreateDirectory((Join-Path $fixture $nom))
    [IO.File]::WriteAllText((Join-Path $rep.FullName 'temoin.txt'), 'test')
  }
  $env:TEMP = Join-Path $fixture 'Documents'
  foreach ($nom in 'Dossier-Nettoyable','Dossiers-TemporairesWindows') {
    $fonction = $ast.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $nom }, $true)
    $source = $fonction.Extent.Text
    if ($nom -eq 'Dossiers-TemporairesWindows') {
      $api = '[Environment]::GetFolderPath([Environment+SpecialFolder]$nom)'
      if (-not $source.Contains($api)) { throw "La simulation des dossiers Windows doit être adaptée." }
      $source = $source.Replace($api,'(Join-Path $fixture $nom)')
    }
    . ([scriptblock]::Create($source))
  }
  $cibles = @(Dossiers-TemporairesWindows)
  if ($cibles.Count -ne 2 -or $cibles -contains $env:TEMP) { throw "Mauvaises cibles de nettoyage." }
  foreach ($chemin in $cibles) {
    if ($chemin -notin @(([IO.Path]::Combine($fixture,'Windows','Temp')),([IO.Path]::Combine($fixture,'LocalApplicationData','Temp')))) { throw "Chemin inattendu." }
  }
  $bloc = $ast.Find({ param($n) $n -is [Management.Automation.Language.IfStatementAst] -and $n.Clauses[0].Item1.Extent.Text -eq '$NettoyageTemp' -and $n.Clauses[0].Item2.Extent.Text.Contains('Vider-Dossier') }, $true)
  if (-not $bloc -or $bloc.Extent.Text -match '\$env:') { throw "Le nettoyage doit utiliser les dossiers vérifiés." }
  # Le bloc de nettoyage se mesure uniquement sur un lecteur Windows.
  if ($env:OS -eq 'Windows_NT') {
    function Etape($texte) {}
    function Ok($texte) {}
    function Echec($texte) { throw $texte }
    $NettoyageTemp = $true
    . ([scriptblock]::Create($bloc.Extent.Text))
    foreach ($chemin in $cibles) { if (Test-Path (Join-Path $chemin 'temoin.txt')) { throw "Fichier temporaire conservé." } }
  }
  if (-not (Test-Path (Join-Path $env:TEMP 'temoin.txt'))) { throw "Fichier personnel supprimé." }
  Write-Host "PASS dossiers temporaires autorisés, TEMP redirigé protégé"
} finally {
  $env:TEMP = $ancienTemp
  if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force }
}
