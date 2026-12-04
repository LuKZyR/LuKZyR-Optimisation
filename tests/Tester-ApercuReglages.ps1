param([string]$ProjectRoot = (Split-Path -Parent $PSScriptRoot))
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $ProjectRoot 'scripts/LuKZyR-Optimisation.ps1'), [ref]$null, [ref]$null)
foreach ($nom in 'Optimiser', 'Construire-Plan', 'Confirmer-Plan', 'Maj-EtatHibernation', 'Maj-TitreAccueil', 'Creer-LignesApercu', 'Avertissements-Apercu', 'Appliquer-Accueil', 'Appliquer-Selection') {
  $definition = $ast.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $nom }, $true)
  if (-not $definition) { throw "Fonction absente : $nom" }
  . ([scriptblock]::Create($definition.Extent.Text))
}
function T($texte) { $texte }
function Chemin-Winget { return $null }
function EtapeScript($nom, $fichier, $params) { @{ Nom = $nom; Fichier = $fichier; Args = $params } }
function Choisir-Profil($cle) { $script:choisi = $cle }
function Lancer-Plan($plan, [switch]$Ici, $Resume, $Titre) {
  $script:execution = @{ Plan = $plan; Resume = $Resume }
}
function Afficher-ApercuReglages($r, $titre) {
  $script:lignesApercu = @(Creer-LignesApercu $r.Actifs)
  $script:message = (@(Avertissements-Apercu $r) -join "`n")
  $script:titreApercu = $titre
  return $script:accepter
}
function Lire-Reg($chemin, $nom) {
  if ($script:reglagesLus -is [hashtable]) { return $script:reglagesLus[$nom] }
  $script:registre
}
$script:enCours = $false
$script:profilChoisi = $null
$script:langue = 'fr'
$portable = $false; $energieConnue = $true
$definitionProfils = $ast.Find({ param($n) $n -is [Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -eq '$profils' }, $true)
. ([scriptblock]::Create($definitionProfils.Extent.Text))
foreach ($profil in $profils.Values) {
  if ($profil.On -contains 'optim:VBS') { throw "Un profil désactive la protection de Windows." }
}
$cles = @('optim:ModeJeu','optim:Hibernation','optim:VBS','optim:PlanifGPU')
$toggles = @(
  @{ Checked = $false; Enabled = $true; Tag = @{ Cle = 'optim:ModeJeu'; Titre = 'Mode Jeu'; Badge = 's' } },
  @{ Checked = $false; Enabled = $false; Tag = @{ Cle = 'optim:Hibernation'; Titre = 'Hibernation'; ActionPlan = "Désactiver l'hibernation"; Badge = 's' } },
  @{ Checked = $false; Enabled = $true; Tag = @{ Cle = 'optim:VBS'; Titre = 'Désactiver VBS / intégrité de la mémoire'; Badge = 'a' } },
  @{ Checked = $true; Enabled = $true; Tag = @{ Cle = 'optim:PlanifGPU'; Titre = 'Planification GPU accélérée'; Badge = 's' } }
)
$script:choisi = $null; $script:execution = $null; $script:accepter = $false
Optimiser
if ($script:choisi -or $script:execution -or $toggles[0].Checked -or -not $toggles[3].Checked) { throw 'Annuler a changé les réglages ou lancé une opération.' }
if ($script:lignesApercu.Reglage -notcontains 'Mode Jeu' -or $script:message -match 'VBS' -or ($script:lignesApercu.Reglage -join ' ') -match 'Hibernation|VBS') { throw "Contenu ou avertissements de l’aperçu incorrects." }
if ($script:titreApercu -ne 'Profil : Gaming max' -or $script:lignesApercu.Count -ne 2) { throw "Le profil affiché ne correspond pas au plan." }
$vbs = @(Creer-LignesApercu @($toggles[2]))[0]
if ($vbs.Inchange -or $vbs.Avant -ne "État non vérifié" -or $vbs.Apres -ne "Demande de désactivation" -or -not $vbs.Attire) { throw "L’aperçu VBS laisse entendre que la protection est déjà désactivée." }
$script:accepter = $true
Optimiser
if ($script:choisi -ne 'gaming' -or $script:execution.Resume -notcontains 'Mode Jeu' -or $script:execution.Resume -contains 'Désactiver VBS / intégrité de la mémoire') { throw 'Le profil appliqué ne correspond pas à l’’aperçu.' }
if ($script:execution.Plan[0].Fichier -ne 'Point-Restauration.ps1' -or $script:execution.Plan[1].Fichier -ne 'Sauvegarde-Reglages.ps1') { throw 'Les protections ont changé.' }
$script:profilChoisi = 'gaming'; $script:choisi = $null; $script:execution = $null
Optimiser
if ($script:choisi -or $script:execution.Resume -notcontains 'Planification GPU accélérée' -or $script:execution.Resume -contains 'Mode Jeu') { throw 'Les choix manuels du profil ont été ignorés.' }
$toggles[1].Enabled = $true; $toggles[1].Checked = $true
$r = Construire-Plan $cles
if ($r.Liste -notcontains "Désactiver l'hibernation" -or $r.Plan[-1].Args -notmatch ' -Hibernation') { throw 'Hibernation : libellé et action incohérents.' }
$tip = [PSCustomObject]@{}; $tip | Add-Member ScriptMethod SetToolTip { param($el, $message) }
$script:lEtatHibernation = @{ Text = '' }
$swOpt = @{ 'optim:Hibernation' = @{ Checked = $true; AccessibleDescription = ''; Parent = @{ Tag = @{ Description = @{ Text = 'Une action' } } } } }
$script:registre = 1; Maj-EtatHibernation
if ($script:lEtatHibernation.Text -ne 'Windows : activée') { throw 'La case cochée masque l’’état activé de Windows.' }
$script:registre = 0; Maj-EtatHibernation
if ($script:lEtatHibernation.Text -ne 'Windows : désactivée') { throw 'L’’état désactivé de Windows est incorrect.' }
$script:registre = $null; Maj-EtatHibernation
if ($script:lEtatHibernation.Text -ne 'Windows : état inconnu') { throw 'Une lecture manquante est affichée comme certaine.' }
$script:reglagesLus = @{ HibernateEnabled = 0; HwSchMode = 2; AutoGameModeEnabled = 1; AllowAutoGameMode = 1; GameDVR_Enabled = 0; AppCaptureEnabled = 0 }
$testRows = @(Creer-LignesApercu $toggles)
$inch = @($testRows | Where-Object { $_.Inchange })
if (($inch.Reglage -join ',') -ne 'Mode Jeu,Hibernation,Planification GPU accélérée') { throw "L’onglet Inchangés doit contenir seulement les états confirmés." }
$gpu = @($testRows | Where-Object { $_.Reglage -match 'GPU' })[0]
if ($gpu.Groupe -ne "identique" -or $gpu.Avant -ne $gpu.Apres -or $gpu.Note -notmatch 'pris en charge') { throw "Une préférence GPU ne prouve pas sa mise en service." }
$script:reglagesLus = @{ AutoGameModeEnabled = 1 }
$modeJeu = @(Creer-LignesApercu @($toggles[0]))[0]
if ($modeJeu.Groupe -ne "inconnu" -or $modeJeu.Avant -ne "État inconnu") { throw "Une lecture incomplète ne peut pas rendre le réglage inchangé." }
$tagTemp = @{ Tag = @{ Cle = 'optim:NettoyageTemp'; Titre = 'Fichiers temporaires'; Badge = 'n' } }
$temp = @(Creer-LignesApercu @($tagTemp))[0]
$attn = @(Avertissements-Apercu @{ Actifs = @($tagTemp); Edge = $false; NonRev = @('Fichiers temporaires'); Risques = @() })
if ($temp.Inchange -or $temp.Apres -ne "Vider" -or $attn.Count -ne 1 -or $attn[0] -notmatch 'Tout annuler.*Fichiers temporaires') { throw "Le nettoyage n’est pas signalé correctement." }
Write-Host "PASS aperçu sans effet avant confirmation, comparaison réelle ou inconnue, filtres et avertissements"

$lEtat = [PSCustomObject]@{ Text = ''; Tag = $null; AccessibleName = ''; SelectionColor = $null; Selections = [Collections.Generic.List[string]]::new() }
$lEtat | Add-Member ScriptMethod Select { param($position, $longueur) $this.Selections.Add("$position,$longueur") }
$script:cBlanc = [Drawing.Color]::White
$script:cVif = [Drawing.Color]::Cyan
Maj-TitreAccueil "Ton PC peut " " aller plus vite"
if ($lEtat.Text -cne "Ton PC peut aller plus vite" -or $lEtat.AccessibleName -cne $lEtat.Text -or $lEtat.Selections[1] -ne '12,15') { throw "Le titre doit contenir un seul espace et une seule suite colorée." }
Maj-TitreAccueil "Ton PC peut " "aller plus vite"
if ($lEtat.Selections.Count -ne 3) { throw "Le titre inchangé a été redessiné." }
$script:cVif = [Drawing.Color]::DarkCyan
Maj-TitreAccueil "Ton PC peut " "aller plus vite"
if ($lEtat.Selections.Count -ne 6 -or $lEtat.SelectionColor -ne $script:cVif) { throw "La couleur du titre ne suit pas le thème." }
Write-Host "PASS titre de l’Accueil : espace unique, accent et changement de thème"

$risqueVbs = "AVANCÉ : Désactiver VBS / intégrité de la mémoire"
$risqueAutre = "AVANCÉ : Exemple d’autre réglage"
$planAccueil = @{ Plan = @(@{ Fichier = "démonstration" }); Liste = @("Désactiver VBS / intégrité de la mémoire", "Fichiers temporaires"); Actifs = @($toggles[2], $tagTemp); Edge = $false; NonRev = @("Fichiers temporaires"); Risques = @($risqueVbs, $risqueAutre) }
$alertes = @(Avertissements-Apercu $planAccueil)
if ($alertes.Count -ne 3 -or ($alertes -join " ") -match [regex]::Escape($risqueVbs) -or ($alertes -join " ") -notmatch [regex]::Escape($risqueAutre)) { throw "L’encadré répète VBS ou masque un autre avertissement." }
$script:accepter = $false; $script:execution = $null
Appliquer-Accueil $planAccueil
if ($script:execution -or $script:titreApercu -ne "Réglages sélectionnés") { throw "Le bouton Appliquer de l’Accueil doit afficher l’aperçu sans lancer le plan en cas d’annulation." }
$script:accepter = $true
Appliquer-Accueil $planAccueil
if ($script:execution.Plan[0].Fichier -ne "démonstration") { throw "Le bouton Appliquer de l’Accueil ne lance pas le plan confirmé." }
Write-Host "PASS avertissements sans doublon et validation du bouton Appliquer sur l’Accueil"

$script:reglagesLus = @{ HwSchMode = 1; EnableTransparency = 0 }
$ligneTransparence = @{ Tag = @{ Cle = 'optim:Transparence'; Titre = 'Transparence' } }
$rows = @(Creer-LignesApercu @($toggles[3],$ligneTransparence,$tagTemp))
if (($rows.Groupe -join ',') -ne 'change,identique,inconnu') { throw "Les valeurs lues et les états inconnus sont mélangés." }
if ((Construire-Plan @()).Actifs.Count) { throw "Une sélection vide inclut des réglages." }
function Page-De($sw) { $sw.Tag.Page }
function Boite($msg,$boutons,$icone) { $script:questions += $msg; $script:reponse }
$pages = @{ perf = @{ Titre = 'Performance' }; nettoyage = @{ Titre = 'Nettoyage' }; sysoutils = @{ Titre = 'Système' } }
$nomsSousPages = @{}
$toggles[1].Tag.Page = 'perf'; $toggles[3].Tag.Page = 'sysoutils'
$script:pageActive = 'nettoyage'; $script:questions = @(); $script:execution = $null; $script:reponse = 'No'
Appliquer-Selection
if ($script:execution -or $script:questions.Count -ne 1 -or $script:questions[0] -notmatch 'Aucun réglage sélectionné') { throw "Une page vide permet de lancer un autre onglet par erreur." }
$script:reponse = 'Yes'; $script:accepter = $false
Appliquer-Selection
if ($script:execution -or $script:lignesApercu.Count -ne 2) { throw "La sélection hors page contourne son aperçu." }
$script:pageActive = 'perf'; $script:reponse = 'No'; $script:accepter = $true
Appliquer-Selection
if ($script:execution.Resume.Count -ne 1 -or $script:execution.Resume[0] -ne "Désactiver l'hibernation") { throw "La sélection locale inclut un autre onglet." }
$toggles[2].Checked = $true; $toggles[2].Tag.Page = 'sysoutils'
$script:reponse = 'Yes'
Appliquer-Selection
if ($script:execution.Resume.Count -ne 3 -or $script:message -notmatch 'VBS réduit la protection') { throw "Le choix manuel ou son avertissement a été perdu." }
Write-Host "PASS profils réels, états inconnus et choix de la portée du bouton Appliquer"
