param([Parameter(Mandatory)][string]$ProjectRoot, [Parameter(Mandatory)][string]$BuildAttendu)

$ErrorActionPreference = 'Stop'
$principal = Join-Path $ProjectRoot 'scripts/LuKZyR-Optimisation.ps1'
$arbre = [Management.Automation.Language.Parser]::ParseFile($principal, [ref]$null, [ref]$null)
foreach ($nom in '$VersionApp', '$VersionBeta', '$VersionInterne', '$UrlMiseAJourDefaut', '$UrlReleasesDefaut', '$codeReseauMaj') {
  $affectation = $arbre.Find({
    param($n)
    $n -is [Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -eq $nom
  }, $true)
  if (-not $affectation) { throw "Affectation de mise à jour introuvable : $nom" }
  . ([scriptblock]::Create($affectation.Extent.Text))
}
foreach ($nom in 'Url-Https', 'Verifier-MiseAJour') {
  $fonction = $arbre.Find({
    param($n)
    $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $nom
  }, $true)
  if (-not $fonction) { throw "Fonction de mise à jour introuvable : $nom" }
  . ([scriptblock]::Create($fonction.Extent.Text))
}
if ($VersionApp -ne '0.2' -or -not $VersionBeta -or $VersionInterne -ne $BuildAttendu) {
  throw "Version attendue : v0.2 bêta build $BuildAttendu."
}

function Url-MiseAJour { $script:urlSimulee }
function Maj-AffichageMaj {}
function Lancer-Arriere($bloc, $arguments) {
  # Ne remplace que la lecture HTTPS. Le code réel vérifie et compare les réponses.
  $source = $bloc.ToString()
  $routine = [Management.Automation.Language.Parser]::ParseInput($source, [ref]$null, [ref]$null)
  $lecture = $routine.Find({
    param($n)
    $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Lire-Https'
  }, $true)
  if (-not $lecture) { throw 'La lecture réseau ne peut pas être simulée.' }
  $lectureSimulee = @'
function Lire-Https($url, $accept) {
  [void]$script:requetes.Add($url)
  if (-not $script:reponses.ContainsKey($url)) { throw 'Réseau indisponible (simulation).' }
  $script:reponses[$url]
}
'@
  $source = $source.Substring(0, $lecture.Extent.StartOffset) + $lectureSimulee + $source.Substring($lecture.Extent.EndOffset)
  $etat = $etatMaj
  & ([scriptblock]::Create($source)) @arguments
}
function Test-Manifeste($nom, $local, $build, [bool]$beta, $manifeste, $attendu, $origine = 'version.json', $repli = $null) {
  $script:VersionApp = $local
  $script:VersionInterne = $build
  $script:VersionBeta = $beta
  $script:urlSimulee = $UrlMiseAJourDefaut
  $script:etatMaj = @{ Statut = ""; Version = ""; Build = ""; Source = ""; Url = ""; Notes = ""; Erreur = ""; Sha256 = "" }
  $script:requetes = [Collections.Generic.List[string]]::new()
  $script:reponses = @{}
  if ($manifeste) { $script:reponses[$UrlMiseAJourDefaut] = ($manifeste | ConvertTo-Json -Compress) }
  if ($repli) { $script:reponses[$UrlReleasesDefaut] = ($repli | ConvertTo-Json -Depth 6 -Compress) }
  Verifier-MiseAJour
  if ($etatMaj.Statut -ne $attendu -or ($origine -and $etatMaj.Source -ne $origine) -or -not $requetes.Count) {
    throw "${nom} : état attendu $attendu ($origine), obtenu $($etatMaj.Statut) ($($etatMaj.Source)). $($etatMaj.Erreur)"
  }
}

$zip = 'https://example.invalid/LuKZyR.zip'
$sha = 'a' * 64
$stable = @{ version = 'v0.2'; build = $BuildAttendu; url = $zip; sha256 = $sha }
$beta = @{ version = 'v0.2 bêta'; build = $BuildAttendu; url = $zip; sha256 = $sha }
Test-Manifeste 'Migration de la v0.1' '0.1' '5.17' $true $beta 'dispo'
if ($etatMaj.Url -ne $zip -or $etatMaj.Sha256 -cne $sha -or $etatMaj.Build -ne $BuildAttendu) {
  throw 'Le manifeste valide ne transmet pas son URL, son empreinte et son build.'
}
Test-Manifeste 'Build identique' '0.2' $BuildAttendu $true $beta 'ajour'
Test-Manifeste 'Build inférieur' '0.2' '999.0' $true $beta 'ajour'
Test-Manifeste 'Version finale déjà installée' '0.2' '6.5' $false $beta 'ajour'
Test-Manifeste 'Version finale succédant à une bêta' '0.2' $BuildAttendu $true $stable 'dispo'
Test-Manifeste 'Somme de contrôle invalide' '0.1' '5.17' $true (@{ version = $beta.version; build = $BuildAttendu; url = $zip; sha256 = 'illisible' }) 'erreur' $null
$http = @{ version = $beta.version; build = $BuildAttendu; url = 'http://example.invalid/LuKZyR.zip'; sha256 = $sha }
Test-Manifeste 'Adresse HTTP refusée' '0.1' '5.17' $true $http 'erreur' $null
$repli = @{ name = 'LuKZyR Optimisation v0.2 bêta'; tag_name = 'opti'; draft = $false; assets = @(@{ name = 'LuKZyR.zip'; browser_download_url = $zip }) }
Test-Manifeste 'Manifeste absent, version GitHub disponible' '0.1' '5.17' $true $null 'dispo' 'releases' $repli
if ($etatMaj.Url -ne $zip) { throw 'La version GitHub de secours ne transmet pas son ZIP.' }
Write-Host 'PASS migration, ordre des builds, HTTPS, empreinte et repli de mise à jour'
