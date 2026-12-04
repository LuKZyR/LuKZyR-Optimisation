# Les seules données partagées avec l'interface sont des résultats déjà publiés.
$script:clesDetectionMateriel = @('processeur', 'PC', 'batterie', 'carte graphique', 'mémoire', 'Windows', 'carte mère', 'BIOS', 'disques', 'guide')
$script:codeDetectionMateriel = {
  param($chemin, $retours, [bool]$Disques)
  function Lire($cle, [scriptblock]$requete) {
    try {
      $ErrorActionPreference = 'Stop'
      $retours[$cle] = @{ Ok = $true; Valeurs = @(& $requete) }
    } catch {
      $retours[$cle] = @{ Ok = $false; Erreur = $_.Exception.Message; Valeurs = @() }
    }
  }
  if ($Disques) {
    Lire 'disques' { Get-PhysicalDisk }
    return
  }
  Lire 'processeur' { Get-CimInstance -ClassName Win32_Processor -OperationTimeoutSec 7 | Select-Object -First 1 }
  Lire 'PC' { Get-CimInstance -ClassName Win32_ComputerSystem -OperationTimeoutSec 7 | Select-Object -First 1 }
  Lire 'batterie' {
    $pc = $retours['PC']
    $type = if ($pc.Valeurs.Count) { [int]$pc.Valeurs[0].PCSystemType } else { 0 }
    $chassis = try { @((Get-CimInstance -ClassName Win32_SystemEnclosure -OperationTimeoutSec 7 | Select-Object -First 1).ChassisTypes) } catch { @() }
    $batteries = @(Get-CimInstance -ClassName Win32_Battery -OperationTimeoutSec 7 | Where-Object {
      "$($_.Name) $($_.DeviceID)" -notmatch 'UPS|APC|Eaton|CyberPower|Back-?UPS|Onduleur|Smart-UPS'
    })
    $fixe = @($chassis | Where-Object { $_ -in 3, 4, 5, 6, 7, 13, 15, 16, 24, 35 }).Count -gt 0
    $portable = ($type -eq 2) -or ($batteries.Count -gt 0 -and -not $fixe)
    [pscustomobject]@{ Presente = $portable -or ($batteries.Count -gt 0); Portable = $portable; Chassis = $chassis }
  }
  Lire 'carte graphique' { Get-CimInstance -ClassName Win32_VideoController -OperationTimeoutSec 7 }
  Lire 'mémoire' { Get-CimInstance -ClassName Win32_PhysicalMemory -OperationTimeoutSec 7 }
  Lire 'Windows' { Get-CimInstance -ClassName Win32_OperatingSystem -OperationTimeoutSec 7 }
  Lire 'carte mère' { Get-CimInstance -ClassName Win32_BaseBoard -OperationTimeoutSec 7 | Select-Object -First 1 }
  Lire 'BIOS' { Get-CimInstance -ClassName Win32_BIOS -OperationTimeoutSec 7 | Select-Object -First 1 }
  Lire 'guide' {
    . (Join-Path $chemin 'Guide-BIOS.ps1')
    $energie = $retours['batterie'].Valeurs | Select-Object -First 1
    $base = @{
      Cpu = ($retours['processeur'].Valeurs | Select-Object -First 1)
      Systeme = ($retours['PC'].Valeurs | Select-Object -First 1)
      Board = ($retours['carte mère'].Valeurs | Select-Object -First 1)
      Bios = ($retours['BIOS'].Valeurs | Select-Object -First 1)
      Gpus = $retours['carte graphique'].Valeurs
      Mems = $retours['mémoire'].Valeurs
      Batterie = if ($energie) { $energie.Presente } else { $null }
      Chassis = if ($energie) { $energie.Chassis } else { @() }
    }
    Lire-MaterielBios $base
  }
}

function Demarrer-LectureMateriel($chemin, [switch]$Disques) {
  $ps = [powershell]::Create()
  $retours = [hashtable]::Synchronized(@{})
  try {
    [void]$ps.AddScript($script:codeDetectionMateriel).AddArgument($chemin).AddArgument($retours).AddArgument([bool]$Disques)
    @{ PS = $ps; Travail = $ps.BeginInvoke(); Retours = $retours }
  } catch {
    $ps.Dispose()
    throw
  }
}

function Arreter-LectureMateriel($lecture) {
  if (-not $lecture -or $lecture.Stop -or $lecture.Travail.IsCompleted) { return }
  try { $lecture.Stop = $lecture.PS.BeginStop($null, $null) } catch {}
}

function Terminer-LectureMateriel($lecture) {
  if (-not $lecture -or -not $lecture.Travail.IsCompleted -or ($lecture.Stop -and -not $lecture.Stop.IsCompleted)) { return }
  if ($lecture.Stop) { try { $lecture.PS.EndStop($lecture.Stop) } catch {} }
  try { [void]$lecture.PS.EndInvoke($lecture.Travail) } catch {} finally { $lecture.PS.Dispose() }
}

function Recevoir-LecturesDemarrage($lectures, $chrono, [int]$budgetMs = 18000) {
  $resultats = @{}
  foreach ($lecture in $lectures) {
    if (-not $lecture) { continue }
    $reste = [int][math]::Max(0, $budgetMs - $chrono.ElapsedMilliseconds)
    if ($reste -and -not $lecture.Travail.IsCompleted) {
      [void]$lecture.Travail.AsyncWaitHandle.WaitOne($reste)
    }
    foreach ($cle in $script:clesDetectionMateriel) {
      if ($lecture.Retours.ContainsKey($cle)) { $resultats[$cle] = $lecture.Retours[$cle] }
    }
    if ($lecture.Travail.IsCompleted) { Terminer-LectureMateriel $lecture }
    else { Arreter-LectureMateriel $lecture }
  }
  return $resultats
}
