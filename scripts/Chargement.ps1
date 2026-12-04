# =====================================================================
#  LUKZYR OPTIMISATION v0.2 bêta - Écran de chargement
#  L'écran C# (scripts\LkChargement.dll) tourne sur un fil STA indépendant.
#  Si la DLL manque, un écran WinForms PowerShell prend le relais dans un runspace STA.
#  Le lanceur reçoit séparément le premier rendu et l'ouverture de la fenêtre principale.
# =====================================================================
$chg = [hashtable]::Synchronized(@{ Hwnd = [IntPtr]::Zero; Pct = 0.0; Etape = ""; Fin = $false; Ferme = $false; Pret = $false; Clair = $false; Version = ""; Logo = ""; Ico = ""; Racine = ""; Visible = $false; Reduit = $false; Anglais = $false; Natif = $null; ErreurSecours = ""; Relai = ""; Principal = "" })

function Initialiser-IdentiteAppli($racine) {
  try {
    if (-not ("LkIdentiteAppli" -as [type])) {
      Add-Type -Path (Join-Path $racine "assets\source-lanceur\LkIdentiteAppli.cs") -ErrorAction Stop
    }
    [LkIdentiteAppli]::EnregistrerProcessus()
  } catch {}
}

# DPI : déclaré avant la 1re fenêtre (sans compilation C#, donc instantané)
function Activer-DpiChargement {
  try {
    $natif = 'LkDpiNatif' -as [type]
    if (-not $natif) {
      $ab = [AppDomain]::CurrentDomain.DefineDynamicAssembly([Reflection.AssemblyName]::new("LkDpi"), [Reflection.Emit.AssemblyBuilderAccess]::Run)
      $tb = $ab.DefineDynamicModule("LkDpi").DefineType("LkDpiNatif", "Public, Class")
      $attributs = [Reflection.MethodAttributes]"Public, Static, PinvokeImpl"
      $appel = [Reflection.CallingConventions]::Standard
      $natifWin = [Runtime.InteropServices.CallingConvention]::Winapi
      $unicode = [Runtime.InteropServices.CharSet]::Unicode
      $entierRef = [int].MakeByRefType()
      [void]$tb.DefinePInvokeMethod("SetProcessDPIAware", "user32.dll", $attributs, $appel, [bool], [Type[]]@(), $natifWin, $unicode)
      [void]$tb.DefinePInvokeMethod("SystemParametersInfoW", "user32.dll", $attributs, $appel, [bool], [Type[]]@([int], [int], $entierRef, [int]), $natifWin, $unicode)
      [void]$tb.DefinePInvokeMethod("DwmSetWindowAttribute", "dwmapi.dll", $attributs, $appel, [int], [Type[]]@([IntPtr], [int], $entierRef, [int]), $natifWin, $unicode)
      $natif = $tb.CreateType()
    }
    $chg.Natif = $natif
    [void]$natif::SetProcessDPIAware()
    $vt = 1
    if ($natif::SystemParametersInfoW(0x1042, 0, [ref]$vt, 0) -and $vt -eq 0) { $chg.Reduit = $true }
  } catch {}
}

$codeChargement = {
  $ErrorActionPreference = 'Stop'
  if ($chg.Ferme -or $chg.Pret) { return }
  $ressources = [Collections.Generic.List[IDisposable]]::new()
  try {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    if (-not [Windows.Forms.SystemInformation]::IsMenuAnimationEnabled) { $chg.Reduit = $true }
    $horloge = [Diagnostics.Stopwatch]::StartNew()
    $debutLanceur = 0L
    $age = 0.0
    if ([long]::TryParse($env:LK_SPLASH_DEBUT, [ref]$debutLanceur)) {
      $delai = ([Diagnostics.Stopwatch]::GetTimestamp() - [double]$debutLanceur) / [Diagnostics.Stopwatch]::Frequency
      if ($delai -ge 0 -and $delai -le 600) { $age = [math]::Max(0.0, $delai - $horloge.Elapsed.TotalSeconds) }
    }

    $ecran = [Windows.Forms.Screen]::PrimaryScreen
    $origine = $null
    if ($env:LK_SPLASH_POSITION -match '^(-?\d+),(-?\d+)$') {
      $x = 0; $y = 0
      if ([int]::TryParse($Matches[1], [ref]$x) -and [int]::TryParse($Matches[2], [ref]$y)) {
        $point = [Drawing.Point]::new($x, $y)
        foreach ($moniteur in [Windows.Forms.Screen]::AllScreens) {
          if ($moniteur.WorkingArea.Contains($point)) { $ecran = $moniteur; $origine = $point; break }
        }
      }
    }
    $gDpi = [Drawing.Graphics]::FromHwnd([IntPtr]::Zero)
    try { $s = [math]::Max(1.0, $gDpi.DpiX / 96.0) } finally { $gDpi.Dispose() }
    if ($ecran) { $s = [math]::Min($s, [math]::Min($ecran.WorkingArea.Width / 632.0, $ecran.WorkingArea.Height / 272.0)) }
    function S($v) { [int][math]::Round($v * $s) }
    function Zone($x, $y, $w, $h) { [Drawing.Rectangle]::FromLTRB((S $x), (S $y), (S ($x + $w)), (S ($y + $h))) }
    function Couleur($sombre, $clair) { [Drawing.ColorTranslator]::FromHtml($(if ($chg.Clair) { $clair } else { $sombre })) }
    function Police($taille, $style) {
      $police = [Drawing.Font]::new('Segoe UI', [float]($taille * $s), [Drawing.FontStyle]$style, [Drawing.GraphicsUnit]::Pixel)
      $ressources.Add($police)
      return $police
    }
    function Rail-Arrondi([Drawing.RectangleF]$rectangle) {
      $p = [Drawing.Drawing2D.GraphicsPath]::new()
      $d = [math]::Min($rectangle.Height, $rectangle.Width)
      if ($d -lt 1) { $p.AddRectangle($rectangle); return $p }
      $p.AddArc($rectangle.Left, $rectangle.Top, $d, $d, 180, 90)
      $p.AddArc($rectangle.Right - $d, $rectangle.Top, $d, $d, 270, 90)
      $p.AddArc($rectangle.Right - $d, $rectangle.Bottom - $d, $d, $d, 0, 90)
      $p.AddArc($rectangle.Left, $rectangle.Bottom - $d, $d, $d, 90, 90)
      $p.CloseFigure()
      return $p
    }

    $fond = Couleur '#141723' '#f5f7fc'
    $bord = Couleur '#303851' '#d8deeb'
    $texte = Couleur '#f2f4ff' '#171c30'
    $secondaire = Couleur '#aab3ca' '#475371'
    $accent = Couleur '#a9e5ff' '#493294'
    $piste = Couleur '#343c54' '#e0e4f0'
    $debutRail = Couleur '#45bdf0' '#286dc8'
    $finRail = Couleur '#a485ff' '#704adc'
    $attente = Couleur '#ffd286' '#8b4b06'
    $titre = Police 16 'Bold'; $petite = Police 13 'Regular'
    $repere = Police 11 'Bold'; $phase = Police 22 'Bold'
    if ($chg.Anglais) {
      $reperes = @('STEP 1 OF 3 · STARTUP', 'STEP 2 OF 3 · HARDWARE', 'STEP 3 OF 3 · INTERFACE')
      $aides = @('Loading PowerShell components.', "Reading your PC’s hardware.", 'Preparing the dashboard.')
    } else {
      $reperes = @('ÉTAPE 1 SUR 3 · DÉMARRAGE', 'ÉTAPE 2 SUR 3 · MATÉRIEL', 'ÉTAPE 3 SUR 3 · INTERFACE')
      $aides = @('Chargement des composants PowerShell.', 'Lecture des composants de votre PC.', 'Mise en place du tableau de bord.')
    }
    function Phase-Cible($cible) { if ($cible -ge 70) { return 2 }; if ($cible -ge 20) { return 1 }; return 0 }
    $baseTexte = [Windows.Forms.TextFormatFlags]'VerticalCenter,SingleLine,NoPrefix,NoPadding,PreserveGraphicsClipping,EndEllipsis'
    $droite = $baseTexte -bor [Windows.Forms.TextFormatFlags]::Right
    $centre = $baseTexte -bor [Windows.Forms.TextFormatFlags]::HorizontalCenter

    $f = [Windows.Forms.Form]::new(); $ressources.Add($f)
    $f.Text = 'LuKZyR Optimisation'; $f.FormBorderStyle = 'None'; $f.StartPosition = 'CenterScreen'
    $f.AutoScaleMode = 'None'; $f.ClientSize = [Drawing.Size]::new((S 600), (S 240))
    if ($null -ne $origine -and $ecran.WorkingArea.Contains([Drawing.Rectangle]::new($origine, $f.Size))) {
      $f.StartPosition = 'Manual'; $f.Location = $origine
    }
    $f.BackColor = $fond
    $f.AccessibleName = if ($chg.Anglais) { 'LuKZyR startup' } else { 'Démarrage de LuKZyR' }
    $f.GetType().GetProperty('DoubleBuffered', [Reflection.BindingFlags]'NonPublic,Instance').SetValue($f, $true, $null)
    $f.Add_HandleCreated({
      if ('LkIdentiteAppli' -as [type]) { [LkIdentiteAppli]::EnregistrerFenetre($this.Handle, $chg.Racine) }
      if ($chg.Natif) {
        try { $natif = $chg.Natif; $coins = 2; [void]$natif::DwmSetWindowAttribute($this.Handle, 33, [ref]$coins, 4) } catch {}
      }
    })
    $icone = $null
    try {
      if ([IO.File]::Exists($chg.Ico)) { $icone = [Drawing.Icon]::new($chg.Ico) }
      else { $icone = [Drawing.Icon]::ExtractAssociatedIcon((Join-Path $chg.Racine 'LuKZyR Optimisation.exe')) }
      if ($icone) { $f.Icon = $icone; $ressources.Add($icone) }
    } catch {}

    $zMarque = Zone 0 0 128 240; $zLogo = Zone 28 78 72 72
    $zTemps = Zone 398 22 178 24; $zRepere = Zone 152 69 424 21
    $zPhase = Zone 152 94 347 34; $zPct = Zone 498 94 78 34
    $zAide = Zone 152 133 424 27; $zRail = Zone 152 179 424 7
    $zRetard = Zone 152 196 424 24
    $zActivite = Zone 152 69 424 118
    $decor = [Drawing.Bitmap]::new($f.ClientSize.Width, $f.ClientSize.Height); $ressources.Add($decor)
    $g = [Drawing.Graphics]::FromImage($decor)
    try {
      $g.Clear($fond); $g.SmoothingMode = 'AntiAlias'; $g.InterpolationMode = 'HighQualityBicubic'
      $fondMarque = [Drawing.Drawing2D.LinearGradientBrush]::new($zMarque, (Couleur '#181d36' '#edf5ff'), (Couleur '#30254c' '#e3dbfa'), [float]45)
      try { $g.FillRectangle($fondMarque, $zMarque) } finally { $fondMarque.Dispose() }
      $diagonale = [Drawing.Pen]::new((Couleur '#394262' '#d0cdea'))
      try {
        $g.DrawLine($diagonale, 0, (S 58), (S 58), 0)
        $g.DrawLine($diagonale, (S 58), (S 240), (S 128), (S 170))
      } finally { $diagonale.Dispose() }
      $pen = [Drawing.Pen]::new($bord)
      try {
        $g.DrawLine($pen, $zMarque.Right, 0, $zMarque.Right, $decor.Height)
        $g.DrawRectangle($pen, 0, 0, $decor.Width - 1, $decor.Height - 1)
      } finally { $pen.Dispose() }
      $logo = $null
      try {
        try { $logo = [Drawing.Image]::FromFile($chg.Logo) } catch { if ($icone) { $logo = $icone.ToBitmap() } }
        if ($logo) { $g.DrawImage($logo, $zLogo) }
        else { [Windows.Forms.TextRenderer]::DrawText($g, 'L', $titre, $zLogo, $accent, $centre) }
      } finally { if ($logo) { $logo.Dispose() } }
      [Windows.Forms.TextRenderer]::DrawText($g, 'LuKZyR Optimisation', $titre, (Zone 152 21 250 27), $texte, $baseTexte)
      [Windows.Forms.TextRenderer]::DrawText($g, [string]$chg.Version, $petite, (Zone 6 201 116 22), $secondaire, $centre)
      $chemin = Rail-Arrondi $zRail; $brosse = [Drawing.SolidBrush]::new($piste)
      try { $g.FillPath($brosse, $chemin) } finally { $brosse.Dispose(); $chemin.Dispose() }
    } finally { $g.Dispose() }
    $degrade = [Drawing.Drawing2D.LinearGradientBrush]::new([Drawing.PointF]::new(0, 0), [Drawing.PointF]::new(100, 0), $debutRail, $finRail)
    $degrade.WrapMode = [Drawing.Drawing2D.WrapMode]::TileFlipX
    $ressources.Add($degrade)
    $maintenant = $horloge.Elapsed.TotalSeconds
    $st = @{
      Relai = $false; Aff = [double]$chg.Pct; Cible = [double]$chg.Pct; Etape = [string]$chg.Etape
      Phase = Phase-Cible $chg.Pct; Dernier = $maintenant; Changement = $maintenant; Fin = -1.0; Longue = $false; Secondes = [int][math]::Floor($age + $maintenant)
    }
    $f.AccessibleDescription = $st.Etape
    $tm = [Windows.Forms.Timer]::new(); $ressources.Add($tm); $tm.Interval = 120
    $f.Add_Paint({
      param($fenetre, $peinture)
      try {
        $graph = $peinture.Graphics
        $clip = $peinture.ClipRectangle
        $graph.DrawImage($decor, $clip, $clip, [Drawing.GraphicsUnit]::Pixel)
        if ($clip.IntersectsWith($zActivite)) {
          $libelle = $st.Etape.TrimEnd([char[]]'.…')
          [Windows.Forms.TextRenderer]::DrawText($graph, $reperes[$st.Phase], $repere, $zRepere, $accent, $baseTexte)
          [Windows.Forms.TextRenderer]::DrawText($graph, $libelle, $phase, $zPhase, $texte, $baseTexte)
          [Windows.Forms.TextRenderer]::DrawText($graph, $aides[$st.Phase], $petite, $zAide, $secondaire, $baseTexte)
          [Windows.Forms.TextRenderer]::DrawText($graph, ("{0} %" -f [int][math]::Floor($st.Aff)), $phase, $zPct, $accent, $droite)
          $largeur = [float]($zRail.Width * $st.Aff / 100)
          if ($largeur -ge 1) {
            $graph.SmoothingMode = 'AntiAlias'
            $degrade.ResetTransform()
            $degrade.ScaleTransform([float]($largeur / 100), [float]1)
            $degrade.TranslateTransform([float]$zRail.X, [float]$zRail.Y, [Drawing.Drawing2D.MatrixOrder]::Append)
            $contour = Rail-Arrondi ([Drawing.RectangleF]::new($zRail.X, $zRail.Y, $largeur, $zRail.Height))
            try { $graph.FillPath($degrade, $contour) } finally { $contour.Dispose() }
          }
        }
        if ($st.Secondes -ge 8 -and $clip.IntersectsWith($zTemps)) {
          $temps = $st.Secondes
          $duree = if ($temps -lt 60) { "$temps s" } else { '{0} min {1:00} s' -f [math]::Floor($temps / 60), ($temps % 60) }
          $libelle = if ($chg.Anglais) { "Elapsed · $duree" } else { "Temps écoulé · $duree" }
          [Windows.Forms.TextRenderer]::DrawText($graph, $libelle, $petite, $zTemps, $secondaire, $droite)
        }
        if ($st.Longue -and $clip.IntersectsWith($zRetard)) {
          $message = if ($chg.Anglais) { 'This step is taking longer…' } else { 'Cette étape prend du temps…' }
          [Windows.Forms.TextRenderer]::DrawText($graph, $message, $petite, $zRetard, $attente, $baseTexte)
        }
        if (-not $st.Relai -and $fenetre.Visible -and -not $chg.Ferme -and -not $chg.Pret) {
          $chg.Hwnd = $fenetre.Handle; $chg.Visible = $true; $st.Relai = $true
          if ($chg.Relai) {
            $evt = $null
            try { $evt = [Threading.EventWaitHandle]::OpenExisting($chg.Relai); [void]$evt.Set() }
            catch [Threading.WaitHandleCannotBeOpenedException] {}
            finally { if ($evt) { $evt.Dispose() } }
          }
        }
      } catch { $chg.ErreurSecours = $_.Exception.Message; $tm.Stop(); $f.Close() }
    })
    $tm.Add_Tick({
      try {
        $t = $horloge.Elapsed.TotalSeconds
        if ($chg.Ferme -or $t -ge 600) { $tm.Stop(); $f.Close(); return }
        $pret = $chg.Pret
        if ($pret -and $chg.Reduit) { $tm.Stop(); $f.Close(); return }
        $etape = [string]$chg.Etape
        $cible = if ($pret) { 100.0 } else { [math]::Min(99.0, [math]::Max($st.Cible, [double]$chg.Pct)) }
        $dt = [math]::Max(0.0, $t - $st.Dernier); $st.Dernier = $t
        $nouvelle = $cible
        if (-not $pret -and -not $chg.Reduit -and $cible -gt $st.Aff) {
          $nouvelle = $cible - ($cible - $st.Aff) * [math]::Exp(-15 * $dt)
          if ($cible - $nouvelle -lt 0.15) { $nouvelle = $cible }
        }
        if ($cible -ne $st.Cible -or $etape -ne $st.Etape) { $st.Changement = $t }
        $tracer = [math]::Floor($nouvelle) -ne [math]::Floor($st.Aff) -or [math]::Round($nouvelle * $zRail.Width / 100) -ne [math]::Round($st.Aff * $zRail.Width / 100)
        $st.Aff = $nouvelle
        $phaseCible = Phase-Cible $cible
        if ($tracer -or $etape -ne $st.Etape -or $phaseCible -ne $st.Phase) {
          $st.Phase = $phaseCible
          if ($etape -ne $st.Etape) { $f.AccessibleDescription = $etape }
          $st.Etape = $etape; $f.Invalidate($zActivite)
        }
        $st.Cible = $cible
        $secondes = [int][math]::Floor($age + $t); $longue = (-not $pret -and ($t - $st.Changement) -ge 12)
        if ($secondes -ne $st.Secondes) {
          $st.Secondes = $secondes
          if ($secondes -ge 8) { $f.Invalidate($zTemps) }
        }
        if ($longue -ne $st.Longue) { $st.Longue = $longue; $f.Invalidate($zRetard) }
        if ($pret) {
          if ($st.Fin -lt 0) { $st.Fin = $t }
          $reste = [math]::Max(0.0, 1.0 - ($t - $st.Fin) / 0.12)
          if ($reste -le 0.02) { $tm.Stop(); $f.Close(); return }
          $f.Opacity = $reste * $reste * (3.0 - 2.0 * $reste)
        }
        $intervalle = if ($pret -or $st.Aff -lt $cible) { 32 } else { 120 }
        if ($tm.Interval -ne $intervalle) { $tm.Interval = $intervalle }
      } catch { $chg.ErreurSecours = $_.Exception.Message; $tm.Stop(); $f.Close() }
    })
    $f.Add_Shown({
      if ($chg.Ferme -or $chg.Pret) { $f.Close(); return }
      $tm.Start(); $f.Refresh()
    })
    if (-not $chg.Ferme -and -not $chg.Pret) { [Windows.Forms.Application]::Run($f) }
  } catch { $chg.ErreurSecours = $_.Exception.Message }
  finally {
    $chg.Visible = $false; $chg.Hwnd = [IntPtr]::Zero
    for ($i = $ressources.Count - 1; $i -ge 0; $i--) { $ressources[$i].Dispose() }
  }
}

$script:modeChargement = ""
$script:attenteChargement = $null
function Demarrer-SecoursChargement {
  $rs = $null; $ps = $null
  try {
    Initialiser-IdentiteAppli $chg.Racine
    Activer-DpiChargement
    $rs = [runspacefactory]::CreateRunspace(); $rs.ApartmentState = "STA"; $rs.ThreadOptions = "UseNewThread"; $rs.Open()
    $rs.SessionStateProxy.SetVariable("chg", $chg)
    $ps = [powershell]::Create(); $ps.Runspace = $rs; [void]$ps.AddScript($codeChargement)
    $script:chgH = $ps.BeginInvoke(); $script:chgPs = $ps; $script:modeChargement = "ps"
  } catch {
    $chg.ErreurSecours = $_.Exception.Message; $script:modeChargement = ""
    if ($ps) { $ps.Dispose() }
    if ($rs) { $rs.Dispose() }
  }
}
function Demarrer-Chargement($racine, $version, $beta = $false) {
  $chg.Racine = $racine
  try {
    $pr = Get-ItemProperty -Path "HKCU:\Software\Lukzyr" -ErrorAction SilentlyContinue
    $chg.Reduit = ("$($pr.Animations)" -eq "0" -or "$($pr.AnimationsReduites)" -eq "1")
    if ($env:LK_SPLASH_READY -match '^[0-9a-f]{32}$') {
      $chg.Relai = "Local\LuKZyR-Chargement-$env:LK_SPLASH_READY"
      $chg.Principal = "Local\LuKZyR-Pret-$env:LK_SPLASH_READY"
    }
    $chg.Clair = ("$($pr.Theme)" -eq "clair")
    $en = if ("$($pr.Langue)" -in @("fr", "en")) { "$($pr.Langue)" -eq "en" } else { (Get-UICulture).TwoLetterISOLanguageName -ne "fr" }
    $chg.Anglais = $en
    $chg.Etape = if ($en) { "Preparing startup…" } else { "Préparation du démarrage…" }
    $chg.Version = "v$version" + $(if ($beta) { if ($en) { " beta" } else { " bêta" } } else { "" }); $chg.Pct = 10.0   # suite du lanceur .exe (0 -> 10 %)
    $chg.Logo = Join-Path $racine "assets\logo.png"; $chg.Ico = Join-Path $racine "assets\lukzyr.ico"
    # DLL chargée depuis ses octets : marche même si le zip téléchargé a « bloqué » les fichiers
    $dll = Join-Path $racine "scripts\LkChargement.dll"
    if ($env:LK_CHARGEMENT_PS) { throw "écran PowerShell demandé (test)" }
    if (-not ("LkChargement" -as [type])) { [void][Reflection.Assembly]::Load([IO.File]::ReadAllBytes($dll)) }
    Initialiser-IdentiteAppli $racine
    if (-not [LkChargement]::StartAsync([bool]$chg.Clair, [string]$chg.Version, [string]$racine, [string]$chg.Etape, 10, [bool]$chg.Reduit, [bool]$en)) { throw ([LkChargement]::DerniereErreur) }
    $script:attenteChargement = [Diagnostics.Stopwatch]::StartNew()
    $script:modeChargement = "dll"
  } catch {
    $script:erreurChargement = "$($_.Exception.Message)"
    Demarrer-SecoursChargement
  }
}
function Texte-Chargement($texte) { if (Get-Command T -ErrorAction SilentlyContinue) { T $texte } else { $texte } }
# Les pourcentages correspondent aux étapes effectivement atteintes.
function Etape-Chargement($pct, $max, $texte) {
  try {
    $avance = [double]$pct
    if ($chg.Pret -or $chg.Ferme -or [double]::IsNaN($avance) -or [double]::IsInfinity($avance) -or $avance -lt $chg.Pct) { return }
    $tx = if ($texte) { Texte-Chargement $texte } else { $null }
    $chg.Pct = [math]::Min(99.0, $avance); if ($tx) { $chg.Etape = $tx }
    if ($script:modeChargement -eq "dll") {
      [LkChargement]::Step([float]$pct, [float]$max, $tx)
      if (([LkChargement]::DerniereErreur -or (-not [LkChargement]::InitialisationTerminee -and $script:attenteChargement.ElapsedMilliseconds -ge 1200)) -and [LkChargement]::AnnulerInitialisation()) {
        $script:erreurChargement = [LkChargement]::DerniereErreur
        if (-not $script:erreurChargement) { $script:erreurChargement = "L'affichage de la DLL a dépassé le délai de secours." }
        Demarrer-SecoursChargement
      }
    }
  } catch {}
}
function Signaler-RelaiChargement($nom) {
  if (-not $nom) { return }
  try {
    $relai = [Threading.EventWaitHandle]::OpenExisting($nom)
    try { [void]$relai.Set() } finally { $relai.Dispose() }
  } catch {}
}
# La fenêtre principale est opaque et dessinée : le chargement peut se refermer.
function Pret-Chargement {
  if ($chg.Pret -or $chg.Ferme) { return }
  try {
    $tx = Texte-Chargement "Prêt"
    if ($script:modeChargement -eq "dll") { [LkChargement]::Finish($tx); [LkChargement]::Ready() }
    else { $chg.Etape = $tx; $chg.Pct = 100.0; $chg.Fin = $true }
  } catch {} finally {
    $chg.Pret = $true
    if ($script:modeChargement -ne "dll") { Signaler-RelaiChargement $chg.Principal }
  }
}
function Fermer-Chargement {
  try {
    $chg.Fin = $true; $chg.Ferme = $true
    if ($script:modeChargement -eq "dll") { [LkChargement]::Close(); return }
    # écran PowerShell : on poste aussi WM_CLOSE à sa fenêtre (marche même si son minuteur ne tourne plus)
    if ($chg.Hwnd -ne [IntPtr]::Zero -and ("LkNative" -as [type])) { [void][LkNative]::PostMessage([IntPtr]$chg.Hwnd, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero) }
  } catch {}
}
