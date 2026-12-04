param([Parameter(Mandatory)][string]$ProjectRoot)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$dll = Join-Path $ProjectRoot 'scripts/LkChargement.dll'
$assembly = [Reflection.Assembly]::Load([IO.File]::ReadAllBytes($dll))
$internes = [Reflection.BindingFlags]'Instance,NonPublic'
$surface = $assembly.GetType('LkSurfaceChargement', $true)
$afficher = $surface.GetMethod('AfficherProgression', $internes)
$barre = $surface.GetProperty('BarreProgression', $internes)
$horloge = $surface.GetMethod('AfficherTemps', $internes)
$afficherEtape = $surface.GetMethod('AfficherEtape', $internes)

function Capturer($fenetre) {
  $image = [Drawing.Bitmap]::new($fenetre.ClientSize.Width, $fenetre.ClientSize.Height)
  try { $fenetre.DrawToBitmap($image, $fenetre.ClientRectangle); return $image }
  catch { $image.Dispose(); throw }
}

function Rendre($fenetre, [float]$valeur, [string]$etape) {
  [void]$afficher.Invoke($fenetre, [object[]]@($valeur, $etape))
  return (Capturer $fenetre)
}

function Zone-Modifiee($avant, $apres, [Drawing.Rectangle]$zone) {
  $pixels = 0
  for ($y = $zone.Top; $y -lt $zone.Bottom; $y += 2) {
    for ($x = $zone.Left; $x -lt $zone.Right; $x += 2) {
      if ($avant.GetPixel($x, $y).ToArgb() -ne $apres.GetPixel($x, $y).ToArgb()) {
        $pixels++
        if ($pixels -ge 5) { return $true }
      }
    }
  }
  return $false
}

foreach ($clair in $false, $true) {
  $fenetre = [Activator]::CreateInstance($surface, $internes, $null, [object[]]@($clair, 'v0.2', $ProjectRoot, $false), $null)
  $images = [Collections.Generic.List[Drawing.Bitmap]]::new()
  try {
    # Même fenêtre et même horloge pour isoler le changement d'étape et celui du remplissage.
    $images.Add((Rendre $fenetre 0 ''))
    $images.Add((Rendre $fenetre 0 'Lecture du matériel'))
    $images.Add((Rendre $fenetre 50 'Lecture du matériel'))
    $images.Add((Rendre $fenetre 100 'Lecture du matériel'))
    if ($fenetre.AccessibleDescription -cne 'Lecture du matériel') { throw "Étape de chargement inaccessible au lecteur d’écran." }
    $rail = $barre.GetValue($fenetre, $null)
    if ($rail.Width -lt 4 -or -not $fenetre.ClientRectangle.Contains($rail)) { throw 'Barre de progression hors de la fenêtre.' }
    $images.Add((Rendre $fenetre 20 'Lecture du matériel'))
    $remplis20 = 0; $remplis50 = 0; $remplis100 = 0
    $y = $rail.Top + [int][Math]::Floor($rail.Height / 2)
    for ($x = $rail.Left; $x -lt $rail.Right; $x++) {
      $vide = $images[1].GetPixel($x, $y).ToArgb()
      if ($images[4].GetPixel($x, $y).ToArgb() -ne $vide) { $remplis20++ }
      if ($images[2].GetPixel($x, $y).ToArgb() -ne $vide) { $remplis50++ }
      if ($images[3].GetPixel($x, $y).ToArgb() -ne $vide) { $remplis100++ }
    }
    if ([Math]::Abs($remplis20 - $rail.Width * 0.2) -gt 2) { throw "La barre à 20 % couvre $remplis20 pixels sur $($rail.Width)." }
    $debut = $images[4].GetPixel($rail.Left + [int]($rail.Width * 0.02), $y)
    $fin = $images[4].GetPixel($rail.Left + [int]($rail.Width * 0.18), $y)
    if ($fin.R - $debut.R -lt 30 -or $debut.G - $fin.G -lt 10) { throw "Le dégradé cyan-violet est absent à 20 % (clair=$clair)." }
    if ($remplis50 -lt $rail.Width * 0.47 -or $remplis50 -gt $rail.Width * 0.53 -or $remplis100 -lt $rail.Width * 0.97) {
      throw "Remplissage incorrect pour le thème clair=$clair : 50 %=$remplis50, 100 %=$remplis100, largeur=$($rail.Width)."
    }
    if (-not (Zone-Modifiee $images[0] $images[1] $fenetre.ClientRectangle)) { throw "Le texte de l'étape manque (clair=$clair)." }

    $largeur = $fenetre.ClientSize.Width; $hauteur = $fenetre.ClientSize.Height
    $coinHorloge = [Drawing.Rectangle]::FromLTRB([int]($largeur * 0.66), 0, $largeur, [int]($hauteur * 0.24))
    [void]$horloge.Invoke($fenetre, [object[]]@([double]7.999, $false))
    $images.Add((Capturer $fenetre))
    if (Zone-Modifiee $images[4] $images[5] $coinHorloge) { throw 'Le compteur apparaît avant huit secondes.' }
    [void]$horloge.Invoke($fenetre, [object[]]@([double]8, $false))
    $images.Add((Capturer $fenetre))
    if (-not (Zone-Modifiee $images[5] $images[6] $coinHorloge)) { throw "Le compteur d'attente manque à huit secondes." }

    # Le numéro d'étape suit la cible réelle pendant que la barre rattrape son retard.
    $zonePhase = [Drawing.Rectangle]::FromLTRB([int]($largeur * 0.25), [int]($hauteur * 0.27), $largeur, [int]($hauteur * 0.38))
    $precedente = $null
    foreach ($cible in 10, 19.9, 20, 69.9, 70, 99) {
      [void]$afficherEtape.Invoke($fenetre, [object[]]@([float]10, [float]$cible, 'Chargement'))
      $courante = Capturer $fenetre
      $images.Add($courante)
      if ($precedente) {
        $modifiee = Zone-Modifiee $precedente $courante $zonePhase
        if ($modifiee -ne ($cible -in 20, 70)) { throw "Phase de démarrage incorrecte à $cible % (clair=$clair)." }
      }
      $precedente = $courante
    }
  } finally {
    foreach ($image in $images) { $image.Dispose() }
    $fenetre.Dispose()
  }
}

$modele = $assembly.GetType('ProgressionChargement', $true)
$progression = [Activator]::CreateInstance($modele, $internes, $null, [object[]]@([float]0), $null)
$avancer = $modele.GetMethod('Avancer', $internes)
$valeur = $modele.GetProperty('Valeur', $internes)
[void]$avancer.Invoke($progression, [object[]]@([float]60, [double]0.025, $false))
$premiere = $valeur.GetValue($progression, $null)
if ($premiere -le 0 -or $premiere -ge 60) { throw 'La progression animée saute directement à sa cible.' }
[void]$avancer.Invoke($progression, [object[]]@([float]80, [double]0, $true))
[void]$avancer.Invoke($progression, [object[]]@([float]20, [double]0, $true))
if ($valeur.GetValue($progression, $null) -ne 80) { throw 'En mode mouvement réduit, la progression doit être immédiate et monotone.' }

# Isole le vrai premier dessin du secours, avant que le scénario EXE ferme la fenêtre.
function Tester-RelaisSecours {
  . (Join-Path $ProjectRoot 'scripts/Chargement.ps1')
  $contexte = @{}
  foreach ($nom in 'LK_SPLASH_READY', 'LK_CHARGEMENT_PS') {
    $contexte[$nom] = [Environment]::GetEnvironmentVariable($nom, 'Process')
  }
  $id = [guid]::NewGuid().ToString('N')
  $dessin = [Threading.EventWaitHandle]::new($false, 'ManualReset', "Local\LuKZyR-Chargement-$id")
  $principal = [Threading.EventWaitHandle]::new($false, 'ManualReset', "Local\LuKZyR-Pret-$id")
  try {
    $env:LK_CHARGEMENT_PS = '1'; $env:LK_SPLASH_READY = $id
    Demarrer-Chargement $ProjectRoot '0.2' $true
    if ($script:modeChargement -ne 'ps' -or -not $dessin.WaitOne(12000) -or -not $chg.Visible -or $chg.Hwnd -eq [IntPtr]::Zero) {
      throw "Le secours PowerShell doit signaler son premier dessin pendant que sa fenêtre est visible. $($chg.ErreurSecours)"
    }
    if ($principal.WaitOne(0)) { throw 'Le secours a confondu son premier dessin avec la disponibilité de la fenêtre principale.' }
    Etape-Chargement 75 75 'Préparation des réglages'
    if ($chg.Pct -ne 75 -or $chg.Etape -cne 'Préparation des réglages') { throw 'Le secours a perdu une étape de chargement.' }
    Pret-Chargement
    if (-not $principal.WaitOne(5000) -or -not $script:chgH.AsyncWaitHandle.WaitOne(5000) -or $chg.Visible) {
      throw 'Le secours reste affiché après le relais vers la fenêtre principale.'
    }
  } finally {
    Fermer-Chargement
    if ($script:chgPs) {
      $runspace = $script:chgPs.Runspace
      try { if (-not $script:chgH.AsyncWaitHandle.WaitOne(3000)) { $script:chgPs.Stop() } }
      finally { $script:chgPs.Dispose(); $runspace.Dispose() }
    }
    $dessin.Dispose(); $principal.Dispose()
    foreach ($nom in $contexte.Keys) { [Environment]::SetEnvironmentVariable($nom, $contexte[$nom], 'Process') }
  }
}
Tester-RelaisSecours
$message = 'PASS chargement Windows, étapes, dégradé et compteur différé dans les deux thèmes, mouvement réduit et relais du secours PowerShell'
Write-Host $message
if ($env:GITHUB_ACTIONS -eq 'true') { Write-Host "::notice title=Validation du chargement::$message" }
