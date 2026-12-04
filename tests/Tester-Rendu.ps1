param(
  [Windows.Forms.TextBox]$Recherche,
  [Windows.Forms.Control]$Loupe,
  [Windows.Forms.Control]$Fermer,
  [Windows.Forms.Control]$Reduire,
  [Windows.Forms.Control]$Theme,
  [string]$Indication
)
$ErrorActionPreference = 'Stop'

# Cherche un trait contrasté dans l'image produite par le contrôle.
function Test-Trait([Drawing.Bitmap]$image, [Drawing.Color]$fond) {
  $nombre = 0
  for ($y = 0; $y -lt $image.Height; $y++) {
    for ($x = 0; $x -lt $image.Width; $x++) {
      $p = $image.GetPixel($x, $y)
      $ecart = [Math]::Max([Math]::Abs($p.R - $fond.R), [Math]::Max([Math]::Abs($p.G - $fond.G), [Math]::Abs($p.B - $fond.B)))
      if ($ecart -gt 32) { $nombre++; if ($nombre -ge 4) { return $true } }
    }
  }
  return $false
}

foreach ($controle in $Loupe, $Fermer, $Reduire, $Theme) {
  if (-not $controle.Visible) { throw "Commande cachée : $($controle.Text)." }
  $image = [Drawing.Bitmap]::new($controle.Width, $controle.Height)
  try {
    $controle.DrawToBitmap($image, $controle.ClientRectangle)
    if (-not (Test-Trait $image $image.GetPixel(0, 0))) { throw "Icône vide dans la fenêtre : $($controle.Text)." }
  } finally { $image.Dispose() }
}

# Le catalogue complet doit produire des pixels avec la DLL réellement chargée.
$catalogue = [LkIcons].GetField('defs', [Reflection.BindingFlags]'Static,NonPublic').GetValue($null)
$ancienTheme = [LkBadge]::Light
try {
  foreach ($clair in $false, $true) {
    [LkBadge]::Light = $clair
    $fond = if ($clair) { [Drawing.Color]::WhiteSmoke } else { [Drawing.Color]::MidnightBlue }
    $trait = if ($clair) { [Drawing.Color]::Indigo } else { [Drawing.Color]::Lavender }
    foreach ($taille in 16, 24, 32) {
      $image = [Drawing.Bitmap]::new($taille, $taille)
      $g = [Drawing.Graphics]::FromImage($image)
      try {
        $cadre = [Drawing.RectangleF]::new(0, 0, $taille, $taille)
        foreach ($nom in (@($catalogue.Keys) + 'theme')) {
          $g.Clear($fond)
          [LkIcons]::Draw($g, $nom, $cadre, $trait, 2)
          if (-not (Test-Trait $image $fond)) { throw "Aucun tracé pour $nom à $taille px (clair=$clair)." }
        }
      } finally { $g.Dispose(); $image.Dispose() }
    }
  }
} finally { [LkBadge]::Light = $ancienTheme }

# Lit le texte effectivement enregistré par le contrôle d'édition Windows.
if (-not ('LkTestChamp' -as [type])) {
  Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public static class LkTestChamp {
  [DllImport("user32.dll", CharSet = CharSet.Unicode, ExactSpelling = true)]
  static extern IntPtr SendMessageW(IntPtr handle, int message, StringBuilder buffer, IntPtr capacity);
  public static string Indication(IntPtr handle) {
    StringBuilder buffer = new StringBuilder(128);
    SendMessageW(handle, 0x1502, buffer, new IntPtr(buffer.Capacity));
    return buffer.ToString();
  }
}
'@
}
if ($Recherche.Text -or ([LkTestChamp]::Indication($Recherche.Handle) -cne $Indication)) { throw 'Indication de recherche absente du champ vide.' }
