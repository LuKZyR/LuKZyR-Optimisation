# Appelé sur Performance par le test de la fenêtre. La simulation ne lance aucun téléchargement.
$ErrorActionPreference = 'Stop'
$exemple = @{ Statut = 'dispo'; Version = '0.2 bêta'; Build = '6.13' }
try {
  Maj-CarteMiseAJour $exemple
  if (-not $banniere.Visible -or $iconeMaj.Text -ne 'package' -or -not $iconeMaj.ShowChip -or $lBan.Text -ne (T "Mise à jour disponible")) { throw "Carte de mise à jour absente ou incomplète." }
  if ($lVersionBan.Text -ne ("v0.2 " + (T "bêta") + " · build 6.13") -or $bBan.Text -ne (T "Télécharger") -or -not $bBan.Enabled) { throw "Version ou bouton Télécharger incorrect." }
  if ((Largeur $lBan.Text $lBan.Font) -gt $lBan.Width) { throw "Titre de mise à jour tronqué." }
  if ($banniere.Bottom -gt $zone.Top -or $sub.Right -gt $banniere.Left -or $h1.Right -gt $banniere.Left) { throw "La carte masque un élément de la page." }
  if ($bBan.Top -lt $lVersionBan.Bottom -or $bBan.Top -lt $iconeMaj.Bottom -or $iconeMaj.Right -gt $lBan.Left -or $lBan.Bottom -gt $lVersionBan.Top) { throw "Chevauchement dans la carte de mise à jour." }
  if ([Math]::Abs($bBan.Left - ($banniere.ClientSize.Width - $bBan.Right)) -gt 1 -or $bBan.Bottom -ge $banniere.Height) { throw "Bouton mal cadré." }
  foreach ($etat in 'telechargement','telecharge') {
    $exemple.Statut = $etat; Maj-CarteMiseAJour $exemple
    $action = if ($etat -eq 'telecharge') { T "Ouvrir" } else { T "En cours…" }
    if ($bBan.Text -ne $action -or $bBan.Enabled -ne ($etat -eq 'telecharge')) { throw "Action incorrecte pendant $etat." }
    if ((Largeur $lBan.Text $lBan.Font) -gt $lBan.Width) { throw "Texte de la carte tronqué pendant $etat." }
  }
  $exemple.Version = 'v0.3'; $exemple.Build = ''; Maj-CarteMiseAJour $exemple
  if ($lVersionBan.Text -ne 'v0.3') { throw "Version sans build mal formatée." }
  foreach ($etat in 'verif','erreur','ajour','aucun') {
    $exemple.Statut = $etat; Maj-CarteMiseAJour $exemple
    if ($banniere.Visible -or $bBan.Enabled -or $sub.Width -ne (S 871)) { throw "Carte périmée encore active." }
  }
  Write-Host "PASS carte de mise à jour, cadrage, numéro de version et états du téléchargement"
} finally { Maj-CarteMiseAJour }
