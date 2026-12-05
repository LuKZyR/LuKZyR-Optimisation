param([string]$ProjectRoot = (Split-Path -Parent $PSScriptRoot))
$ErrorActionPreference = 'Stop'
$ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $ProjectRoot 'scripts/LuKZyR-Optimisation.ps1'), [ref]$null, [ref]$null)
foreach ($nom in '$codeReseauMaj','$codeTelechargementMaj') {
  $definition = $ast.Find({ param($n) $n -is [Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -eq $nom }, $true)
  . ([scriptblock]::Create($definition.Extent.Text))
}
. $codeReseauMaj
$fixture = Join-Path ([IO.Path]::GetTempPath()) ('lukzyr-transfert-' + [guid]::NewGuid().ToString('N'))
$bureau = Join-Path $fixture 'Bureau'
try {
  [void][IO.Directory]::CreateDirectory($bureau)
  $rep = [IO.Directory]::CreateDirectory((Join-Path $fixture 'contenu'))
  [IO.File]::WriteAllText((Join-Path $rep.FullName 'exemple.txt'), 'Test')
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  $reference = Join-Path $fixture 'test.zip'
  [IO.Compression.ZipFile]::CreateFromDirectory($rep.FullName, $reference)
  $sha = (Get-FileHash -LiteralPath $reference -Algorithm SHA256).Hash
  $url = 'https://example.invalid/test.zip'
  $base = Join-Path $bureau 'test.zip'
  $etat = @{}; $script:lectures = 0; $script:scenario = 'coupure'
  function Recevoir-ZipMaj($url,$tmp) {
    $script:lectures++
    if ($script:scenario -eq 'coupure') { [IO.File]::WriteAllText($tmp,'incomplet'); throw 'connexion interrompue (simulation)' }
    if ($script:scenario -eq 'course') { [IO.File]::WriteAllText($base,'autre fichier') }
    if ($script:scenario -eq 'mauvais') { [IO.File]::WriteAllText($tmp,'pas un zip'); return }
    [IO.File]::Copy($reference,$tmp)
  }
  & $codeTelechargementMaj $url 'v0.2' $bureau $sha
  if ($etat.Statut -ne 'interrompu' -or -not $etat.Erreur -or @(Get-ChildItem -LiteralPath $bureau -Force).Count) { throw "Une coupure doit préserver le Bureau et permettre de réessayer." }
  $script:scenario = 'ok'
  & $codeTelechargementMaj $url 'v0.2' $bureau $sha
  if ($etat.Statut -ne 'telecharge' -or $etat.Fichier -ne $base -or $etat.Erreur) { throw "La reprise a échoué." }
  & $codeTelechargementMaj $url 'v0.2' $bureau $sha
  if ($script:lectures -ne 2 -or $etat.Fichier -ne $base) { throw "Le ZIP vérifié a été téléchargé deux fois." }
  Remove-Item -LiteralPath $base
  $script:scenario = 'course'
  & $codeTelechargementMaj $url 'v0.2' $bureau $sha
  $copie = Join-Path $bureau 'test (1).zip'
  if ($etat.Statut -ne 'telecharge' -or $etat.Fichier -ne $copie -or [IO.File]::ReadAllText($base) -ne 'autre fichier') { throw "Un fichier arrivé pendant le transfert a été écrasé." }
  $script:scenario = 'ok'
  & $codeTelechargementMaj $url 'v0.2' $bureau $sha
  if ($script:lectures -ne 3 -or $etat.Fichier -ne $copie) { throw "La copie numérotée valide doit être reconnue." }
  & $codeTelechargementMaj $url 'v0.2' $bureau ''
  if ($script:lectures -ne 4 -or $etat.Fichier -ne (Join-Path $bureau 'test (2).zip')) { throw "Une archive sans empreinte publiée doit rester distincte." }
  $script:scenario = 'mauvais'
  & $codeTelechargementMaj $url 'v0.2' $bureau ('0' * 64)
  if ($etat.Statut -ne 'interrompu' -or $etat.Erreur -notmatch 'SHA-256') { throw "Archive non conforme acceptée." }
  & $codeTelechargementMaj $url 'v0.2' $bureau ''
  if ($etat.Statut -ne 'interrompu' -or @(Get-ChildItem -LiteralPath $bureau -Filter '*.part').Count) { throw "ZIP illisible accepté ou fichier partiel oublié." }
  Write-Host "PASS coupure, réessai, réutilisation du ZIP, collision concurrente, empreinte et archive invalides"
} finally { if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force } }
