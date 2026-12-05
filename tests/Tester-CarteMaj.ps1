# Appelé sur Performance par le test de la fenêtre. La simulation ne lance aucun téléchargement.
$ErrorActionPreference = 'Stop'
$exemple = @{ Statut = 'dispo'; Version = '0.2 bêta'; Build = '6.14'; Notes = 'Nouveautés du build'; Erreur = 'Réseau indisponible' }
try {
  Maj-CarteMiseAJour $exemple
  if (-not $banniere.Visible -or $iconeMaj.Text -ne 'package' -or -not $iconeMaj.ShowChip -or $lBan.Text -ne (T "Mise à jour disponible")) { throw "Carte de mise à jour absente ou incomplète." }
  if ($lVersionBan.Text -ne ("v0.2 " + (T "bêta") + " · build 6.14") -or $bBan.Text -ne (T "Télécharger") -or -not $bBan.Enabled) { throw "Version ou bouton Télécharger incorrect." }
  if ((Largeur $lBan.Text $lBan.Font) -gt $lBan.Width) { throw "Titre de mise à jour tronqué." }
  if ($banniere.Bottom -gt $zone.Top -or $sub.Right -gt $banniere.Left -or $h1.Right -gt $banniere.Left) { throw "La carte masque un élément de la page." }
  if ($bBan.Top -lt $lVersionBan.Bottom -or $bBan.Top -lt $iconeMaj.Bottom -or $iconeMaj.Right -gt $lBan.Left -or $lBan.Bottom -gt $lVersionBan.Top) { throw "Chevauchement dans la carte de mise à jour." }
  if ([Math]::Abs($bBan.Left - ($banniere.ClientSize.Width - $bBan.Right)) -gt 1 -or $bBan.Bottom -ge $banniere.Height) { throw "Bouton mal cadré." }
  if (-not $lienNotes.Visible -or $lienNotes.Top -lt $lVersionBan.Bottom - 1 -or $lienNotes.Bottom -gt $bBan.Top -or -not $lienNotes.TabStop) { throw "Lien des nouveautés inaccessible ou mal cadré." }
  foreach ($etat in 'telechargement','interrompu','telecharge') {
    $exemple.Statut = $etat; Maj-CarteMiseAJour $exemple
    $action = switch ($etat) { 'telecharge' { T "Afficher dans le dossier" } 'interrompu' { T "Réessayer" } default { T "En cours…" } }
    if ($bBan.Text -ne $action -or $bBan.Enabled -ne ($etat -ne 'telechargement')) { throw "Action incorrecte pendant $etat." }
    if ((Largeur $lBan.Text $lBan.Font) -gt $lBan.Width) { throw "Texte de la carte tronqué pendant $etat." }
  }
  $exemple.Notes = " "
  Maj-CarteMiseAJour $exemple
  if ($lienNotes.Visible) { throw "Lien vide affiché." }
  Afficher "accueil"
  Maj-CarteMiseAJour $exemple
  $scoreAvant = $script:scoreDisques
  try {
    Alerte-Disques @{ Problemes = @("Disque test"); PcLibre = 60; Lettre = "C" }
    if (-not $bMajAccueil.Visible -or -not $alSante.Carte.Visible -or $alSante.Texte.Text -notmatch 'Disque test') { throw "Une mise à jour masque l’alerte disque." }
    if ($bMajAccueil.Bottom -gt $bOpti.Top) { throw "Le raccourci de mise à jour masque une action de l’accueil." }
  } finally { $script:scoreDisques = $scoreAvant; Afficher "perf" }
  $exemple.Version = 'v0.3'; $exemple.Build = ''; Maj-CarteMiseAJour $exemple
  if ($lVersionBan.Text -ne 'v0.3') { throw "Version sans build mal formatée." }
  foreach ($etat in 'verif','erreur','ajour','aucun') {
    $exemple.Statut = $etat; Maj-CarteMiseAJour $exemple
    if ($banniere.Visible -or $bBan.Enabled -or $sub.Width -ne (S 871)) { throw "Carte périmée encore active." }
  }
  Write-Host "PASS carte de mise à jour, cadrage, numéro de version et états du téléchargement"
} finally { Maj-CarteMiseAJour }
