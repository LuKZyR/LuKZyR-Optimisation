param([Parameter(Mandatory)][string]$ProjectRoot, [Parameter(Mandatory)][string]$BuildAttendu)
$ErrorActionPreference = 'Stop'
function Assert-Ok([bool]$condition, [string]$message) { if (-not $condition) { throw $message } }
function Lire-Ast($nom) {
  [Management.Automation.Language.Parser]::ParseFile((Join-Path $ProjectRoot "scripts/$nom"), [ref]$null, [ref]$null)
}
function Lire-Affectation($ast, $nom) {
  $ast.Find({ param($n) $n -is [Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -eq $nom }, $true)
}
$app = Lire-Ast 'LuKZyR-Optimisation.ps1'
$optim = Lire-Ast 'Optimisation-PC.ps1'
foreach ($nom in '$optims','$profils','$VersionApp','$VersionInterne') { . ([scriptblock]::Create((Lire-Affectation $app $nom).Extent.Text)) }
foreach ($nom in '$reglages','$optionnels') { . ([scriptblock]::Create((Lire-Affectation $optim $nom).Extent.Text)) }
Assert-Ok ($VersionApp -eq '0.2' -and $VersionInterne -eq $BuildAttendu) 'Numéro de version incorrect.'

$tests = @{
  AnimationsFenetre = @('HKCU\Control Panel\Desktop\WindowMetrics|MinAnimate', 'REG_SZ', @{ Existe=$true; Type='String'; Valeur='1' })
  AnimationsBarre = @('HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced|TaskbarAnimations', 'REG_DWORD', @{ Existe=$false })
  ExplorateurRecents = @('HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer|ShowRecent', 'REG_DWORD', @{ Existe=$true; Type='DWord'; Valeur=1 })
  ExplorateurFrequents = @('HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer|ShowFrequent', 'REG_DWORD', @{ Existe=$false })
}
$dir = Join-Path ([IO.Path]::GetTempPath()) ('lukzyr-restauration-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($dir)
$ancienProgramData = $env:ProgramData
$env:ProgramData = $dir
try {
  . (Join-Path $ProjectRoot 'scripts/Sauvegarde-Reglages.ps1')
  $ErrorActionPreference = 'Stop'
  $script:registre = @{}
  function Lire-ValeurReg($id) { $script:registre[$id] }
  function Ecrire-ValeurReg($id, $etat) {
    if ($id -eq $script:refusRestauration) { throw "Échec de restauration simulé pour $id." }
    $script:registre[$id] = $etat
  }
  function Etape {}
  function Ok($m) { "SUCCÈS $m" }
  function reg {
    $id = $args[1] + '|' + $args[3]
    $script:commandes.Add("$id,$($args[5]),$($args[7])")
    if ($script:refus) { $script:echecs++; return }
    $script:registre[$id] = @{ Existe=$true; Type=if ($args[5] -eq 'REG_DWORD') { 'DWord' } else { 'String' }; Valeur=if ($args[5] -eq 'REG_DWORD') { [int]$args[7] } else { [string]$args[7] } }
  }
  $bloc = Lire-Sauvegarde
  foreach ($nom in $tests.Keys) {
    $id, $type, $avant = $tests[$nom]
    $ligne = $optims | Where-Object { $_[0] -eq $nom }
    $categorie = if ($nom -like 'Explorateur*') { 'explorateur' } else { 'perf' }
    Assert-Ok ($ligne[3] -eq $false -and $ligne[4] -eq 's' -and $ligne[5] -eq $categorie) "Mauvaise présentation par défaut de $nom."
    Assert-Ok ($reglages -contains $nom -and $optionnels -contains $nom) "$nom est absent du mode console ou peut s'activer par défaut."
    foreach ($profil in $profils.Values) { Assert-Ok ($profil.On -notcontains "optim:$nom") "$nom est coché dans un profil." }
    $sauvId = $script:CatalogueReglages["optim:$nom"].Registre
    Assert-Ok ($sauvId.Count -eq 1 -and $sauvId[0] -ceq $id) "Mauvaise clé enregistrée pour $nom."
    $script:registre[$id] = $avant
    [void](Retenir-Registre $sauvId $bloc)
    $ifReg = $optim.Find({ param($n) $n -is [Management.Automation.Language.IfStatementAst] -and $n.Clauses[0].Item1.Extent.Text -eq ('$' + $nom) }, $true)
    Set-Variable $nom $true
    $script:commandes = [Collections.Generic.List[string]]::new()
    $script:echecs = 0; $script:refus = $false
    $sortie = & ([scriptblock]::Create($ifReg.Extent.Text))
    Assert-Ok ($commandes.Count -eq 1 -and $commandes[0] -eq "$id,$type,0" -and $sortie -match '^SUCCÈS') "Écriture inattendue de $nom."
    $script:refus = $true
    $sortie = & ([scriptblock]::Create($ifReg.Extent.Text))
    Assert-Ok ($script:echecs -eq 1 -and -not $sortie) "Un refus de $nom a été compté comme une réussite."
  }
  Ecrire-Sauvegarde $bloc
  $script:refusRestauration = $tests.AnimationsFenetre[0]
  $original = [IO.File]::ReadAllText($script:FichierSauvegarde)
  $partiel = Restaurer-Tout
  Assert-Ok ($partiel.Ko -eq 1) 'Le refus de restauration ne remonte pas.'
  Assert-Ok ((Test-Path -LiteralPath $script:FichierSauvegarde) -and [IO.File]::ReadAllText($script:FichierSauvegarde) -ceq $original) 'La sauvegarde a été perdue ou modifiée après un échec.'
  $script:refusRestauration = $null
  $bilan = Restaurer-Tout
  Assert-Ok ($bilan.Ko -eq 0 -and $bilan.Ok -eq $tests.Count) 'Échec de la restauration simulée.'
  foreach ($nom in $tests.Keys) {
    $id, $type, $avant = $tests[$nom]
    Assert-Ok (Etat-Identique $script:registre[$id] $avant) "Le type, la valeur ou l'absence d'origine de $nom est perdu."
  }
  Assert-Ok (-not (Test-Path -LiteralPath $script:FichierSauvegarde)) 'La sauvegarde active reste présente après la restauration.'
  Write-Host "PASS réglages indépendants, écritures simulées, refus et restauration du type ou de l'absence initiale"
} finally {
  $env:ProgramData = $ancienProgramData
  Remove-Item -LiteralPath $dir -Recurse -Force
}
