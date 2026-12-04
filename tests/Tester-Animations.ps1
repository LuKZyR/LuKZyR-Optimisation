param([Parameter(Mandatory)][string]$ProjectRoot)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$dlls = @(Get-ChildItem -LiteralPath (Join-Path $ProjectRoot 'scripts') -Filter 'LkUi-*.dll' -File)
if ($dlls.Count -ne 1) { throw "Une DLL d’interface est attendue dans le ZIP." }
Add-Type -Path $dlls[0].FullName

# Suit le même chemin que les messages de molette, y compris le filtrage des pages cachées.
function Envoyer-Molette([IntPtr]$fenetre, [Drawing.Point]$point, [int]$delta) {
  $position = ($point.X -band 65535) -bor (($point.Y -band 65535) -shl 16)
  $message = [Windows.Forms.Message]::Create($fenetre, 0x020A, [IntPtr]($delta -shl 16), [IntPtr]$position)
  return [Windows.Forms.Application]::FilterMessage([ref]$message)
}
function Attendre-Repos {
  $chrono = [Diagnostics.Stopwatch]::StartNew()
  while ([LkAnim]::Actif -and $chrono.Elapsed.TotalSeconds -lt 3) {
    [Windows.Forms.Application]::DoEvents()
    [Threading.Thread]::Sleep(10)
  }
  if ([LkAnim]::Actif) { throw 'Le minuteur tourne encore après la dernière animation.' }
}
$avantReduit = [LkAnim]::Reduit
$avantPause = [LkAnim]::Pause
$avantOn = [LkAnim]::On
$f = New-Object Windows.Forms.Form
try {
  $f.StartPosition = 'Manual'
  $f.Location = [Drawing.Point]::new(-900, -450)
  $f.ShowInTaskbar = $false
  $p = New-Object LkScroll
  $p.Size = [Drawing.Size]::new(120, 80)
  $fin = New-Object Windows.Forms.Label
  $fin.Location = [Drawing.Point]::new(3, 500)
  $p.Content.Controls.Add($fin)
  $f.Controls.Add($p)
  $f.Show()
  $p.Recalc()
  [LkAnim]::On = $true
  [LkAnim]::Pause = $false
  [LkAnim]::Reduit = $true

  $point = $p.PointToScreen([Drawing.Point]::new(8, 8))
  foreach ($delta in -1, -1) {
    if (-not (Envoyer-Molette $f.Handle $point $delta)) { throw 'La page visible ne reçoit pas la molette.' }
  }
  if ($p.Offset -ne 1 -or [LkAnim]::Actif) { throw 'Les petits mouvements se perdent ou animent le mode réduit.' }
  $p.Hide()
  if (Envoyer-Molette $f.Handle $point -120) { throw 'Une page cachée intercepte la molette.' }
  $p.Show()
  [LkAnim]::Reduit = $false
  if (-not (Envoyer-Molette $f.Handle $point -120)) { throw 'La page réouverte ne reçoit plus la molette.' }
  Attendre-Repos
  if ($p.Offset -ne 61) { throw "La molette a atteint $($p.Offset) au lieu de 61 pixels." }

  [LkAnim]::AddLoop([Func[bool]]{ return $false })
  if (-not [LkAnim]::Actif) { throw 'Une animation visible ne démarre pas.' }
  [LkAnim]::Pause = $true
  if ([LkAnim]::Actif) { throw 'Une pulsation seule continue en arrière-plan.' }
  [LkAnim]::Pause = $false
  if (-not [LkAnim]::Actif) { throw 'La pulsation ne reprend pas au premier plan.' }
  Attendre-Repos
  if ([LkAnim]::NbBoucles -or [LkAnim]::NbJobs -or [LkAnim]::Erreurs) { throw "Animation incomplète. $([LkAnim]::DerniereErreur)" }
} finally {
  $f.Dispose()
  [LkAnim]::Reduit = $avantReduit
  [LkAnim]::Pause = $avantPause
  [LkAnim]::On = $avantOn
}
Write-Host 'PASS animations, molette haute résolution, page cachée, mode réduit et arrêt au repos'
