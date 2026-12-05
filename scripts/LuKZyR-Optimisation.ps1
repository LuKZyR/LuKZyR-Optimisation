param([switch]$TestAuto, [switch]$VerifierInterface, [string]$DossierTests)
if ($VerifierInterface) {
  if (-not $DossierTests) {
    $testsDuDepot = Join-Path (Split-Path -Parent $PSScriptRoot) 'tests'
    if (Test-Path -LiteralPath $testsDuDepot -PathType Container) { $DossierTests = $testsDuDepot }
  }
  $TestAuto = $false
  try { [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false) } catch {}
}
# =====================================================================
#  LUKZYR OPTIMISATION v0.2 bêta (build 6.14) - Tableau de bord
#  Détecte le matériel, propose les pilotes officiels, nettoie et optimise
#  -TestAuto : (tests uniquement) active tout et applique sans confirmation
# =====================================================================
$VersionApp = "0.2"          # version publique (comparée au version.json des mises à jour)
$VersionBeta = $true
$VersionInterne = "6.14"
# Mise à jour automatique : adresse d'un fichier version.json (voir LISEZ-MOI).
# Vide = pas de serveur. Peut aussi être réglée dans C:\ProgramData\Lukzyr\config.json : { "urlMiseAJour": "https://..." }
# v5.7 : le dépôt officiel (avant : adresse vide => « Aucun serveur de mise à jour configuré », rien n'était vérifié)
$UrlMiseAJourDefaut = "https://raw.githubusercontent.com/LuKZyR/LuKZyR-Optimisation/main/version.json"
# 2e source si version.json est absent ou illisible : les releases GitHub du dépôt (pré-versions comprises)
$UrlReleasesDefaut  = "https://api.github.com/repos/LuKZyR/LuKZyR-Optimisation/releases?per_page=5"
# v5.12 : serveur Discord pour signaler les bugs (Paramètres > « Signaler un bug (Discord) », messages de plantage)
# v5.13 : Accueil, carte « Carte graphique » : nom court au lieu de la VRAM ; badges d'état en regular (plus de gras)
# v5.14 : 12 optimisations sûres (Système > Réparer, Matériel > Diagnostic, mode Meilleures performances, carte graphique
#         par jeu, Optimiser les lecteurs) + correctifs (DNS de « Tout annuler », hibernation sur portable, point de
#         restauration, relance de la session de jeu, interrupteurs indisponibles, score, ASRock, Spotify, TRIM)
$UrlDiscord = "https://discord.gg/2RrjqvC5vv"
# v5.6 : un plantage au démarrage n'est plus invisible : journal ProgramData\Lukzyr\plantage-demarrage.txt + message
$script:fichierPlantage = Join-Path $env:ProgramData "Lukzyr\plantage-demarrage.txt"
function Noter-Plantage($texte) {
  try { [void](New-Item -ItemType Directory -Force (Split-Path $script:fichierPlantage)); [IO.File]::AppendAllText($script:fichierPlantage, "[$(Get-Date -Format s)] $texte`r`n", [Text.Encoding]::UTF8) } catch {}
}
# v5.9 : $details = texte exact de l'erreur (erreurs du compilateur C#, exception) : écrit en entier dans le journal
#        et affiché (raccourci) dans le message, pour savoir enfin POURQUOI ça plante
function Plantage-Demarrage($texte, $details) {
  $infos = ""
  try { $infos = "PowerShell $($PSVersionTable.PSVersion) | CLR $($PSVersionTable.CLRVersion) | " + $(if ([Environment]::Is64BitProcess) { "64 bits" } else { "32 bits" }) + " | Windows $([Environment]::OSVersion.Version) | LuKZyR Optimisation v$VersionApp bêta (build $VersionInterne)" } catch {}
  $journal = $texte
  if ($details) { $journal += "`r`n--- Détail de l'erreur ---`r`n" + (($details -split "`r?`n") -join "`r`n") }
  if ($infos) { $journal += "`r`n--- Système ---`r`n" + $infos }
  $journal += "`r`nSignale le bug sur Discord : $UrlDiscord (joins ce fichier)"
  Noter-Plantage $journal
  try { Fermer-Chargement } catch {}
  if (-not $env:LK_TEST -and -not $VerifierInterface) {
    $court = ""
    if ($details) { $court = [string]$details; if ($court.Length -gt 1200) { $court = $court.Substring(0, 1200) + " [...]" }; $court = "`n`nErreur :`n" + $court }
    try { Add-Type -AssemblyName System.Windows.Forms; [void][Windows.Forms.MessageBox]::Show(("LuKZyR Optimisation n'a pas pu démarrer :`n`n" + $texte + $court + "`n`nDétails complets : " + $script:fichierPlantage + "`n`nSignale le bug sur Discord : " + $UrlDiscord + " (joins ce fichier)"), "LuKZyR Optimisation", "OK", "Error") } catch {}
  }
  exit 3   # 3 = déjà signalé à l'utilisateur (le lanceur n'affiche pas un 2e message)
}
# (pas de « trap » global : il interromprait des fonctions qui continuent normalement après une petite erreur ;
#  les plantages non prévus sont signalés par le lanceur, qui lit la sortie d'erreur de PowerShell)
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
# v5.10 : une erreur dans l'interface (dessin d'un contrôle...) ne doit plus afficher la boîte « exception non gérée »
#         de WinForms : mode « capturer » réglé AVANT la 1re fenêtre ; le gestionnaire (LkSafe) est branché après la compilation
try { [System.Windows.Forms.Application]::SetUnhandledExceptionMode([System.Windows.Forms.UnhandledExceptionMode]::CatchException) } catch {}
if (-not $VerifierInterface -and -not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    # v5.6 : UAC refusé = message clair (avant : rien ne se passait)
    $extra = if ($TestAuto) { " -TestAuto" } else { "" }
    try { $pr = Start-Process powershell "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`"$extra" -Verb RunAs -PassThru -ErrorAction Stop }
    catch { [void][Windows.Forms.MessageBox]::Show("LuKZyR Optimisation a besoin des droits administrateur pour modifier les réglages de Windows.`n`nLa demande a été refusée : rien n'a été modifié. Relance l'appli et clique sur « Oui ».", "LuKZyR Optimisation", "OK", "Warning"); exit 1 }
    # on attend la fin de l'appli : si elle s'arrête sur une erreur sans l'avoir signalée (code autre que 0 / 3), on le dit
    try { $pr.WaitForExit(); $codeFin = $pr.ExitCode } catch { $codeFin = 0 }
    if ($codeFin -ne 0 -and $codeFin -ne 3) { [void][Windows.Forms.MessageBox]::Show("LuKZyR Optimisation s'est arrêté de façon inattendue (code $codeFin).`n`nLance plutôt « LuKZyR Optimisation.exe » : il affiche le détail de l'erreur. Les journaux sont dans C:\ProgramData\Lukzyr.`n`nSignale le bug sur Discord : $UrlDiscord", "LuKZyR Optimisation", "OK", "Error") }
    exit $codeFin
}
# v5.2 : écran de chargement affiché TOUT DE SUITE (avant la compilation de l'interface et la détection du matériel)
. (Join-Path (Split-Path -Parent $PSCommandPath) "Chargement.ps1")
Demarrer-Chargement (Split-Path -Parent (Split-Path -Parent $PSCommandPath)) $VersionApp $VersionBeta
# v5.9 : -IgnoreWarnings : Windows PowerShell 5.1 traite les AVERTISSEMENTS du compilateur C# comme des erreurs
#        (en v5.7/5.8, l'avertissement CS1690 sur LkHero.Fill bloquait toute l'interface au démarrage).
#        Les vraies erreurs sont gardées (-ErrorVariable / catch) et écrites dans plantage-demarrage.txt.
$erreursCompil = @(); $exceptionCompil = $null
$lecturesDemarrage = @()
$chronoMateriel = [Diagnostics.Stopwatch]::StartNew()
. (Join-Path (Split-Path -Parent $PSCommandPath) "Detection-Materiel.ps1")
if (-not $env:LK_SIMU_RAPIDE) {
  $dirMateriel = Split-Path -Parent $PSCommandPath
  try { $lecturesDemarrage += Demarrer-LectureMateriel $dirMateriel } catch { $erreurLectureMateriel = $_.Exception.Message }
  try { $lecturesDemarrage += Demarrer-LectureMateriel $dirMateriel -Disques } catch { $erreurLectureDisques = $_.Exception.Message }
}
Etape-Chargement 14 20 "Préparation des composants…"
$swCompil = [Diagnostics.Stopwatch]::StartNew()
$codeUi = @"
using System; using System.Drawing; using System.Drawing.Drawing2D; using System.Drawing.Text; using System.Windows.Forms;
using System.Runtime.InteropServices; using System.Collections.Concurrent; using System.Collections.Generic; using System.Diagnostics; using System.Text;

// v5.10 : filet de sécurité. Une erreur de dessin (ou toute erreur non gérée de l'interface) est écrite dans
// C:\ProgramData\Lukzyr\erreurs-interface.txt et l'appli continue (avant : boîte « exception non gérée » de WinForms).
public static class LkSafe {
  public static string Journal = null; public static int Erreurs = 0, Dessins = 0; public static string Derniere = "";
  public static string Discord = "https://discord.gg/2RrjqvC5vv";   // v5.12 : serveur Discord pour signaler les bugs
  static readonly object verrou = new object(); static Dictionary<string, int> vus = new Dictionary<string, int>(); static bool installe;
  public static void Noter(string quoi, Exception ex) {
    try {
      lock (verrou) {
        Erreurs++; Derniere = quoi + " : " + (ex == null ? "?" : ex.GetType().Name + " " + ex.Message);
        string cle = quoi + "|" + (ex == null ? "" : ex.GetType().FullName + "|" + ex.Message); int n; vus.TryGetValue(cle, out n); vus[cle] = n + 1;
        if (n >= 3 || Erreurs > 300 || string.IsNullOrEmpty(Journal)) return;   // la même erreur 3 fois maximum (pas d'avalanche à 60 images/s)
        System.IO.Directory.CreateDirectory(System.IO.Path.GetDirectoryName(Journal));
        // v5.12 : en-tête (une fois par fichier) : où signaler le bug
        if (!System.IO.File.Exists(Journal)) System.IO.File.WriteAllText(Journal, "LuKZyR Optimisation - erreurs de l'interface (l'appli a continué).\r\nSignale le bug sur Discord : " + Discord + " (joins ce fichier)\r\n\r\n", Encoding.UTF8);
        System.IO.File.AppendAllText(Journal, "[" + DateTime.Now.ToString("s") + "] " + quoi + "\r\n" + (ex == null ? "" : ex.ToString()) + "\r\n\r\n", Encoding.UTF8);
      }
    } catch { }
  }
  // appelé par chaque OnPaint / OnPaintBackground des contrôles Lk* : on note, on efface proprement, on continue
  public static void Paint(Control c, Exception ex, PaintEventArgs e) {
    Dessins++; Noter("Dessin " + (c == null ? "?" : c.GetType().Name), ex);
    try { if (c != null && e != null) e.Graphics.Clear(LkCard.BackOf(c)); } catch { }
  }
  public static void Installer(string journal) {
    Journal = journal; if (installe) return; installe = true;
    Application.ThreadException += delegate(object s, System.Threading.ThreadExceptionEventArgs a) { Noter("Erreur non gérée de l'interface (l'appli continue)", a.Exception); };
    AppDomain.CurrentDomain.UnhandledException += delegate(object s, UnhandledExceptionEventArgs a) { Noter("Erreur non gérée" + (a.IsTerminating ? " (arrêt)" : ""), a.ExceptionObject as Exception); };
  }
}

public static class LkNative {
  [DllImport("user32.dll")] public static extern bool ReleaseCapture();
  [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, int m, IntPtr w, IntPtr l);
  // v5.3 : fenêtre de l'Explorateur (CabinetWClass) dont le titre est le dossier ; marche même si l'appli est en administrateur
  delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc f, IntPtr l);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowTextW(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassNameW(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  public static bool FenetreExplorateur(string chemin) {
    string c = chemin.TrimEnd('\\'); string nom = System.IO.Path.GetFileName(c); bool ok = false;
    EnumWindows(delegate(IntPtr h, IntPtr l) {
      if (!IsWindowVisible(h)) return true;
      StringBuilder k = new StringBuilder(64); GetClassNameW(h, k, 64); if (k.ToString() != "CabinetWClass") return true;
      StringBuilder t = new StringBuilder(512); GetWindowTextW(h, t, 512); string s = t.ToString().TrimEnd('\\');
      if (s.Equals(nom, StringComparison.OrdinalIgnoreCase) || s.Equals(c, StringComparison.OrdinalIgnoreCase) || s.StartsWith(nom + " ", StringComparison.OrdinalIgnoreCase) || s.StartsWith(nom + " -", StringComparison.OrdinalIgnoreCase)) { ok = true; return false; }
      return true; }, IntPtr.Zero);
    return ok;
  }
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("uxtheme.dll", CharSet = CharSet.Unicode)] public static extern int SetWindowTheme(IntPtr h, string app, string id);
  [DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr h, int a, ref int v, int s);
  [DllImport("kernel32.dll")] static extern bool GetSystemTimes(out long idle, out long kernel, out long user);
  [StructLayout(LayoutKind.Sequential)] class MEMSTAT { public uint dwLength = 64; public uint dwMemoryLoad; public ulong a, b, c, d, e, f, g; }
  [DllImport("kernel32.dll")] static extern bool GlobalMemoryStatusEx([In, Out] MEMSTAT m);
  static long pi, pk, pu;
  public static int CpuLoad() {
    long i, k, u; if (!GetSystemTimes(out i, out k, out u)) return -1;
    long di = i - pi, dt = (k - pk) + (u - pu); pi = i; pk = k; pu = u;
    if (dt <= 0) return 0; return (int)Math.Max(0, Math.Min(100, 100 - di * 100 / dt));
  }
  [DllImport("user32.dll")] static extern bool SystemParametersInfo(int a, int b, ref int v, int c);
  // Réglage Windows « Afficher les animations dans Windows » (SPI_GETCLIENTAREAANIMATION)
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
  public struct DEVMODE {
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmDeviceName;
    public short dmSpecVersion, dmDriverVersion, dmSize, dmDriverExtra; public int dmFields;
    public int dmPositionX, dmPositionY, dmDisplayOrientation, dmDisplayFixedOutput;
    public short dmColor, dmDuplex, dmYResolution, dmTTOption, dmCollate;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmFormName;
    public short dmLogPixels; public int dmBitsPerPel, dmPelsWidth, dmPelsHeight, dmDisplayFlags, dmDisplayFrequency;
    public int dmICMMethod, dmICMIntent, dmMediaType, dmDitherType, dmReserved1, dmReserved2, dmPanningWidth, dmPanningHeight;
  }
  [DllImport("user32.dll", CharSet = CharSet.Unicode, EntryPoint = "EnumDisplaySettingsW")] static extern bool EnumDisplaySettings(string dev, int mode, ref DEVMODE dm);
  // v5.5 : fréquence actuelle de l'écran principal et maximum proposé à la même résolution
  public static int[] Frequences() {
    try {
      DEVMODE d = new DEVMODE(); d.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE));
      if (!EnumDisplaySettings(null, -1, ref d)) return new int[] { 0, 0 };
      int cur = d.dmDisplayFrequency, max = cur;
      for (int i = 0; i < 2000; i++) {
        DEVMODE m = new DEVMODE(); m.dmSize = d.dmSize;
        if (!EnumDisplaySettings(null, i, ref m)) break;
        if (m.dmPelsWidth == d.dmPelsWidth && m.dmPelsHeight == d.dmPelsHeight && m.dmDisplayFrequency > max) max = m.dmDisplayFrequency;
      }
      return new int[] { cur, max };
    } catch { return new int[] { 0, 0 }; }
  }
  public static int FrequenceActuelle() { try { DEVMODE d = new DEVMODE(); d.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE)); return EnumDisplaySettings(null, -1, ref d) ? d.dmDisplayFrequency : 0; } catch { return 0; } }   // v5.15
  public static bool SystemAnimations() { int v = 1; try { if (SystemParametersInfo(0x1042, 0, ref v, 0)) return v != 0; } catch { } return true; }
  public static int RamLoad() { MEMSTAT m = new MEMSTAT(); return GlobalMemoryStatusEx(m) ? (int)m.dwMemoryLoad : -1; }
  // Gèle / dégèle le dessin d'un conteneur (WM_SETREDRAW) : échange de pages en une seule image
  public static void Redraw(Control c, bool on) { Redraw(c, on, true); }
  public static void Redraw(Control c, bool on, bool immediat) {
    SendMessage(c.Handle, 0x0B, (IntPtr)(on ? 1 : 0), IntPtr.Zero);
    if (on) { if (immediat) c.Refresh(); else c.Invalidate(true); }
  }
  public static void Drag(Form f) { ReleaseCapture(); SendMessage(f.Handle, 0xA1, (IntPtr)2, IntPtr.Zero); }
  // v5.10 : rectangle utilisable par LinearGradientBrush (largeur et hauteur >= 1, jamais NaN / infini)
  public static float Fini(float v) { return float.IsNaN(v) || float.IsInfinity(v) ? 0f : Math.Max(-100000f, Math.Min(100000f, v)); }
  public static RectangleF R1(RectangleF r) { return new RectangleF(Fini(r.X), Fini(r.Y), Math.Max(1f, Fini(r.Width)), Math.Max(1f, Fini(r.Height))); }
  public static GraphicsPath Round(RectangleF r, float rad) {
    r = new RectangleF(Fini(r.X), Fini(r.Y), Math.Max(0f, Fini(r.Width)), Math.Max(0f, Fini(r.Height))); rad = Math.Max(0f, Fini(rad));
    GraphicsPath p = new GraphicsPath(); float d = Math.Min(rad * 2, Math.Min(r.Width, r.Height));
    if (d < 1) { p.AddRectangle(r); return p; }
    p.AddArc(r.X, r.Y, d, d, 180, 90); p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
    p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90); p.AddArc(r.X, r.Bottom - d, d, d, 90, 90); p.CloseFigure(); return p;
  }
}

// Moteur d'animation : UN seul minuteur WinForms (15 ms) pour toute l'appli, qui ne tourne
// que pendant une animation. Tout est calculé en C# (rien par image côté PowerShell).
// LkAnim.On = false -> chaque animation saute directement à son état final.
public static class LkAnim {
  public static bool On = true;
  public static bool Closing = false;
  public static float Lent = 1f;             // tests uniquement : ralenti (ex. 6 = six fois plus lent)
  public static int Erreurs = 0; public static string DerniereErreur = "";
  // v5.5 : UN seul minuteur (~60 images/s) pour toute l'appli ; il s'arrête dès que plus rien n'anime.
  // Les « boucles » (pulsations pendant une exécution) sont mises en pause quand la fenêtre est
  // réduite ou inactive, et ne tournent jamais au repos.
  static Timer t; static List<Func<bool>> jobs = new List<Func<bool>>(); static List<Func<bool>> boucles = new List<Func<bool>>();
  public static bool Reduit = false;          // option « Animations réduites » : courtes, sans glissement ni boucle
  static bool pause;
  public static bool Pause { get { return pause; } set { pause = value; ReglerMinuteur(); } }
  public static bool Boucles { get { return On && !Reduit && !Closing; } }
  public static long Images = 0;              // images calculées (mesures de consommation)
  public static bool Actif { get { return t != null && t.Enabled; } }
  public static int NbJobs { get { return jobs.Count; } }
  public static int NbBoucles { get { return boucles.Count; } }
  // v5.15 : minuteur PRÉCIS pendant les animations seulement. Le minuteur Windows avance par pas de 15,6 ms :
  // « 16 ms » tombait en réalité à 31 ms (environ 32 images/s, saccadé). timeBeginPeriod(1) le temps d'une
  // animation, rendu dès qu'elle finit (aucun coût au repos), et intervalle calé sur la fréquence de l'écran.
  [DllImport("winmm.dll")] static extern uint timeBeginPeriod(uint p);
  [DllImport("winmm.dll")] static extern uint timeEndPeriod(uint p);
  static bool precis; public static int Intervalle = 15;
  static void Precision(bool on) {
    if (on == precis) return;
    try { if (on) precis = timeBeginPeriod(1) == 0; else { timeEndPeriod(1); precis = false; } } catch { }
  }
  public static void Regler(int hz) { Intervalle = hz >= 50 ? Math.Max(8, 1000 / hz - 1) : 15; ReglerMinuteur(); }
  // mesure du rythme réel des images (tests et diagnostic) : écart moyen et pire écart entre deux images
  static Stopwatch horloge = Stopwatch.StartNew(); static long derniere = -1; static double somme, pire; static long nbEcarts;
  public static void RazMesure() { somme = 0; pire = 0; nbEcarts = 0; derniere = -1; }
  public static string Mesure() { return nbEcarts == 0 ? "aucune image" : string.Format(System.Globalization.CultureInfo.InvariantCulture, "{0} images, ecart moyen {1:0.0} ms ({2:0} images/s), pire {3:0.0} ms", nbEcarts + 1, somme / nbEcarts, 1000.0 / (somme / nbEcarts), pire); }
  internal static long Millisecondes { get { return horloge.ElapsedMilliseconds; } }
  static void ReglerMinuteur() {
    bool interaction = jobs.Count != 0;
    if (!interaction && (pause || boucles.Count == 0)) {
      if (t != null && t.Enabled) t.Stop();
      Precision(false); derniere = -1; return;
    }
    if (t == null) { t = new Timer(); t.Tick += Tick; }
    // Les changements de page, de survol et la molette suivent l'écran.
    // Une simple pulsation conserve une cadence plus lente, sans résolution système supplémentaire.
    int intervalle = interaction ? Intervalle : 33;
    if (t.Interval != intervalle) t.Interval = intervalle;
    Precision(interaction && On && !Reduit && !pause);
    if (!t.Enabled) { derniere = -1; t.Start(); }
  }
  public static void Add(Func<bool> step) { jobs.Add(step); ReglerMinuteur(); }
  public static void AddLoop(Func<bool> step) { boucles.Add(step); ReglerMinuteur(); }
  static void Run(List<Func<bool>> l) {
    for (int i = l.Count - 1; i >= 0; i--) {
      if (i >= l.Count) continue;
      bool keep; try { keep = l[i](); } catch (Exception ex) { keep = false; Erreurs++; DerniereErreur = ex.ToString(); }
      if (!keep && i < l.Count) l.RemoveAt(i);
    }
  }
  static void Tick(object s, EventArgs e) {
    Images++;
    long now = horloge.ElapsedTicks; if (derniere >= 0) { double ms = (now - derniere) * 1000.0 / Stopwatch.Frequency; somme += ms; nbEcarts++; if (ms > pire) pire = ms; } derniere = now;
    Run(jobs);
    if (!pause) Run(boucles);
    ReglerMinuteur();
  }
  // Apparition échelonnée : les éléments visibles d'une page montent de dy pixels, l'un après l'autre
  static int stTok;
  public static void Stagger(Control parent, int dy, int ms, int pas, int max) {
    int my = ++stTok;
    if (!On || Reduit || parent == null || ms <= 0) return;
    int vis = parent.Parent != null ? parent.Parent.ClientSize.Height : parent.Height;
    List<Control> l = new List<Control>();
    foreach (Control c in parent.Controls) { if (!c.Visible) continue; int y = c.Top + (parent.Parent is ScrollableControl || parent.Top < 0 ? parent.Top : 0); if (y < vis && y + c.Height > 0) l.Add(c); }
    l.Sort((a, b) => a.Top != b.Top ? a.Top.CompareTo(b.Top) : a.Left.CompareTo(b.Left));
    if (l.Count > max) l.RemoveRange(max, l.Count - max);
    if (l.Count == 0) return;
    int n = l.Count; int[] cible = new int[n]; int[] pose = new int[n]; bool[] fini = new bool[n];
    for (int k = 0; k < n; k++) { cible[k] = l[k].Top; pose[k] = cible[k] + dy; l[k].Top = pose[k]; }
    int dur = Math.Max(1, (int)(ms * Lent)); Stopwatch sw = Stopwatch.StartNew();
    Add(() => {
      bool reste = false; long el = sw.ElapsedMilliseconds;
      for (int k = 0; k < n; k++) {
        if (fini[k]) continue;
        Control c = l[k];
        if (c.IsDisposed || c.Top != pose[k]) { fini[k] = true; continue; }   // déplacé ailleurs entre-temps : on n'y touche plus
        float p = my != stTok ? 1f : Math.Max(0f, Math.Min(1f, (float)(el - k * pas) / dur));
        int y = cible[k] + (int)Math.Round(dy * (1f - Ease(p)));
        if (y != c.Top) { c.Top = y; pose[k] = y; }
        if (p >= 1f) fini[k] = true; else reste = true;
      }
      return reste;
    });
  }
  public static float Ease(float p) { float q = 1f - p; return 1f - q * q * q; }
  public static float Ease5(float p) { float q = 1f - p; return 1f - q * q * q * q * q; }
  // v5.3 : variante avec courbe au choix (glissement des pages plus doux à l'arrivée)
  public static void TweenQ(int ms, Action<float> apply, Action done) {
    if (!On || ms <= 0) { apply(1f); if (done != null) done(); return; }
    if (Reduit) ms = Math.Min(ms, 120);
    ms = Math.Max(1, (int)(ms * Lent)); Stopwatch sw = Stopwatch.StartNew(); apply(0f);
    Add(() => { float p = !On ? 1f : Math.Min(1f, (float)sw.ElapsedMilliseconds / ms); apply(Ease5(p)); if (p >= 1f) { if (done != null) done(); return false; } return true; });
  }
  public static Color Mix(Color a, Color b, float p) {
    if (float.IsNaN(p) || p <= 0f) return a; if (p >= 1f) return b;   // v5.10 : NaN -> a (avant : exception dans Color.FromArgb)
    return Color.FromArgb(C255(a.A + (b.A - a.A) * p), C255(a.R + (b.R - a.R) * p), C255(a.G + (b.G - a.G) * p), C255(a.B + (b.B - a.B) * p));
  }
  public static int C255(float v) { return float.IsNaN(v) ? 0 : (int)Math.Max(0f, Math.Min(255f, v)); }
  // Interpolation de 0 à 1 (adoucie) sur ms millisecondes ; apply(p) est appelée à chaque image
  public static void Tween(int ms, Action<float> apply, Action done) {
    Tween(ms, null, apply, done);
  }
  public static void Tween(int ms, Func<bool> courant, Action<float> apply, Action done) {
    if (!On || Pause || ms <= 0) { apply(1f); if (done != null) done(); return; }
    if (Reduit) ms = Math.Min(ms, 85);
    ms = Math.Max(1, (int)(ms * Lent));
    Stopwatch sw = Stopwatch.StartNew();
    apply(0f);
    Add(() => {
      if (courant != null && !courant()) return false;
      float p = !On || Pause || (Reduit && sw.ElapsedMilliseconds >= 85) ? 1f : Math.Min(1f, (float)sw.ElapsedMilliseconds / ms);
      apply(p >= 1f ? 1f : Ease(p));
      if (p >= 1f) { if (done != null) done(); return false; }
      return true;
    });
  }
  // Fenêtre : apparition / disparition en fondu
  public static void FadeIn(Form f, int ms) { FadeIn(f, ms, null); }
  public static void FadeIn(Form f, int ms, Action termine) {
    double depart = Math.Min(1, Math.Max(0.86, f.Opacity));
    Action notifier = termine == null ? null : (Action)(() => {
      if (!f.IsDisposed && !Closing) f.BeginInvoke(termine);
    });
    Tween(Reduit ? 0 : ms, () => !f.IsDisposed, p => {
      if (f.IsDisposed || Closing) return;
      double opacite = depart + (1 - depart) * p;
      try { if (Math.Abs(f.Opacity - opacite) >= 0.004 || p >= 1f) f.Opacity = opacite; } catch { }
    }, notifier);
  }
  public static void FadeClose(Form f, int ms) {
    Closing = true;
    if (!On) { f.Close(); return; }
    double o0 = f.Opacity;
    Tween(ms, p => { try { f.Opacity = o0 * (1 - p); } catch { } }, () => f.Close());
  }
  // Changement de page : glissement court + titre en fondu
  static int slideTok;
  public static void SlideIn(Control c, int dx, int ms) {
    int my = ++slideTok;
    if (!On || Reduit) { c.Left = 0; return; }
    TweenQ(ms, p => { if (my == slideTok) c.Left = (int)Math.Round(dx * (1f - p)); }, () => { if (my == slideTok) c.Left = 0; });
  }
  // v5.15 : un seul fondu de texte à la fois par contrôle (avant : en changeant vite de page, deux fondus se battaient
  // sur le même titre = scintillement) ; la couleur n'est réécrite que si elle change (moins de repeints)
  static int prochainFondu;
  static Dictionary<Control, int> foreTok = new Dictionary<Control, int>();
  public static void FadeFore(Control c, Color from, Color to, int ms) {
    if (c == null) return;
    if (foreTok.ContainsKey(c)) from = c.ForeColor;
    if (c.IsDisposed || !c.IsHandleCreated || !c.Visible || ms <= 0 || from.ToArgb() == to.ToArgb()) {
      foreTok.Remove(c);
      if (!c.IsDisposed && c.ForeColor.ToArgb() != to.ToArgb()) c.ForeColor = to;
      return;
    }
    int my = ++prochainFondu; foreTok[c] = my;
    Tween(ms, () => {
      int cur;
      if (!foreTok.TryGetValue(c, out cur) || cur != my) return false;
      if (!c.IsDisposed) return true;
      foreTok.Remove(c);
      return false;
    }, p => {
      if (c.IsDisposed) { foreTok.Remove(c); return; }
      Color k = Mix(from, to, p); if (c.ForeColor.ToArgb() != k.ToArgb()) c.ForeColor = k;
      if (p >= 1f) foreTok.Remove(c);
    }, null);
  }
  // Indicateur de sélection qui glisse verticalement
  static int moveTok;
  public static void MoveY(Control c, int y, int ms) {
    int my = ++moveTok; int y0 = c.Top;
    Tween(ms, p => { if (my == moveTok) c.Top = (int)Math.Round(y0 + (y - y0) * p); }, null);
  }
  // Soulignement des onglets : glisse et change de largeur
  static int tabTok;
  public static void MoveXW(Control c, int x, int w, int ms) {
    int my = ++tabTok; int x0 = c.Left, w0 = c.Width;
    Tween(ms, p => { if (my == tabTok) c.SetBounds((int)Math.Round(x0 + (x - x0) * p), c.Top, (int)Math.Round(w0 + (w - w0) * p), c.Height); }, null);
  }
  // v5.1 : le soulignement est posé TOUT DE SUITE sous le bon onglet (même si l'interface est occupée),
  // puis s'élargit depuis le centre ; s'il n'y a pas d'animation, il est déjà à sa place finale.
  public static void PlaceXW(Control c, int x, int w, int ms) {
    int my = ++tabTok;
    if (!On || ms <= 0) { c.SetBounds(x, c.Top, w, c.Height); c.Update(); return; }
    int w0 = Math.Max(4, (int)(w * 0.55f));
    c.SetBounds(x + (w - w0) / 2, c.Top, w0, c.Height); c.Update();
    Tween(ms, p => { if (my == tabTok) { int ww = (int)Math.Round(w0 + (w - w0) * p); c.SetBounds(x + (w - ww) / 2, c.Top, ww, c.Height); } }, () => { if (my == tabTok) c.SetBounds(x, c.Top, w, c.Height); });
  }
  // Nombre qui défile jusqu'à sa valeur (1er affichage des statistiques)
  public static void CountTo(Label l, int to, string suffix, int ms) {
    if (!On || Reduit) { l.Text = to.ToString() + suffix; return; }
    Tween(ms, p => { string s = ((int)Math.Round(to * p)).ToString() + suffix; if (l.IsDisposed) return; if (l.Text != s) l.Text = s; }, null);   // v5.15 : texte réécrit seulement s'il change
  }
}

// Petite barre violette arrondie qui marque la page active dans la barre latérale
public class LkIndicator : Control {
  public Color Fill = Color.FromArgb(167, 139, 250); public Color Fill2 = Color.Empty;
  public LkIndicator() { SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true); }
  protected override void OnPaintBackground(PaintEventArgs e) { try { e.Graphics.Clear(Parent != null ? Parent.BackColor : BackColor); } catch (Exception ex) { LkSafe.Paint(this, ex, e); } }
  protected override void OnPaint(PaintEventArgs e) { try { PeindreLk(e); } catch (Exception ex) { LkSafe.Paint(this, ex, e); } }   // v5.10
  void PeindreLk(PaintEventArgs e) {
    e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
    if (Width < 2 || Height < 1) return;
    using (GraphicsPath p = LkNative.Round(new RectangleF(0, 0, Width - 1, Height - 1), (Math.Min(Width, Height) - 1) / 2f))
    using (Brush b = Fill2.IsEmpty ? (Brush)new SolidBrush(Fill) : new LinearGradientBrush(LkNative.R1(new RectangleF(-1, 0, Width + 2, Height)), Fill2, Fill, 0f)) e.Graphics.FillPath(b, p);
  }
}

// Panneau double tampon (pages sans défilement) : pas de scintillement pendant les glissements
public class LkPanel : Panel {
  public LkPanel() { SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer, true); }
}

// Carte à coins arrondis (fond = couleur du parent, remplissage = Fill) ; survol et sélection en fondu
public class LkCard : Panel {
  public Color Fill = Color.FromArgb(23, 23, 31); public int Radius = 12; bool hover; public Color HoverFill = Color.Empty;
  Color shown = Color.Empty; int tok; float hp; public Color Glow = Color.FromArgb(167, 139, 250);
  // v5.7 : bordure fine (définit la carte sans l'alourdir) ; au survol elle glisse vers HoverBorder
  public Color Border = Color.Empty, HoverBorder = Color.Empty;
  public static Color BordDefaut = Color.Empty, BordSurvolDefaut = Color.Empty; public bool BordAuto = true;   // bordure du thème (changée en un coup)
  // v5.7 : rendu « composé » (WS_EX_COMPOSITED) : la carte et ses textes sont peints ensemble, d'un seul bloc,
  // plus de texte qui « clignote » au survol ou pendant un défilement. Coupé automatiquement si la carte
  // contient une zone de texte (curseur clignotant) ou si l'option Paramètres > Rendu lissé est désactivée.
  public static bool Compose = true; public static bool Instant = false;
  public bool Composited = true;
  public LkCard() { SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true); }
  bool DansCompose() { for (Control p = Parent; p != null; p = p.Parent) { LkCard k = p as LkCard; if (k != null && k.Composited && Compose) return true; if (p is LkHero && Compose) return true; } return false; }
  protected override CreateParams CreateParams { get { CreateParams cp = base.CreateParams; if (Compose && Composited && !DansCompose()) cp.ExStyle |= 0x02000000; return cp; } }
  protected override void OnControlAdded(ControlEventArgs e) {
    base.OnControlAdded(e);
    if (Composited && (e.Control is TextBoxBase || e.Control is WebBrowserBase)) { Composited = false; if (IsHandleCreated) UpdateStyles(); }
  }
  Color Target { get { return hover && !HoverFill.IsEmpty ? HoverFill : Fill; } }
  public Color CurrentFill { get { return shown.IsEmpty ? Target : shown; } }
  public static Color BackOf(Control c) {
    if (c.Parent == null) return c.BackColor; LkCard k = c.Parent as LkCard; if (k != null) return k.CurrentFill;
    LkHero h = c.Parent as LkHero; if (h != null) { Color hf = h.Fill; if (!hf.IsEmpty) return hf; }   // v5.9 : copie locale (évite l'avertissement CS1690)
    return c.Parent.BackColor; }
  public void SetHover(bool h) { if (HoverFill.IsEmpty || hover == h) return; Color from = CurrentFill; hover = h; Retarget(from); }
  public void SetFill(Color c) { Color from = CurrentFill; Fill = c; Retarget(from); }
  void Retarget(Color from) {
    Color to = Target; int my = ++tok;
    float h0 = hp, h1 = hover ? 1f : 0f;
    if (Instant || !IsHandleCreated || !Visible || (from.ToArgb() == to.ToArgb() && h0 == h1)) { shown = to; hp = h1; Sync(); return; }
    LkAnim.Tween(160, () => my == tok && !IsDisposed, p => { shown = LkAnim.Mix(from, to, p); hp = h0 + (h1 - h0) * p; Sync(); }, null);
  }
  // v5.15 : les enfants ne sont touchés que si la couleur de fond change vraiment (avant : à chaque image,
  // même quand seule la bordure glissait -> tous les textes de la carte repeints 60 fois par seconde)
  Color synchro = Color.Empty;
  void Sync() {
    Color c0 = CurrentFill;
    if (c0.ToArgb() != synchro.ToArgb() || synchro.IsEmpty) { synchro = c0; foreach (Control c in Controls) { if (c is Label) { if (c.BackColor.ToArgb() != c0.ToArgb()) c.BackColor = c0; } else c.Invalidate(); } }
    Invalidate();
  }
  protected override void OnPaintBackground(PaintEventArgs e) { try { e.Graphics.Clear(LkCard.BackOf(this)); } catch (Exception ex) { LkSafe.Paint(this, ex, e); } }
  protected override void OnPaint(PaintEventArgs e) { try { PeindreLk(e); } catch (Exception ex) { LkSafe.Paint(this, ex, e); } }   // v5.10
  void PeindreLk(PaintEventArgs e) {
    e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
    using (GraphicsPath p = LkNative.Round(new RectangleF(0, 0, Width - 0.5f, Height - 0.5f), Radius))
    using (SolidBrush b = new SolidBrush(CurrentFill)) e.Graphics.FillPath(b, p);
    Color b0 = !Border.IsEmpty ? Border : (BordAuto ? BordDefaut : Color.Empty);
    Color b1 = !HoverBorder.IsEmpty ? HoverBorder : (BordAuto && !HoverFill.IsEmpty ? BordSurvolDefaut : Color.Empty);
    if (!b0.IsEmpty) {
      Color bc = b1.IsEmpty ? b0 : LkAnim.Mix(b0, b1, hp);
      using (GraphicsPath p = LkNative.Round(new RectangleF(0.5f, 0.5f, Width - 1.5f, Height - 1.5f), Math.Max(1, Radius - 0.5f)))
      using (Pen pn = new Pen(bc, 1f)) e.Graphics.DrawPath(pn, p);
    }
    base.OnPaint(e);
  }
}

public class LkActionControl : Control {
  protected LkActionControl() { SetStyle(ControlStyles.Selectable, true); TabStop = true; }
  static bool EstActivation(Keys touche) { return touche == Keys.Space || touche == Keys.Enter; }
  protected override bool IsInputKey(Keys touche) { return EstActivation(touche) || base.IsInputKey(touche); }
  protected override void OnKeyDown(KeyEventArgs e) {
    if (EstActivation(e.KeyData)) e.Handled = true;
    base.OnKeyDown(e);
  }
  protected override void OnKeyUp(KeyEventArgs e) {
    if (Enabled && EstActivation(e.KeyData)) { e.Handled = true; OnClick(EventArgs.Empty); }
    base.OnKeyUp(e);
  }
  protected override void OnGotFocus(EventArgs e) { base.OnGotFocus(e); Invalidate(); }
  protected override void OnLostFocus(EventArgs e) { base.OnLostFocus(e); Invalidate(); }
  protected void PeindreFocus(Graphics g, float radius) {
    if (!Focused || !ShowFocusCues || Width < 7 || Height < 7) return;
    Color ink = LkBadge.Light ? Color.FromArgb(79, 46, 176) : Color.FromArgb(210, 198, 255);
    using (GraphicsPath p = LkNative.Round(new RectangleF(1.5f, 1.5f, Width - 4, Height - 4), radius))
    using (Pen pen = new Pen(ink, 1.5f)) g.DrawPath(pen, p);
  }
}

// Interrupteur avec coche d'état et rendu désactivé distinct.
public class LkToggle : LkActionControl {
  bool on; float pos; int tok; public Color OnColor = Color.FromArgb(112, 74, 220); public Color OffColor = Color.FromArgb(56, 59, 79);
  public event EventHandler CheckedChanged;
  public LkToggle() { SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw | ControlStyles.SupportsTransparentBackColor, true); Cursor = Cursors.Hand; AccessibleRole = AccessibleRole.CheckButton; }
  public bool Checked { get { return on; } set { if (on == value) return; on = value; Glisse(); if (CheckedChanged != null) CheckedChanged(this, EventArgs.Empty); } }
  // Le bouton rond glisse et la couleur passe progressivement du gris au violet
  void Glisse() {
    float from = pos, to = on ? 1f : 0f; int my = ++tok;
    if (!IsHandleCreated || !Visible) { pos = to; Invalidate(); return; }
    LkAnim.Tween(LkAnim.Reduit ? 0 : 125, () => my == tok && !IsDisposed, p => { pos = from + (to - from) * p; Invalidate(); }, null);
  }
  protected override void OnClick(EventArgs e) { Checked = !Checked; base.OnClick(e); }
  protected override void OnEnabledChanged(EventArgs e) { base.OnEnabledChanged(e); Invalidate(); }
  protected override void OnPaintBackground(PaintEventArgs e) { try { e.Graphics.Clear(LkCard.BackOf(this)); } catch (Exception ex) { LkSafe.Paint(this, ex, e); } }
  protected override void OnPaint(PaintEventArgs e) { try { PeindreLk(e); } catch (Exception ex) { LkSafe.Paint(this, ex, e); } }   // v5.10
  void PeindreLk(PaintEventArgs e) {
    Graphics g = e.Graphics; g.SmoothingMode = SmoothingMode.AntiAlias;
    float h = Height - 1, w = Width - 1;
    Color piste = LkAnim.Mix(OffColor, OnColor, pos);
    if (!Enabled) piste = LkAnim.Mix(piste, LkCard.BackOf(this), 0.62f);
    using (GraphicsPath p = LkNative.Round(new RectangleF(0, 0, w, h), h / 2)) {
      using (SolidBrush b = new SolidBrush(piste)) g.FillPath(b, p);
      using (Pen pen = new Pen(LkAnim.Mix(piste, LkBadge.Light ? Color.Black : Color.White, Enabled ? 0.18f : 0.08f))) g.DrawPath(pen, p);
    }
    float m = h * 0.125f, k = h - 2 * m; float x = m + (w - 2 * m - k) * pos;
    Color repos = LkBadge.Light ? Color.FromArgb(250, 250, 255) : Color.FromArgb(208, 214, 233);
    Color pouce = LkAnim.Mix(repos, Color.White, pos);
    if (!Enabled) pouce = LkAnim.Mix(pouce, piste, 0.46f);
    using (SolidBrush b = new SolidBrush(pouce)) g.FillEllipse(b, x, m, k, k);
    if (pos > 0.75f) {
      float ico = k * 0.62f;
      LkIcons.Draw(g, "check", new RectangleF(x + (k - ico) / 2, m + (k - ico) / 2, ico, ico), Enabled ? Color.FromArgb(83, 49, 172) : piste, 3f);
    }
    PeindreFocus(g, h / 2);
  }
}

// Petite barre de progression arrondie (0-100, -1 = vide)
public class LkBar : Control {
  int v; float shown; int tok; bool busy; float phase; public Color Track = Color.FromArgb(35, 35, 45); public Color Fill = Color.FromArgb(140, 82, 255);
  public Color Fill2 = Color.Empty;   // v5.5 : si défini, dégradé Fill2 -> Fill (couleurs du logo)
  public LkBar() { SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true); }
  // La barre glisse de l'ancienne valeur vers la nouvelle
  public int Value { get { return v; } set {
    int n = Math.Max(0, Math.Min(100, value)); if (n == v) return; v = n;
    float from = shown, to = n; int my = ++tok;
    if (!IsHandleCreated || !Visible) { shown = to; Invalidate(); return; }
    // v5.5 : petits écarts (jauges du tableau de bord) = mise à jour directe, sans animation
    if (Math.Abs(to - from) < 4f) { ++tok; shown = to; Invalidate(); return; }
    LkAnim.Tween(220, () => my == tok && !IsDisposed, p => { shown = from + (to - from) * p; Invalidate(); }, null);
  } }
  // Mode « en cours » : un reflet lumineux balaie la barre en boucle
  public bool Busy { get { return busy; } set {
    if (busy == value) return; busy = value; Invalidate();
    Lancer();
  } }
  // v5.5 : la boucle ne tourne que si la barre est réellement affichée (page cachée ou barre retirée = arrêt)
  bool boucle;
  void Lancer() {
    if (boucle || !busy || !LkAnim.Boucles || IsDisposed || Parent == null || !Visible) return; boucle = true;
    LkAnim.AddLoop(() => { if (!LkAnim.Boucles || !busy || IsDisposed || Parent == null || !Visible) { boucle = false; Invalidate(); return false; } phase = (LkAnim.Millisecondes % 1400) / 1400f; Invalidate(); return true; });
  }
  protected override void OnVisibleChanged(EventArgs e) { base.OnVisibleChanged(e); Lancer(); }
  protected override void OnParentChanged(EventArgs e) { base.OnParentChanged(e); Lancer(); }
  protected override void OnPaintBackground(PaintEventArgs e) { try { e.Graphics.Clear(LkCard.BackOf(this)); } catch (Exception ex) { LkSafe.Paint(this, ex, e); } }
  protected override void OnPaint(PaintEventArgs e) { try { PeindreLk(e); } catch (Exception ex) { LkSafe.Paint(this, ex, e); } }   // v5.10
  void PeindreLk(PaintEventArgs e) {
    Graphics g = e.Graphics; g.SmoothingMode = SmoothingMode.AntiAlias; float r = Height / 2f;
    using (GraphicsPath p = LkNative.Round(new RectangleF(0, 0, Width - 1, Height - 1), r)) using (SolidBrush b = new SolidBrush(Track)) g.FillPath(b, p);
    float w = (Width - 1) * shown / 100f;
    if (w >= 1) { if (w < Height) w = Height; using (GraphicsPath p = LkNative.Round(new RectangleF(0, 0, w, Height - 1), r)) using (Brush b = Fill2.IsEmpty ? (Brush)new SolidBrush(Fill) : new LinearGradientBrush(LkNative.R1(new RectangleF(-1, 0, Width + 2, Height)), Fill2, Fill, 0f)) g.FillPath(b, p); }
    if (busy && LkAnim.Boucles) {
      float sw = (Width - 1) * 0.22f, x = -sw + (Width - 1 + sw) * phase;
      using (GraphicsPath clip = LkNative.Round(new RectangleF(0, 0, Width - 1, Height - 1), r)) {
        g.SetClip(clip);
        using (LinearGradientBrush lb = new LinearGradientBrush(LkNative.R1(new RectangleF(x - 1, 0, sw + 2, Height)), Color.FromArgb(0, 200, 180, 255), Color.FromArgb(0, 200, 180, 255), 0f)) {
          ColorBlend cb = new ColorBlend(3); cb.Colors = new Color[] { Color.FromArgb(0, 200, 180, 255), Color.FromArgb(230, 200, 180, 255), Color.FromArgb(0, 200, 180, 255) }; cb.Positions = new float[] { 0f, 0.5f, 1f };
          lb.InterpolationColors = cb; g.FillRectangle(lb, x, 0, sw, Height);
        }
        g.ResetClip();
      }
    }
  }
}

// Bouton arrondi
public class LkButton : LkActionControl {
  public Color Fill = Color.FromArgb(140, 82, 255), HoverFill = Color.FromArgb(124, 66, 240), DisabledFill = Color.FromArgb(60, 50, 90); public int Radius = 10;
  public Color Fill2 = Color.Empty;   // v5.7 : si défini, dégradé Fill2 (gauche) -> Fill (droite)
  public Color Border = Color.Empty;
  public string Icon = null;
  float h; int tok; bool pressed; bool busy; float pulse; int dots;
  public LkButton() { SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true); Cursor = Cursors.Hand; ForeColor = Color.White; AccessibleRole = AccessibleRole.PushButton; }
  // Survol : la couleur glisse en douceur
  void Survol(float to) {
    float from = h; int my = ++tok;
    if (from == to) return;
    LkAnim.Tween((int)(130 * Math.Abs(to - from)), () => my == tok && !IsDisposed, p => { h = from + (to - from) * p; Invalidate(); }, null);
  }
  protected override void OnMouseEnter(EventArgs e) { Survol(1f); base.OnMouseEnter(e); }
  protected override void OnMouseLeave(EventArgs e) { if (pressed) { pressed = false; Invalidate(); } Survol(0f); base.OnMouseLeave(e); }
  // Appui : le bouton s'enfonce légèrement
  protected override void OnMouseDown(MouseEventArgs e) { if (e.Button == MouseButtons.Left && Enabled) { pressed = true; Invalidate(); } base.OnMouseDown(e); }
  protected override void OnMouseUp(MouseEventArgs e) { if (pressed) { pressed = false; Invalidate(); } base.OnMouseUp(e); }
  // Pendant l'exécution : couleur qui pulse et points de suspension animés
  public bool Busy { get { return busy; } set {
    if (busy == value) return; busy = value; Invalidate();
    Lancer();
  } }
  bool boucle;
  void Lancer() {
    if (boucle || !busy || !LkAnim.Boucles || IsDisposed || Parent == null || !Visible) return; boucle = true;
    LkAnim.AddLoop(() => {
      if (!LkAnim.Boucles || !busy || IsDisposed || Parent == null || !Visible) { boucle = false; pulse = 0f; Invalidate(); return false; }
      long ms = LkAnim.Millisecondes; pulse = (float)(0.5 - 0.5 * Math.Cos(ms * 2 * Math.PI / 1300.0)); dots = (int)(ms / 400 % 4); Invalidate(); return true; });
  }
  protected override void OnVisibleChanged(EventArgs e) { base.OnVisibleChanged(e); Lancer(); }
  protected override void OnParentChanged(EventArgs e) { base.OnParentChanged(e); Lancer(); }
  protected override void OnEnabledChanged(EventArgs e) { Invalidate(); base.OnEnabledChanged(e); }
  protected override void OnTextChanged(EventArgs e) { Invalidate(); base.OnTextChanged(e); }
  public void PerformClick() { if (Enabled) OnClick(EventArgs.Empty); }
  protected override void OnPaintBackground(PaintEventArgs e) { try { e.Graphics.Clear(LkCard.BackOf(this)); } catch (Exception ex) { LkSafe.Paint(this, ex, e); } }
  protected override void OnPaint(PaintEventArgs e) { try { PeindreLk(e); } catch (Exception ex) { LkSafe.Paint(this, ex, e); } }   // v5.10
  void PeindreLk(PaintEventArgs e) {
    Graphics g = e.Graphics; g.SmoothingMode = SmoothingMode.AntiAlias; g.TextRenderingHint = TextRenderingHint.ClearTypeGridFit;
    Color c; string txt = Text;
    if (busy) {
      c = LkAnim.Boucles ? LkAnim.Mix(Fill, Color.FromArgb(178, 140, 255), pulse * 0.55f) : Fill;
      if (LkAnim.Boucles) txt = Text.TrimEnd('.', ' ') + new string('.', dots).PadRight(3);
    } else c = !Enabled ? DisabledFill : LkAnim.Mix(Fill, HoverFill, h);
    RectangleF rc = new RectangleF(0, 0, Width - 1, Height - 1);
    if (pressed) { float d = Math.Max(1f, Height * 0.04f); rc.Inflate(-d, -d); c = LkAnim.Mix(c, Color.Black, 0.12f); }
    using (GraphicsPath p = LkNative.Round(rc, Radius)) {
      if (!Fill2.IsEmpty && Enabled && rc.Width > 2) {
        Color c2 = LkAnim.Mix(Fill2, Color.Black, h * 0.12f + (pressed ? 0.12f : 0f));
        using (LinearGradientBrush b = new LinearGradientBrush(LkNative.R1(new RectangleF(rc.X - 1, rc.Y, rc.Width + 2, rc.Height)), c2, c, 0f)) g.FillPath(b, p);
      } else using (SolidBrush b = new SolidBrush(c)) g.FillPath(b, p);
      if (!Border.IsEmpty) using (Pen pen = new Pen(Border)) g.DrawPath(pen, p);
    }
    Color fc = (Enabled || busy) ? ForeColor : Color.FromArgb(190, 190, 210);
    if (Icon != null && !busy) {
      TextFormatFlags tf = TextFormatFlags.Left | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine | TextFormatFlags.NoPrefix | TextFormatFlags.NoPadding;
      float isz = Font.Size * 1.15f, gap = Font.Size * 0.5f; int tw = TextRenderer.MeasureText(g, txt, Font, Size.Empty, tf).Width;
      float x0 = rc.X + (rc.Width - (isz + gap + tw)) / 2f;
      LkIcons.Draw(g, Icon, new RectangleF(x0, rc.Y + (rc.Height - isz) / 2f, isz, isz), fc, 2.2f);
      TextRenderer.DrawText(g, txt, Font, new Rectangle((int)(x0 + isz + gap), (int)rc.Y, tw + 4, (int)rc.Height), fc, tf);
    } else TextRenderer.DrawText(g, txt, Font, Rectangle.Round(rc), fc, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine | TextFormatFlags.NoPrefix);
    PeindreFocus(g, Radius);
  }
}

// Zone défilante sans barre Windows : molette + fine barre violette dessinée
public class LkScroll : Panel, IMessageFilter {
  public Panel Content = new LkPanel(); int off; public int Bar = 8; public Color Thumb = Color.FromArgb(60, 60, 80);
  // v5.7 : molette = défilement doux (le contenu glisse vers sa cible), pas de saut de 60 px
  public int Step = 60; int target, resteMolette; bool filtre, glisse, drag; int dragY0, dragOff0;
  public LkScroll() {
    SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true);
    Controls.Add(Content);
  }
  public void Recalc() {
    int h = 0; foreach (Control c in Content.Controls) h = Math.Max(h, c.Bottom);
    Content.BackColor = BackColor; Content.Size = new Size(Math.Max(0, Width - Bar - 4), Math.Max(h + 4, Height)); ScrollTo(off);
  }
  int Borne(int y) { return Math.Max(0, Math.Min(y, Content.Height - Height)); }
  public int Offset { get { return off; } }
  void Barre() { Invalidate(new Rectangle(Math.Max(0, Width - Bar - 2), 0, Bar + 2, Height)); }
  public void ScrollTo(int y) {
    target = Borne(y);
    off = target;
    if (Content.Top != -off) Content.Top = -off;
    Barre();
  }
  public void ScrollSmooth(int y) {
    target = Borne(y);
    if (!LkAnim.Boucles || LkAnim.Pause || !Visible) { ScrollTo(target); return; }
    if (target == off || glisse) return; glisse = true;
    Stopwatch sw = Stopwatch.StartNew(); long last = 0;
    LkAnim.Add(() => {
      if (IsDisposed || !Visible) { glisse = false; return false; }
      if (!LkAnim.Boucles || LkAnim.Pause) { ScrollTo(target); glisse = false; return false; }
      long now = sw.ElapsedMilliseconds; double dt = Math.Max(1, now - last); last = now;
      int d = target - off;
      if (Math.Abs(d) <= 1) {
        if (off != target) { off = target; Content.Top = -off; Barre(); }
        glisse = false; return false;
      }
      int pas = (int)Math.Round(d * (1.0 - Math.Exp(-dt / 32.0))); if (pas == 0) pas = Math.Sign(d);
      off += pas; Content.Top = -off; Barre(); return true;
    });
  }
  Rectangle Pouce() {
    if (Content.Height <= Height) return Rectangle.Empty;
    float th = Math.Max(30f, (float)Height * Height / Content.Height); float ty = (Height - th) * off / (float)(Content.Height - Height);
    return new Rectangle(Width - Bar - 2, (int)ty, Bar + 2, (int)th);
  }
  protected override void OnMouseDown(MouseEventArgs e) {
    base.OnMouseDown(e);
    if (e.Button != MouseButtons.Left || Content.Height <= Height || e.X < Width - Bar - 4) return;
    Rectangle p = Pouce();
    if (!p.Contains(e.Location)) { ScrollSmooth(off + (e.Y < p.Top ? -Height : Height) * 9 / 10); return; }
    drag = true; dragY0 = e.Y; dragOff0 = off; Capture = true;
  }
  protected override void OnMouseMove(MouseEventArgs e) {
    base.OnMouseMove(e);
    if (!drag) return;
    Rectangle p = Pouce(); float course = Height - p.Height; if (course < 1) return;
    ScrollTo(dragOff0 + (int)((e.Y - dragY0) * (Content.Height - Height) / course));
  }
  protected override void OnMouseUp(MouseEventArgs e) { base.OnMouseUp(e); drag = false; Capture = false; }
  public bool PreFilterMessage(ref Message m) {
    if (m.Msg != 0x020A || !filtre || Content.Height <= Height) return false;
    Control destinataire = Control.FromChildHandle(m.HWnd);
    if (destinataire == null || destinataire.FindForm() != FindForm()) return false;
    long point = m.LParam.ToInt64();
    if (!RectangleToScreen(ClientRectangle).Contains((short)point, (short)(point >> 16))) return false;
    int delta = (short)(m.WParam.ToInt64() >> 16);
    int distance = resteMolette + delta * Step;
    resteMolette = distance % 120;
    int pixels = distance / 120;
    if (pixels != 0) ScrollSmooth((glisse ? target : off) - pixels);
    return true;
  }
  protected override void OnPaint(PaintEventArgs e) { try { PeindreLk(e); } catch (Exception ex) { LkSafe.Paint(this, ex, e); } }   // v5.10
  void PeindreLk(PaintEventArgs e) {
    e.Graphics.Clear(BackColor);
    if (Content.Height <= Height) return;
    e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
    float th = Math.Max(30f, (float)Height * Height / Content.Height); float ty = (Height - th) * off / (float)(Content.Height - Height);
    using (GraphicsPath p = LkNative.Round(new RectangleF(Width - Bar + 2, ty, Bar - 4, th), (Bar - 4) / 2f)) using (SolidBrush b = new SolidBrush(Thumb)) e.Graphics.FillPath(b, p);
  }
  protected override void OnResize(EventArgs e) { base.OnResize(e); Recalc(); }
  void FiltrerMolette(bool actif) {
    if (actif == filtre) return;
    filtre = actif;
    if (actif) Application.AddMessageFilter(this);
    else { Application.RemoveMessageFilter(this); resteMolette = 0; }
  }
  protected override void OnHandleCreated(EventArgs e) { base.OnHandleCreated(e); FiltrerMolette(Visible); }
  protected override void OnHandleDestroyed(EventArgs e) { FiltrerMolette(false); base.OnHandleDestroyed(e); }
  protected override void OnVisibleChanged(EventArgs e) {
    base.OnVisibleChanged(e);
    FiltrerMolette(IsHandleCreated && Visible);
    if (Visible) Recalc();
  }
  protected override void Dispose(bool d) { if (d) FiltrerMolette(false); base.Dispose(d); }
}

// Badge de réglage : couleur, cadre et pictogramme, avec un libellé lisible dans les deux thèmes.
public class LkBadge : Control {
  public static bool Light = false;
  public Color Accent = Color.FromArgb(110, 231, 183), AccentLight = Color.Empty; public int Radius = 6;
  public string Icon = null;
  const TextFormatFlags TextFlags = TextFormatFlags.Left | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine | TextFormatFlags.NoPadding | TextFormatFlags.NoPrefix;
  public LkBadge() {
    SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true);
    SetStyle(ControlStyles.Selectable, false);
    TabStop = false;
    AccessibleRole = AccessibleRole.StaticText;
  }
  static int DebutTexte(int hauteur) { return (int)Math.Round(hauteur * 1.12f); }
  public static int RequiredWidth(string texte, Font police, int hauteur) {
    return TextRenderer.MeasureText(texte, police, Size.Empty, TextFlags).Width + DebutTexte(hauteur) + (int)Math.Ceiling(hauteur * 0.42f);
  }
  public Color Ink { get { return (Light && !AccentLight.IsEmpty) ? AccentLight : Accent; } }
  protected override void OnTextChanged(EventArgs e) { Invalidate(); base.OnTextChanged(e); }
  protected override void OnPaintBackground(PaintEventArgs e) { try { e.Graphics.Clear(LkCard.BackOf(this)); } catch (Exception ex) { LkSafe.Paint(this, ex, e); } }
  protected override void OnPaint(PaintEventArgs e) { try { PeindreLk(e); } catch (Exception ex) { LkSafe.Paint(this, ex, e); } }   // v5.10
  void PeindreLk(PaintEventArgs e) {
    if (Width < 4 || Height < 4) return;
    Graphics g = e.Graphics; g.SmoothingMode = SmoothingMode.AntiAlias;
    Color k = Ink;
    using (GraphicsPath p = LkNative.Round(new RectangleF(0.5f, 0.5f, Width - 1.5f, Height - 1.5f), Radius)) {
      using (SolidBrush b = new SolidBrush(Color.FromArgb(Light ? 17 : 23, k))) g.FillPath(b, p);
      using (Pen pen = new Pen(Color.FromArgb(Light ? 60 : 77, k))) g.DrawPath(pen, p);
    }
    float ico = Height * 0.68f;
    LkIcons.Draw(g, Icon, new RectangleF(Height * 0.23f, (Height - ico) / 2f, ico, ico), k, 2.3f);
    int x = DebutTexte(Height);
    TextRenderer.DrawText(g, Text, Font, new Rectangle(x, 0, Math.Max(0, Width - x), Height), k, TextFlags | TextFormatFlags.EndEllipsis);
  }
}

// v5.2 : jeu d'icônes vectoriel (grille 24, trait 2, bouts ronds, style Lucide/Fluent), net à toutes les échelles.
// Une icône = une liste de formes : l (ligne) p/P (polyligne ouverte/fermée) c (cercle) e (ellipse) a (arc)
// b (courbe de Bézier) r (rectangle arrondi) f (point plein) g (roue dentée).
public static class LkIcons {
  static readonly Dictionary<string, string> defs = new Dictionary<string, string> {
    {"risk-safe", "p 12 2.5 20.5 6 20.5 11; b 20.5 11 20.5 16.3 17.3 19.4 12 22; b 12 22 6.7 19.4 3.5 16.3 3.5 11; p 3.5 11 3.5 6 12 2.5; p 8 11.8 10.8 14.6 16 9.4"},
    {"risk-advanced", "P 12 3 22 20 2 20; l 12 9 12 13.4; f 12 16.6 1.25"},
    {"risk-locked", "r 4.5 10 15 11 2.5; a 12 7.5 4.5 180 180; l 7.5 7.5 7.5 10; l 16.5 7.5 16.5 10; l 12 14.2 12 17.2"},
    {"risk-permanent", "P 8 2.8 16 2.8 21.2 8 21.2 16 16 21.2 8 21.2 2.8 16 2.8 8; l 12 7.2 12 12.8; f 12 16.4 1.25"},
    {"nav-performance", "a 12 13 9 151 238; l 12 13 16.5 8.4; f 12 13 1.5; l 8.6 19 15.4 19"},
    {"nav-clean", "P 9.5 3 11.7 8.8 17.5 11 11.7 13.2 9.5 19 7.3 13.2 1.5 11 7.3 8.8; l 19.5 2.8 19.5 8.3; l 16.75 5.55 22.25 5.55; f 19.5 17.8 1.3"},
    {"nav-journal", "r 5 3 15 18 2.5; l 3 7.5 6.2 7.5; l 3 12 6.2 12; l 3 16.5 6.2 16.5; l 9.4 8.5 16.5 8.5; l 9.4 12 16.5 12; l 9.4 15.5 14.4 15.5"},
    {"sun", "c 12 12 4; l 12 2 12 4; l 12 20 12 22; l 4.93 4.93 6.34 6.34; l 17.66 17.66 19.07 19.07; l 2 12 4 12; l 20 12 22 12; l 6.34 17.66 4.93 19.07; l 19.07 4.93 17.66 6.34"},
    {"moon", "a 12 12 9 0 270; a 16.5 7.5 6.364 225 -180"},
    {"settings", "g 12 12 9.6 7.4 8; c 12 12 3"},
    {"x", "l 18 6 6 18; l 6 6 18 18"},
    {"minus", "l 5 12 19 12"},
    {"home", "p 3 11 12 3.5 21 11; p 5.5 9 5.5 20.5 10 20.5 10 14.5 14 14.5 14 20.5 18.5 20.5 18.5 9"},
    {"list", "l 8.5 6 21 6; l 8.5 12 21 12; l 8.5 18 21 18; f 4 6 1.3; f 4 12 1.3; f 4 18 1.3"},
    {"sliders", "l 3 7 13 7; l 19 7 21 7; c 16 7 2.6; l 3 17 5 17; l 11 17 21 17; c 8 17 2.6"},
    {"search", "c 11 11 7; l 21 21 16 16"},
    {"chevron", "p 9 18 15 12 9 6"},
    {"check", "p 20 6 9 17 4 12"},
    {"check-circle", "c 12 12 10; p 8 12.3 11 15.2 16.2 9.3"},
    {"x-circle", "c 12 12 10; l 15 9 9 15; l 9 9 15 15"},
    {"alert", "P 12 3.2 21.6 20 2.4 20; l 12 9.5 12 13.5; f 12 16.8 1.2"},
    {"info", "c 12 12 10; l 12 11 12 16.5; f 12 7.8 1.2"},
    {"heart", "l 12 21 5 14; b 5 14 3.5 12.55 2 10.8 2 8.5; a 7.5 8.5 5.5 180 90; b 7.5 3 9.26 3 10.5 3.5 12 5; b 12 5 13.5 3.5 14.74 3 16.5 3; a 16.5 8.5 5.5 270 90; b 22 8.5 22 10.79 20.49 12.54 19 14; l 19 14 12 21; p 3.5 12 8.5 12 10 9.5 13 15 14.5 12 20.5 12"},
    {"zap", "P 13 2 3 14 12 14 11 22 21 10 12 10"},
    {"trash", "l 3 6 21 6; p 19 6 19 20 17 22 7 22 5 20 5 6; p 8 6 8 4 10 2 14 2 16 4 16 6; l 10 11 10 17; l 14 11 14 17"},
    {"sparkles", "P 10 3 11.8 8.2 17 10 11.8 11.8 10 17 8.2 11.8 3 10 8.2 8.2; l 19 3 19 7; l 17 5 21 5; l 18 16 18 20; l 16 18 20 18"},
    {"grid", "r 3 3 7.5 7.5 1.8; r 13.5 3 7.5 7.5 1.8; r 13.5 13.5 7.5 7.5 1.8; r 3 13.5 7.5 7.5 1.8"},
    {"monitor", "r 2 3 20 14 2.2; l 8 21 16 21; l 12 17 12 21"},
    {"cpu", "r 4 4 16 16 2.2; r 9 9 6 6 1; l 9 1.5 9 4; l 15 1.5 15 4; l 9 20 9 22.5; l 15 20 15 22.5; l 20 9 22.5 9; l 20 15 22.5 15; l 1.5 9 4 9; l 1.5 15 4 15"},
    {"undo", "a 12 12 9 180 -315; l 5.64 5.64 3 8; p 3 3 3 8 8 8"},
    {"history", "a 12 12 9 180 -315; l 5.64 5.64 3 8; p 3 3 3 8 8 8; p 12 7 12 12 15.5 14"},
    {"refresh", "a 12 12 9 0 315; l 18.36 5.64 21 8; p 21 3 21 8 16 8"},
    {"power", "l 12 2 12 11; a 12 12.5 9 -55 290"},
    {"globe", "c 12 12 10; l 2 12 22 12; e 12 12 4.2 10"},
    {"bug", "e 12 14.5 5 6.5; l 12 10 12 20.5; a 12 8.6 3.2 180 180; l 9.6 6.4 8 4; l 14.4 6.4 16 4; l 7.2 12.5 3.5 11; l 16.8 12.5 20.5 11; l 7 16.5 3.5 18; l 17 16.5 20.5 18"},
    {"play", "c 12 12 10; P 10 8.2 15.8 12 10 15.8"},
    {"package", "P 12 2.4 20.8 7.3 20.8 16.8 12 21.8 3.2 16.8 3.2 7.3; p 3.2 7.3 12 12.2 20.8 7.3; l 12 12.2 12 21.8; l 7.6 9.8 16.4 4.9"},
    {"download", "l 12 3 12 15; p 7 10 12 15 17 10; p 3 15 3 19 5 21 19 21 21 19 21 15"},
    {"plug", "l 9 2 9 7; l 15 2 15 7; P 6 7 18 7 18 11 14.5 15.5 9.5 15.5 6 11; l 12 15.5 12 22"},
    {"shield", "b 12 22 12 22 20 18 20 12; l 20 12 20 5; l 20 5 12 2; l 12 2 4 5; l 4 5 4 12; b 4 12 4 18 12 22 12 22"},
    {"shield-check", "b 12 22 12 22 20 18 20 12; l 20 12 20 5; l 20 5 12 2; l 12 2 4 5; l 4 5 4 12; b 4 12 4 18 12 22 12 22; p 8.8 12 11 14.2 15.4 9.8"},
    {"lock", "r 4 11 16 10.5 2.2; a 12 7 5 180 180; l 7 7 7 11; l 17 7 17 11"},
    {"gauge", "a 12 14 9 150 240; l 12 14 16 9.5; f 12 14 1.4"},
    {"drive", "r 2 13 20 8 2; p 2 13 5.5 4.5 18.5 4.5 22 13; f 6.5 17 1.1; l 10 17 17 17"},
    {"memory", "r 2 6 20 12 1.8; l 6 10 6 14; l 10 10 10 14; l 14 10 14 14; l 18 10 18 14; l 6 18 6 21; l 12 18 12 21; l 18 18 18 21"},
    {"spinner", "a 12 12 9 -90 270"},
    {"gamepad", "r 2 7 20 11 4; l 6 12.5 10 12.5; l 8 10.5 8 14.5; f 15.5 11.5 1.1; f 18 13.8 1.1"},
    {"file-text", "p 14 2 6 2 4 4 4 20 6 22 18 22 20 20 20 8 14 2; p 14 2 14 8 20 8; l 8 13 16 13; l 8 17 16 17"},
    {"pie", "a 12 12 10 -90 270; p 12 2 12 12 22 12"},
    {"activity", "p 2 12 6 12 9 4 15 20 18 12 22 12"},
    {"thermo", "l 12 4 12 14; a 12 17.5 3.5 -60 300; a 12 4 2 180 180; l 10 4 10 14; l 14 4 14 14"}
  };
  public static bool Has(string n) { return n != null && (n == "theme" || defs.ContainsKey(n)); }
  // Accepte un nom d'icône ou un ancien glyphe Segoe MDL2 (compatibilité)
  public static string Resolve(string t) {
    if (string.IsNullOrEmpty(t)) return null;
    if (t.Length == 1) { switch ((int)t[0]) { case 0xE706: return "theme"; case 0xE713: return "settings"; case 0xEA99: return "trash"; case 0xE7A7: return "undo"; case 0xE777: return "history"; case 0xE772: return "plug"; case 0xE72C: return "power"; case 0xE774: return "globe"; case 0xE768: return "play"; case 0xE895: return "refresh"; case 0xE946: return "info"; case 0xE7BA: return "alert"; case 0xE73E: return "check-circle"; case 0xE783: return "x-circle"; case 0xE95E: return "heart"; case 0xE930: return "check-circle"; case 0xE945: return "zap"; case 0xE74D: return "sparkles"; case 0xE71D: return "grid"; case 0xE770: return "monitor"; case 0xE950: return "cpu"; case 0xE76C: return "chevron"; case 0xE721: return "search"; case 0xE896: return "download"; case 0x2715: return "x"; case 0x2013: return "minus"; case 0x21B6: return "undo"; } return (int)t[0] < 0x2000 ? t : null; }   // nom d'1 lettre (ex. « x » = fermer) : c'est un nom, pas un glyphe
    return t;
  }
  static PointF[] Gear(float cx, float cy, float ro, float ri, int n, float k, float ox, float oy) {
    List<PointF> l = new List<PointF>(); float st = 360f / n;
    for (int i = 0; i < n; i++) {
      float a = i * st;
      float[,] q = { { a - st * 0.30f, ri }, { a - st * 0.17f, ro }, { a + st * 0.17f, ro }, { a + st * 0.30f, ri } };
      for (int j = 0; j < 4; j++) { double t = (q[j, 0] - 90) * Math.PI / 180; l.Add(new PointF(ox + (float)(cx + q[j, 1] * Math.Cos(t)) * k, oy + (float)(cy + q[j, 1] * Math.Sin(t)) * k)); }
    }
    return l.ToArray();
  }
  // v5.7 : chaque icône est analysée une seule fois puis gardée en mémoire
  static readonly Dictionary<string, List<KeyValuePair<string, float[]>>> cache = new Dictionary<string, List<KeyValuePair<string, float[]>>>();
  static List<KeyValuePair<string, float[]>> Parts(string name, string d) {
    List<KeyValuePair<string, float[]>> l;
    if (cache.TryGetValue(name, out l)) return l;
    l = new List<KeyValuePair<string, float[]>>();
    foreach (string part in d.Split(new char[] { ';' })) {
      string[] a = part.Trim().Split(new char[] { ' ' }, StringSplitOptions.RemoveEmptyEntries);
      if (a.Length == 0) continue;
      float[] v = new float[a.Length - 1];
      for (int i = 1; i < a.Length; i++) v[i - 1] = float.Parse(a[i], System.Globalization.CultureInfo.InvariantCulture);
      l.Add(new KeyValuePair<string, float[]>(a[0], v));
    }
    cache[name] = l; return l;
  }
  public static void Draw(Graphics g, string name, RectangleF box, Color col, float stroke) {
    if (name == "theme") name = LkBadge.Light ? "moon" : "sun";
    string d; if (name == null || !defs.TryGetValue(name, out d) || box.Width < 2) return;
    float k = Math.Min(box.Width, box.Height) / 24f;
    float ox = box.X + (box.Width - 24 * k) / 2f, oy = box.Y + (box.Height - 24 * k) / 2f;
    GraphicsState gs = g.Save();
    g.SmoothingMode = SmoothingMode.AntiAlias; g.PixelOffsetMode = PixelOffsetMode.HighQuality;
    try {
      using (Pen pen = new Pen(col, Math.Max(1.25f, stroke * k))) using (SolidBrush br = new SolidBrush(col)) {
        pen.StartCap = LineCap.Round; pen.EndCap = LineCap.Round; pen.LineJoin = LineJoin.Round;
        foreach (KeyValuePair<string, float[]> kv in Parts(name, d)) {
          float[] v = kv.Value; string op = kv.Key;
          switch (op) {
            case "l": g.DrawLine(pen, ox + v[0] * k, oy + v[1] * k, ox + v[2] * k, oy + v[3] * k); break;
            case "p": case "P": {
              PointF[] pts = new PointF[v.Length / 2];
              for (int i = 0; i < pts.Length; i++) pts[i] = new PointF(ox + v[2 * i] * k, oy + v[2 * i + 1] * k);
              if (op == "P") g.DrawPolygon(pen, pts); else g.DrawLines(pen, pts); break; }
            case "c": g.DrawEllipse(pen, ox + (v[0] - v[2]) * k, oy + (v[1] - v[2]) * k, 2 * v[2] * k, 2 * v[2] * k); break;
            case "e": g.DrawEllipse(pen, ox + (v[0] - v[2]) * k, oy + (v[1] - v[3]) * k, 2 * v[2] * k, 2 * v[3] * k); break;
            case "f": g.FillEllipse(br, ox + (v[0] - v[2]) * k, oy + (v[1] - v[2]) * k, 2 * v[2] * k, 2 * v[2] * k); break;
            case "a": g.DrawArc(pen, ox + (v[0] - v[2]) * k, oy + (v[1] - v[2]) * k, 2 * v[2] * k, 2 * v[2] * k, v[3], v[4]); break;
            case "b": g.DrawBezier(pen, ox + v[0] * k, oy + v[1] * k, ox + v[2] * k, oy + v[3] * k, ox + v[4] * k, oy + v[5] * k, ox + v[6] * k, oy + v[7] * k); break;
            case "r": using (GraphicsPath p = LkNative.Round(new RectangleF(ox + v[0] * k, oy + v[1] * k, v[2] * k, v[3] * k), v[4] * k)) g.DrawPath(pen, p); break;
            case "g": g.DrawPolygon(pen, Gear(v[0], v[1], v[2], v[3], (int)v[4], k, ox, oy)); break;
          }
        }
      }
    } finally { g.Restore(gs); }
  }
}
// Icône (remplace les glyphes Segoe MDL2) : couleur = ForeColor, pastille colorée optionnelle (Chip)
public class LkIcon : Control {
  public static bool Chips = false;   // v5.4 (épuré) : pas de pastille colorée derrière les icônes
  public Color Chip = Color.Empty; public int ChipAlpha = 34; public float Radius = 9; public float IconSize = 0; public float Stroke = 1.6f;
  public bool ShowChip = false;
  public LkIcon() { SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw | ControlStyles.SupportsTransparentBackColor, true); }
  protected override void OnTextChanged(EventArgs e) { Invalidate(); base.OnTextChanged(e); }
  protected override void OnPaintBackground(PaintEventArgs e) { try { PeindreFondLk(e); } catch (Exception ex) { LkSafe.Paint(this, ex, e); } }   // v5.10
  void PeindreFondLk(PaintEventArgs e) {
    LkCard k = Parent as LkCard;
    if (k != null) e.Graphics.Clear(k.CurrentFill); else if (BackColor.A == 255) e.Graphics.Clear(BackColor); else base.OnPaintBackground(e);
  }
  protected override void OnPaint(PaintEventArgs e) { try { PeindreLk(e); } catch (Exception ex) { LkSafe.Paint(this, ex, e); } }   // v5.10
  void PeindreLk(PaintEventArgs e) {
    Graphics g = e.Graphics; g.SmoothingMode = SmoothingMode.AntiAlias;
    if (!Chip.IsEmpty && (Chips || ShowChip)) {
      float cs = Math.Min(Width, Height) - 1;
      using (GraphicsPath p = LkNative.Round(new RectangleF((Width - 1 - cs) / 2f, (Height - 1 - cs) / 2f, cs, cs), Radius))
      using (SolidBrush b = new SolidBrush(Color.FromArgb(Math.Min(255, LkBadge.Light ? ChipAlpha + 8 : ChipAlpha), Chip))) g.FillPath(b, p);
    }
    float sz = IconSize > 0 ? IconSize : Math.Min(Width, Height) * 0.6f;
    LkIcons.Draw(g, LkIcons.Resolve(Text), new RectangleF((Width - sz) / 2f, (Height - sz) / 2f, sz, sz), Enabled ? ForeColor : Color.Gray, Stroke);
  }
}


// Bandeau d'alerte : conteneur arrondi teinté + bordure (enfants : labels transparents)
public class LkTint : Panel {
  // v5.4 (épuré) : plus d'encadré coloré ; une simple ligne icône + texte
  public Color Accent = Color.FromArgb(245, 158, 11); public int Radius = 12;
  public void Apparaitre() { }
  public LkTint() { SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw | ControlStyles.SupportsTransparentBackColor, true); }
}

// Grand bandeau violet du Tableau de bord (dégradé + halo), identique en thème clair et sombre
public class LkHero : Panel {
  // v5.4 (épuré) : zone à plat, sans dégradé ; seule la fine barre de progression d'OPTIMISER est dessinée
  public int Radius = 18;
  public float Prog = -1f; public Rectangle ProgRect = Rectangle.Empty; float progShown; int ptok;
  public void SetProg(float v) {
    float from = progShown < 0 ? 0 : progShown; Prog = v; int my = ++ptok;
    if (v < 0) { progShown = -1; Invalidate(); return; }
    if (!LkAnim.On || !IsHandleCreated) { progShown = v; Invalidate(); return; }
    LkAnim.Tween(400, () => my == ptok && !IsDisposed, p => { progShown = from + (v - from) * p; Invalidate(Rectangle.Inflate(ProgRect, 2, 2)); }, null);
  }
  public LkHero() { SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true); }
  // v5.7 : fond de carte + bordure + halo (Fill vide = ancien rendu à plat)
  public Color Fill = Color.Empty, Border = Color.Empty, Glow = Color.FromArgb(140, 82, 255), Glow2 = Color.FromArgb(18, 224, 255); public Rectangle GlowRect = Rectangle.Empty; public int GlowAlpha = 46;
  protected override CreateParams CreateParams { get { CreateParams cp = base.CreateParams; if (LkCard.Compose) cp.ExStyle |= 0x02000000; return cp; } }
  protected override void OnPaintBackground(PaintEventArgs e) { try { e.Graphics.Clear(LkCard.BackOf(this)); } catch (Exception ex) { LkSafe.Paint(this, ex, e); } }
  protected override void OnPaint(PaintEventArgs e) { try { PeindreLk(e); } catch (Exception ex) { LkSafe.Paint(this, ex, e); } }   // v5.10
  void PeindreLk(PaintEventArgs e) {
    Graphics g = e.Graphics; g.SmoothingMode = SmoothingMode.AntiAlias;
    if (!Fill.IsEmpty) {
      using (GraphicsPath p = LkNative.Round(new RectangleF(0, 0, Width - 0.5f, Height - 0.5f), Radius)) {
        using (SolidBrush b = new SolidBrush(Fill)) g.FillPath(b, p);
        if (!GlowRect.IsEmpty) {
          g.SetClip(p);
          using (GraphicsPath el = new GraphicsPath()) {
            el.AddEllipse(GlowRect);
            using (PathGradientBrush pb = new PathGradientBrush(el)) {
              pb.CenterColor = Color.FromArgb(GlowAlpha, Glow); pb.SurroundColors = new Color[] { Color.FromArgb(0, Glow2) };
              g.FillPath(pb, el);
            }
          }
          g.ResetClip();
        }
      }
      if (!Border.IsEmpty) using (GraphicsPath p = LkNative.Round(new RectangleF(0.5f, 0.5f, Width - 1.5f, Height - 1.5f), Radius - 0.5f)) using (Pen pn = new Pen(Border, 1f)) g.DrawPath(pn, p);
    }
    if (Prog >= 0 && progShown >= 0 && ProgRect.Width > 0) {
      RectangleF pr = ProgRect; float rr = pr.Height / 2f;
      Color tr = LkBadge.Light ? Color.FromArgb(228, 228, 234) : Color.FromArgb(36, 36, 44);
      using (GraphicsPath t = LkNative.Round(pr, rr)) using (SolidBrush b = new SolidBrush(tr)) g.FillPath(b, t);
      float w = pr.Width * Math.Max(0f, Math.Min(100f, progShown)) / 100f;
      if (w >= 1) { if (w < pr.Height) w = pr.Height; using (GraphicsPath t = LkNative.Round(new RectangleF(pr.X, pr.Y, w, pr.Height), rr)) using (LinearGradientBrush b = new LinearGradientBrush(LkNative.R1(new RectangleF(pr.X - 1, pr.Y, pr.Width + 2, pr.Height)), Color.FromArgb(18, 224, 255), Color.FromArgb(140, 82, 255), 0f)) g.FillPath(b, t); }
    }
  }
}

// Pastille de profil dans le bandeau (titre + sous-titre), sélection en blanc plein
// v5.8 : élément de navigation de la barre latérale (icône + texte, survol en fondu, actif = fond teinté + barre cyan -> violet)
public class LkNav : LkActionControl {
  public Color HoverFill = Color.FromArgb(23, 23, 28), ActiveFill = Color.FromArgb(28, 23, 48), ActiveFore = Color.White;
  public string Icon = null; public int Radius = 10; public float IconSize = 18f; public Font ActiveFont;
  bool active; float h; int tok;
  public LkNav() { SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true); Cursor = Cursors.Hand; AccessibleRole = AccessibleRole.PageTab; }
  public bool Active { get { return active; } set { if (active == value) return; active = value; Invalidate(); } }
  void Survol(float to) {
    float from = h; int my = ++tok;
    if (from == to) return;
    LkAnim.Tween((int)(120 * Math.Abs(to - from)), () => my == tok && !IsDisposed, p => { h = from + (to - from) * p; Invalidate(); }, null);
  }
  protected override void OnMouseEnter(EventArgs e) { Survol(1f); base.OnMouseEnter(e); }
  protected override void OnMouseLeave(EventArgs e) { Survol(0f); base.OnMouseLeave(e); }
  protected override void OnTextChanged(EventArgs e) { Invalidate(); base.OnTextChanged(e); }
  protected override void OnPaintBackground(PaintEventArgs e) { try { e.Graphics.Clear(LkCard.BackOf(this)); } catch (Exception ex) { LkSafe.Paint(this, ex, e); } }
  protected override void OnPaint(PaintEventArgs e) { try { PeindreLk(e); } catch (Exception ex) { LkSafe.Paint(this, ex, e); } }   // v5.10
  void PeindreLk(PaintEventArgs e) {
    Graphics g = e.Graphics; g.SmoothingMode = SmoothingMode.AntiAlias;
    Color fond = LkCard.BackOf(this);
    RectangleF r = new RectangleF(0.5f, 0.5f, Width - 1.5f, Height - 1.5f);
    Color icoActif = LkBadge.Light ? Color.FromArgb(83, 51, 173) : Color.FromArgb(198, 182, 255);
    if (active) {
      using (GraphicsPath p = LkNative.Round(r, Radius)) {
        using (SolidBrush b = new SolidBrush(ActiveFill)) g.FillPath(b, p);
        using (Pen pen = new Pen(Color.FromArgb(LkBadge.Light ? 58 : 64, icoActif))) g.DrawPath(pen, p);
      }
    } else if (h > 0.01f) using (GraphicsPath p = LkNative.Round(r, Radius)) using (SolidBrush b = new SolidBrush(LkAnim.Mix(fond, HoverFill, h))) g.FillPath(b, p);
    Color fc = active ? ActiveFore : LkAnim.Mix(ForeColor, ActiveFore, h * 0.75f);
    float x0 = Height * 0.34f;
    if (!string.IsNullOrEmpty(Icon)) {
      float tuile = Height * 0.72f, tuileX = Height * 0.16f;
      if (active) {
        using (GraphicsPath p = LkNative.Round(new RectangleF(tuileX, (Height - tuile) / 2f, tuile, tuile), tuile * 0.28f))
        using (SolidBrush b = new SolidBrush(Color.FromArgb(LkBadge.Light ? 22 : 28, icoActif))) g.FillPath(b, p);
      }
      LkIcons.Draw(g, Icon, new RectangleF(tuileX + (tuile - IconSize) / 2f, (Height - IconSize) / 2f, IconSize, IconSize), active ? icoActif : fc, 2f);
      x0 = tuileX + tuile + Height * 0.22f;
    }
    Font f = active && ActiveFont != null ? ActiveFont : Font;
    TextRenderer.DrawText(g, Text, f, new Rectangle((int)x0, 0, Math.Max(10, Width - (int)x0 - 6), Height), fc, TextFormatFlags.Left | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine | TextFormatFlags.NoPrefix | TextFormatFlags.EndEllipsis);
    PeindreFocus(g, Radius);
  }
}

public class LkPill : Control {
  // v5.4 (épuré) : contour fin, rempli d'une teinte légère quand il est choisi
  public string Sub = ""; public bool Selected; public int Radius = 12; public Font SubFont; float h; int tok;
  public string Icon = null; public bool SubRight = false;   // v5.8 : ligne large (icône, nom à gauche, nombre de réglages à droite)
  public LkPill() { SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw | ControlStyles.SupportsTransparentBackColor, true); BackColor = Color.Transparent; Cursor = Cursors.Hand; }
  void Survol(float to) {
    float from = h; int my = ++tok;
    if (from == to) return;
    LkAnim.Tween((int)(130 * Math.Abs(to - from)), () => my == tok && !IsDisposed, p => { h = from + (to - from) * p; Invalidate(); }, null);
  }
  protected override void OnMouseEnter(EventArgs e) { Survol(1f); base.OnMouseEnter(e); }
  protected override void OnMouseLeave(EventArgs e) { Survol(0f); base.OnMouseLeave(e); }
  protected override void OnTextChanged(EventArgs e) { Invalidate(); base.OnTextChanged(e); }
  protected override void OnPaintBackground(PaintEventArgs e) { try { e.Graphics.Clear(LkCard.BackOf(this)); } catch (Exception ex) { LkSafe.Paint(this, ex, e); } }
  protected override void OnPaint(PaintEventArgs e) { try { PeindreLk(e); } catch (Exception ex) { LkSafe.Paint(this, ex, e); } }   // v5.10
  void PeindreLk(PaintEventArgs e) {
    Graphics g = e.Graphics; g.SmoothingMode = SmoothingMode.AntiAlias; g.TextRenderingHint = TextRenderingHint.ClearTypeGridFit;
    bool L = LkBadge.Light;
    Color acc = L ? Color.FromArgb(124, 77, 255) : Color.FromArgb(167, 139, 250);
    Color ligne = L ? Color.FromArgb(220, 220, 228) : Color.FromArgb(44, 44, 54);
    Color ligneH = L ? Color.FromArgb(190, 190, 202) : Color.FromArgb(70, 70, 84);
    RectangleF r = new RectangleF(0.75f, 0.75f, Width - 2f, Height - 2f);
    using (GraphicsPath p = LkNative.Round(r, Radius)) {
      if (Selected) {
        using (SolidBrush b = new SolidBrush(Color.FromArgb(L ? 20 : 26, acc))) g.FillPath(b, p);
        using (Pen pn = new Pen(acc, 1.5f)) g.DrawPath(pn, p);
      } else using (Pen pn = new Pen(LkAnim.Mix(ligne, ligneH, h), 1f)) g.DrawPath(pn, p);
    }
    int pad = (int)(Height * 0.28f);
    Color c1 = Selected ? acc : (L ? Color.FromArgb(24, 24, 31) : Color.FromArgb(237, 237, 242));
    Color c2 = L ? Color.FromArgb(95, 95, 110) : Color.FromArgb(139, 139, 154);
    if (SubRight) {
      float isz = Height * 0.40f, x0 = Height * 0.30f;
      if (!string.IsNullOrEmpty(Icon)) { LkIcons.Draw(g, Icon, new RectangleF(x0, (Height - isz) / 2f, isz, isz), acc, 2.2f); x0 += isz + Height * 0.26f; }
      TextFormatFlags tl = TextFormatFlags.Left | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine | TextFormatFlags.NoPrefix | TextFormatFlags.EndEllipsis;
      TextFormatFlags tr = TextFormatFlags.Right | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine | TextFormatFlags.NoPrefix;
      int ws = SubFont != null ? TextRenderer.MeasureText(g, Sub, SubFont, Size.Empty, tr).Width : 0;
      TextRenderer.DrawText(g, Text, Font, new Rectangle((int)x0, 0, Math.Max(10, Width - (int)x0 - ws - pad * 2), Height), c1, tl);
      if (SubFont != null) TextRenderer.DrawText(g, Sub, SubFont, new Rectangle(0, 0, Width - pad, Height), c2, tr);
      return;
    }
    using (SolidBrush b1 = new SolidBrush(c1)) g.DrawString(Text, Font, b1, pad, Height * 0.14f);
    if (SubFont != null) using (SolidBrush b2 = new SolidBrush(c2)) g.DrawString(Sub, SubFont, b2, pad, Height * 0.54f);
  }
}

// Gros bouton rond « OPTIMISER » : halo qui respire en continu, pulsation plus forte pendant l'exécution
public class LkOrb : Control {
  public string Sub = ""; public Font SubFont; bool busy; float phase; float h; int tok; bool loop; int dots;
  float progShown = -1f; int ptok;   // v5.15 : champs jamais lus retirés (ripple, prog)
  // v5.8 : mode anneau de score (Score >= 0) : piste + arc dégradé cyan -> violet, grand nombre au centre.
  // Pendant OPTIMISER, l'arc montre la progression à la place du score.
  public float Score = -1f; float scoreShown = 0f; int stok; public Font SmallFont;
  public void SetScore(float v) {
    v = Math.Max(0f, Math.Min(1f, v));
    if (v == Score) return;
    float from = Score < 0f ? 0f : scoreShown; Score = v; int my = ++stok;
    if (!IsHandleCreated || !Visible || LkAnim.Reduit) { scoreShown = v; Invalidate(); return; }
    LkAnim.Tween(280, () => my == stok && !IsDisposed, p => { scoreShown = p >= 1f ? v : from + (v - from) * p; Invalidate(); }, null);
  }
  void PaintScore(Graphics g, bool L) {
    float cx = Width / 2f, cy = Height / 2f, R = Math.Min(Width, Height) / 2f - 2f, w = Math.Max(4f, R * 0.15f), rr = R - w / 2f;
    if (R < 8f || rr - w < 2f) return;   // v5.10 : trop petit pour l'anneau (rectangles négatifs -> exception GDI+)
    float ph = LkAnim.Boucles && busy ? phase : 0f;
    Color piste = L ? Color.FromArgb(228, 228, 236) : Color.FromArgb(40, 40, 50);
    piste = LkAnim.Mix(piste, L ? Color.FromArgb(210, 200, 250) : Color.FromArgb(62, 50, 110), ph * 0.6f);
    RectangleF rc = new RectangleF(cx - rr, cy - rr, rr * 2, rr * 2);
    using (Pen tr = new Pen(piste, w)) g.DrawEllipse(tr, rc);
    float frac = progShown >= 0f ? progShown : scoreShown;
    if (frac > 0.003f) using (LinearGradientBrush gb = new LinearGradientBrush(LkNative.R1(new RectangleF(cx - R, cy - R, R * 2, R * 2)), Color.FromArgb(18, 224, 255), Color.FromArgb(140, 82, 255), 135f))
      using (Pen pn = new Pen(gb, w)) { pn.StartCap = LineCap.Round; pn.EndCap = LineCap.Round; g.DrawArc(pn, rc, -90f, 360f * Math.Min(1f, frac)); }
    string t = Text; if (busy && LkAnim.Boucles) t = Text.TrimEnd('.', ' ') + new string('.', dots).PadRight(3);
    using (StringFormat sf = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center }) {
      float ri = rr - w;
      Font ft = (SmallFont != null && Text.TrimEnd('.', ' ').Length > 3) ? SmallFont : Font;
      using (SolidBrush b = new SolidBrush(ForeColor)) g.DrawString(t, ft, b, new RectangleF(cx - ri - 4, cy - ri * 0.62f, ri * 2 + 8, ri * 0.95f), sf);
      if (SubFont != null) using (SolidBrush b = new SolidBrush(L ? Color.FromArgb(95, 95, 110) : Color.FromArgb(139, 139, 154))) g.DrawString(Sub, SubFont, b, new RectangleF(cx - ri, cy + ri * 0.30f, ri * 2, ri * 0.45f), sf);
    }
  }
  // v5.3 : anneau de progression autour du bouton (v < 0 : caché)
  public void SetProgress(float v) {
    if (v < 0f) { ++ptok; progShown = -1f; Invalidate(); return; }
    v = Math.Min(1f, v); float from = progShown < 0f ? 0f : progShown; int my = ++ptok;
    LkAnim.Tween(420, () => my == ptok && !IsDisposed, p => { progShown = from + (v - from) * p; Invalidate(); }, null);
  }
  public LkOrb() { SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw | ControlStyles.SupportsTransparentBackColor, true); BackColor = Color.Transparent; Cursor = Cursors.Hand; }
  public bool Busy { get { return busy; } set { busy = value; Invalidate(); Boucle(); } }
  // Une seule boucle d'animation, seulement quand le bouton est visible
  public void Boucle() {
    if (loop || !busy || !LkAnim.Boucles || !Visible || IsDisposed) return; loop = true;   // v5.5 : rien au repos
    LkAnim.AddLoop(() => {
      if (IsDisposed || !Visible || !busy || !LkAnim.Boucles) { loop = false; phase = 0f; Invalidate(); return false; }
      long ms = LkAnim.Millisecondes; const double per = 1100.0;
      phase = (float)(0.5 - 0.5 * Math.Cos(ms * 2 * Math.PI / per)); dots = (int)(ms / 400 % 4); Invalidate(); return true;
    });
  }
  protected override void OnVisibleChanged(EventArgs e) { base.OnVisibleChanged(e); if (Visible) Boucle(); }
  void Survol(float to) {
    float from = h; int my = ++tok;
    if (from == to) return;
    LkAnim.Tween((int)(150 * Math.Abs(to - from)), () => my == tok && !IsDisposed, p => { h = from + (to - from) * p; Invalidate(); }, null);
  }
  protected override void OnMouseEnter(EventArgs e) { Survol(1f); base.OnMouseEnter(e); }
  protected override void OnMouseLeave(EventArgs e) { Survol(0f); base.OnMouseLeave(e); }
  protected override void OnTextChanged(EventArgs e) { Invalidate(); base.OnTextChanged(e); }
  public void PerformClick() { if (Enabled) OnClick(EventArgs.Empty); }
  protected override void OnPaint(PaintEventArgs e) { try { PeindreLk(e); } catch (Exception ex) { LkSafe.Paint(this, ex, e); } }   // v5.10
  void PeindreLk(PaintEventArgs e) {
    // v5.4 (épuré) : disque plein violet, anneau fin qui respire très doucement, anneau de progression
    Graphics g = e.Graphics; g.SmoothingMode = SmoothingMode.AntiAlias; g.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
    bool L = LkBadge.Light;
    if (Score >= 0f) { PaintScore(g, L); return; }
    Color acc = Color.FromArgb(140, 82, 255);
    float cx = Width / 2f, cy = Height / 2f, R = Math.Min(Width, Height) / 2f - 2;
    if (R < 4f) return;   // v5.10 : trop petit pour être dessiné
    float ph = LkAnim.Boucles ? phase : 0f;
    float rp = R * 0.94f, w = Math.Max(2f, R * 0.035f);
    Color piste = L ? Color.FromArgb(226, 222, 245) : Color.FromArgb(40, 34, 64);
    using (Pen tr = new Pen(LkAnim.Mix(piste, Color.FromArgb(L ? 205 : 62, L ? 196 : 50, L ? 245 : 110), busy ? ph : ph * 0.5f), w)) g.DrawEllipse(tr, cx - rp, cy - rp, rp * 2, rp * 2);
    if (progShown >= 0f && progShown > 0.002f) using (LinearGradientBrush gb = new LinearGradientBrush(LkNative.R1(new RectangleF(cx - rp - 2, cy - rp - 2, rp * 2 + 4, rp * 2 + 4)), Color.FromArgb(18, 224, 255), Color.FromArgb(167, 139, 250), 45f)) using (Pen pn = new Pen(gb, w * 1.6f)) { pn.StartCap = LineCap.Round; pn.EndCap = LineCap.Round; g.DrawArc(pn, cx - rp, cy - rp, rp * 2, rp * 2, -90f, 360f * progShown); }
    float ri = R * (0.78f + 0.015f * h);
    Color fill = busy ? LkAnim.Mix(acc, Color.FromArgb(160, 112, 255), ph * 0.6f) : LkAnim.Mix(acc, Color.FromArgb(122, 64, 238), h);
    Color fill2 = LkAnim.Mix(Color.FromArgb(76, 110, 255), Color.FromArgb(60, 92, 240), busy ? 0f : h);
    using (LinearGradientBrush b = new LinearGradientBrush(LkNative.R1(new RectangleF(cx - ri - 1, cy - ri - 1, ri * 2 + 2, ri * 2 + 2)), fill2, fill, 45f)) g.FillEllipse(b, cx - ri, cy - ri, ri * 2, ri * 2);
    string t = Text; if (busy && LkAnim.Boucles) t = Text.TrimEnd('.', ' ') + new string('.', dots).PadRight(3);
    using (StringFormat sf = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center }) {
      using (SolidBrush b = new SolidBrush(Color.White)) g.DrawString(t, Font, b, new RectangleF(cx - ri, cy - ri * 0.55f, ri * 2, ri * 0.7f), sf);
      if (SubFont != null) using (SolidBrush b = new SolidBrush(Color.FromArgb(215, 255, 255, 255))) g.DrawString(Sub, SubFont, b, new RectangleF(cx - ri * 0.92f, cy + ri * 0.12f, ri * 1.84f, ri * 0.5f), sf);
    }
  }
}

// v5.7 : titre de section : petite barre cyan -> violet, texte, filet fin jusqu'au bord (un seul contrôle)
public class LkSection : Control {
  public Color Line = Color.FromArgb(37, 37, 45); public Color A1 = Color.FromArgb(18, 224, 255), A2 = Color.FromArgb(140, 82, 255);
  public LkSection() { SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true); }
  protected override void OnTextChanged(EventArgs e) { Invalidate(); base.OnTextChanged(e); }
  protected override void OnPaintBackground(PaintEventArgs e) { try { e.Graphics.Clear(LkCard.BackOf(this)); } catch (Exception ex) { LkSafe.Paint(this, ex, e); } }
  protected override void OnPaint(PaintEventArgs e) { try { PeindreLk(e); } catch (Exception ex) { LkSafe.Paint(this, ex, e); } }   // v5.10
  void PeindreLk(PaintEventArgs e) {
    Graphics g = e.Graphics; g.SmoothingMode = SmoothingMode.AntiAlias;
    float bh = Height * 0.62f, bw = Math.Max(3f, Height * 0.16f), by = (Height - bh) / 2f;
    using (GraphicsPath p = LkNative.Round(new RectangleF(0, by, bw, bh), bw / 2f))
    using (LinearGradientBrush b = new LinearGradientBrush(LkNative.R1(new RectangleF(0, by - 1, bw, bh + 2)), A1, A2, 90f)) g.FillPath(b, p);
    int x = (int)(bw + Height * 0.45f);
    TextFormatFlags tf = TextFormatFlags.Left | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine | TextFormatFlags.NoPrefix | TextFormatFlags.NoPadding;
    int tw = TextRenderer.MeasureText(g, Text, Font, Size.Empty, tf).Width;
    TextRenderer.DrawText(g, Text, Font, new Rectangle(x, 0, Width - x, Height), ForeColor, LkCard.BackOf(this), tf);
    int lx = x + tw + (int)(Height * 0.6f);
    if (lx < Width - 4) using (Pen pn = new Pen(Line, 1f)) { g.SmoothingMode = SmoothingMode.None; g.DrawLine(pn, lx, Height / 2, Width - 2, Height / 2); }
  }
}

public class LkSearchBox : TextBox {
  const int EM_SETCUEBANNER = 0x1501;
  [DllImport("user32.dll", EntryPoint = "SendMessageW", ExactSpelling = true, CharSet = CharSet.Unicode)]
  static extern IntPtr SetCueBanner(IntPtr hwnd, int message, IntPtr showWhenFocused, string text);
  string prompt = "";
  public string Prompt {
    get { return prompt; }
    set { prompt = value ?? ""; if (IsHandleCreated) ApplyPrompt(); }
  }
  void ApplyPrompt() { SetCueBanner(Handle, EM_SETCUEBANNER, new IntPtr(1), prompt); }
  protected override void OnHandleCreated(EventArgs e) { base.OnHandleCreated(e); ApplyPrompt(); }
  protected override bool IsInputKey(Keys touche) {
    return touche == Keys.Up || touche == Keys.Down || touche == Keys.Enter || base.IsInputKey(touche);
  }
}

public class LkSearchResult : LkActionControl {
  public Color Accent, Secondary, SelectedFill, SelectedBorder;
  public string Icon, Detail;
  public Font DetailFont;
  bool selected;
  public bool Selected { get { return selected; } set { if (selected != value) { selected = value; Invalidate(); } } }
  public LkSearchResult() {
    SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true);
    Cursor = Cursors.Hand; AccessibleRole = AccessibleRole.PushButton;
  }
  protected override void OnPaintBackground(PaintEventArgs e) { try { e.Graphics.Clear(LkCard.BackOf(this)); } catch (Exception ex) { LkSafe.Paint(this, ex, e); } }
  protected override void OnPaint(PaintEventArgs e) {
    try {
      Graphics g = e.Graphics; g.SmoothingMode = SmoothingMode.AntiAlias;
      float h = Height, r = h * 0.18f;
      if (selected) {
        using (GraphicsPath p = LkNative.Round(new RectangleF(.5f, .5f, Width - 1.5f, Height - 1.5f), r)) {
          using (var b = new SolidBrush(SelectedFill)) g.FillPath(b, p);
          using (var pen = new Pen(SelectedBorder)) g.DrawPath(pen, p);
        }
      }
      float taille = h * .42f;
      LkIcons.Draw(g, Icon, new RectangleF(h * .23f, (h - taille) / 2, taille, taille), Accent, 2f);
      if (selected) LkIcons.Draw(g, "chevron", new RectangleF(Width - h * .52f, h * .34f, h * .32f, h * .32f), Accent, 2f);
      int gauche = (int)(h * .86f), large = Math.Max(0, Width - gauche - (int)(h * .66f));
      const TextFormatFlags lignes = TextFormatFlags.Left | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPadding | TextFormatFlags.NoPrefix;
      TextRenderer.DrawText(g, Text, Font, new Rectangle(gauche, (int)(h * .08f), large, (int)(h * .42f)), ForeColor, lignes);
      TextRenderer.DrawText(g, Detail, DetailFont ?? Font, new Rectangle(gauche, (int)(h * .52f), large, (int)(h * .38f)), Secondary, lignes);
      PeindreFocus(g, r);
    } catch (Exception ex) { LkSafe.Paint(this, ex, e); }
  }
}

// v5.7 : mini-courbe d'historique (moniteur en direct) : 40 dernières valeurs, trait en dégradé + remplissage léger
public class LkSpark : Control {
  int[] v = new int[40]; int n = 0; public Color A1 = Color.FromArgb(18, 224, 255), A2 = Color.FromArgb(140, 82, 255);
  public LkSpark() { SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true); }
  public void Push(int x) { if (x < 0) return; x = Math.Max(0, Math.Min(100, x)); if (n < v.Length) v[n++] = x; else { Array.Copy(v, 1, v, 0, v.Length - 1); v[v.Length - 1] = x; } Invalidate(); }
  public void Clear() { n = 0; Invalidate(); }
  protected override void OnPaintBackground(PaintEventArgs e) { try { e.Graphics.Clear(LkCard.BackOf(this)); } catch (Exception ex) { LkSafe.Paint(this, ex, e); } }
  protected override void OnPaint(PaintEventArgs e) { try { PeindreLk(e); } catch (Exception ex) { LkSafe.Paint(this, ex, e); } }   // v5.10
  void PeindreLk(PaintEventArgs e) {
    if (n < 2 || Width < 4 || Height < 4) return;
    Graphics g = e.Graphics; g.SmoothingMode = SmoothingMode.AntiAlias;
    float dx = (Width - 2f) / (v.Length - 1), h = Height - 3f; PointF[] pts = new PointF[n];
    for (int i = 0; i < n; i++) pts[i] = new PointF(1 + (v.Length - n + i) * dx, 1.5f + h * (1f - v[i] / 100f));
    using (GraphicsPath f = new GraphicsPath()) {
      f.AddLines(pts); f.AddLine(pts[n - 1].X, pts[n - 1].Y, pts[n - 1].X, Height); f.AddLine(pts[n - 1].X, Height, pts[0].X, Height); f.CloseFigure();
      using (LinearGradientBrush b = new LinearGradientBrush(LkNative.R1(new RectangleF(0, 0, Width, Height + 1)), Color.FromArgb(46, A2), Color.FromArgb(0, A2), 90f)) g.FillPath(b, f);
    }
    using (LinearGradientBrush lb = new LinearGradientBrush(LkNative.R1(new RectangleF(-1, 0, Width + 2, Height)), A1, A2, 0f)) using (Pen p = new Pen(lb, Math.Max(1.5f, Height / 22f))) { p.LineJoin = LineJoin.Round; g.DrawLines(p, pts); }
  }
}

// v5.7 : moniteur en direct, lu sur un fil d'arrière-plan (jamais sur celui de l'interface) et seulement
// quand le Tableau de bord est affiché : charge 3D du GPU et mémoire vidéo (compteurs Windows « GPU Engine »
// et « GPU Adapter Memory », Windows 10 1709+), température des zones thermiques si Windows la donne.
public static class LkMonitor {
  static volatile bool wanted;
  static readonly System.Threading.AutoResetEvent demande = new System.Threading.AutoResetEvent(false);
  public static bool Wanted {
    get { return wanted; }
    set { if (wanted != value) { wanted = value; demande.Set(); } }
  }
  static volatile int gpu = -1, temp = -1; static long vram = -1; static System.Threading.Thread th;
  public static int Gpu { get { return gpu; } }
  public static int Temp { get { return temp; } }
  public static long Vram { get { return System.Threading.Interlocked.Read(ref vram); } }
  public static string Erreur = "";
  static Dictionary<string, CounterSample> prev = new Dictionary<string, CounterSample>();
  public static void Start() {
    if (th != null) return;
    th = new System.Threading.Thread(Boucle); th.IsBackground = true; th.Priority = System.Threading.ThreadPriority.BelowNormal; th.Name = "LkMonitor"; th.Start();
  }
  static void Boucle() {
    bool gOk = true, vOk = true, tOk = true; int n = 0;
    while (true) {
      if (!Wanted) {
        prev.Clear();
        demande.WaitOne();
        continue;
      }
      demande.Reset();
      if (!Wanted) continue;
      try {
        if (gOk) gOk = LireGpu();
        if (vOk) vOk = LireVram();
        if (tOk && n % 3 == 0) tOk = LireTemp();
        n++;
      } catch (Exception ex) { Erreur = ex.Message; }
      demande.WaitOne(2000);
    }
  }
  static string Luid(string n) { int i = n.IndexOf("luid_", StringComparison.OrdinalIgnoreCase); if (i < 0) return ""; int j = n.IndexOf("_phys", i, StringComparison.OrdinalIgnoreCase); return j > i ? n.Substring(i, j - i) : n.Substring(i); }
  static bool LireGpu() {
    try {
      if (!PerformanceCounterCategory.Exists("GPU Engine")) return false;
      InstanceDataCollectionCollection all = new PerformanceCounterCategory("GPU Engine").ReadCategory();
      InstanceDataCollection col = all["Utilization Percentage"]; if (col == null) return false;
      Dictionary<string, CounterSample> cur = new Dictionary<string, CounterSample>(); Dictionary<string, float> parLuid = new Dictionary<string, float>();
      foreach (InstanceData d in col.Values) {
        string nm = d.InstanceName; if (nm.IndexOf("engtype_3D", StringComparison.OrdinalIgnoreCase) < 0) continue;
        CounterSample s = d.Sample; cur[nm] = s; string l = Luid(nm); if (!parLuid.ContainsKey(l)) parLuid[l] = 0f;
        CounterSample p; if (prev.TryGetValue(nm, out p)) { try { parLuid[l] += CounterSample.Calculate(p, s); } catch { } }
      }
      bool premier = prev.Count == 0; prev = cur;
      if (premier) return true;
      float mx = 0f; foreach (float x in parLuid.Values) if (x > mx) mx = x;
      gpu = (int)Math.Round(Math.Max(0f, Math.Min(100f, mx)));
      return true;
    } catch (Exception ex) { Erreur = "GPU : " + ex.Message; gpu = -1; return false; }
  }
  static bool LireVram() {
    try {
      if (!PerformanceCounterCategory.Exists("GPU Adapter Memory")) return false;
      InstanceDataCollection col = new PerformanceCounterCategory("GPU Adapter Memory").ReadCategory()["Dedicated Usage"]; if (col == null) return false;
      long mx = 0; foreach (InstanceData d in col.Values) if (d.RawValue > mx) mx = d.RawValue;
      System.Threading.Interlocked.Exchange(ref vram, mx); return true;
    } catch (Exception ex) { Erreur = "VRAM : " + ex.Message; return false; }
  }
  static bool LireTemp() {
    try {
      if (!PerformanceCounterCategory.Exists("Thermal Zone Information")) return false;
      InstanceDataCollectionCollection all = new PerformanceCounterCategory("Thermal Zone Information").ReadCategory();
      InstanceDataCollection hp = all["High Precision Temperature"], tp = all["Temperature"];
      double mx = -1;
      if (hp != null) foreach (InstanceData d in hp.Values) { double c = d.RawValue / 10.0 - 273.15; if (Plausible(c) && c > mx) mx = c; }
      if (mx < 0 && tp != null) foreach (InstanceData d in tp.Values) { double c = d.RawValue - 273.15; if (Plausible(c) && c > mx) mx = c; }
      temp = mx < 0 ? -1 : (int)Math.Round(mx); return mx >= 0;
    } catch { return false; }
  }
  static bool Plausible(double c) { return c >= 15 && c <= 115 && Math.Abs(c - 27.8) > 0.15; }
}

// v5.7 : taille d'un dossier (lecture seule), rapide, sans suivre les jonctions, avec un temps maximum
public static class LkDisk {
  public static long Size(string path, int maxMs, out bool complet) {
    complet = true;
    long total = 0;
    Stopwatch sw = Stopwatch.StartNew();
    Stack<string> pile = new Stack<string>();
    pile.Push(path);
    while (pile.Count > 0) {
      if (sw.ElapsedMilliseconds >= maxMs) { complet = false; return total; }
      try {
        var dossier = new System.IO.DirectoryInfo(pile.Pop());
        if (!dossier.Exists) { complet = false; continue; }
        if ((dossier.Attributes & System.IO.FileAttributes.ReparsePoint) != 0) continue;
        foreach (System.IO.FileSystemInfo entry in dossier.EnumerateFileSystemInfos()) {
          if (sw.ElapsedMilliseconds >= maxMs) { complet = false; return total; }
          try {
            var attributs = entry.Attributes;
            if ((attributs & System.IO.FileAttributes.ReparsePoint) != 0) continue;
            if ((attributs & System.IO.FileAttributes.Directory) != 0) pile.Push(entry.FullName);
            else total += ((System.IO.FileInfo)entry).Length;
          } catch { complet = false; }
        }
      } catch { complet = false; }
    }
    return total;
  }
  // Sous-dossiers directs les plus gros : "chemin|octets|complet" (triés).
  public static string[] Top(string path, int n, int maxMs) {
    var elements = new List<Tuple<string, long, bool>>();
    var sw = Stopwatch.StartNew();
    try {
      var dossier = new System.IO.DirectoryInfo(path);
      if ((dossier.Attributes & System.IO.FileAttributes.ReparsePoint) != 0) return new string[0];
      foreach (var enfant in dossier.EnumerateDirectories()) {
        int reste = maxMs - (int)sw.ElapsedMilliseconds;
        if (reste <= 0) break;
        try {
          if ((enfant.Attributes & System.IO.FileAttributes.ReparsePoint) != 0) continue;
        } catch { continue; }
        bool complet;
        long octets = Size(enfant.FullName, Math.Min(reste, Math.Max(1, maxMs / 3)), out complet);
        elements.Add(Tuple.Create(enfant.FullName, octets, complet));
      }
    } catch { }
    elements.Sort((a, b) => b.Item2.CompareTo(a.Item2));
    List<string> resultat = new List<string>();
    for (int i = 0; i < elements.Count && i < n; i++) {
      var element = elements[i];
      resultat.Add(element.Item1 + "|" + element.Item2 + "|" + (element.Item3 ? "1" : "0"));
    }
    return resultat.ToArray();
  }
}

// Lance un processus caché et récupère sa sortie ligne par ligne (sans bloquer l'interface)
public class LkProc {
  public readonly ConcurrentQueue<string> Lines = new ConcurrentQueue<string>();
  Process p;
  volatile bool outputClosed, errorClosed;
  readonly Stopwatch exitWait = new Stopwatch();
  public void Start(string file, string args) {
    ProcessStartInfo si = new ProcessStartInfo(file, args);
    si.UseShellExecute = false; si.CreateNoWindow = true; si.RedirectStandardOutput = true; si.RedirectStandardError = true; si.RedirectStandardInput = true;
    si.StandardOutputEncoding = Encoding.UTF8; si.StandardErrorEncoding = Encoding.UTF8;
    p = new Process(); p.StartInfo = si;
    p.OutputDataReceived += (s, e) => { if (e.Data == null) outputClosed = true; else Add(e.Data, ""); };
    p.ErrorDataReceived += (s, e) => { if (e.Data == null) errorClosed = true; else Add(e.Data, "[erreur] "); };
    p.Start(); try { p.StandardInput.Close(); } catch { }
    p.BeginOutputReadLine(); p.BeginErrorReadLine();
  }
  void Add(string s, string pre) {
    foreach (string part in s.Replace("\0", "").Split(new char[] { '\r' })) {
      string t = part.TrimEnd(); if (t.Trim().Length == 0) continue;
      if (System.Text.RegularExpressions.Regex.IsMatch(t, @"^[\s\-\\|/]+$")) continue;
      if (t.IndexOf('\u2588') >= 0 || t.IndexOf('\u2592') >= 0) continue;
      Lines.Enqueue(pre + t);
    }
  }
  // Le délai sert seulement si un processus enfant garde un flux ouvert.
  public bool Done {
    get {
      if (p == null) return true;
      if (!p.HasExited) return false;
      if (outputClosed && errorClosed) return true;
      if (!exitWait.IsRunning) exitWait.Start();
      return exitWait.ElapsedMilliseconds >= 1500;
    }
  }
  public void Close() { if (p != null) p.Dispose(); }
  public int ExitCode { get { try { return p.ExitCode; } catch { return -1; } } }
  // v5.6 : arrête le script ET tout ce qu'il a lancé (winget, DISM, installeurs...) quand on ferme l'appli
  public void KillTree() {
    try {
      if (p == null || p.HasExited) return;
      ProcessStartInfo k = new ProcessStartInfo(System.IO.Path.Combine(Environment.SystemDirectory, "taskkill.exe"), "/PID " + p.Id + " /T /F");
      k.UseShellExecute = false; k.CreateNoWindow = true;
      using (Process t = Process.Start(k)) { if (t != null) t.WaitForExit(8000); }
      if (!p.HasExited) p.Kill();
    } catch { }
  }
}
"@
# v5.15 : démarrage plus rapide. Les composants de l'interface étaient recompilés (csc) à CHAQUE lancement
#         (1 à 4 s). Ils sont compilés une fois dans scripts\cache\LkUi-<empreinte>.dll puis rechargés tels quels.
#         L'empreinte change avec le code (nouvelle version = nouvelle compilation). Le cache est dans le dossier
#         de l'appli (mêmes droits que les scripts eux-mêmes). Au moindre souci : compilation en mémoire, comme avant.
$script:sourceUi = "compilé"
try {
  $shaDistribue = [Security.Cryptography.SHA256]::Create()
  try {
    $sourceNormalisee = $codeUi.Replace("`r`n", "`n")
    $idDistribue = ([BitConverter]::ToString($shaDistribue.ComputeHash([Text.Encoding]::UTF8.GetBytes($sourceNormalisee))) -replace '-', '').Substring(0, 20)
    $dllDistribuee = Join-Path (Split-Path -Parent $PSCommandPath) "LkUi-$idDistribue.dll"
    if ([IO.File]::Exists($dllDistribuee)) {
      [void][Reflection.Assembly]::Load([IO.File]::ReadAllBytes($dllDistribuee))
      if ("LkAnim" -as [type]) { $script:sourceUi = "précompilé" }
    }
  } finally { $shaDistribue.Dispose() }
} catch {}
if (-not ("LkAnim" -as [type])) {
  try {
    $shaUi = [Security.Cryptography.SHA256]::Create()
    try { $empreinteUi = ([BitConverter]::ToString($shaUi.ComputeHash([Text.Encoding]::UTF8.GetBytes($codeUi + "|" + $PSVersionTable.CLRVersion + "|" + [IntPtr]::Size))) -replace '-', '').Substring(0, 20) } finally { $shaUi.Dispose() }
    $dosCacheUi = Join-Path (Split-Path -Parent $PSCommandPath) "cache"
    $dllUi = Join-Path $dosCacheUi "LkUi-$empreinteUi.dll"
    if (Test-Path -LiteralPath $dllUi) {
      try { Add-Type -Path $dllUi -ErrorAction Stop; $script:sourceUi = "cache" } catch { try { Remove-Item -LiteralPath $dllUi -Force -ErrorAction Stop } catch {} }
    }
    if (-not ("LkAnim" -as [type])) {
      if (-not (Test-Path -LiteralPath $dosCacheUi)) { [void](New-Item -ItemType Directory -Path $dosCacheUi -Force -ErrorAction Stop) }
      foreach ($vieux in @(Get-ChildItem -LiteralPath $dosCacheUi -Filter "LkUi-*.dll" -ErrorAction SilentlyContinue)) { try { Remove-Item -LiteralPath $vieux.FullName -Force -ErrorAction Stop } catch {} }
      $tmpUi = Join-Path $dosCacheUi ("LkUi-" + [Guid]::NewGuid().ToString("N") + ".tmp")
      Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -IgnoreWarnings -TypeDefinition $codeUi -OutputAssembly $tmpUi -OutputType Library -ErrorAction Stop
      if ("LkAnim" -as [type]) { $script:sourceUi = "compilé" }   # déjà chargé par la compilation : on ne charge pas une 2e copie
      else { Move-Item -LiteralPath $tmpUi -Destination $dllUi -Force -ErrorAction Stop; Add-Type -Path $dllUi -ErrorAction Stop; $script:sourceUi = "compilé (mis en cache)" }
    }
  } catch { try { if ($tmpUi -and (Test-Path -LiteralPath $tmpUi)) { Remove-Item -LiteralPath $tmpUi -Force } } catch {} }
}
if (-not ("LkAnim" -as [type])) {
  $script:sourceUi = "compilé en mémoire"
  try { Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -IgnoreWarnings -ErrorAction SilentlyContinue -ErrorVariable erreursCompil -TypeDefinition $codeUi } catch { $exceptionCompil = $_ }
}
$script:msCompil = $swCompil.ElapsedMilliseconds
if (-not ("LkProc" -as [type]) -or -not ("LkAnim" -as [type])) {
  $lignes = New-Object System.Collections.Generic.List[string]
  foreach ($e in @($erreursCompil) + @($exceptionCompil)) {
    if ($null -eq $e) { continue }
    $m = if ($e -is [System.Management.Automation.ErrorRecord]) { $e.Exception.Message } elseif ($e -is [Exception]) { $e.Message } else { [string]$e }
    if ($m -and -not $lignes.Contains($m.Trim())) { $lignes.Add($m.Trim()) }
  }
  if ($lignes.Count -eq 0) { $lignes.Add("(aucun message du compilateur : types LkProc / LkAnim introuvables après Add-Type)") }
  Plantage-Demarrage "Les composants de l'interface n'ont pas pu être compilés." ($lignes -join "`r`n")
}
# v5.10 : erreurs de dessin et erreurs non gérées de l'interface -> journal, l'appli continue
try { [LkSafe]::Installer((Join-Path $env:ProgramData "Lukzyr\erreurs-interface.txt")) } catch {}
$dir    = Split-Path -Parent $PSCommandPath
$racine = Split-Path -Parent $dir
$ErrorActionPreference = "SilentlyContinue"

# Animations : réglage enregistré dans HKCU\Software\Lukzyr (Animations = 1/0).
# Par défaut, on suit le réglage Windows « Afficher les animations dans Windows ».
$cleConfig = "HKCU:\Software\Lukzyr"
$prefs = Get-ItemProperty -Path $cleConfig -ErrorAction SilentlyContinue
$prefAnim = $prefs.Animations
# v5.5 : si Windows a désactivé les « effets d'animation », l'appli n'anime rien (quel que soit le réglage de l'appli)
$script:animWindows = [LkNative]::SystemAnimations()
$script:animAppli = if ($null -ne $prefAnim) { [bool][int]$prefAnim } else { $true }
[LkAnim]::On = $script:animAppli -and $script:animWindows
try { [LkAnim]::Regler([LkNative]::FrequenceActuelle()) } catch {}   # v5.15 : images calées sur l'écran (60 Hz -> 15 ms, 144 Hz -> 10 ms)
[LkAnim]::Reduit = [bool][int]("0" + $prefs.AnimationsReduites)
function Enregistrer-Pref($nom, $valeur) {
  if ($VerifierInterface) { return }
  try {
    if (-not (Test-Path $cleConfig)) { [void](New-Item -Path $cleConfig -Force) }
    if ($valeur -is [int] -or $valeur -is [bool]) { Set-ItemProperty -Path $cleConfig -Name $nom -Value ([int]$valeur) -Type DWord -Force }
    else { Set-ItemProperty -Path $cleConfig -Name $nom -Value "$valeur" -Type String -Force }
  } catch {}
}
# Thème (Theme = "clair"/"sombre") et langue (Langue = "fr"/"en", par défaut celle de Windows)
$script:themeClair = ("$($prefs.Theme)" -eq "clair")
$script:langue = if ("$($prefs.Langue)" -in @("fr","en")) { "$($prefs.Langue)" } elseif ((Get-UICulture).TwoLetterISOLanguageName -eq "fr") { "fr" } else { "en" }
. (Join-Path $dir "Traductions.ps1")
$uGo = if ($script:langue -eq "en") { "GB" } else { "Go" }
function T($t) { if ($script:langue -eq "en" -and $null -ne $t) { if ($ENexact -and $ENexact.ContainsKey([string]$t)) { return $ENexact[[string]$t] }; if ($EN.ContainsKey([string]$t)) { return $EN[[string]$t] } }; return $t }
# « v0.1 bêta » / « v0.1 beta »
function Version-Affichee { "v$VersionApp" + $(if ($VersionBeta) { " " + (T "bêta") } else { "" }) }
function Boite($msg, $boutons = "OK", $icone = "Information") { [Windows.Forms.MessageBox]::Show($msg, "LuKZyR Optimisation", $boutons, $icone) }
# Fonctions « Tout annuler » (sauvegarde des réglages d'origine)
. (Join-Path $dir "Sauvegarde-Reglages.ps1")
function Signaler-EchecSauvegarde($contexte, $detail) {
  $nomSauvegarde = T "Sauvegarde des réglages d'origine"
  Log "$contexte : sauvegarde impossible : $detail"
  if (-not $TestAuto -and -not $env:LK_TEST) {
    [void](Boite ($nomSauvegarde + " :`n`n" + $detail + "`n`n" + (T "Arrêté : rien n'a été modifié.")) "OK" "Error")
  }
}
function Enregistrer-Animations([bool]$on) {
  if ($VerifierInterface) { return }
  try {
    if (-not (Test-Path $cleConfig)) { [void](New-Item -Path $cleConfig -Force) }
    Set-ItemProperty -Path $cleConfig -Name Animations -Value ([int]$on) -Type DWord -Force
  } catch {}
}

# DPI : rendu net en 125/150 % ; toutes les dimensions passent par S()
[void][LkNative]::SetProcessDPIAware()
[System.Windows.Forms.Application]::EnableVisualStyles()
$gDpi = [Drawing.Graphics]::FromHwnd([IntPtr]::Zero); $sc = $gDpi.DpiX / 96.0; $gDpi.Dispose()
if ($sc -lt 1) { $sc = 1.0 }
# v5.1 : à 125/150 % sur un petit écran, la fenêtre (1000 x 660) pourrait dépasser : on réduit l'échelle juste assez
$scDpi = $sc
try {
  $wa = [Windows.Forms.Screen]::PrimaryScreen.WorkingArea
  # v5.15 : largeur réelle = 1000 + barre latérale 232 (avant : 1010 -> fenêtre plus large que l'écran en 1024 x 768)
  $scMax = [math]::Min($wa.Width / 1242.0, $wa.Height / 670.0)
  if ($sc -gt $scMax) { $sc = [math]::Max(0.8, [math]::Floor($scMax * 20) / 20) }
} catch {}
function S($v) { [int][math]::Round($v * $sc) }
function Pt($x, $y) { [Drawing.Point]::new([int]($x * $sc), [int]($y * $sc)) }
function Sz($w, $h) { [Drawing.Size]::new([int]($w * $sc), [int]($h * $sc)) }
# v5.7 : polices gardées en cache (une seule police par taille / style au lieu d'une par contrôle)
$script:polices = @{}
function Police($px, $style = "Regular", $famille = "Segoe UI") {
  $k = "$px|$style|$famille"; $p = $script:polices[$k]
  if (-not $p) { $p = New-Object Drawing.Font($famille, [float]($px * $sc), [Drawing.FontStyle]$style, [Drawing.GraphicsUnit]::Pixel); $script:polices[$k] = $p }
  return $p }
# Regroupe la mise en page sans modifier la visibilité native des panneaux.
function Geler($c, [bool]$gel) {
  if (-not $c -or $c.IsDisposed) { return }
  if ($gel) { $c.SuspendLayout() }
  else { $c.ResumeLayout(); if ($c.Visible) { $c.Invalidate($true) } }
}
# v5.7 : vider une page en libérant vraiment les contrôles (avant : Controls.Clear() seul = handles jamais rendus)
function Vider($pg) { $l = @($pg.Controls); $pg.Controls.Clear(); foreach ($c in $l) { try { $c.Dispose() } catch {} } }

# ===================== DÉTECTION DU MATÉRIEL =====================
# Consomme une seule fois les résultats déjà disponibles. La collecte peut être partielle.
$script:erreursDetection = @($erreurLectureMateriel, $erreurLectureDisques | Where-Object { $_ })
Etape-Chargement 20 29 "Détection du matériel…"
$script:relevesDemarrage = Recevoir-LecturesDemarrage $lecturesDemarrage $chronoMateriel
function Lire-ReleveMateriel($quoi) {
  if ($env:LK_SIMU_RAPIDE) { return }
  $releve = $script:relevesDemarrage[$quoi]
  if ($releve.Ok) { return $releve.Valeurs }
  $message = if ($releve.Erreur) { $releve.Erreur } else { T "Lecture indisponible au démarrage." }
  $script:erreursDetection += "$(T $quoi) : $message"
}

# v5.17 : typologie CPU / VM / RAM (fonctions de Guide-BIOS.ps1) disponible dès la détection
try { . (Join-Path $dir "Guide-BIOS.ps1") } catch {}
Etape-Chargement 20 30 "Détection du processeur..."
$cpu   = Lire-ReleveMateriel "processeur"
if (-not $cpu) { $cpu = [pscustomobject]@{ Name = ""; Manufacturer = ""; NumberOfCores = 0; NumberOfLogicalProcessors = 0; MaxClockSpeed = 0 } }
Etape-Chargement 30 40 "Carte graphique..."
$tousGpu = @(Lire-ReleveMateriel "carte graphique" | Where-Object { $_ })
# Cartes dédiées / iGPU connus en premier ; les adaptateurs de base / virtuels servent de repli (plus de « GPU non détecté » à vide)
$gpus  = @($tousGpu | Where-Object { $_.Name -notmatch '(?i)Microsoft Basic|Basic Display|Virtual Display|Remote Display|Parsec|Meta Quest|Indirect Display' })
if (-not $gpus.Count) {
  foreach ($g in $tousGpu) {
    $nomG = if ($g.PNPDeviceID -match "VEN_1002") { "AMD Radeon (pilote non installé)" }
            elseif ($g.PNPDeviceID -match "VEN_10DE") { "NVIDIA GeForce (pilote non installé)" }
            elseif ($g.PNPDeviceID -match "VEN_8086") { "Intel Graphics (pilote non installé)" }
            elseif ("$($g.Name)" -match '(?i)QEMU|Bochs|Virtio|Red Hat|Standard VGA|Microsoft Basic|Basic Display|Hyper-V Video|VMware SVGA') { "Carte d'affichage de base" }
            elseif ("$($g.Name)") { "$($g.Name)" } else { $null }
    if ($nomG) { $gpus += [pscustomobject]@{ Name = $nomG; AdapterCompatibility = "$($g.AdapterCompatibility)"; PNPDeviceID = "$($g.PNPDeviceID)"; DriverVersion = $g.DriverVersion; DriverDate = $g.DriverDate; AdapterRAM = $g.AdapterRAM } }
  }
}
# v5.3 : mémoire vidéo réelle (Win32_VideoController.AdapterRAM plafonne à 4 Go) : registre du pilote, qwMemorySize
# Mémoire vidéo et version du pilote proviennent des mêmes clés.
$clesPilotesGraphiques = if ($gpus.Count) {
  Get-ChildItem "HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}" -ErrorAction SilentlyContinue |
    Where-Object { $_.PSChildName -match '^\d{4}$' } |
    ForEach-Object { Get-ItemProperty -LiteralPath $_.PSPath -ErrorAction SilentlyContinue }
}
function Vram-Go($g) {
  $lues = @()
  try {
    foreach ($p in $clesPilotesGraphiques) {
      $desc = "$($p.DriverDesc)"
      $ok = ($desc -eq "$($g.Name)") -or ($desc -and "$($g.Name)" -and ($desc.StartsWith("$($g.Name)".Substring(0, [math]::Min(12, "$($g.Name)".Length))) -or "$($g.Name)".StartsWith($desc.Substring(0, [math]::Min(12, $desc.Length)))))
      if (-not $ok) { continue }
      $o = $p."HardwareInformation.qwMemorySize"
      if (-not $o) { $o = $p."HardwareInformation.MemorySize"; if ($o -is [byte[]]) { $o = [BitConverter]::ToUInt32($o, 0) } }
      if ($o -and [double]$o -gt 0) { $lues += [double]$o }
    }
  } catch {}
  if ($lues.Count) { return [math]::Round(([double]($lues | Measure-Object -Maximum).Maximum) / 1GB) }
  # AdapterRAM est un UInt32 : au-delà de 4 Go-1 il sature (0 ou 4294967295) — on l'ignore alors
  if ($g.AdapterRAM -gt 0 -and [uint64]$g.AdapterRAM -lt 4294967295) { return [math]::Round([double]$g.AdapterRAM / 1GB) }
  return 0
}
foreach ($g in $gpus) { try { $g | Add-Member -NotePropertyName VramGo -NotePropertyValue (Vram-Go $g) -Force } catch {} }
# carte dédiée (plus de mémoire vidéo) en premier
$gpus = @($gpus | Sort-Object { -[double]$_.VramGo })
Etape-Chargement 40 47 "Carte mère..."
$board = Lire-ReleveMateriel "carte mère"
$bios  = Lire-ReleveMateriel "BIOS"
Etape-Chargement 47 54 "Mémoire..."
$mems  = @(Lire-ReleveMateriel "mémoire" | Where-Object { $_ })
$os    = Lire-ReleveMateriel "Windows"
$systeme = Lire-ReleveMateriel "PC"
Etape-Chargement 54 62 "Disques..."
$disks = @(Lire-ReleveMateriel "disques" | Where-Object { $_ })
$cvWin = Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion"
$osVer = $cvWin.DisplayVersion
$osNomDetect = ("$($os.Caption)" -replace '^Microsoft\s+','').Trim()
$osLtsc = ("$osNomDetect $($cvWin.EditionID) $($cvWin.InstallationType)" -match '(?i)LTSC|LTSB|EnterpriseS|IoTEnterpriseS')
$osHome = ("$($cvWin.EditionID)" -match '(?i)^Core|Home')
$script:archiArm = ("$env:PROCESSOR_ARCHITECTURE" -eq "ARM64") -or ("$env:PROCESSOR_ARCHITEW6432" -eq "ARM64")
$energie = Lire-ReleveMateriel "batterie"
$energieConnue = $null -ne $energie
$portable = $energieConnue -and $energie.Portable
$batterie = $energieConnue -and $energie.Presente
# v5.14 : 2 cartes graphiques (puce du processeur + carte dédiée) : « carte graphique puissante pour les jeux » proposée
$deuxGpu = @($tousGpu | Where-Object { "$($_.PNPDeviceID)" -like 'PCI\*' }).Count -ge 2
$buildWin = 0; try { $buildWin = [int]$cvWin.CurrentBuild } catch {}

$cpuNom = ("$($cpu.Name)" -replace '\s+',' ').Trim()
$clsCpu = if (Get-Command Classer-Cpu -ErrorAction SilentlyContinue) { Classer-Cpu $cpu } else { $null }
$script:virtuel = $false
if (Get-Command Est-Virtuel -ErrorAction SilentlyContinue) {
  $script:virtuel = Est-Virtuel ([pscustomobject]@{ Cpu = $cpu; Board = $board; Bios = $bios; Systeme = $systeme; Gpus = $tousGpu })
}
if ($clsCpu -and $clsCpu.Virtuel) { $script:virtuel = $true }
if ($script:archiArm -and $clsCpu) { $clsCpu.Arm = $true; if (-not $clsCpu.Marque) { $clsCpu.Marque = "ARM" } }
$cpuMarque = if ($clsCpu -and $clsCpu.Marque) { $clsCpu.Marque } elseif ($cpu.Manufacturer -match "Intel") { "Intel" } elseif ($cpu.Manufacturer -match "AMD") { "AMD" } else { "$($cpu.Manufacturer)" }
# Conseils chipset / « Windows et Ryzen » : seulement un vrai processeur concerné, pas un CPU d'hyperviseur (QEMU TCG, etc.)
$cpuRyzen = ($cpuMarque -eq "AMD" -and -not $script:virtuel -and $cpuNom -match '(?i)Ryzen|Threadripper|EPYC')
$cpuIntelReel = ($cpuMarque -eq "Intel" -and -not $script:virtuel)
$ramGo = [math]::Round((($mems | Measure-Object Capacity -Sum).Sum)/1GB)
if (-not $ramGo) { $ramGo = [math]::Round($os.TotalVisibleMemorySize/1MB) }
$ramType = if (Get-Command Type-Ram -ErrorAction SilentlyContinue) { Type-Ram (($mems | Select-Object -First 1).SMBIOSMemoryType) } else { switch (($mems | Select-Object -First 1).SMBIOSMemoryType) { 26 {"DDR4"} 34 {"DDR5"} 24 {"DDR3"} default {""} } }
$ramMhz = ($mems | Select-Object -First 1).ConfiguredClockSpeed
if (-not $ramMhz) { $ramMhz = ($mems | Select-Object -First 1).Speed }
$ramSoudee = ((@($mems | Where-Object { $ff = 0; try { $ff = [int]$_.FormFactor } catch {}; ($ff -eq 13) -or ("$($_.BankLabel) $($_.DeviceLocator)" -match '(?i)solder|onboard|system board') }).Count -gt 0) -or ($ramType -match 'LPDDR'))
$cmMarque = ("$($board.Manufacturer)" -replace 'Micro-Star International Co\., Ltd\.?','MSI' -replace 'ASUSTeK COMPUTER INC\.?','ASUS' -replace 'Gigabyte Technology Co\., Ltd\.?','Gigabyte' -replace 'Hewlett-Packard','HP' -replace 'Dell Inc\.?','Dell' -replace 'To [bB]e [fF]illed by O\.?E\.?M\.?','').Trim()
$cmModele = "$($board.Product)".Trim()

function Gpu-Marque($g) {
  $n = "$($g.Name) $($g.AdapterCompatibility) $($g.PNPDeviceID)"
  if ($n -match '(?i)NVIDIA|GeForce|RTX|GTX|Quadro|TITAN|Tesla|VEN_10DE') { "NVIDIA" }
  elseif ($n -match '(?i)Radeon|FirePro|Instinct|VEN_1002') { "AMD" }
  elseif ($n -match '(?i)Arc\b|Iris|UHD|Xe Graphics|Intel|VEN_8086') { "Intel" }
  else { "$($g.AdapterCompatibility)" }
}
function Disque-Marque($d) {
  if (Get-Command Marque-Disque -ErrorAction SilentlyContinue) { return (Marque-Disque "$($d.FriendlyName)") }
  $n = "$($d.FriendlyName)"
  if ($n -match "Samsung") {"Samsung"} elseif ($n -match "CT\d|Crucial|Micron") {"Crucial"} elseif ($n -match "WD|Western|SanDisk") {"WD"}
  elseif ($n -match "Kingston|SA400|SNV|KC\d") {"Kingston"} elseif ($n -match "Seagate|ST\d") {"Seagate"} else {""}
}

# ===================== GUIDE BIOS PERSONNALISÉ =====================
Etape-Chargement 62 70 "Carte mère et BIOS..."
# Détection carte mère / BIOS / UEFI / Secure Boot / TPM + texte du guide (scripts\Guide-BIOS.ps1)
$profilBios = $null; $texteBios = ""; $matBios = $null
try {
  $matBios = Lire-ReleveMateriel "guide"
  if (-not $matBios) {
    $matBios = [pscustomobject]@{ Cpu = $cpu; Board = $board; Bios = $bios; Gpus = $tousGpu; Mems = $mems; Systeme = $systeme; Batterie = $batterie; Chassis = $energie.Chassis }
  }
  $profilBios = Get-ProfilBios $matBios
} catch { $texteBios = "Le guide personnalisé n'a pas pu être généré ($($_.Exception.Message)).`r`nUtilise le guide générique : guides\Guide-BIOS.txt" }

# ===================== PILOTES OFFICIELS =====================
$pilotes = @()
$enc = [uri]::EscapeDataString
if ($cpuRyzen) {
  $pilotes += @{ Nom = "Pilotes chipset AMD"; Desc = "Ouvre la page officielle AMD (chipset Ryzen)."; Url = "https://www.amd.com/fr/support/download/drivers.html" }
} elseif ($cpuIntelReel) {
  $pilotes += @{ Nom = "Intel Driver & Support Assistant"; Desc = "Chipset, Wi-Fi, iGPU. Installé automatiquement depuis Intel (winget)."; Winget = "Intel.IntelDriverAndSupportAssistant"; Url = "https://www.intel.com/content/www/fr/fr/support/detect.html" }
}
foreach ($g in $gpus) {
  switch (Gpu-Marque $g) {
    "NVIDIA" { $pilotes += @{ Nom = "Pilote NVIDIA (NVIDIA App)"; Desc = ((T "Pour {0}. Ouvre la page officielle NVIDIA.") -f $g.Name); Url = "https://www.nvidia.com/fr-fr/software/nvidia-app/" } }
    "AMD"    { $pilotes += @{ Nom = "Pilote AMD Adrenalin"; Desc = ((T "Pour {0}. Ouvre la page officielle AMD.") -f $g.Name); Url = "https://www.amd.com/fr/support/download/drivers.html" } }
    "Intel"  { if (-not ($pilotes | Where-Object { $_.Winget -eq "Intel.IntelDriverAndSupportAssistant" })) {
                 $pilotes += @{ Nom = "Pilote graphique Intel"; Desc = ((T "Pour {0}. Installé automatiquement depuis Intel (winget).") -f $g.Name); Winget = "Intel.IntelDriverAndSupportAssistant"; Url = "https://www.intel.com/content/www/fr/fr/support/detect.html" } } }
  }
}
if (-not $script:virtuel) {
  $nomCm = if ($profilBios -and $profilBios.Nom -and $profilBios.Nom -ne "carte mère non identifiée") { $profilBios.Nom } else { "$cmMarque $cmModele".Trim() }
  $urlCm = if ($profilBios -and $profilBios.UrlSupport) { $profilBios.UrlSupport } else { "https://www.google.com/search?q=" + $enc.Invoke("$cmMarque $cmModele drivers support officiel") }
  if ($nomCm) { $pilotes += @{ Nom = "Carte mère / PC $nomCm"; Desc = "BIOS, LAN, audio : page support officielle du fabricant."; Url = $urlCm } }
}
$vus = @{}
foreach ($d in $disks) {
  $m = Disque-Marque $d
  if (-not $m -or $vus[$m]) { continue }; $vus[$m] = $true
  switch ($m) {
    "Samsung"  { $pilotes += @{ Nom = "Samsung Magician"; Desc = "Firmware et santé des SSD Samsung (page officielle)."; Url = "https://semiconductor.samsung.com/consumer-storage/support/tools/" } }
    "Crucial"  { $pilotes += @{ Nom = "Crucial Storage Executive"; Desc = "Firmware des SSD Crucial (page officielle)."; Url = "https://www.crucial.com/support/storage-executive" } }
    "WD"       { $pilotes += @{ Nom = "WD Dashboard"; Desc = "Firmware des SSD WD / SanDisk (page officielle)."; Url = "https://support-en.wd.com/app/products/downloads/softwaredownloads" } }
    "Kingston" { $pilotes += @{ Nom = "Kingston SSD Manager"; Desc = "Firmware des SSD Kingston. Installé automatiquement (winget)."; Winget = "Kingston.SSDManager"; Url = "https://www.kingston.com/fr/support/technical/ssdmanager" } }
    "Seagate"  { $pilotes += @{ Nom = "Seagate SeaTools"; Desc = "Diagnostic des disques Seagate (page officielle)."; Url = "https://www.seagate.com/fr/fr/support/downloads/seatools/" } }
    "Kioxia"   { $pilotes += @{ Nom = "Kioxia / Toshiba Storage"; Desc = "Outils et firmware des SSD Kioxia / Toshiba (page officielle)."; Url = "https://www.kioxia.com/en-jp/support.html" } }
    "SK Hynix" { $pilotes += @{ Nom = "SK Hynix / Solidigm"; Desc = "Outils et firmware des SSD SK Hynix / Solidigm (page officielle)."; Url = "https://www.solidigm.com/support.html" } }
    "ADATA"    { $pilotes += @{ Nom = "ADATA / XPG"; Desc = "Outils et firmware des SSD ADATA / XPG (page officielle)."; Url = "https://www.adata.com/support/" } }
    "Corsair"  { $pilotes += @{ Nom = "Corsair SSD Toolbox"; Desc = "Outils et firmware des SSD Corsair (page officielle)."; Url = "https://www.corsair.com/support" } }
    "Lexar"    { $pilotes += @{ Nom = "Lexar DiskMaster"; Desc = "Outils des SSD Lexar (page officielle)."; Url = "https://www.lexar.com/support/" } }
  }
}
$volC = $null
try {
  $lecteurSysteme = [IO.DriveInfo]::new($env:SystemDrive)
  if ($lecteurSysteme.IsReady) { $volC = @{ SizeRemaining = $lecteurSysteme.AvailableFreeSpace; Size = $lecteurSysteme.TotalSize } }
} catch {}

# Noms courts pour les cartes de statistiques
$cpuCourt = (($cpuNom -replace '\((R|TM)\)','' -replace '\bCPU\b|\bProcessor\b|\d+-Core|\bAMD\b|\bIntel\b','' -replace '@.*$','') -split '\s+' | Where-Object { $_ }) -join ' '
$gpuNom = if ($gpus.Count) { "$($gpus[0].Name)" } else { "" }
# v5.13 : nom court pour la carte Accueil (comme le processeur). Repli : nom complet, puis « Carte graphique ».
$gpuCourt = if ($gpuNom) { ($gpuNom -replace '\((R|TM)\)','' -replace '\bAMD\b|\bRadeon\b|\bNVIDIA\b|\bGeForce\b|\bGraphics\b|\(pilote non installé\)','' -replace '\s+',' ').Trim() } else { "" }
if (-not $gpuCourt) { $gpuCourt = $gpuNom }
function Gpu-SousTitre { if ($gpuCourt) { $gpuCourt } else { T "Carte graphique" } }

# ===================== THÈME =====================
function Hex($h) { [Drawing.ColorTranslator]::FromHtml($h) }
# Deux palettes (sombre / claire) : mêmes rôles, l'accent violet ne change pas.
# Chaque couleur claire est différente de toutes les autres : le changement de thème en direct
# remplace une couleur par son équivalent dans toute la fenêtre.
$palettes = @{
  sombre = [ordered]@{ Titre = "#10121b"; Fond = "#141723"; Carte = "#1b1f2e"; CarteSurvol = "#24293d"; Blanc = "#f2f4ff"; Gris = "#b9c3d9"; Gris2 = "#a6b1ca"; Gris3 = "#66718b"
    AccentClair = "#c6b6ff"; NavActif = "#2b2546"; NavSurvol = "#1a1d2d"; Piste = "#353c54"; Piste2 = "#292e42"; Pouce = "#49516e"; Texte2 = "#c8d1e7"; BoutonTitre = "#282d40"; Off = "#383b4f"; Orange = "#f3aa55"; Vert = "#a994ff"; Rouge = "#fb8993"; Bord = "#2e354c"; BordSurvol = "#554879"; Vif = "#6cdcf2" }
  clair  = [ordered]@{ Titre = "#edf0f8"; Fond = "#f5f7fc"; Carte = "#fdfdff"; CarteSurvol = "#f0f1f9"; Blanc = "#171c30"; Gris = "#475371"; Gris2 = "#596680"; Gris3 = "#7b86a1"
    AccentClair = "#5835b4"; NavActif = "#e9e2ff"; NavSurvol = "#e4e9f5"; Piste = "#cbd2e3"; Piste2 = "#dce1ee"; Pouce = "#a4afca"; Texte2 = "#323e5a"; BoutonTitre = "#e0e5f2"; Off = "#8b96af"; Orange = "#934504"; Vert = "#6041c5"; Rouge = "#ad253a"; Bord = "#d8deeb"; BordSurvol = "#b7a6ee"; Vif = "#126d83" }
}
function Charger-Palette($clair) {
  $pl = $palettes[$(if ($clair) { "clair" } else { "sombre" })]
  $script:cTitre = Hex $pl.Titre; $script:cSide = Hex $pl.Titre; $script:cFond = Hex $pl.Fond; $script:cCarte = Hex $pl.Carte; $script:cCarteSurvol = Hex $pl.CarteSurvol
  $script:cBlanc = Hex $pl.Blanc; $script:cGris = Hex $pl.Gris; $script:cGris2 = Hex $pl.Gris2; $script:cGris3 = Hex $pl.Gris3
  $script:cVif = Hex $pl.Vif; $script:cAccentClair = Hex $pl.AccentClair; $script:cNavActif = Hex $pl.NavActif; $script:cNavSurvol = Hex $pl.NavSurvol
  $script:cPiste = Hex $pl.Piste; $script:cPiste2 = Hex $pl.Piste2; $script:cPouce = Hex $pl.Pouce; $script:cTexte2 = Hex $pl.Texte2; $script:cBoutonTitre = Hex $pl.BoutonTitre; $script:cOff = Hex $pl.Off
  $script:cTexteActif = if ($clair) { Hex "#4b22c9" } else { [Drawing.Color]::White }
  $script:cOrange = Hex $pl.Orange; $script:cVert = Hex $pl.Vert; $script:cRouge = Hex $pl.Rouge
  $script:cBord = Hex $pl.Bord; $script:cBordSurvol = Hex $pl.BordSurvol
}
Charger-Palette $script:themeClair
[LkBadge]::Light = $script:themeClair
[LkCard]::BordDefaut = $cBord; [LkCard]::BordSurvolDefaut = $cBordSurvol
# v5.7 : rendu lissé (WS_EX_COMPOSITED) désactivable dans Paramètres (pris en compte au prochain démarrage)
[LkCard]::Compose = -not ("$($prefs.RenduLisse)" -eq "0")
$cAccent  = Hex "#704adc"
$cAccent2 = Hex "#4d54c8"   # départ du dégradé des boutons principaux
$cCyan    = Hex "#12e0ff"

# ===================== FENÊTRE =====================
Etape-Chargement 70 80 "Préparation de l'interface..."
# v5.8 : barre latérale à gauche (232 px), la zone des pages garde ses 1000 px
$largeurNav = 232
$f = New-Object Windows.Forms.Form
$f.Text = "LuKZyR Optimisation"
$f.Add_HandleCreated({ if ("LkIdentiteAppli" -as [type]) { [LkIdentiteAppli]::EnregistrerFenetre($this.Handle, $racine) } })
$f.ClientSize = Sz (1000 + $largeurNav) 660
$f.StartPosition = "CenterScreen"
$f.FormBorderStyle = "None"
$f.BackColor = $cFond
$f.ForeColor = $cBlanc
$f.Font = Police 13
$f.AutoScaleMode = "None"
function DoubleTampon($c) { try { $c.GetType().GetProperty("DoubleBuffered", [Reflection.BindingFlags]"NonPublic,Instance").SetValue($c, $true, $null) } catch {} }
DoubleTampon $f
$f.KeyPreview = $true
# Bulles d'aide (survol d'un réglage)
$tip = New-Object Windows.Forms.ToolTip; $tip.InitialDelay = 450; $tip.ReshowDelay = 150; $tip.AutoPopDelay = 20000; $tip.ShowAlways = $true
# Logo : UN seul jeu de fichiers à remplacer (assets\lukzyr.ico pour la fenêtre et l'exe, assets\logo.png pour l'en-tête)
$ico = Join-Path $racine "assets\lukzyr.ico"
$logoPng = Join-Path $racine "assets\logo.png"
if (Test-Path $ico) { try { $f.Icon = New-Object Drawing.Icon($ico) } catch {} }
$f.Add_Shown({ try { $v = 2; [void][LkNative]::DwmSetWindowAttribute($f.Handle, 33, [ref]$v, 4) } catch {} })

function Lbl($parent, $texte, $x, $y, $w, $h, $font, $couleur, $fond) {
  $l = New-Object Windows.Forms.Label; $l.Text = (T $texte); $l.Location = Pt $x $y; $l.Size = Sz $w $h; $l.Font = $font
  $l.ForeColor = $couleur; $l.BackColor = $fond; $l.AutoEllipsis = $true; $l.UseMnemonic = $false
  $parent.Controls.Add($l); return $l
}
function Largeur($texte, $font) { [Windows.Forms.TextRenderer]::MeasureText([string]$texte, $font).Width }
# v5.2 : icône vectorielle (s'emploie comme Lbl ; $texte = nom d'icône ou ancien glyphe ; -Puce = pastille colorée derrière)
function Icone($parent, $texte, $x, $y, $w, $h, $taille, $couleur, $fond, $Puce = $null) {
  $i = New-Object LkIcon; $i.Text = "$texte"; $i.Location = Pt $x $y; $i.Size = Sz $w $h; $i.IconSize = [float]($taille * $sc)
  $i.ForeColor = $couleur; $i.BackColor = $fond; $i.Radius = S 9
  if ($Puce) { $i.Chip = $Puce }
  $parent.Controls.Add($i); return $i
}

# --- v5.8 : barre latérale (logo, recherche, navigation à icônes, « Tout annuler », Paramètres) ---
$nav = New-Object LkPanel; $nav.Location = Pt 0 0; $nav.Size = Sz $largeurNav 660; $nav.BackColor = $cSide
$f.Controls.Add($nav)
$traitNav = New-Object Windows.Forms.Panel; $traitNav.Location = Pt ($largeurNav - 1) 0; $traitNav.Size = Sz 1 660; $traitNav.BackColor = $cPiste2
$nav.Controls.Add($traitNav)
# --- Barre du haut (au-dessus des pages) : fil d'Ariane, thème, réduire, fermer ---
$titreBar = New-Object Windows.Forms.Panel
$titreBar.Location = Pt $largeurNav 0; $titreBar.Size = Sz 1000 56; $titreBar.BackColor = $cFond
DoubleTampon $titreBar
$f.Controls.Add($titreBar)
# v5.5 : logo réduit une seule fois en haute qualité à la taille exacte (net en petite taille)
function Logo-Net($taille) {
  try {
    $src = if (Test-Path $logoPng) { [Drawing.Image]::FromFile($logoPng) } elseif (Test-Path $ico) { (New-Object Drawing.Icon($ico, 256, 256)).ToBitmap() } else { return $null }
    $n = S $taille; $bm = New-Object Drawing.Bitmap $n, $n; $gr = [Drawing.Graphics]::FromImage($bm)
    $gr.InterpolationMode = "HighQualityBicubic"; $gr.PixelOffsetMode = "HighQuality"; $gr.SmoothingMode = "AntiAlias"
    $gr.DrawImage($src, 0, 0, $n, $n); $gr.Dispose(); $src.Dispose(); return $bm
  } catch { return $null }
}
$logoImg = New-Object Windows.Forms.PictureBox; $logoImg.Location = Pt 20 18; $logoImg.Size = Sz 34 34; $logoImg.SizeMode = "CenterImage"; $logoImg.BackColor = $cSide
$logoImg.Image = Logo-Net 34
$nav.Controls.Add($logoImg)
$logo = Lbl $nav "LuKZyR" 62 15 150 24 (Police 17 "Bold") $cBlanc $cSide; $logo.TextAlign = "MiddleLeft"
$credit = Lbl $nav ("Optimisation · " + (Version-Affichee)) 63 39 160 16 (Police 10.5 "Bold") $cGris2 $cSide; $credit.TextAlign = "MiddleLeft"
$tip.SetToolTip($credit, (T "Version bêta : merci de signaler les bugs (Journal > Exporter le journal)."))
$bBeta = $null
$lFil = Lbl $titreBar "" 32 0 640 56 (Police 12 "Bold") $cGris2 $cFond; $lFil.TextAlign = "MiddleLeft"
foreach ($c in $nav, $titreBar, $lFil, $logo, $credit, $logoImg) { $c.Add_MouseDown({ if ($_.Button -eq "Left") { [LkNative]::Drag($f) } }) }
function BoutonTitre($txt, $x, $survol, $taille = 16) {
  $b = Icone $titreBar $txt $x 0 44 56 $taille $cGris $cFond
  $b.Cursor = "Hand"; $b.Tag = $survol
  $b.Add_MouseEnter({ $this.BackColor = $this.Tag; $this.ForeColor = $cBlanc }); $b.Add_MouseLeave({ $this.BackColor = $cFond; $this.ForeColor = $cGris })
  return $b
}
$bFermer = BoutonTitre "x" 956 (Hex "#c4283c") 15
$bMini   = BoutonTitre "minus" 912 $cBoutonTitre 15
$bTheme  = BoutonTitre "theme" 868 $cBoutonTitre 17
foreach ($bt in $bFermer, $bMini, $bTheme) { $bt.BringToFront() }
$tip.SetToolTip($bFermer, (T "Fermer")); $tip.SetToolTip($bMini, (T "Réduire")); $tip.SetToolTip($bTheme, (T "Thème clair / sombre"))
$bFermer.Add_Click({ $f.Close() })
$bMini.Add_Click({ $f.WindowState = "Minimized" })

# Sections (onglets) et leurs sous-pages (pastilles en haut de la zone)
$groupes = [ordered]@{
  accueil     = @{ Nom = "Tableau de bord"; Pages = @("accueil") }
  performance = @{ Nom = "Performance"; Pages = @("perf", "session") }
  nettoyage   = @{ Nom = "Nettoyage"; Pages = @("nettoyage") }
  applis      = @{ Nom = "Applications"; Pages = @("applis") }
  systeme     = @{ Nom = "Système"; Pages = @("demarrage", "reseau", "espace", "explorateur", "sysoutils", "reparer") }
  materiel    = @{ Nom = "Matériel"; Pages = @("infos", "diagnostic", "pilotes", "sante", "bios") }
  journal     = @{ Nom = "Journal"; Pages = @("journal") }
  parametres  = @{ Nom = "Paramètres"; Pages = @("parametres") }
}
$groupeDe = @{}; $derniere = @{}
foreach ($g in $groupes.Keys) { foreach ($pg in $groupes[$g].Pages) { $groupeDe[$pg] = $g }; $derniere[$g] = $groupes[$g].Pages[0] }
$nomsSousPages = @{ perf = "Réglages"; session = "Session de jeu"; espace = "Espace disque"; infos = "Mon PC"; demarrage = "Démarrage"; reseau = "Réseau"; explorateur = "Explorateur"; sysoutils = "Réparation et sécurité"; pilotes = "Pilotes"; sante = "Santé"; bios = "BIOS"; reparer = "Réparer"; diagnostic = "Diagnostic" }

# v5.8 : navigation de la barre latérale (une entrée par section + raccourci « Session de jeu »)
$fNav = Police 13.5; $fNavActif = Police 13.5 "Bold"
$onglets = [ordered]@{}
function Element-Nav($cle, $icone, $texte, $y) {
  $n = New-Object LkNav; $n.Text = (T $texte); $n.Icon = $icone; $n.Font = $fNav; $n.ActiveFont = $fNavActif; $n.IconSize = [float](19 * $sc); $n.Radius = S 10
  $n.Location = Pt 12 $y; $n.Size = Sz 208 40; $n.ForeColor = $cGris; $n.ActiveFore = $cBlanc; $n.HoverFill = $cNavSurvol; $n.ActiveFill = $cNavActif; $n.Tag = $cle
  $n.AccessibleName = $n.Text
  $n.Add_Click({ if ($this.Tag -eq "session") { Afficher "session" } else { Afficher-Groupe $this.Tag } })
  $nav.Controls.Add($n); $script:onglets[$cle] = $n
}
$defNav = @(
  @("accueil", "home", "Accueil"), @("performance", "nav-performance", "Performance"), @("session", "gamepad", "Session de jeu"),
  @("nettoyage", "nav-clean", "Nettoyage"), @("applis", "grid", "Applications"), @("systeme", "sliders", "Système"),
  @("materiel", "cpu", "Matériel"), @("journal", "nav-journal", "Journal")
)
$yNav = 124
foreach ($d in $defNav) { Element-Nav $d[0] $d[1] $d[2] $yNav; $yNav += 42 }
# Encadré « Tout est annulable »
$boiteAnn = New-Object LkCard; $boiteAnn.Fill = $cCarte; $boiteAnn.Radius = S 12; $boiteAnn.Location = Pt 12 474; $boiteAnn.Size = Sz 208 112
[void](Lbl $boiteAnn "Sauvegarde des réglages" 14 11 180 20 (Police 12.5 "Bold") $cBlanc $cCarte)
[void](Lbl $boiteAnn "Point de restauration + sauvegarde avant chaque changement." 14 32 184 34 (Police 11) $cGris $cCarte)
$bAnnNav = New-Object LkButton; $bAnnNav.Text = (T "Tout annuler"); $bAnnNav.Icon = "undo"; $bAnnNav.Font = Police 12 "Bold"; $bAnnNav.Radius = S 9
$bAnnNav.Location = Pt 12 70; $bAnnNav.Size = Sz 184 32; $bAnnNav.Fill = $cCarteSurvol; $bAnnNav.HoverFill = $cNavActif; $bAnnNav.ForeColor = $cBlanc
$bAnnNav.Border = $cBord
$bAnnNav.Add_Click({ Tout-Annuler })
$boiteAnn.Controls.Add($bAnnNav); $nav.Controls.Add($boiteAnn)
$tip.SetToolTip($bAnnNav, (T "Remet les réglages modifiés par LuKZyR à leur valeur d'origine."))
Element-Nav "parametres" "settings" "Paramètres" 598
$souligne = New-Object LkIndicator; $souligne.Visible = $false   # v5.8 : plus de soulignement d'onglet

# --- Zone principale ---
$main = New-Object LkPanel
$main.Location = Pt $largeurNav 56; $main.Size = Sz 1000 604; $main.BackColor = $cFond
$f.Controls.Add($main)
$hIcon = Icone $main "" 32 15 50 50 26 $cAccentClair $cFond -Puce $cAccentClair
$hIcon.ShowChip = $true; $hIcon.Radius = S 13; $hIcon.Stroke = 1.9
$h1  = Lbl $main "" 96 11 760 38 (Police 26 "Bold") $cBlanc $cFond
$h1.UseCompatibleTextRendering = $true
$sub = Lbl $main "" 97 50 871 22 (Police 13) $cGris $cFond

# Zone des pages de section (le Tableau de bord a son propre panneau plein écran)
$zone = New-Object LkPanel
$zone.Location = Pt 32 84; $zone.Size = Sz 936 456; $zone.BackColor = $cFond
$main.Controls.Add($zone)
# Pastilles des sous-pages (Système, Matériel)
$barresPastilles = @{}; $pastilles = @{}
foreach ($g in $groupes.Keys) {
  if ($groupes[$g].Pages.Count -lt 2) { continue }
  $bp = New-Object LkPanel; $bp.Location = Pt 0 0; $bp.Size = Sz 936 34; $bp.BackColor = $cFond; $bp.Visible = $false
  $xc = 0
  foreach ($pg in $groupes[$g].Pages) {
    $b = New-Object LkButton; $b.Font = Police 12.5 "Bold"; $b.Radius = S 9; $b.Text = (T $nomsSousPages[$pg]); $b.Tag = $pg
    $w = [math]::Ceiling((Largeur $b.Text $b.Font) / $sc) + 34
    $b.Location = Pt $xc 0; $b.Size = Sz $w 32; $b.Fill = $cFond; $b.HoverFill = $cCarteSurvol; $b.ForeColor = $cGris
    $b.Add_Click({ Afficher $this.Tag })
    $bp.Controls.Add($b); $pastilles[$pg] = $b; $xc += $w + 8
  }
  $zone.Controls.Add($bp); $barresPastilles[$g] = $bp
}

$pages = [ordered]@{}
$script:pageParPanneau = @{}
$toggles = New-Object System.Collections.ArrayList
function NouvellePage($nom, $titre, $sousTitre, [switch]$Defile, $Construire = $null) {
  $multi = $groupes[$groupeDe[$nom]].Pages.Count -gt 1
  if ($Defile) { $p = New-Object LkScroll; $p.Bar = S 8; $p.Thumb = $cPouce; $p.Step = S 72 } else { $p = New-Object LkPanel }
  if ($multi) { $p.Location = Pt 0 44; $p.Size = Sz 936 412 } else { $p.Location = Pt 0 0; $p.Size = $zone.ClientSize }
  $p.BackColor = $cFond; $p.Visible = $false
  $zone.Controls.Add($p)
  $script:pages[$nom] = @{ Panel = $p; Titre = $titre; Sous = $sousTitre; Construire = $Construire; Construite = $false; Haut = $p.Top }
  $script:pageParPanneau[$p] = $nom
  if ($Defile) {
    $script:pageParPanneau[$p.Content] = $nom
    $p.Content.BackColor = $cFond
    return $p.Content
  }
  return $p
}
function Afficher-Groupe($g) {
  # La barre latérale a déjà un raccourci distinct pour « Session de jeu ».
  if ($g -eq "performance") { Afficher "perf"; return }
  Afficher $derniere[$g]
}
# v5.1 : l'onglet actif (gras + soulignement) est mis à jour TOUT DE SUITE et la barre redessinée
# immédiatement, avant de construire la page : il ne dépend plus de la fin d'une animation.
function Maj-Onglets($g) {
  # v5.8 : entrée active de la barre latérale + fil d'Ariane (« Système › Espace disque »)
  $cle = if ($script:pageActive -eq "session") { "session" } else { $g }
  foreach ($k in $onglets.Keys) { $onglets[$k].Active = ($k -eq $cle) }
  $pa = $script:pageActive
  $lFil.Text = if ($g -eq "accueil") { "" } else { (T $groupes[$g].Nom) + $(if ($groupes[$g].Pages.Count -gt 1 -and $nomsSousPages[$pa]) { "  ›  " + (T $nomsSousPages[$pa]) } else { "" }) }
}
function Afficher($nom, [switch]$Forcer) {
  $ancienne = $script:pageActive
  if ($ancienne -eq $nom -and -not $Forcer) { return }
  if (-not $pages.Contains($nom)) { return }
  if ($tip) { $tip.Active = $false; $tip.Active = $true }
  $script:pageActive = $nom
  if ($nom -eq "perf") { Maj-EtatHibernation }
  $g = $groupeDe[$nom]; $derniere[$g] = $nom; $script:groupeActif = $g
  $info = $pages[$nom]; $nouv = $info.Panel
  Maj-Onglets $g
  $accueil = ($nom -eq "accueil")
  # Pages lues sur le système : construites au 1er affichage (la lecture longue se fait en arrière-plan)
  if ($info.Construire -and -not $info.Construite) { $info.Construite = $true; try { & $info.Construire } catch { Log "Erreur page $nom : $($_.Exception.Message)" } }
  if ($nom -eq "session") { try { Maj-Session } catch { Log "Session de jeu : $($_.Exception.Message)" } }
  if ($nom -eq "perf" -and -not $script:verifsLancees) { $script:verifsLancees = $true; try { Lancer-Verifs } catch { Log "Vérifications : $($_.Exception.Message)" } }
  $anime = [LkAnim]::On -and -not [LkAnim]::Reduit -and -not [LkAnim]::Pause -and $ancienne -and $ancienne -ne $nom -and $f.Visible
  Geler $main $true
  try {
    foreach ($clePage in $pages.Keys) {
      if ($clePage -ne $nom) { $pages[$clePage].Panel.Visible = $false }
    }
    foreach ($c in $hIcon, $h1, $sub, $zone) { if ($c) { $c.Visible = -not $accueil } }
    $barreBas.Visible = $true
    if ($script:listeRech) { Fermer-Recherche }
    if ($accueil) { $nouv.Left = 0; $nouv.Visible = $true; $nouv.BringToFront() }
    else {
      foreach ($k in $barresPastilles.Keys) { $barresPastilles[$k].Visible = ($k -eq $g) }
      if ($barresPastilles.ContainsKey($g)) {
        foreach ($pg in $groupes[$g].Pages) {
          $b = $pastilles[$pg]
          if ($pg -eq $nom) {
            $b.Fill = $cNavActif; $b.HoverFill = $cNavActif; $b.ForeColor = $cAccentClair; $b.Border = $cBordSurvol
          } else {
            $b.Fill = $cFond; $b.HoverFill = $cCarteSurvol; $b.ForeColor = $cGris; $b.Border = $cBord
          }
          $b.Invalidate()
        }
      }
      $nouv.Left = 0; $nouv.Visible = $true; $nouv.BringToFront()
      $cleNav = if ($nom -eq "session") { "session" } else { $g }
      $hIcon.Text = $onglets[$cleNav].Icon
      $h1.Text = (T $info.Titre); $sub.Text = (T $info.Sous)
    }
    $barreBas.BringToFront()
    Maj-CarteMiseAJour
    $sub.ForeColor = $cGris
    $departTitre = if ($anime -and -not $accueil) { [LkAnim]::Mix($cBlanc, $cAccentClair, 0.55) } else { $cBlanc }
    [LkAnim]::FadeFore($h1, $departTitre, $cBlanc, $(if ($anime -and -not $accueil) { 135 } else { 0 }))
  } finally {
    Geler $main $false
  }
  try { Maj-Moniteur } catch {}
}

# Badges : SÛR (vert) / NON RÉVERSIBLE (ardoise) / AVANCÉ (ambre) / DÉFINITIF (rouge)
# v5.6 : « NON RÉVERSIBLE » = sans risque pour Windows, mais « Tout annuler » ne peut pas le défaire
# (applis supprimées ou installées, fichiers effacés, réparation) : plus de fausse promesse de réversibilité.
$badges = @{
  s = @{ Texte = "SÛR"; Clair = "#83e4bf"; Fonce = "#126446"; Icone = "risk-safe" }
  n = @{ Texte = "NON RÉVERSIBLE"; Clair = "#c0cee6"; Fonce = "#425370"; Icone = "risk-locked" }
  a = @{ Texte = "AVANCÉ"; Clair = "#ffd286"; Fonce = "#8b4b06"; Icone = "risk-advanced" }
  d = @{ Texte = "DÉFINITIF"; Clair = "#ffabb4"; Fonce = "#a3253c"; Icone = "risk-permanent" }
  hi = @{ Texte = "IMPACT ÉLEVÉ"; Clair = "#ffd286"; Fonce = "#8b4b06"; Icone = "zap" }
  mo = @{ Texte = "IMPACT MOYEN"; Clair = "#d0baff"; Fonce = "#5e37a8"; Icone = "gauge" }
  lo = @{ Texte = "IMPACT FAIBLE"; Clair = "#c0cee6"; Fonce = "#425370"; Icone = "check" }
}
$fBadge = Police 10.5 "Bold"
$aidesBadge = @{
  s = "SÛR : réversible avec « Tout annuler »."
  n = "NON RÉVERSIBLE : sans risque pour Windows, mais « Tout annuler » ne peut pas le défaire (applis supprimées ou installées, fichiers effacés)."
  a = "AVANCÉ : réversible, mais change un comportement important de Windows. Lis bien la description."
  d = "DÉFINITIF : ne peut pas être annulé par « Tout annuler » (seulement par un point de restauration)."
  hi = "Impact estimé ÉLEVÉ : appli connue pour ralentir l'ouverture de session (launcher, synchro, logiciel RGB...). La désactiver ne la désinstalle pas."
  mo = "Impact estimé MOYEN : programme assez lourd lancé avec Windows."
  lo = "Impact estimé FAIBLE : petit programme, peu de différence au démarrage."
}
function Largeur-Badge($type) { [LkBadge]::RequiredWidth((T $badges[$type].Texte), $fBadge, (S 22)) }
function Badge($parent, $type, $x, $y) {
  $bd = New-Object LkBadge; $bd.Text = (T $badges[$type].Texte); $bd.Font = $fBadge; $bd.Radius = S 6
  $bd.Accent = Hex $badges[$type].Clair; $bd.AccentLight = Hex $badges[$type].Fonce
  $bd.Icon = $badges[$type].Icone
  $bd.Location = New-Object Drawing.Point($x, $y); $bd.Size = New-Object Drawing.Size((Largeur-Badge $type), (S 22))
  $parent.Controls.Add($bd); return $bd
}

# Ligne de réglage : carte arrondie + titre + badge + description + interrupteur (toute la carte est cliquable)
# -X / -W : position et largeur (grille 2 colonnes) ; -Badge s|a|d
$script:silencieux = $false
function Ligne($page, $y, $titre, $desc, $actif = $true, $couleur = $null, $cle = $null, [switch]$Hors, $X = 0, $W = 920, $Badge = $null) {
  $h = if ($Badge) { 76 } else { 62 }
  $c = New-Object LkCard; $c.Fill = $cCarte; $c.HoverFill = $cCarteSurvol; $c.Radius = S 12
  $c.Location = Pt $X $y; $c.Size = Sz $W $h; $c.Cursor = "Hand"
  $fT = Police 14 "Bold"
  $wBadge = if ($Badge) { [math]::Ceiling((Largeur-Badge $Badge) / $sc) + 8 } else { 0 }
  $wMax = $W - 18 - 72 - $wBadge
  foreach ($tp in 13, 12) { if (([math]::Ceiling((Largeur (T $titre) $fT) / $sc) + 4) -gt $wMax) { $fT = Police $tp "Bold" } }
  $wT = [math]::Min($wMax, [math]::Ceiling((Largeur (T $titre) $fT) / $sc) + 4)
  $t = Lbl $c $titre 18 10 $wT 24 $fT $(if ($couleur) { $couleur } else { $cBlanc }) $cCarte; $t.TextAlign = "MiddleLeft"
  $els = @($c, $t)
  if ($Badge) { $bd = Badge $c $Badge ($t.Right + (S 8)) (S 11); $els += $bd }
  $d = Lbl $c $desc 18 34 ($W - 96) $(if ($Badge) { 40 } else { 18 }) (Police 12.5) $cGris $cCarte
  if ($Badge) { $d.UseCompatibleTextRendering = $true; $d.AutoEllipsis = $false }
  $els += $d
  $sw = New-Object LkToggle; $sw.Size = Sz 44 24; $sw.Location = Pt ($W - 62) ([int](($h - 24) / 2)); $sw.OffColor = $cOff
  if ($couleur) { $sw.OnColor = $couleur }
  $sw.AccessibleName = (T $titre)
  $sw.Checked = $actif; $sw.Tag = @{ Titre = $titre; Cle = $cle; Badge = $Badge; Desc = $desc }
  $sw.Add_CheckedChanged({ Confirmer-Risque $this; MajCompteur })
  $c.Controls.Add($sw)
  foreach ($el in $els) {
    $el.Cursor = "Hand"
    $el.Add_Click({ $card = if ($this -is [LkCard]) { $this } else { $this.Parent }; $s = $card.Controls | Where-Object { $_ -is [LkToggle] }; if ($s.Enabled) { $s.Checked = -not $s.Checked } })
    $el.Add_MouseEnter({ $card = if ($this -is [LkCard]) { $this } else { $this.Parent }; $card.SetHover($true) })
    $el.Add_MouseLeave({ $card = if ($this -is [LkCard]) { $this } else { $this.Parent }; if (-not $card.ClientRectangle.Contains($card.PointToClient([Windows.Forms.Cursor]::Position))) { $card.SetHover($false) } })
  }
  # Bulle d'aide : description complète + ce que veut dire le badge
  $aide = (T $titre) + "`n" + (T $desc)
  if ($Badge) { $aide += "`n`n" + (T $aidesBadge[$Badge]) }
  $sw.AccessibleDescription = $aide
  foreach ($el in @($els) + @($sw)) { $tip.SetToolTip($el, $aide) }
  $c.Tag = @{ Toggle = $sw; Titre = $titre; Description = $d }
  $page.Controls.Add($c); if (-not $Hors) { [void]$script:toggles.Add($sw); $script:index = $null }
  return $sw
}
# Activer une option AVANCÉ / DÉFINITIF à la main demande une confirmation (pas pendant le choix d'un profil)
function Confirmer-Risque($sw) {
  if ($script:silencieux -or -not $sw.Checked -or $sw.Tag.Badge -notin @("a", "d") -or $TestAuto -or $env:LK_TEST) { return }
  $msg = if ($sw.Tag.Badge -eq "d") { (T "Option DÉFINITIVE : « {0} » ne pourra pas être annulé par « Tout annuler ».") -f (T $sw.Tag.Titre) } else { (T "Option AVANCÉE : « {0} ». Lis bien sa description avant de l'activer.") -f (T $sw.Tag.Titre) }
  if ((Boite ($msg + "`n`n" + (T "L'activer quand même ?")) "YesNo" "Warning") -ne "Yes") { $script:silencieux = $true; try { $sw.Checked = $false } finally { $script:silencieux = $false } }
}
# Grille 2 colonnes : titres de section + cartes d'option
function Grille($page) { @{ Page = $page; Y = 0; Col = 0; H = 0 } }
function G-Fin($g) { if ($g.Col -eq 1) { $g.Y += $g.H + 8; $g.Col = 0 } }
function G-Section($g, $texte) { G-Fin $g; if ($g.Y -gt 0) { $g.Y += 12 }; Section $g.Page $g.Y $texte; $g.Y += 32 }
function G-Option($g, $titre, $desc, $badge, $actif, $cle, $couleur = $null) {
  $x = if ($g.Col) { 464 } else { 0 }
  $sw = Ligne $g.Page $g.Y $titre $desc $actif $couleur $cle -X $x -W 456 -Badge $badge
  $g.H = 76
  if ($g.Col) { $g.Col = 0; $g.Y += 84 } else { $g.Col = 1 }
  return $sw
}
function Section($page, $y, $texte) {
  $s = New-Object LkSection; $s.Text = (T $texte); $s.Font = Police 11.5 "Bold"; $s.ForeColor = $cTexte2; $s.BackColor = $cFond; $s.Line = $cPiste2
  $s.Location = Pt 2 ($y + 4); $s.Size = Sz 918 20; $page.Controls.Add($s); $script:derniereSection = $s
}
# Carte-action : icône + titre + description (+ contrôle à droite), cliquable
function Survol-Carte($el) {
  $el.Add_MouseEnter({ $cd = $this; while ($cd -and -not ($cd -is [LkCard])) { $cd = $cd.Parent }; if ($cd) { $cd.SetHover($true) } })
  $el.Add_MouseLeave({ $cd = $this; while ($cd -and -not ($cd -is [LkCard])) { $cd = $cd.Parent }; if ($cd -and -not $cd.ClientRectangle.Contains($cd.PointToClient([Windows.Forms.Cursor]::Position))) { $cd.SetHover($false) } })
}
function LigneOption($page, $y, $glyphe, $titre, $desc, $couleurIcone = $null, $X = 0, $W = 920, $Badge = $null) {
  $c = New-Object LkCard; $c.Fill = $cCarte; $c.HoverFill = $cCarteSurvol; $c.Radius = S 12
  $c.Location = Pt $X $y; $c.Size = Sz $W 62; $c.Cursor = "Hand"
  $colI = if ($couleurIcone) { $couleurIcone } else { $cAccentClair }
  $ic = Icone $c $(if ($glyphe -is [string]) { $glyphe } else { [string][char]$glyphe }) 13 14 34 34 19 $colI $cCarte -Puce $colI
  $fT = Police 14 "Bold"; $wT = [math]::Min(($W - 260), [math]::Ceiling((Largeur (T $titre) $fT) / $sc) + 4)
  $t = Lbl $c $titre 56 11 $wT 22 $fT $cBlanc $cCarte
  $d = Lbl $c $desc 56 33 ($W - 250) 18 (Police 12) $cGris $cCarte
  $els = @($c, $ic, $t, $d)
  if ($Badge) { $els += (Badge $c $Badge (S (56 + $wT + 6)) (S 13)) }
  foreach ($el in $els) { $el.Cursor = "Hand"; Survol-Carte $el }
  $page.Controls.Add($c)
  return @{ Carte = $c; Icone = $ic; Titre = $t; Desc = $d; Elements = $els }
}
# v5.3 : ouverture de dossier fiable (Paramètres > À propos, Journal)
# Crée le dossier s'il manque, lance explorer.exe (chemin entre guillemets), vérifie qu'une fenêtre
# s'est bien ouverte ; sinon 2e essai par le Shell Windows ; sinon message avec le chemin (copié).
function Fenetre-DossierOuverte($chemin) {
  try {
    try { if ([LkNative]::FenetreExplorateur([IO.Path]::GetFullPath($chemin))) { return $true } } catch {}
    $cible = ([IO.Path]::GetFullPath($chemin)).TrimEnd('\').ToLower()
    foreach ($w in @((New-Object -ComObject Shell.Application).Windows())) {
      try { $p = "$($w.Document.Folder.Self.Path)".TrimEnd('\').ToLower(); if ($p -eq $cible) { return $true } } catch {}
    }
  } catch {}
  return $false
}
function Ouvrir-Dossier($chemin) {
  try {
    if (-not (Test-Path -LiteralPath $chemin)) { [void](New-Item -ItemType Directory -Path $chemin -Force -ErrorAction Stop) }
    Log ((T "Ouverture du dossier") + " : $chemin")
    [void][Diagnostics.Process]::Start((Join-Path $env:WINDIR "explorer.exe"), "`"$chemin`"")
  } catch {
    [void](Boite ((T "Impossible d'ouvrir le dossier") + " :`n$chemin`n`n$($_.Exception.Message)") "OK" "Error"); return
  }
  # vérification sans bloquer l'interface : la fenêtre doit exister 3 à 6 s plus tard
  $script:dossierAVerifier = $chemin; $script:essaiDossier = 1
  if (-not $script:tDossier) {
    $script:tDossier = New-Object Windows.Forms.Timer; $script:tDossier.Interval = 3000
    $script:tDossier.Add_Tick({
      $ch = $script:dossierAVerifier
      if (Fenetre-DossierOuverte $ch) { $script:tDossier.Stop(); Log ((T "Dossier ouvert") + " : $ch"); return }
      # PC lent : on laisse encore 3 s à l'Explorateur avant un 2e essai (sinon deux fenêtres)
      if ($script:essaiDossier -eq 1) { $script:essaiDossier = 2; return }
      if ($script:essaiDossier -eq 2) {
        $script:essaiDossier = 3; Log "Explorateur : pas de fenêtre, 2e essai par le Shell Windows."
        try { (New-Object -ComObject Shell.Application).Open($ch) } catch {}
        return
      }
      $script:tDossier.Stop()
      try { [Windows.Forms.Clipboard]::SetText($ch) } catch {}
      Log "Explorateur : le dossier ne s'est pas ouvert ($ch)."
      if (-not $env:LK_TEST) { [void](Boite ((T "L'Explorateur Windows n'a pas ouvert le dossier. Son chemin a été copié : colle-le dans la barre d'adresse de l'Explorateur.") + "`n`n$ch") "OK" "Warning") }
    })
  }
  $script:tDossier.Stop(); $script:tDossier.Start()
}
function Bouton($parent, $texte, $x, $y, $w, $h, [switch]$Principal, $Couleur = $null) {
  $b = New-Object LkButton; $b.Text = (T $texte); $b.Font = Police 12 "Bold"; $b.Radius = S 10; $b.Location = Pt $x $y; $b.Size = Sz $w $h
  if ($Couleur) { $b.Fill = $Couleur; $b.HoverFill = [LkAnim]::Mix($Couleur, [Drawing.Color]::Black, 0.12) }
  elseif ($Principal) { $b.Fill = $cAccent; $b.Fill2 = $cAccent2; $b.HoverFill = Hex "#7a40ee" } else { $b.Fill = $cCarteSurvol; $b.HoverFill = $cNavActif; $b.ForeColor = $cBlanc }
  $parent.Controls.Add($b); $b.BringToFront(); return $b   # v5.3 : jamais caché sous un texte de la carte
}

# ===================== MATÉRIEL > MON PC =====================
$pInfos = NouvellePage "infos" "Matériel" "Composants détectés sur ce PC." -Defile
$osNom = ("$($os.Caption)" -replace '^Microsoft\s+','').Trim()
if (-not $osNom) { $osNom = if ($buildWin -ge 22000) { "Windows 11" } elseif ($buildWin) { "Windows 10" } else { "Windows" } }
$infos = @(
  @("PROCESSEUR", $cpuNom),
  @("CARTE GRAPHIQUE", $(if ($gpus.Count) { ($gpus | ForEach-Object { "$($_.Name)" + $(if ($_.VramGo -gt 0) { " · $($_.VramGo) $uGo" } else { "" }) }) -join "`n" } else { T "Non détectée" })),
  @("CARTE MÈRE", ((("$cmMarque $cmModele".Trim() | ForEach-Object { if ($_) { $_ } else { T "Non communiquée" } }) + "`nBIOS $($bios.SMBIOSBIOSVersion)"))),
  @("MÉMOIRE", ("$ramGo $uGo $ramType".Trim() + $(if ($ramMhz) { "`n$ramMhz MHz" } else { "" }))),
  @("STOCKAGE", $(($disks | ForEach-Object { "$($_.FriendlyName) · $([math]::Round($_.Size/1GB)) $uGo $(if ("$($_.MediaType)" -match 'SSD|HDD') { $_.MediaType })".Trim() }) -join "`n")),
  @("SYSTÈME", ("$osNom $osVer".Trim() + $(if ($volC) { "`n$($env:SystemDrive) $([math]::Round($volC.SizeRemaining/1GB)) $(T 'Go libres sur') $([math]::Round($volC.Size/1GB)) $uGo" }) + $(if ($portable) { "`n" + (T "PC portable") } else { "" })))
)
$iconesInfos = @("cpu", "monitor", "plug", "memory", "drive", "shield-check")
for ($i = 0; $i -lt $infos.Count; $i++) {
  $c = New-Object LkCard; $c.Fill = $cCarte; $c.Radius = S 12
  $c.Location = Pt (($i % 2) * 464) ([math]::Floor($i / 2) * 122); $c.Size = Sz 456 114
  [void](Lbl $c $infos[$i][0] 18 14 400 16 (Police 10.5 "Bold") $cAccentClair $cCarte)
  [void](Lbl $c $infos[$i][1] 18 36 380 70 (Police 13 "Bold") $cBlanc $cCarte)
  [void](Icone $c $iconesInfos[$i] 402 14 36 36 19 $cAccentClair $cCarte -Puce $cAccent)
  $pInfos.Controls.Add($c)
}
# v5.7 : rapport système (lecture seule, fichier sur le Bureau)
$yInfos = [math]::Ceiling($infos.Count / 2) * 122 + 12
Section $pInfos $yInfos "RAPPORT"; $yInfos += 32
$oRap = LigneOption $pInfos $yInfos "file-text" "Rapport système" "Matériel, pilotes, Windows et réglages appliqués dans un fichier HTML + texte sur le Bureau. Rien n'est envoyé."
$bRap = Bouton $oRap.Carte "Exporter" 756 13 148 36 -Principal; $bRap.Icon = "download"
$bRap.Add_Click({ Exporter-Rapport })
foreach ($el in $oRap.Elements) { $el.Add_Click({ Exporter-Rapport }) }

# ===================== MATÉRIEL > PILOTES =====================
$pP = NouvellePage "pilotes" "Pilotes" "Pilotes officiels des fabricants de tes composants." -Defile
$y = 0
# v5.7 : version et âge du pilote graphique INSTALLÉ (lecture seule) + lien vers la page officielle
function Info-PiloteGpu($g) {
  $r = @{ Version = "$($g.DriverVersion)"; Date = $null; Age = -1; Logiciel = "" }
  try { $d = $g.DriverDate; if ($d -is [datetime]) { $r.Date = $d } elseif ("$d" -match '^(\d{8})') { $r.Date = [datetime]::ParseExact($matches[1], "yyyyMMdd", $null) } } catch {}
  if ($r.Date) { $r.Age = [int]((Get-Date) - $r.Date).TotalDays }
  try {
    foreach ($p in $clesPilotesGraphiques) {
      if ("$($p.DriverDesc)" -ne "$($g.Name)") { continue }
      if ($p.RadeonSoftwareVersion) { $r.Logiciel = "AMD Software Adrenalin $($p.RadeonSoftwareVersion)" }
      break
    }
  } catch {}
  return $r
}
$script:infosPilotes = @()
foreach ($g in $gpus) {
  if (-not $g.DriverVersion) { continue }
  $ip = Info-PiloteGpu $g; $ip.Nom = "$($g.Name)"; $script:infosPilotes += $ip
  $c = New-Object LkCard; $c.Fill = $cCarte; $c.Radius = S 12; $c.Location = Pt 0 $y; $c.Size = Sz 920 84
  [void](Icone $c "monitor" 13 22 40 40 20 $cAccentClair $cCarte -Puce $cAccent)
  [void](Lbl $c ((T "Pilote graphique installé") + " · $($g.Name)") 66 10 660 22 (Police 14 "Bold") $cBlanc $cCarte)
  $l2 = (T "Version") + " $($ip.Version)" + $(if ($ip.Date) { " · " + ((T "du {0}") -f $ip.Date.ToString("dd/MM/yyyy")) + " (" + ((T "il y a {0} jours") -f $ip.Age) + ")" } else { "" }) + $(if ($ip.Logiciel) { " · $($ip.Logiciel)" } else { "" })
  $lb2 = Lbl $c $l2 66 33 660 18 (Police 12) $cGris $cCarte; $lb2.AutoEllipsis = $true
  if ($ip.Age -gt 180) { $txt3 = "Pilote de plus de 6 mois : une version plus récente existe sûrement. Vérifie sur le site officiel."; $col3 = $cOrange }
  elseif ($ip.Age -ge 0) { $txt3 = "Pilote récent : rien à faire."; $col3 = $cVert } else { $txt3 = "Date du pilote inconnue."; $col3 = $cGris }
  [void](Lbl $c $txt3 66 54 660 18 (Police 12 "Bold") $col3 $cCarte)
  $url = switch (Gpu-Marque $g) { "NVIDIA" { "https://www.nvidia.com/fr-fr/drivers/" } "AMD" { "https://www.amd.com/fr/support/download/drivers.html" } "Intel" { "https://www.intel.com/content/www/fr/fr/support/detect.html" } default { $null } }
  if ($url) {
    $bS = Bouton $c "Site officiel" 740 22 164 40; $bS.Icon = "globe"; $bS.Tag = $url
    $bS.Add_Click({ try { Start-Process $this.Tag; Log ((T "Ouverture") + " : $($this.Tag)") } catch {} })
  }
  $pP.Controls.Add($c); $y += 92
}
if ($y) { $y += 4; Section $pP $y "PAGES OFFICIELLES DES FABRICANTS"; $y += 32 }
foreach ($pi in $pilotes) {
  $sw = Ligne $pP $y $pi.Nom $pi.Desc $false $null "pilote" -Badge "n"
  $sw.Tag.Pilote = $pi; $y += 86
}
if (-not $pilotes.Count) { [void](Lbl $pP "Aucun pilote spécifique détecté sur ce PC." 2 0 600 20 (Police 13) $cGris $cFond) }

# ===================== RAPPORT SYSTÈME (v5.7, lecture seule) =====================
# Fichier HTML (lisible, à envoyer pour avoir de l'aide) + même contenu en texte, sur le Bureau.
# Ne contient ni mot de passe, ni clé de licence, ni fichier personnel.
function Encoder-Html($s) { [Net.WebUtility]::HtmlEncode("$s") }
function Construire-RapportHtml($sections, $synthese, $pc, $date, $version, $pied) {
  $html = New-Object Text.StringBuilder
  $titre = T "Rapport système"
  $lang = if ($script:langue -eq "en") { "en" } else { "fr" }
  [void]$html.AppendLine('<!doctype html><html lang="' + $lang + '"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>' + (Encoder-Html "$titre · $pc") + '</title>')
  [void]$html.AppendLine(@'
<style>
  :root{color-scheme:dark;--base:#10131e;--panel:#1a2030;--line:#303951;--text:#f2f4ff;--muted:#b3bdd5;--accent:#c6b6ff}
  *{box-sizing:border-box}
  html{scroll-padding-top:22px}
  body{margin:0;background:var(--base);color:var(--text);font:15px/1.5 "Segoe UI",system-ui,sans-serif}
  .wrap{max-width:1320px;margin-inline:auto;padding-inline:clamp(18px,4vw,50px)}
  .hero{padding-block:38px 34px;border-bottom:1px solid var(--line);background:radial-gradient(ellipse at 84% 0%,#382960,transparent 55%),linear-gradient(120deg,#192c3c,#161b2c 63%)}
  .brand{color:#bcdbf5;font-size:13px;font-weight:700;letter-spacing:.05em}
  h1{margin:10px 0 16px;font-size:clamp(31px,4.2vw,55px);line-height:1.08;letter-spacing:-.04em}
  .meta{display:flex;flex-wrap:wrap;gap:8px 24px;margin:0;color:var(--muted);font-size:13px}
  .meta div{display:flex;flex-wrap:wrap;gap:.5rem}
  dt,dd{margin:0}
  .meta dd{font-weight:600;color:var(--text);overflow-wrap:anywhere}
  .overview{padding-top:28px}
  .overview h2,.toc h2{margin:0 0 12px;font-size:14px;color:var(--muted)}
  .tiles{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:12px;margin:0}
  .tile{min-width:0;border:1px solid var(--line);border-radius:14px;padding:15px 16px;background:var(--panel)}
  .tile dt{color:var(--accent);font-weight:650;font-size:12px}
  .tile dd{margin-top:5px;overflow-wrap:anywhere;font-size:16px;font-weight:670;line-height:1.38}
  .body{display:grid;grid-template-columns:218px minmax(0,1fr);gap:24px;align-items:start;margin-block:32px 0}
  .toc{position:sticky;top:22px;border:1px solid var(--line);border-radius:14px;background:var(--panel);padding:15px 11px}
  .toc h2{margin-left:9px}
  .toc ul{margin:0;padding:0;list-style:none}
  .toc a{display:block;padding:7px 9px;border-radius:7px;font-size:13px;color:var(--text);text-decoration:none}
  .toc a:hover,.toc a:focus-visible{background:#30314b;color:var(--accent)}
  .toc a:focus-visible{outline:2px solid var(--accent)}
  .reports{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:14px;align-items:start}
  .card{min-width:0;background:var(--panel);border:1px solid var(--line);border-radius:14px}
  .card:target{border-color:var(--accent);box-shadow:0 0 0 2px #c6b6ff30}
  .wide{grid-column:1/-1}
  .card h2{margin:0;padding:13px 16px 12px;border-bottom:1px solid var(--line);color:var(--accent);font-size:15px;line-height:1.4}
  table{width:100%;border-collapse:collapse;text-align:left;font-size:13px}
  th,td{padding:9px 12px;vertical-align:top;overflow-wrap:anywhere}
  th{padding-left:16px;width:38%;color:var(--muted);font-weight:500}
  td{padding-right:16px}
  tr:not(:last-child)>*{border-bottom:1px solid #2b3347}
  .empty{margin:12px 16px;color:var(--muted);font-size:13px}
  footer{margin-top:26px;padding-block:16px 24px;border-top:1px solid var(--line);color:var(--muted);font-size:12px}
  @media(max-width:1000px){.body{grid-template-columns:minmax(0,1fr);gap:16px}.toc{position:static}.toc ul{display:flex;flex-wrap:wrap;gap:2px 5px}}
  @media(max-width:680px){.tiles{grid-template-columns:repeat(2,minmax(0,1fr))}.reports{grid-template-columns:minmax(0,1fr)}.hero{padding-block:24px}.body{margin-top:22px}.toc a{padding:5px 7px}}
  @media print{
    :root{color-scheme:light;--base:#fff;--panel:#fff;--line:#cbd0d9;--text:#121827;--muted:#373f50;--accent:#37266a}
    .wrap{max-width:100%;padding-inline:0}.hero{padding:0 0 12px;background:none}.brand{color:var(--accent)}h1{font-size:27px;margin:5px 0 10px}
    .overview{padding-top:12px}.tile{padding:8px}.tile dd{font-size:12px}.tiles{grid-template-columns:repeat(4,minmax(0,1fr))}
    .body{display:block;margin-top:14px}.reports{display:block}.toc{display:none}
    .card{margin-bottom:10px}.card h2{break-after:avoid-page}.card:target{box-shadow:none}
    tr{break-inside:avoid}tr:not(:last-child)>*{border-color:var(--line)}th,td{padding:5px 10px}
  }
</style>
'@)
  [void]$html.AppendLine('</head><body><header class="hero"><div class="wrap"><div class="brand">LuKZyR Optimisation</div><h1>' + (Encoder-Html $titre) + '</h1><dl class="meta">')
  foreach ($info in @(@((T "Nom du PC"), $pc), @((T "Date du rapport"), $date), @((T "Version"), $version))) {
    [void]$html.AppendLine('<div><dt>' + (Encoder-Html $info[0]) + '</dt><dd>' + (Encoder-Html $info[1]) + '</dd></div>')
  }
  [void]$html.AppendLine('</dl></div></header><main class="wrap"><section class="overview"><h2>' + (Encoder-Html (T "En un coup d’œil")) + '</h2><dl class="tiles">')
  foreach ($item in $synthese) {
    [void]$html.AppendLine('<div class="tile"><dt>' + (Encoder-Html $item[0]) + '</dt><dd>' + (Encoder-Html $item[1]) + '</dd></div>')
  }
  [void]$html.AppendLine('</dl></section><div class="body"><nav class="toc" aria-labelledby="sommaire"><h2 id="sommaire">' + (Encoder-Html (T "Dans ce rapport")) + '</h2><ul>')
  $titres = @($sections.Keys | Where-Object { $_ -ne "LuKZyR Optimisation" })
  for ($i = 0; $i -lt $titres.Count; $i++) {
    [void]$html.AppendLine('<li><a href="#rubrique-' + $i + '">' + (Encoder-Html $titres[$i]) + '</a></li>')
  }
  [void]$html.AppendLine('</ul></nav><div class="reports">')
  $larges = @((T "Stockage"), (T "Réglages appliqués par LuKZyR"), (T "Applis au démarrage"), (T "Diagnostic"), (T "Réglages d'autres optimiseurs"))
  for ($i = 0; $i -lt $titres.Count; $i++) {
    $k = $titres[$i]; $classe = if ($k -in $larges) { "card wide" } else { "card" }
    [void]$html.AppendLine('<section class="' + $classe + '" id="rubrique-' + $i + '"><h2>' + (Encoder-Html $k) + '</h2>')
    if ($sections[$k].Count) {
      [void]$html.AppendLine('<table><tbody>')
      foreach ($ln in $sections[$k]) {
        [void]$html.AppendLine('<tr><th scope="row">' + (Encoder-Html $ln[0]) + '</th><td>' + (Encoder-Html $ln[1]) + '</td></tr>')
      }
      [void]$html.AppendLine('</tbody></table>')
    } else { [void]$html.AppendLine('<p class="empty">' + (Encoder-Html (T "Aucune donnée disponible.")) + '</p>') }
    [void]$html.AppendLine('</section>')
  }
  [void]$html.AppendLine('</div></div><footer>' + (Encoder-Html $pied) + '</footer></main></body></html>')
  return $html.ToString()
}
function Exporter-Rapport {
  try {
    $maintenant = Get-Date; $date = $maintenant.ToString("dd/MM/yyyy HH:mm")
    $version = "$(Version-Affichee) (build $VersionInterne)"
    $pc = $env:COMPUTERNAME
    $S = [ordered]@{}
    $S["LuKZyR Optimisation"] = @(@((T "Version"), $version), @((T "Date du rapport"), $date), @((T "Nom du PC"), $pc))
    $S[(T "Processeur")] = @(@((T "Modèle"), $cpuNom), @((T "Cœurs / threads"), "$($cpu.NumberOfCores) / $($cpu.NumberOfLogicalProcessors)"), @((T "Fréquence de base"), "$($cpu.MaxClockSpeed) MHz"))
    $lg = @()
    foreach ($g in $gpus) {
      $ip = $script:infosPilotes | Where-Object { $_.Nom -eq "$($g.Name)" } | Select-Object -First 1
      $lg += , @("$($g.Name)", ($(if ($g.VramGo) { "$($g.VramGo) $uGo · " } else { "" }) + (T "pilote") + " $($g.DriverVersion)" + $(if ($ip.Date) { " (" + $ip.Date.ToString("dd/MM/yyyy") + ")" } else { "" }) + $(if ($ip.Logiciel) { " · $($ip.Logiciel)" } else { "" })))
    }
    if (-not $lg.Count) { $lg += , @((T "Carte graphique"), (T "Non détectée")) }
    $S[(T "Carte graphique")] = $lg
    $S[(T "Carte mère et BIOS")] = @(@((T "Modèle"), "$cmMarque $cmModele".Trim()), @("BIOS", "$($bios.SMBIOSBIOSVersion)" + $(if ($bios.ReleaseDate) { " (" + ([datetime]$bios.ReleaseDate).ToString("dd/MM/yyyy") + ")" } else { "" })))
    $lm = @(, @((T "Total"), ("$ramGo $uGo $ramType".Trim() + $(if ($ramMhz) { " · $ramMhz MHz" } else { "" }))))
    $indexRam = 0
    foreach ($m in $mems) {
      $indexRam++
      $slot = "$($m.DeviceLocator)".Trim()
      $barrette = (T "Barrette {0}") -f $indexRam
      if (-not $slot) { $slot = $barrette }
      elseif (@($mems | Where-Object { "$($_.DeviceLocator)".Trim() -eq $slot }).Count -gt 1) { $slot += " · $barrette" }
      $lm += , @($slot, ("$([math]::Round([double]$m.Capacity / 1GB)) $uGo · $("$($m.Manufacturer)".Trim()) $("$($m.PartNumber)".Trim()) · $($m.ConfiguredClockSpeed) MHz"))
    }
    $S[(T "Mémoire")] = $lm
    $ld = @()
    foreach ($d in $disks) { $ld += , @("$($d.FriendlyName)", ("$([math]::Round($d.Size / 1GB)) $uGo · $($d.MediaType) · $($d.BusType) · " + (T "état") + " : $($d.HealthStatus)")) }
    foreach ($v in @([IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq "Fixed" -and $_.IsReady })) { $ld += , @("$($v.Name)", ((Taille-Txt $v.AvailableFreeSpace) + " " + (T "libres sur") + " " + (Taille-Txt $v.TotalSize) + " · $($v.DriveFormat)")) }
    $S[(T "Stockage")] = $ld
    $cv = Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion" -ErrorAction SilentlyContinue
    $boot = $null; try { $boot = [datetime]$os.LastBootUpTime } catch {}
    $S["Windows"] = @(@((T "Édition"), "$osNom $osVer".Trim()), @("Build", "$($cv.CurrentBuild).$($cv.UBR)"), @((T "Démarré le"), $(if ($boot) { $boot.ToString("dd/MM/yyyy HH:mm") } else { "-" })), @((T "Type"), $(if ($portable) { T "PC portable" } elseif ($energieConnue) { T "PC fixe" } else { T "Non communiqué" })))
    $fr = $null; try { $fr = [LkNative]::Frequences() } catch {}
    $ecr = [Windows.Forms.Screen]::PrimaryScreen.Bounds
    $planTxt = "$(& powercfg.exe /getactivescheme 2>$null)"; if ($planTxt -match '\((.+)\)\s*$') { $planTxt = $matches[1] }
    $S[(T "Écran et alimentation")] = @(@((T "Écran principal"), ("$($ecr.Width) x $($ecr.Height)" + $(if ($fr -and $fr[0] -gt 1) { " · $($fr[0]) Hz (" + (T "max") + " $($fr[1]) Hz)" } else { "" }))), @((T "Plan d'alimentation"), $planTxt))
    $tc = if ($script:tempsLhm.Cpu) { "$($script:tempsLhm.Cpu) °C" } elseif ([LkMonitor]::Temp -gt 0) { "$([LkMonitor]::Temp) °C" } else { T "non lue (ouvre LibreHardwareMonitor pour l'avoir)" }
    $S[(T "Températures")] = @(@("CPU", $tc), @("GPU", $(if ($script:tempsLhm.Gpu) { "$($script:tempsLhm.Gpu) °C" } else { "-" })))
    $S[(T "Session de jeu")] = @(, @((T "État"), $(if (Session-Active) { T "en cours" } else { T "aucune" })))
    $lr = @(); $res = @(); try { $res = @(Resume-Sauvegarde) } catch {}
    $der = "$((Get-ItemProperty -Path $cleConfig -Name DerniereOptimisation -ErrorAction Ignore).DerniereOptimisation)"
    $lr += , @((T "Dernière optimisation"), $(if ($der) { $der } else { T "jamais" }))
    $lr += , @((T "Réglages annulables"), "$($res.Count)")
    foreach ($x in ($res | Select-Object -First 60)) { $lr += , @("•", "$x") }
    $S[(T "Réglages appliqués par LuKZyR")] = $lr
    $ldm = @()
    if ($script:demarrage) { foreach ($el in $script:demarrage) { $ldm += , @("$($el.Nom)", ($(if ($el.Actif) { T "actif" } else { T "désactivé" }) + " · " + (T "impact") + " " + (T "$($el.Impact)"))) } }
    else { $ldm += , @("-", (T "Ouvre Système > Démarrage une fois pour l'ajouter au rapport.")) }
    $S[(T "Applis au démarrage")] = $ldm
    # v5.14 : diagnostic du matériel et réglages laissés par d'autres optimiseurs (lus en arrière-plan au démarrage)
    $ldg = @()
    if ($script:diagRes) { foreach ($it in @($script:diagItems)) { $ldg += , @("$($it.Titre)", ("$($it.Statut) · $($it.Detail)" + $(if ($it.Conseil) { " · " + (T "À faire") + " : " + (T $it.Conseil) } else { "" }))) } }
    if (-not $ldg.Count) { $ldg += , @("-", $(if ($script:diagRes) { T "Aucune vérification ne concerne ce PC." } else { T "Ouvre Matériel > Diagnostic une fois pour l'ajouter au rapport." })) }
    $S[(T "Diagnostic")] = $ldg
    $lrp = @()
    if ($script:reparRes) {
      foreach ($pb in @($script:reparRes.Problemes | Where-Object { $_ })) { $tx = Texte-Reparation $pb; $lrp += , @("$($tx[0])", "$($tx[1])") }
      if (-not $lrp.Count) { $lrp += , @("-", (T "Aucun réglage nuisible trouvé.")) }
      foreach ($e in @($script:reparRes.Etats | Where-Object { $_ })) { $lrp += , @("$($e.Id)", ((Texte-StartType $e.Demarrage) + " · $($e.Statut)" + $(if ($e.Antivirus) { " · $($e.Antivirus)" } else { "" }))) }
      $lrp += , @((T "Tâches planifiées d'autres éditeurs"), "$(@($script:reparRes.Taches | Where-Object { $_ }).Count)")
    } else { $lrp += , @("-", (T "Ouvre Système > Réparer une fois pour l'ajouter au rapport.")) }
    $S[(T "Réglages d'autres optimiseurs")] = $lrp

    $synthese = @(
      @((T "Processeur"), $(if ($cpuCourt) { $cpuCourt } elseif ($cpuNom) { $cpuNom } else { "—" })),
      @((T "Carte graphique"), $(if ($gpuNom) { $gpuNom } else { T "Non détectée" })),
      @((T "Mémoire"), $(if ($ramGo) { "$ramGo $uGo $ramType".Trim() } else { "—" })),
      @("Windows", "$osNom $osVer".Trim())
    )
    $nom = "LuKZyR-rapport-" + $maintenant.ToString("yyyyMMdd-HHmmss")
    $dos = if ($env:LK_TEST -or $TestAuto) { $dossierJournal } else { [Environment]::GetFolderPath("Desktop") }
    if (-not (Test-Path -LiteralPath $dos)) { [void](New-Item -ItemType Directory -Path $dos -Force) }
    $fHtml = Join-Path $dos "$nom.html"; $fTxt = Join-Path $dos "$nom.txt"
    $sbT = New-Object Text.StringBuilder
    [void]$sbT.Append("LuKZyR Optimisation - " + (T "Rapport système") + "`r`n" + ("=" * 60) + "`r`n")
    foreach ($k in $S.Keys) {
      [void]$sbT.Append("`r`n[$k]`r`n")
      foreach ($ln in $S[$k]) { [void]$sbT.Append(("  {0,-28} {1}" -f $ln[0], $ln[1]) + "`r`n") }
    }
    $pied = T "Rapport en lecture seule : aucun mot de passe, aucune clé de licence, aucun fichier personnel."
    [void]$sbT.Append("`r`n$pied`r`n")
    $u8 = New-Object Text.UTF8Encoding $true
    $html = Construire-RapportHtml $S $synthese $pc $date $version $pied
    [IO.File]::WriteAllText($fHtml, $html, $u8); [IO.File]::WriteAllText($fTxt, $sbT.ToString(), $u8)
    Log ((T "Rapport système exporté") + " : $fHtml (+ .txt)")
    if (-not $env:LK_TEST -and -not $TestAuto -and -not $VerifierInterface) { try { Start-Process $fHtml -ErrorAction Stop } catch { Ouvrir-Dossier $dos } }
  } catch {
    Log ((T "Rapport système impossible") + " : $($_.Exception.Message)")
    if (-not $env:LK_TEST) { [void](Boite ((T "Rapport système impossible") + " :`n$($_.Exception.Message)") "OK" "Error") }
  }
}

# ===================== NETTOYAGE & CONFIDENTIALITÉ =====================
$pN = NouvellePage "nettoyage" "Nettoyage et confidentialité" "Windows plus léger, moins de pubs et de suivi. Store, Xbox, Defender et Windows Update restent intacts." -Defile
$gN = Grille $pN

# ===================== APPLICATIONS =====================
$pAp = NouvellePage "applis" "Applications" "Installées depuis leurs sources officielles (winget). Décochées = rien ne se passe." -Defile
$gA = Grille $pAp
G-Section $gA "JEUX"
$swSteam    = G-Option $gA "Steam" "La plus grande boutique de jeux PC." "n" $true "app:Steam"
$swEpic     = G-Option $gA "Epic Games Launcher" "Jeux gratuits chaque semaine et Fortnite." "n" $true "app:Epic Games"
$swUbisoft  = G-Option $gA "Ubisoft Connect" "Launcher des jeux Ubisoft (Assassin's Creed, Rainbow Six...)." "n" $true "app:Ubisoft Connect"
$swRockstar = G-Option $gA "Rockstar Games Launcher" "Launcher de GTA V, Red Dead Redemption 2..." "n" $true "app:Rockstar Games"
$swEA       = G-Option $gA "EA app" "Launcher des jeux EA (EA SPORTS FC, Battlefield, Les Sims...)." "n" $false "app:EA app"
$swBnet     = G-Option $gA "Battle.net" "Launcher Blizzard (Call of Duty, Diablo, Overwatch...)." "n" $false "app:Battle.net"
$swGog      = G-Option $gA "GOG Galaxy" "Jeux sans DRM et bibliothèque de tous tes launchers." "n" $false "app:GOG Galaxy"
G-Section $gA "COMMUNICATION ET MUSIQUE"
$swDiscord  = G-Option $gA "Discord" "Discussion vocale et texte pour jouer entre amis." "n" $true "app:Discord"
$swSpotify  = G-Option $gA "Spotify" "Musique et podcasts en streaming." "n" $true "app:Spotify"
G-Section $gA "NAVIGATEURS"
$swBrave    = G-Option $gA "Brave" "Navigateur rapide avec bloqueur de pubs intégré." "n" $true "app:Brave"
G-Section $gA "CRÉATION ET UTILITAIRES"
$swObs      = G-Option $gA "OBS Studio" "Enregistrement et streaming de tes parties." "n" $false "app:OBS Studio"
$sw7zip     = G-Option $gA "7-Zip" "Ouvre et crée les archives .zip, .7z, .rar." "n" $false "app:7-Zip"
$swVlc      = G-Option $gA "VLC" "Lit toutes les vidéos et musiques." "n" $false "app:VLC"
G-Section $gA "ENTRETIEN"
$swMaj      = G-Option $gA "Mettre à jour les autres applis" "Met à jour tout ce que winget sait gérer." "n" $false "majtout"
G-Fin $gA
[void](Lbl $pAp "Une appli installée ne s'enlève pas avec « Tout annuler » : désinstalle-la depuis Paramètres Windows > Applications." 4 $gA.Y 900 20 (Police 11.5) $cGris $cFond)

# ===================== PERFORMANCE =====================
Etape-Chargement 80 88 $null
$pO = NouvellePage "perf" "Performance" "Jeu, affichage, alimentation et démarrage. Tout est annulable avec « Tout annuler »." -Defile
# Clé, titre, description, actif par défaut, badge, page / section
$optims = @(
  @("ModeJeu",           "Mode Jeu", "Windows donne la priorité au jeu, enregistrement en arrière-plan coupé.", $true, "s", "perf", "JEU"),
  @("PrioriteJeux",      "Priorité aux jeux", "Effet faible : un peu moins de processeur réservé aux tâches de fond. Pas de gain d'images/s garanti.", $true, "s", "perf", "JEU"),
  @("Souris",            "Souris sans accélération", "Visée plus précise, mouvement 1:1.", $true, "s", "perf", "JEU"),
  @("GpuJeux",           "Carte graphique puissante pour les jeux", "PC à 2 cartes graphiques : tes jeux Steam et Epic utilisent la carte dédiée. Tes choix déjà faits sont gardés.", $false, "s", "perf", "GRAPHIQUES ET AFFICHAGE"),
  @("PlanifGPU",         "Planification GPU accélérée", "Peut réduire la latence en jeu.", $true, "s", "perf", "GRAPHIQUES ET AFFICHAGE"),
  @("JeuxFenetres",      "Optimisations des jeux en fenêtre", "Moins de latence en plein écran fenêtré, HDR auto possible.", $true, "s", "perf", "GRAPHIQUES ET AFFICHAGE"),
  @("VRR",               "Optimisations VRR (FreeSync / G-Sync)", "Fréquence variable aussi pour les jeux qui ne la gèrent pas.", $true, "s", "perf", "GRAPHIQUES ET AFFICHAGE"),
  @("Transparence",      "Désactiver la transparence", "Effets visuels plus légers.", $true, "s", "perf", "GRAPHIQUES ET AFFICHAGE"),
  @("AnimationsFenetre", "Réduire les animations des fenêtres", "Retire l’animation de réduction et d’agrandissement pour ce compte. Prend effet à la prochaine connexion.", $false, "s", "perf", "EFFETS VISUELS DE WINDOWS"),
  @("AnimationsBarre", "Réduire les animations de la barre des tâches", "Retire les animations des icônes de la barre des tâches pour ce compte. Prend effet à la prochaine connexion.", $false, "s", "perf", "EFFETS VISUELS DE WINDOWS"),
  @("PlanEquilibre",     "Plan d'alimentation Utilisation normale", "Conseillé pour Ryzen : mêmes performances en jeu, moins de chaleur.", $false, "s", "perf", "ALIMENTATION ET VEILLE"),
  @("Alimentation",      "Plan d'alimentation Performances élevées", "Gain faible (0 à 2 %), un peu plus de chaleur. Ignoré sur PC portable.", $true, "s", "perf", "ALIMENTATION ET VEILLE"),
  @("ModeAlimPerf",      "Mode d'alimentation « Meilleures performances »", "Windows 11, sur secteur : le processeur monte plus vite en fréquence. Gain faible. Va avec le plan Utilisation normale.", $false, "s", "perf", "ALIMENTATION ET VEILLE"),
  @("Hibernation",       "Hibernation", "Libère de l’espace et coupe le démarrage rapide.", $false, "s", "perf", "ALIMENTATION ET VEILLE"),
  @("DelaiDemarrage",    "Applis de démarrage sans délai", "Windows lance tes applis de démarrage sans attendre 10 secondes.", $true, "s", "perf", "DÉMARRAGE ET ARRIÈRE-PLAN"),
  @("EdgeArrierePlan",   "Edge sans préchargement", "Edge ne démarre plus avec Windows et ne reste plus ouvert une fois fermé.", $true, "s", "perf", "DÉMARRAGE ET ARRIÈRE-PLAN"),
  @("AppsArrierePlan",   "Bloquer les applis du Store en arrière-plan", "Un peu moins de mémoire utilisée. Certaines notifications peuvent arriver en retard.", $false, "a", "perf", "DÉMARRAGE ET ARRIÈRE-PLAN"),
  @("NettoyageTemp",     "Nettoyage des fichiers temporaires", "Vide les dossiers Temp de Windows et de l'utilisateur (fichiers effacés).", $true, "n", "nettoyage", "FICHIERS ET CACHES"),
  @("AssistantStockage", "Assistant de stockage", "Nettoyage automatique des fichiers inutiles.", $true, "s", "nettoyage", "FICHIERS ET CACHES"),
  @("CachesShaders",     "Nettoyage des caches shaders et miniatures", "Vide les caches de shaders (DirectX, NVIDIA, AMD, Intel) et les miniatures / icônes de l'Explorateur. Les premiers lancements de jeu peuvent recompiler les shaders (un court gel). Cache uniquement : sans risque, mais non annulable.", $false, "n", "nettoyage", "FICHIERS ET CACHES"),
  @("WinSxS",            "Nettoyage des composants Windows", "Supprime les anciennes versions des composants (5 à 15 min). Mises à jour toujours désinstallables.", $false, "n", "nettoyage", "ENTRETIEN WINDOWS"),
  @("OptimDistribution", "Désactiver l'Optimisation de la distribution", "Windows ne partage plus tes mises à jour avec d'autres PC (moins de bande passante).", $true, "s", "reseau", "MISES À JOUR ET BANDE PASSANTE"),
  @("TRIM",              "TRIM des SSD", "Garde les SSD rapides.", $true, "s", "sysoutils", "STOCKAGE"),
  @("OptimLecteurs",     "Optimiser les lecteurs", "Réactive l'optimisation hebdomadaire de Windows si elle a été coupée, et retrim des SSD tout de suite.", $true, "s", "sysoutils", "STOCKAGE"),
  @("ExplorateurRecents", "Masquer les fichiers récents", "Allège l’accueil de l’Explorateur en masquant la liste des fichiers récents. Réversible pour ce compte.", $false, "s", "explorateur", "EXPLORATEUR DE FICHIERS"),
  @("ExplorateurFrequents", "Masquer les dossiers fréquents", "Allège l’accueil de l’Explorateur en masquant les dossiers suggérés. Les dossiers épinglés restent visibles.", $false, "s", "explorateur", "EXPLORATEUR DE FICHIERS"),
  @("Reparation",        "Réparation DISM + SFC", "Vérifie et répare les fichiers Windows (environ 15 min).", $false, "n", "sysoutils", "RÉPARATION"),
  @("VBS",               "Désactiver VBS / intégrité de la mémoire", "Gain variable (souvent faible), un peu moins de sécurité. Peut rester actif avec Hyper-V ou WSL2.", $false, "a", "sysoutils", "SÉCURITÉ WINDOWS")
)
# v5.14 : « carte graphique par jeu » seulement s'il y a 2 cartes graphiques (sinon rien à choisir : pas affiché)
if (-not $deuxGpu) { $optims = @($optims | Where-Object { $_[0] -ne "GpuJeux" }) }
$gO = Grille $pO
function Placer-Optims($pageCle, $grille) {
  $sect = $null
  foreach ($o in @($optims | Where-Object { $_[5] -eq $pageCle })) {
    if ($o[6] -ne $sect) { $sect = $o[6]; G-Section $grille $sect }
    if ($o[0] -eq "CachesShaders") {
      G-Fin $grille
      $swC = Ligne $grille.Page $grille.Y $o[1] $o[2] $o[3] $null "optim:$($o[0])" -X 0 -W 920 -Badge $o[4]
      $bC = Bouton $swC.Parent "Nettoyer" 0 0 148 36 -Principal
      # Utilise les dimensions mises à l'échelle pour aligner les centres au pixel près.
      $bC.Left = $swC.Left - (S 20) - $bC.Width
      $bC.Top = $swC.Top + [int][math]::Floor(($swC.Height - $bC.Height) / 2)
      $bC.Add_Click({ Nettoyer-CachesMaintenant })
      $descC = @($swC.Parent.Controls | Where-Object { $_ -is [Windows.Forms.Label] -and $_.Top -ge (S 28) }) | Select-Object -First 1
      if ($descC) { $descC.Width = $bC.Left - (S 12) - $descC.Left }
      $grille.Y += 84
      continue
    }
    [void](G-Option $grille $o[1] $o[2] $o[4] $o[3] "optim:$($o[0])")
  }
  G-Fin $grille
}
Placer-Optims "perf" $gO
Placer-Optims "nettoyage" $gN
$oCleanmgr = LigneOption $pN $gN.Y 0xEA99 "Nettoyage de disque Windows" "Ouvre l'outil Windows pour vider la corbeille, les anciennes mises à jour, etc."
foreach ($el in $oCleanmgr.Elements) { $el.Add_Click({ Start-Process cleanmgr }) }
$gN.Y += 70
G-Section $gN "APPLICATIONS PRÉINSTALLÉES"
[void](G-Option $gN "Débloat Windows" "Applis inutiles retirées pour tous les comptes du PC (réinstallables via le Store), pubs, Bing, widgets." "n" $true "debloat")
[void](G-Option $gN "Supprimer Copilot" "Retire l'appli Copilot (réinstallable via le Store) et masque son bouton." "n" $false "copilot")
[void](G-Option $gN "Désinstaller OneDrive" "Tes fichiers déjà synchronisés restent sur le PC." "d" $false "onedrive")
[void](G-Option $gN "Désinstaller Microsoft Edge" "Garde WebView2. Fait après l'installation de Brave." "d" $false "edge" $cOrange)
G-Section $gN "ANTIVIRUS ET VPN TIERS"
[void](G-Option $gN "Désinstaller antivirus / VPN tiers" "McAfee, Norton et ExpressVPN. Retire leur protection ou leur VPN." "d" $false "logicielstiers" $cOrange)
G-Section $gN "CONFIDENTIALITÉ"
[void](G-Option $gN "Réduire la télémétrie" "Données de diagnostic au minimum, service DiagTrack arrêté." "s" $true "telemetrie")
G-Fin $gN
# v5.5 : un seul plan d'alimentation à la fois ; Edge absent => réglage grisé
$swOpt = @{}; foreach ($sw in $toggles) { if ("$($sw.Tag.Cle)" -like "optim:*") { $swOpt[$sw.Tag.Cle] = $sw } }
$swOpt["optim:Alimentation"].Add_CheckedChanged({ if ($this.Checked) { $swOpt["optim:PlanEquilibre"].Checked = $false } })
$swOpt["optim:PlanEquilibre"].Add_CheckedChanged({ if ($this.Checked) { $swOpt["optim:Alimentation"].Checked = $false } })
# v5.14 : mode « Meilleures performances » = avec le plan Utilisation normale (il est sans effet avec Performances élevées)
$swOpt["optim:ModeAlimPerf"].Add_CheckedChanged({ if ($this.Checked) { $swOpt["optim:Alimentation"].Checked = $false; $swOpt["optim:PlanEquilibre"].Checked = $true } })
$swOpt["optim:Alimentation"].Add_CheckedChanged({ if ($this.Checked) { $swOpt["optim:ModeAlimPerf"].Checked = $false } })
# v5.14 : un réglage indisponible sur ce PC reste grisé, même après une opération (Tag.Indispo)
function Rendre-Indispo($sw, $texte) {
  if (-not $sw) { return }
  $sw.Checked = $false; $sw.Enabled = $false; $sw.Tag.Indispo = $true
  foreach ($c in $sw.Parent.Controls) { if ($c -is [Windows.Forms.Label] -and $c.Text -eq (T $sw.Tag.Desc)) { $c.Text = (T $texte) } }
}
$script:edgePresent = [bool](@("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") | Where-Object { $_ -and (Test-Path $_) })
if (-not $script:edgePresent) { Rendre-Indispo $swOpt["optim:EdgeArrierePlan"] "Edge n'est pas installé : rien à régler." }
# Ligne d’état séparée de la case : celle-ci sélectionne une action à appliquer,
# elle ne représente pas l’état actuel de Windows.
function Note-Reglage($sw, $texte, $couleur) {
  $desc = $sw.Parent.Tag.Description
  $desc.Height = S 20
  $desc.AutoEllipsis = $true
  $note = Lbl $sw.Parent $texte 18 54 360 17 (Police 10 "Bold") $couleur $cCarte
  $tip.SetToolTip($note, (T $texte))
  return $note
}
$script:lRedemarrageGPU = Note-Reglage $swOpt["optim:PlanifGPU"] "Redémarrage requis" $cOrange
$swOpt["optim:PlanifGPU"].AccessibleDescription += " · " + (T "Redémarrage requis")
$swHiber = $swOpt["optim:Hibernation"]
$swHiber.Tag.ActionPlan = "Désactiver l'hibernation"
$swHiber.AccessibleName = T $swHiber.Tag.ActionPlan
if (-not $energieConnue -or $batterie) {
  $raison = if ($batterie) { "Protégée sur ce PC avec batterie." } else { "Protégée : état de la batterie inconnu." }
  Rendre-Indispo $swHiber $raison
  $swHiber.AccessibleDescription = T $raison
}
$script:lEtatHibernation = Note-Reglage $swHiber "Windows : état inconnu" $cTexte2
function Maj-EtatHibernation {
  if (-not $script:lEtatHibernation) { return }
  $valeur = Lire-Reg "HKLM:\SYSTEM\CurrentControlSet\Control\Power" "HibernateEnabled"
  $etat = if ($null -eq $valeur) { "Windows : état inconnu" } elseif ($valeur -eq 0) { "Windows : désactivée" } else { "Windows : activée" }
  $script:lEtatHibernation.Text = T $etat
  $sw = $swOpt["optim:Hibernation"]
  $sw.AccessibleDescription = (T $etat) + " · " + $sw.Parent.Tag.Description.Text
  foreach ($el in @($sw, $sw.Parent, $sw.Parent.Tag.Description, $script:lEtatHibernation)) { $tip.SetToolTip($el, $sw.AccessibleDescription) }
}
if ($buildWin -and $buildWin -lt 22000) { Rendre-Indispo $swOpt["optim:ModeAlimPerf"] "Windows 11 seulement : non disponible sur ce Windows." }
# v5.5 : VÉRIFICATIONS (lecture seule, rien n'est modifié) + raccourcis vers le bon réglage
G-Fin $gO; $gO.Y += 12; Section $pO $gO.Y "VÉRIFICATIONS (RIEN N'EST MODIFIÉ)"; $gO.Y += 32
$script:verifs = [ordered]@{}
function Ligne-Verif($cle, $glyphe, $titre, $desc, $bouton, $action) {
  $o = LigneOption $pO $gO.Y $glyphe $titre $desc
  $b = Bouton $o.Carte $bouton 756 13 148 36
  $b.Tag = $action; $b.Add_Click({ try { & $this.Tag } catch { Log "$($_.Exception.Message)" } })
  foreach ($el in $o.Elements) { $el.Tag = $action; $el.Add_Click({ try { & $this.Tag } catch {} }) }
  $o.Bouton = $b; $script:verifs[$cle] = $o; $gO.Y += 70
}
function Ouvrir-Reglage($uri) { try { Start-Process $uri; Log ((T "Ouverture") + " : $uri") } catch { Log "$uri : $($_.Exception.Message)" } }
Ligne-Verif "ecran" 0xE770 "Fréquence de l'écran" "Lecture..." "Ouvrir" { Ouvrir-Reglage "ms-settings:display-advanced" }
Ligne-Verif "rebar" 0xE950 "Resizable BAR / Smart Access Memory" "Lecture..." "Guide BIOS" { Afficher "bios" }
Ligne-Verif "antilag" 0xE945 "Radeon Anti-Lag" "Lecture..." "Explications" {
  $exe = Join-Path $env:ProgramFiles "AMD\CNext\CNext\RadeonSoftware.exe"
  if (Test-Path $exe) { Ouvrir-Reglage $exe } else { Ouvrir-Reglage "https://www.amd.com/en/resources/support-articles/faqs/DH3-033.html" }
}
Ligne-Verif "ndd" 0xE7BA "Ne pas déranger en jeu" "Notifications coupées automatiquement quand un jeu est en plein écran." "Ouvrir" { Ouvrir-Reglage "ms-settings:notifications" }
Ligne-Verif "index" 0xE721 "Indexation de la recherche" "Exclure tes dossiers de jeux de l'indexation évite des lectures disque inutiles." "Ouvrir" { Ouvrir-Reglage "ms-settings:cortana-windowssearch" }
Ligne-Verif "anim" 0xE74D "Effets d'animation de Windows" "Lecture..." "Ouvrir" { Ouvrir-Reglage "ms-settings:easeofaccess-visualeffects" }

# ===================== PERFORMANCE > SESSION DE JEU (v5.7) =====================
# Ferme des applis d'arrière-plan pendant qu'on joue, puis les relance. Rien n'est désinstallé, aucun
# service ni réglage Windows n'est touché. L'état est noté dans un fichier : si le PC redémarre ou si
# l'appli est fermée pendant la session, la fin de session est proposée au prochain lancement.
$fichierSession = Join-Path $env:ProgramData "Lukzyr\session-jeu.json"
$candidatsSession = @(
  @{ Cle = "onedrive"; Nom = "OneDrive"; Desc = "Synchro des fichiers (reprend où elle en était)."; Proc = @("OneDrive"); Def = $true; Relancer = $true },
  @{ Cle = "teams"; Nom = "Microsoft Teams"; Desc = "Messagerie Microsoft."; Proc = @("ms-teams", "Teams"); Def = $true; Relancer = $true },
  @{ Cle = "widgets"; Nom = "Widgets Windows"; Desc = "Météo et actus (Windows le relance tout seul si besoin)."; Proc = @("Widgets", "WidgetService"); Def = $true; Relancer = $false },
  @{ Cle = "phonelink"; Nom = "Lien avec le téléphone"; Desc = "Synchro avec ton téléphone."; Proc = @("PhoneExperienceHost"); Def = $true; Relancer = $false },
  @{ Cle = "adobe"; Nom = "Adobe Creative Cloud"; Desc = "Mises à jour et synchro Adobe."; Proc = @("Creative Cloud", "CCXProcess", "AdobeIPCBroker", "CoreSync"); Def = $true; Relancer = $true; Principal = "Creative Cloud" },
  @{ Cle = "spotify"; Nom = "Spotify"; Desc = "Laisse décoché si tu écoutes de la musique en jouant."; Proc = @("Spotify"); Def = $false; Relancer = $true },
  @{ Cle = "discord"; Nom = "Discord"; Desc = "Laisse décoché si tu es en vocal."; Proc = @("Discord"); Def = $false; Relancer = $true },
  @{ Cle = "epic"; Nom = "Epic Games Launcher"; Desc = "Ne coche pas si ton jeu passe par Epic."; Proc = @("EpicGamesLauncher"); Def = $false; Relancer = $true },
  @{ Cle = "ea"; Nom = "EA app"; Desc = "Ne coche pas si ton jeu passe par EA."; Proc = @("EADesktop"); Def = $false; Relancer = $true },
  @{ Cle = "ubisoft"; Nom = "Ubisoft Connect"; Desc = "Ne coche pas si ton jeu passe par Ubisoft."; Proc = @("upc", "UbisoftConnect"); Def = $false; Relancer = $true; Principal = "upc" },
  @{ Cle = "battlenet"; Nom = "Battle.net"; Desc = "Ne coche pas si ton jeu passe par Battle.net."; Proc = @("Battle.net"); Def = $false; Relancer = $true },
  @{ Cle = "rgb"; Nom = "Logiciels RGB (iCUE, G HUB, Razer)"; Desc = "Les lumières peuvent rester figées pendant la session."; Proc = @("iCUE", "lghub", "lghub_agent", "RazerAppEngine", "Razer Synapse 3"); Def = $false; Relancer = $true }
)
$sessionUi = [Diagnostics.Process]::GetCurrentProcess().SessionId
$planHaut = "8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c"
function Plan-Actif { $o = "$(& powercfg.exe /getactivescheme 2>$null)"; if ($o -match '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})') { return $matches[1].ToLower() }; return $null }
function Session-Active { Test-Path -LiteralPath $fichierSession }
function Lire-Session { try { Get-Content -LiteralPath $fichierSession -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop } catch { $null } }
function Procs-Candidat($cd) { @(Get-Process -Name $cd.Proc -ErrorAction SilentlyContinue | Where-Object { $_.Id -ne $PID -and $_.SessionId -eq $sessionUi }) }

$pSe = NouvellePage "session" "Session de jeu" "Ferme les applis inutiles pendant que tu joues, puis les relance. Rien n'est désinstallé ni modifié dans Windows." -Defile
$cSe = New-Object LkCard; $cSe.Fill = $cCarte; $cSe.Radius = S 12; $cSe.Location = Pt 0 0; $cSe.Size = Sz 920 92
[void](Icone $cSe "gamepad" 16 22 48 48 26 $cAccentClair $cCarte -Puce $cAccent)
$lSeT = Lbl $cSe "Aucune session en cours" 80 18 590 24 (Police 15 "Bold") $cBlanc $cCarte
$lSeD = Lbl $cSe "Coche les applis à fermer, puis Démarrer. À la fin, tout est relancé." 80 46 590 36 (Police 12) $cGris $cCarte
$bSe = Bouton $cSe "Démarrer la session" 690 24 214 44 -Principal; $bSe.Icon = "play"
$pSe.Controls.Add($cSe)
$ySe = 104
$swSePlan = Ligne $pSe $ySe "Plan Performances élevées pendant la session" $(if (-not $energieConnue) { "État de la batterie inconnu : le plan reste inchangé." } elseif ($portable) { "Désactivé sur PC portable (autonomie)." } else { "Ton plan d'alimentation actuel est remis à la fin de la session." }) ($energieConnue -and -not $portable) $null "session-plan" -Hors
if (-not $energieConnue -or $portable) { $swSePlan.Checked = $false; $swSePlan.Enabled = $false }
$ySe += 70
Section $pSe $ySe "APPLIS À FERMER (RELANCÉES À LA FIN)"; $ySe += 32
$choixSe = "$($prefs.SessionApps)"
$swSession = [ordered]@{}
foreach ($cd in $candidatsSession) {
  $on = if ($choixSe) { @($choixSe -split ',') -contains $cd.Cle } else { [bool]$cd.Def }
  $sw = Ligne $pSe $ySe $cd.Nom $cd.Desc $on $null "session" -Hors
  $sw.Tag.Session = $cd; $swSession[$cd.Cle] = $sw
  $sw.Add_CheckedChanged({ if (-not $script:silencieux) { Enregistrer-Pref "SessionApps" ((@($swSession.Keys | Where-Object { $swSession[$_].Checked }) + "-") -join ",") } })
  $ySe += 70
}
[void](Lbl $pSe "Jamais fermés : Windows, l'antivirus, les pilotes, ton jeu et tout ce qui n'est pas coché. Une appli fermée perd ce qui n'était pas enregistré : enregistre avant de démarrer." 4 $ySe 900 36 (Police 11.5) $cGris $cFond)

function Maj-Session {
  $actif = Session-Active
  if ($actif) {
    $e = Lire-Session; $deb = $null; try { $deb = [datetime]"$($e.Debut)" } catch {}
    $lSeT.Text = (T "Session de jeu en cours") + $(if ($deb) { " · " + ((T "depuis {0}") -f $deb.ToString("HH:mm")) } else { "" })
    $det = @()
    if (@($e.Apps).Count) { $det += (T "Fermées") + " : " + (@($e.Apps) -join ", ") } else { $det += T "Aucune appli fermée." }
    if ($e.Plan) { $det += T "Plan Performances élevées actif." }
    $lSeD.Text = ($det -join "  ·  ")
    $bSe.Text = T "Terminer la session"; $bSe.Icon = "check"; $bSe.Fill = $cOrange; $bSe.Fill2 = [Drawing.Color]::Empty; $bSe.HoverFill = [LkAnim]::Mix($cOrange, [Drawing.Color]::Black, 0.12)
    $rapides["session"].Text = T "Session en cours"
  } else {
    $lSeT.Text = T "Aucune session en cours"
    $lSeD.Text = T "Coche les applis à fermer, puis Démarrer. À la fin, tout est relancé."
    $bSe.Text = T "Démarrer la session"; $bSe.Icon = "play"; $bSe.Fill = $cAccent; $bSe.Fill2 = $cAccent2; $bSe.HoverFill = Hex "#7a40ee"
    $rapides["session"].Text = T "Ferme les applis en jeu"
  }
  $bSe.Invalidate()
  foreach ($sw in $swSession.Values) {
    $cd = $sw.Tag.Session; $ouv = (Procs-Candidat $cd).Count -gt 0
    foreach ($el in $sw.Parent.Controls) { if ($el -is [Windows.Forms.Label] -and $el.Top -gt (S 28)) { $el.Text = (T $cd.Desc) + "  ·  " + $(if ($ouv) { T "ouverte" } else { T "pas lancée" }) } }
    $sw.Enabled = -not $actif
  }
  $swSePlan.Enabled = (-not $actif) -and $energieConnue -and -not $portable
}
function Demarrer-Session {
  if ($script:enCours) { [void](Boite (T "Attends la fin de l'opération en cours.")); return }
  if (Session-Active) { Terminer-Session; return }
  $procs = @(); $relancer = @(); $noms = @()
  foreach ($sw in $swSession.Values) {
    if (-not $sw.Checked) { continue }
    $cd = $sw.Tag.Session; $l = Procs-Candidat $cd
    if (-not $l.Count) { continue }
    $noms += (T $cd.Nom); $procs += $l
    if ($cd.Relancer) {
      $princ = if ($cd.Principal) { $cd.Principal } else { $null }
      foreach ($p in $l) {
        if ($princ -and $p.ProcessName -ne $princ) { continue }
        $ch = $null; try { $ch = $p.Path } catch {}
        # v5.14 : on garde aussi les arguments d'origine (ex. OneDrive « /background ») pour relancer à l'identique
        $arg = ""; try { $arg = Args-Depuis "$((Get-CimInstance Win32_Process -Filter "ProcessId = $($p.Id)" -ErrorAction Stop).CommandLine)" $ch } catch {}
        if ($ch -and (Test-Path -LiteralPath $ch) -and -not @($relancer | Where-Object { $_.Chemin -eq $ch }).Count) { $relancer += [pscustomobject]@{ Chemin = $ch; Args = $arg } }
        break
      }
    }
  }
  $ancienPlan = $null
  if ($swSePlan.Checked -and $energieConnue -and -not $portable) {
    $actuel = Plan-Actif
    if ($actuel -and $actuel -ne $planHaut -and "$(& powercfg.exe /list 2>$null)" -match $planHaut) { $ancienPlan = $actuel }
  }
  if (-not $procs.Count -and -not $ancienPlan) { [void](Boite (T "Aucune des applis cochées n'est ouverte et le plan d'alimentation est déjà le bon : rien à faire.")); Maj-Session; return }
  # l'état est écrit AVANT de toucher à quoi que ce soit (reprise possible même après un plantage)
  $tempSession = "$fichierSession.$([guid]::NewGuid().ToString('N')).tmp"
  try {
    [void][IO.Directory]::CreateDirectory((Split-Path $fichierSession))
    $etat = [ordered]@{ Debut = (Get-Date -Format s); Plan = $ancienPlan; Relancer = @($relancer); Apps = @($noms) }
    [IO.File]::WriteAllText($tempSession, ($etat | ConvertTo-Json -ErrorAction Stop), (New-Object Text.UTF8Encoding $false))
    [IO.File]::Move($tempSession, $fichierSession)
  } catch { [void](Boite ((T "Session de jeu impossible") + " : $($_.Exception.Message)") "OK" "Error"); return }
  finally { if ([IO.File]::Exists($tempSession)) { Remove-Item -LiteralPath $tempSession -Force -ErrorAction SilentlyContinue } }
  if ($ancienPlan) {
    & powercfg.exe /setactive $planHaut 2>$null | Out-Null
    if ($LASTEXITCODE -ne 0) {
      Log "Session de jeu : activation du plan impossible (code $LASTEXITCODE)."
      try { Remove-Item -LiteralPath $fichierSession -Force -ErrorAction Stop } catch { Log $_.Exception.Message }
      [void](Boite (T "Impossible d'activer le plan d'alimentation de la session.") "OK" "Error")
      Maj-Session
      return
    }
  }
  $ids = @($procs | ForEach-Object { $_.Id })
  Log ((T "Session de jeu démarrée") + " : " + $(if ($noms.Count) { $noms -join ", " } else { T "aucune appli fermée" }) + $(if ($ancienPlan) { " · " + (T "plan Performances élevées") } else { "" }))
  # fermeture propre (fenêtre) puis forcée après 1,5 s, en arrière-plan
  En-Fond "session-jeu" {
    foreach ($i in $ids) { try { $p = [Diagnostics.Process]::GetProcessById($i); if ($p.MainWindowHandle -ne [IntPtr]::Zero) { [void]$p.CloseMainWindow() } } catch {} }
    Start-Sleep -Milliseconds 1500
    $n = 0
    foreach ($i in $ids) { try { $p = [Diagnostics.Process]::GetProcessById($i); if (-not $p.HasExited) { $p.Kill(); $n++ } } catch {} }
    $n
  } @{ ids = $ids } { param($r) Maj-Session }
  Maj-Session
}
# v5.14 : arguments d'une ligne de commande (sans le programme lui-même)
function Args-Depuis($ligne, $chemin) {
  $l = "$ligne".Trim(); if (-not $l) { return "" }
  if ($l.StartsWith('"')) { $i = $l.IndexOf('"', 1); if ($i -gt 0) { return $l.Substring($i + 1).Trim() }; return "" }
  if ($chemin -and $l.StartsWith("$chemin", [StringComparison]::OrdinalIgnoreCase)) { return $l.Substring("$chemin".Length).Trim() }
  $i = $l.IndexOf(' '); if ($i -gt 0) { return $l.Substring($i + 1).Trim() }
  return ""
}
# v5.14 : relance d'une appli avec les droits NORMAUX de l'utilisateur et ses arguments d'origine. C'est le bureau de
# l'Explorateur (non administrateur) qui la lance : plus de fenêtre de l'Explorateur ouverte par erreur. Si ce n'est
# pas possible : l'Explorateur avec le chemin seul (ancienne méthode), jamais en administrateur.
$codeLkShell = @'
using System;
using System.Reflection;
using System.Runtime.InteropServices;
public static class LkShell {
  [ComImport, Guid("85CB6900-4D95-11CF-960C-0080C7F4EE85"), InterfaceType(ComInterfaceType.InterfaceIsDual)]
  interface IShellWindows {
    int Count { get; }
    [return: MarshalAs(UnmanagedType.IDispatch)] object Item([MarshalAs(UnmanagedType.Struct)] object index);
    [return: MarshalAs(UnmanagedType.IUnknown)] object _NewEnum();
    void Register(); void RegisterPending(); void Revoke(); void OnNavigate(); void OnActivated();
    [return: MarshalAs(UnmanagedType.IDispatch)]
    object FindWindowSW([MarshalAs(UnmanagedType.Struct)] ref object pvarLoc, [MarshalAs(UnmanagedType.Struct)] ref object pvarLocRoot, int swClass, out int pHwnd, int swfwOptions);
  }
  [ComImport, Guid("6D5140C1-7436-11CE-8034-00AA006009FA"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IServProv {
    [return: MarshalAs(UnmanagedType.IUnknown)] object QueryService(ref Guid guidService, ref Guid riid);
  }
  [ComImport, Guid("000214E2-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IShellBrowser {
    void GetWindow(); void ContextSensitiveHelp(); void InsertMenusSB(); void SetMenuSB(); void RemoveMenusSB();
    void SetStatusTextSB(); void EnableModelessSB(); void TranslateAcceleratorSB(); void BrowseObject();
    void GetViewStateStream(); void GetControlWindow(); void SendControlMsg();
    [return: MarshalAs(UnmanagedType.Interface)] IShellView QueryActiveShellView();
  }
  [ComImport, Guid("000214E3-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IShellView {
    void GetWindow(); void ContextSensitiveHelp(); void TranslateAccelerator(); void EnableModeless(); void UIActivate();
    void Refresh(); void CreateViewWindow(); void DestroyViewWindow(); void GetCurrentInfo(); void AddPropertySheetPages();
    void SaveViewState(); void SelectItem();
    [return: MarshalAs(UnmanagedType.IDispatch)] object GetItemObject(uint uItem, ref Guid riid);
  }
  // Lance un programme avec les droits NORMAUX de l'utilisateur : c'est le bureau de l'Explorateur (non élevé) qui
  // fait le ShellExecute, avec les arguments d'origine (méthode « ShellWindows / desktop folder view »).
  public static void Lancer(string fichier, string arguments, string dossier) {
    Type t = Type.GetTypeFromCLSID(new Guid("9BA05972-F6A8-11CF-A442-00A0C90A8F39"));
    IShellWindows fenetres = (IShellWindows)Activator.CreateInstance(t);
    object loc = 0; object racine = null; int hwnd;
    object bureau = fenetres.FindWindowSW(ref loc, ref racine, 8, out hwnd, 1);
    if (bureau == null) { throw new InvalidOperationException("bureau de l'Explorateur introuvable"); }
    Guid sid = new Guid("4C96BE40-915C-11CF-99D3-00AA004AE837");
    Guid iidBrowser = typeof(IShellBrowser).GUID;
    IShellBrowser navigateur = (IShellBrowser)((IServProv)bureau).QueryService(ref sid, ref iidBrowser);
    IShellView vue = navigateur.QueryActiveShellView();
    Guid iidDispatch = new Guid("00020400-0000-0000-C000-000000000046");
    object vueDossier = vue.GetItemObject(0, ref iidDispatch);
    object appli = vueDossier.GetType().InvokeMember("Application", BindingFlags.GetProperty, null, vueDossier, null);
    appli.GetType().InvokeMember("ShellExecute", BindingFlags.InvokeMethod, null, appli,
      new object[] { fichier, arguments ?? "", dossier ?? "", "open", 1 });
  }
}
'@
function Lancer-NonEleve($chemin, $arguments) {
  $dos = Split-Path -Parent $chemin
  try {
    if (-not ("LkShell" -as [type])) { Add-Type -TypeDefinition $codeLkShell -ErrorAction Stop }
    [LkShell]::Lancer($chemin, "$arguments", $dos); return $true
  } catch { Log "Relance avec les droits normaux impossible pour $([IO.Path]::GetFileName($chemin)) ($($_.Exception.Message)) : relance par l'Explorateur, sans arguments." }
  try { [void][Diagnostics.Process]::Start((Join-Path $env:WINDIR "explorer.exe"), "`"$chemin`""); return $true } catch { return $false }
}
function Terminer-Session {
  if (@($script:fonds | Where-Object { $_.Nom -eq "session-jeu" }).Count) {
    [void](Boite (T "Attends la fin de l'opération en cours."))
    return
  }
  $e = Lire-Session
  if (-not $e -or -not $e.Debut -or ($e.Plan -and "$($e.Plan)" -notmatch '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$')) {
    [void](Boite ((T "État de la session illisible.") + "`n$fichierSession") "OK" "Error")
    return
  }
  if ($e.Plan) {
    & powercfg.exe /setactive "$($e.Plan)" 2>$null | Out-Null
    if ($LASTEXITCODE -ne 0) {
      Log "Session de jeu : restauration du plan impossible (code $LASTEXITCODE)."
      [void](Boite (T "Impossible de rétablir le plan d'alimentation. La session est conservée pour réessayer.") "OK" "Error")
      return
    }
  }
  $n = 0; $vus = @(); $echecsRelance = @()
  foreach ($r in @($e.Relancer)) {
    # ancien format (v5.7 à v5.13) : juste le chemin
    $ch = if ($r -is [string]) { $r } else { "$($r.Chemin)" }; $arg = if ($r -is [string]) { "" } else { "$($r.Args)" }
    if (-not $ch -or -not (Test-Path -LiteralPath "$ch") -or $vus -contains $ch.ToLower()) { continue }
    $vus += $ch.ToLower()
    if (@(Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension("$ch")) -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $sessionUi }).Count) { continue }
    if (Lancer-NonEleve $ch $arg) { $n++ }
    else { $echecsRelance += [IO.Path]::GetFileName($ch) }
  }
  if ($echecsRelance.Count) {
    $detail = $echecsRelance -join ", "
    Log ((T "La session est conservée pour réessayer les relances.") + " " + $detail)
    [void](Boite ((T "La session est conservée pour réessayer les relances.") + "`n" + $detail) "OK" "Warning")
    Maj-Session
    return
  }
  try { Remove-Item -LiteralPath $fichierSession -Force -ErrorAction Stop }
  catch { [void](Boite ((T "Session de jeu impossible") + " : $($_.Exception.Message)") "OK" "Error"); return }
  Log ((T "Session de jeu terminée : {0} appli(s) relancée(s)") -f $n + $(if ($e.Plan) { ", " + (T "plan d'alimentation remis") } else { "" }) + ".")
  Maj-Session
}
$bSe.Add_Click({ Demarrer-Session })

# Profils en un clic (Tableau de bord) : règlent les interrupteurs, modifiables ensuite
$profils = [ordered]@{
  gaming    = @{ Nom = "Gaming max"; On = @("debloat","telemetrie","copilot","optim:PlanEquilibre","optim:ModeAlimPerf","optim:GpuJeux","optim:OptimLecteurs","optim:ModeJeu","optim:PlanifGPU","optim:PrioriteJeux","optim:Souris","optim:TRIM","optim:NettoyageTemp","optim:Hibernation","optim:AssistantStockage","optim:JeuxFenetres","optim:VRR","optim:DelaiDemarrage","optim:EdgeArrierePlan","optim:Transparence","optim:OptimDistribution") }
  equilibre = @{ Nom = "Équilibré"; On = @("debloat","telemetrie","optim:ModeJeu","optim:PlanifGPU","optim:PrioriteJeux","optim:Souris","optim:TRIM","optim:NettoyageTemp","optim:AssistantStockage","optim:OptimDistribution","optim:JeuxFenetres","optim:VRR","optim:DelaiDemarrage","optim:EdgeArrierePlan","optim:PlanEquilibre","optim:OptimLecteurs") }
  portable  = @{ Nom = "PC portable"; On = @("debloat","telemetrie","optim:ModeJeu","optim:PlanifGPU","optim:TRIM","optim:NettoyageTemp","optim:AssistantStockage","optim:Transparence","optim:OptimDistribution","optim:JeuxFenetres","optim:EdgeArrierePlan","optim:PlanEquilibre","optim:GpuJeux","optim:OptimLecteurs") }
}
$cles = @("debloat","telemetrie","copilot") + @($optims | ForEach-Object { "optim:$($_[0])" })
$script:profilChoisi = $null
function Choisir-Profil($k) {
  if ($script:enCours) { return }
  $script:profilChoisi = $k
  $on = $profils[$k].On
  $script:silencieux = $true
  try { foreach ($sw in $toggles) { if ($cles -contains $sw.Tag.Cle -and -not $sw.Tag.Indispo) { $sw.Checked = ($on -contains $sw.Tag.Cle) } } } finally { $script:silencieux = $false }
  foreach ($kk in $pillules.Keys) { $pillules[$kk].Selected = ($kk -eq $k); $pillules[$kk].Invalidate() }
  Log "Profil « $(T $profils[$k].Nom) » sélectionné (modifiable avant d'appliquer)."
}

# ===================== LECTURES EN ARRIÈRE-PLAN (v5.1) =====================
# Les lectures lentes du système (applis au démarrage, tâches planifiées, santé des disques)
# tournent dans un runspace séparé : la fenêtre ne gèle plus. Le résultat revient sur le fil
# de l'interface via un minuteur (aucun contrôle n'est touché depuis l'arrière-plan).
$script:fonds = New-Object System.Collections.ArrayList
$tFond = New-Object Windows.Forms.Timer; $tFond.Interval = 120
$tFond.Add_Tick({
  foreach ($j in @($script:fonds)) {
    if (-not $j.H.IsCompleted) { continue }
    [void]$script:fonds.Remove($j)
    $res = $null
    try { $res = $j.PS.EndInvoke($j.H); if ($res.Count -eq 1) { $res = $res[0] } elseif ($res.Count -eq 0) { $res = $null } } catch { Log ((T "Lecture en arrière-plan impossible") + " ($($j.Nom)) : $($_.Exception.InnerException.Message)$($_.Exception.Message)") }
    try { $j.PS.Runspace.Close(); $j.PS.Dispose() } catch {}
    try { & $j.Fin $res } catch { Log ((T "Erreur d'affichage") + " ($($j.Nom)) : $($_.Exception.Message)") }
  }
  if (-not $script:fonds.Count) { $tFond.Stop() }
})
function En-Fond($nom, $code, $vars, $fin) {
  try {
    $rs = [runspacefactory]::CreateRunspace(); $rs.ApartmentState = "STA"; $rs.Open()
    foreach ($k in $vars.Keys) { $rs.SessionStateProxy.SetVariable($k, $vars[$k]) }
    $pw = [powershell]::Create(); $pw.Runspace = $rs; [void]$pw.AddScript($code)
    [void]$script:fonds.Add(@{ Nom = $nom; PS = $pw; H = $pw.BeginInvoke(); Fin = $fin }); $tFond.Start()
  } catch {
    Log ((T "Lecture en arrière-plan impossible") + " ($nom) : $($_.Exception.Message)")
    try { & $fin $null } catch {}
  }
}
# Petit message « lecture en cours » au début d'une page
# v5.5 : contenu des VÉRIFICATIONS (page Performance), lu au 1er affichage de la page
function Verif-Texte($cle, $texte, $couleur = $null) {
  $o = $script:verifs[$cle]; if (-not $o) { return }
  $o.Desc.Text = (T $texte); $o.Desc.ForeColor = if ($couleur) { $couleur } else { $cGris }
}
function Lancer-Verifs {
  $fr = [LkNative]::Frequences()
  if ($fr[0] -le 1) { Verif-Texte "ecran" "Fréquence impossible à lire sur ce PC." }
  elseif ($fr[1] -gt $fr[0]) { Verif-Texte "ecran" ((T "Réglée à {0} Hz alors que l'écran accepte {1} Hz : à changer.") -f $fr[0], $fr[1]) $cOrange }
  else { Verif-Texte "ecran" ((T "Réglée à {0} Hz, le maximum proposé (rien à faire).") -f $fr[0]) $cVert }
  if ([LkNative]::SystemAnimations()) { Verif-Texte "anim" "Activés. Les couper rend Windows plus vif sur un PC lent." }
  else { Verif-Texte "anim" "Coupés (l'appli n'anime rien non plus)." }
  $exeAmd = Test-Path (Join-Path $env:ProgramFiles "AMD\CNext\CNext\RadeonSoftware.exe")
  if ($exeAmd) { $script:verifs["antilag"].Bouton.Text = (T "Ouvrir Adrenalin") }
  En-Fond "gpu-rebar" {
    $vc = @(Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue | Where-Object { "$($_.PNPDeviceID)" -match 'VEN_(1002|10DE|8086)' })
    $vc = @($vc | Sort-Object { if ("$($_.PNPDeviceID)" -match 'VEN_8086') { 1 } else { 0 } })
    if (-not $vc.Count) { return @{ Gpu = ""; Amd = $false; Max = -1 } }
    $g = $vc[0]; $max = -1
    try {
      $pe = Get-CimInstance Win32_PnPEntity -Filter ("DeviceID='" + ("$($g.PNPDeviceID)" -replace '\\', '\\') + "'") -ErrorAction Stop
      foreach ($m in @(Get-CimAssociatedInstance -InputObject $pe -ResultClassName Win32_DeviceMemoryAddress -ErrorAction Stop)) {
        $t = [int64]$m.EndingAddress - [int64]$m.StartingAddress + 1; if ($t -gt $max) { $max = $t }
      }
    } catch { $max = -1 }
    return @{ Gpu = "$($g.Name)"; Amd = ("$($g.PNPDeviceID)" -match 'VEN_1002'); Integre = ("$($g.PNPDeviceID)" -match 'VEN_8086'); Max = $max }
  } @{} {
    param($r)
    if (-not $r -or -not $r.Gpu) {
      Verif-Texte "rebar" "Pas de carte graphique AMD ou NVIDIA détectée : sans objet."
      Verif-Texte "antilag" "Carte graphique AMD non détectée : sans objet."
      return
    }
    if ($r.Integre) { Verif-Texte "rebar" "Seule une puce graphique intégrée est détectée : sans objet." }
    elseif ($r.Max -ge 1GB) { Verif-Texte "rebar" ((T "Activé : la carte voit toute sa mémoire ({0} Go).") -f [math]::Round($r.Max / 1GB)) $cVert }
    elseif ($r.Max -gt 0 -and $r.Max -le 256MB) { Verif-Texte "rebar" "Probablement désactivé : active Above 4G Decoding et Re-Size BAR dans le BIOS." $cOrange }
    else { Verif-Texte "rebar" "Impossible à vérifier sur ce PC (Adrenalin l'indique dans Système)." }
    if ($r.Amd) { Verif-Texte "antilag" "Moins de latence souris : Adrenalin > Jeux > Graphismes > Radeon Anti-Lag." }
    else { Verif-Texte "antilag" "Carte graphique AMD non détectée : sans objet." }
    Log ((T "Vérifications : carte graphique") + " $($r.Gpu), BAR max $(if ($r.Max -gt 0) { [math]::Round($r.Max / 1MB) } else { '?' }) Mo.")
  }
}
function Chargement($pg, $texte) {
  Vider $pg
  $l = Lbl $pg $texte 4 6 700 22 (Police 13 "Bold") $cGris $cFond
  $pb = New-Object LkBar; $pb.Location = Pt 4 36; $pb.Size = Sz 300 4; $pb.Track = $cPiste; $pb.Fill = $cAccent; $pg.Controls.Add($pb); $pb.Busy = $true
  return $l
}

# ===================== SYSTÈME > DÉMARRAGE =====================
# Applis lancées avec Windows : clés Run (HKCU / HKLM / 32 bits) et dossiers Démarrage.
# Activer / désactiver se fait comme le Gestionnaire des tâches (StartupApproved : 02 = actif, 03 = désactivé),
# donc réversible à tout moment. Les logiciels de sécurité ne sont jamais modifiables.
$appr = "Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved"
$sourcesDemarrage = @(
  @{ Type = "Run"; Cle = "HKCU\Software\Microsoft\Windows\CurrentVersion\Run"; App = "HKCU\$appr\Run"; Ou = "Utilisateur" },
  @{ Type = "Run"; Cle = "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Run"; App = "HKLM\$appr\Run"; Ou = "Tous les utilisateurs" },
  @{ Type = "Run"; Cle = "HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run"; App = "HKLM\$appr\Run32"; Ou = "Tous les utilisateurs (32 bits)" },
  @{ Type = "Dossier"; Cle = [Environment]::GetFolderPath("Startup"); App = "HKCU\$appr\StartupFolder"; Ou = "Dossier Démarrage" },
  @{ Type = "Dossier"; Cle = [Environment]::GetFolderPath("CommonStartup"); App = "HKLM\$appr\StartupFolder"; Ou = "Dossier Démarrage (tous)" }
)
$regexSecurite = 'SecurityHealth|Windows Defender|MsMpEng|MSASCui|WindowsDefender|avast|\bavg|kaspersky|bitdefender|norton|mcafee|\beset\b|egui|malwarebytes|sophos|trend ?micro|avira|webroot|panda|f-secure|comodo'
$regexLourd = 'steam|discord|epic|onedrive|teams|spotify|adobe|creative ?cloud|origin|eadesktop|ea app|battle\.net|ubisoft|riot|skype|dropbox|googledrive|icloud|nvidia|razer|corsair|g ?hub|lghub|armoury|opera|msedge|chrome|brave'
function Exe-Depuis {
  param($cmd)
  $c = [Environment]::ExpandEnvironmentVariables("$cmd").Trim()
  if ($c -match '^"([^"]+)"') { return $matches[1] }
  if ($c -match '^(.+?\.exe)\b') { return $matches[1] }
  return ($c -split ' ')[0]
}
function Lire-Demarrage {
  $liste = @()
  foreach ($src in $sourcesDemarrage) {
    $elems = @()
    if ($src.Type -eq "Run") {
      $k = Ouvrir-Cle $src.Cle $false $false
      if ($k) { try { foreach ($n in $k.GetValueNames()) { if ($n) { $elems += @{ Nom = $n; Cmd = "$($k.GetValue($n))" } } } } finally { $k.Close() } }
    } elseif ($src.Cle -and (Test-Path $src.Cle)) {
      foreach ($fi in Get-ChildItem $src.Cle -File | Where-Object { $_.Name -ne "desktop.ini" }) {
        $cible = $fi.FullName
        if ($fi.Extension -eq ".lnk") { try { $cible = (New-Object -ComObject WScript.Shell).CreateShortcut($fi.FullName).TargetPath } catch {} }
        $elems += @{ Nom = $fi.Name; Cmd = $cible }
      }
    }
    foreach ($e in $elems) {
      $exe = Exe-Depuis $e.Cmd
      $editeur = ""; $taille = 0
      if ($exe -and (Test-Path $exe)) { $vi = (Get-Item $exe).VersionInfo; $editeur = "$($vi.CompanyName)".Trim(); $taille = (Get-Item $exe).Length }
      $etat = Lire-ValeurReg "$($src.App)|$($e.Nom)"
      $actif = $true
      if ($etat.Existe -and $etat.Type -eq "Binary") { $b = [Convert]::FromBase64String($etat.Valeur); if ($b.Length -and ($b[0] -band 1)) { $actif = $false } }
      $txt = "$($e.Nom) $($e.Cmd) $editeur"
      $impact = if ($txt -match $regexLourd) { "élevé" } elseif ($taille -gt 20MB) { "moyen" } else { "faible" }
      $liste += [pscustomobject]@{ Nom = $e.Nom; Cmd = $e.Cmd; Editeur = $editeur; Ou = $src.Ou; App = $src.App; Actif = $actif; Impact = $impact; Protege = ($txt -match $regexSecurite) }
    }
  }
  return $liste
}
function Basculer-Demarrage($el, [bool]$actif) {
  $id = "$($el.App)|$($el.Nom)"
  try { [void](Retenir-Registre @($id)) }   # original gardé pour « Tout annuler »
  catch {
    Signaler-EchecSauvegarde "Démarrage « $($el.Nom) »" $_.Exception.Message
    return $false
  }
  $b = New-Object byte[] 12
  if ($actif) { $b[0] = 2 } else { $b[0] = 3; [BitConverter]::GetBytes([DateTime]::Now.ToFileTime()).CopyTo($b, 4) }
  Ecrire-ValeurReg $id ([pscustomobject]@{ Existe = $true; Type = "Binary"; Valeur = [Convert]::ToBase64String($b) })
  Log "Démarrage : « $($el.Nom) » $(if ($actif) { 'activé' } else { 'désactivé' })."
  return $true
}
# Code exécuté en arrière-plan : liste des applis au démarrage + tâches planifiées tierces
$codeDemarrage = @"
. "`$cheminSauvegarde"
function Exe-Depuis {
$(${function:Exe-Depuis})
}
function Lire-Demarrage {
$(${function:Lire-Demarrage})
}
`$liste = @(Lire-Demarrage)
`$taches = @()
if (`$avecTaches) { try { `$taches = @(Get-ScheduledTask -ErrorAction Stop | Where-Object { `$_.TaskPath -notlike "\Microsoft\*" -and `$_.State -ne "Disabled" -and @(`$_.Triggers | Where-Object { `$_.CimClass.CimClassName -match "Logon|Boot" }).Count } | ForEach-Object { "`$(`$_.TaskName)  (`$(`$_.TaskPath.Trim('\')))" }) } catch {} }
@{ Liste = `$liste; Taches = `$taches }
"@
function Vars-Demarrage([bool]$taches) { @{ cheminSauvegarde = (Join-Path $dir "Sauvegarde-Reglages.ps1"); sourcesDemarrage = $sourcesDemarrage; regexSecurite = $regexSecurite; regexLourd = $regexLourd; avecTaches = $taches } }
function Construire-Demarrage {
  if ($script:lectureDem) { return }
  $script:lectureDem = $true
  [void](Chargement $pDem (T "Lecture des applis lancées avec Windows..."))
  En-Fond "demarrage" $codeDemarrage (Vars-Demarrage $true) { param($r) $script:lectureDem = $false; Remplir-Demarrage $r }
}
function Remplir-Demarrage($r) {
  $pg = $pDem; Geler $pages["demarrage"].Panel $true
  try { Remplir-Demarrage2 $r } finally { Geler $pages["demarrage"].Panel $false }
}
function Remplir-Demarrage2($r) {
  $pg = $pDem; Vider $pg
  if (-not $r) { [void](Lbl $pg "La liste des applis au démarrage n'a pas pu être lue (voir le Journal)." 2 0 800 20 (Police 13) $cOrange $cFond); $pages["demarrage"].Construite = $false; return }
  # v5.7 : triées par impact (élevé d'abord), badge d'impact, résumé en haut
  $rang = @{ "élevé" = 0; "moyen" = 1; "faible" = 2 }
  $script:demarrage = @($r.Liste | Sort-Object @{ e = { if ($_.Protege) { 3 } elseif ($rang.ContainsKey("$($_.Impact)")) { $rang["$($_.Impact)"] } else { 2 } } }, @{ e = { -not $_.Actif } }, @{ e = { "$($_.Nom)" } })
  $y = 0
  if (-not $script:demarrage.Count) { [void](Lbl $pg "Aucune appli au démarrage trouvée." 2 0 600 20 (Police 13) $cGris $cFond); $y = 30 }
  else {
    $nAct = @($script:demarrage | Where-Object { $_.Actif }).Count
    $nHaut = @($script:demarrage | Where-Object { $_.Actif -and -not $_.Protege -and "$($_.Impact)" -eq "élevé" }).Count
    $cR = New-Object LkCard; $cR.Fill = $cCarte; $cR.Radius = S 12; $cR.Location = Pt 0 0; $cR.Size = Sz 920 56
    [void](Icone $cR $(if ($nHaut) { "zap" } else { "check-circle" }) 14 12 32 32 18 $(if ($nHaut) { $cOrange } else { $cVert }) $cCarte)
    [void](Lbl $cR ((T "{0} applis au démarrage, {1} actives.") -f $script:demarrage.Count, $nAct) 56 8 840 20 (Police 13.5 "Bold") $cBlanc $cCarte)
    $txtR = if ($nHaut) { (T "{0} à fort impact encore active(s) : désactive celles dont tu n'as pas besoin dès l'allumage.") -f $nHaut } else { T "Aucune appli à fort impact active : ton démarrage est propre." }
    [void](Lbl $cR $txtR 56 29 840 18 (Police 12) $cGris $cCarte)
    $pg.Controls.Add($cR); $y = 68
  }
  foreach ($el in $script:demarrage) {
    $bImp = switch ("$($el.Impact)") { "élevé" { "hi" } "moyen" { "mo" } default { "lo" } }
    $desc = "$(if ($el.Editeur) { $el.Editeur } else { T 'Éditeur inconnu' }) · $(T $el.Ou)"
    if ($el.Protege) {
      # v5.6 : état RÉEL affiché (avant : toujours « actif »), mais jamais modifiable
      $sw = Ligne $pg $y $el.Nom ("$desc · " + (T "Logiciel de sécurité : non modifiable")) $el.Actif $cVert "demarrage" -Hors
      $sw.Enabled = $false
    } else {
      $sw = Ligne $pg $y $el.Nom $desc $el.Actif $null "demarrage" -Hors -Badge $bImp
      $sw.Tag.Element = $el
      $sw.Add_CheckedChanged({
        if ($script:silencieux) { return }
        if (-not (Basculer-Demarrage $this.Tag.Element $this.Checked)) {
          $script:silencieux = $true
          try { $this.Checked = -not $this.Checked } finally { $script:silencieux = $false }
        }
      })
    }
    $y += 84
  }
  # Tâches planifiées lancées à l'ouverture de session / au démarrage (information seulement)
  $taches = @($r.Taches)
  Section $pg $y "TÂCHES PLANIFIÉES AU DÉMARRAGE (POUR LES DÉSACTIVER : SYSTÈME › RÉPARER)"; $y += 28
  $c = New-Object LkCard; $c.Fill = $cCarte; $c.Radius = S 12; $c.Location = Pt 0 $y
  $txt = if ($taches.Count) { ($taches | Select-Object -First 12) -join "`n" } else { T "Aucune tâche planifiée tierce au démarrage." }
  $n = [math]::Max(1, [math]::Min(12, $taches.Count))
  $c.Size = Sz 920 (24 + 19 * $n)
  [void](Lbl $c $txt 18 12 890 (19 * $n) (Police 12) $cGris $cCarte)
  $pg.Controls.Add($c)
  $pages["demarrage"].Panel.Recalc()
  Log ((T "Démarrage : {0} appli(s) trouvée(s).") -f $script:demarrage.Count)
}
$pDem = NouvellePage "demarrage" "Démarrage" "Appliqué tout de suite, comme le Gestionnaire des tâches. Annulable avec « Tout annuler »." -Defile -Construire { Construire-Demarrage }

# ===================== SYSTÈME > ESPACE DISQUE (v5.7, lecture seule) =====================
# Mesure ce qui prend de la place (dossiers perso, temporaires, corbeille, jeux Steam, fichiers système,
# AppData). Lecture en arrière-plan, chaque mesure a un temps maximum. RIEN n'est supprimé ni déplacé.
$codeEspace = {
  $l = New-Object System.Collections.ArrayList
  $rapide = [bool]("LkDisk" -as [type])
  function Mesure($p, $ms) {
    if ($rapide) { $ok = $false; $s = [LkDisk]::Size($p, $ms, [ref]$ok); return @([int64]$s, [bool]$ok) }
    $s = (Get-ChildItem -LiteralPath $p -Recurse -File -Force -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
    return @([int64]$s, $true)
  }
  function Ajout($cat, $nom, $ch, $ms, [switch]$Fichier) {
    if (-not $ch -or -not (Test-Path -LiteralPath $ch)) { return }
    if ($Fichier) { try { $s = (Get-Item -LiteralPath $ch -Force -ErrorAction Stop).Length; [void]$l.Add(@{ Cat = $cat; Nom = $nom; Chemin = $ch; Taille = [int64]$s; Complet = $true; Fichier = $true }) } catch {}; return }
    $m = Mesure $ch $ms
    [void]$l.Add(@{ Cat = $cat; Nom = $nom; Chemin = $ch; Taille = $m[0]; Complet = $m[1]; Fichier = $false })
  }
  $tel = $null; try { $tel = (Get-ItemProperty "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Shell Folders" -ErrorAction Stop)."{374DE290-123F-4565-9164-39C4925E467B}" } catch {}
  if (-not $tel) { $tel = Join-Path $env:USERPROFILE "Downloads" }
  Ajout "perso" "Téléchargements" $tel 8000
  Ajout "perso" "Bureau" ([Environment]::GetFolderPath("Desktop")) 6000
  Ajout "perso" "Documents" ([Environment]::GetFolderPath("MyDocuments")) 8000
  Ajout "perso" "Vidéos" ([Environment]::GetFolderPath("MyVideos")) 6000
  Ajout "perso" "Images" ([Environment]::GetFolderPath("MyPictures")) 6000
  Ajout "perso" "Musique" ([Environment]::GetFolderPath("MyMusic")) 4000
  $localTemp = [Environment]::GetFolderPath('LocalApplicationData')
  $winTemp = [Environment]::GetFolderPath('Windows')
  if ($localTemp) { Ajout "temp" "Fichiers temporaires (utilisateur)" (Join-Path $localTemp 'Temp') 6000 }
  if ($winTemp) { Ajout "temp" "Fichiers temporaires (Windows)" (Join-Path $winTemp 'Temp') 6000 }
  Ajout "temp" "Corbeille" (Join-Path $env:SystemDrive '$Recycle.Bin') 6000
  # Steam : bibliothèques lues dans libraryfolders.vdf, plus gros jeux de chaque bibliothèque
  $steam = $null; try { $steam = "$((Get-ItemProperty "HKCU:\Software\Valve\Steam" -ErrorAction Stop).SteamPath)" -replace '/', '\' } catch {}
  $biblis = @()
  if ($steam -and (Test-Path -LiteralPath $steam)) {
    $biblis += $steam
    $vdf = Join-Path $steam "steamapps\libraryfolders.vdf"
    if (Test-Path -LiteralPath $vdf) { foreach ($m in [regex]::Matches((Get-Content -LiteralPath $vdf -Raw), '"path"\s+"([^"]+)"')) { $biblis += ($m.Groups[1].Value -replace '\\\\', '\') } }
  }
  $vus = @{}
  foreach ($b in $biblis) {
    $com = Join-Path $b "steamapps\common"; $k = $com.ToLower().TrimEnd('\')
    if ($vus[$k] -or -not (Test-Path -LiteralPath $com)) { continue }; $vus[$k] = $true
    if ($rapide) {
      foreach ($ln in [LkDisk]::Top($com, 8, 20000)) { $pp = "$ln".Split('|'); if ($pp.Count -ge 3) { [void]$l.Add(@{ Cat = "steam"; Nom = [IO.Path]::GetFileName($pp[0]); Chemin = $pp[0]; Taille = [int64]$pp[1]; Complet = ($pp[2] -eq "1"); Fichier = $false }) } }
    } else { foreach ($d in @(Get-ChildItem -LiteralPath $com -Directory -ErrorAction SilentlyContinue | Select-Object -First 30)) { Ajout "steam" $d.Name $d.FullName 3000 } }
  }
  foreach ($fs in "hiberfil.sys", "pagefile.sys", "swapfile.sys") { Ajout "systeme" $fs (Join-Path ($env:SystemDrive + "\") $fs) 0 -Fichier }
  if ($rapide) {
    foreach ($ln in [LkDisk]::Top($env:LOCALAPPDATA, 6, 15000)) { $pp = "$ln".Split('|'); if ($pp.Count -ge 3) { [void]$l.Add(@{ Cat = "appdata"; Nom = "AppData\Local\" + [IO.Path]::GetFileName($pp[0]); Chemin = $pp[0]; Taille = [int64]$pp[1]; Complet = ($pp[2] -eq "1"); Fichier = $false }) } }
  }
  ,$l.ToArray()
}
function Taille-Txt([double]$o) {
  if ($o -ge 1GB) { return ("{0:N1} " -f ($o / 1GB)) + $uGo }
  if ($o -ge 1MB) { return ("{0:N0} " -f ($o / 1MB)) + (T "Mo") }
  return ("{0:N0} " -f ($o / 1KB)) + (T "Ko")
}
function Construire-Espace {
  if ($script:lectureEsp) { return }
  $script:lectureEsp = $true
  [void](Chargement $pEsp (T "Mesure de l'espace utilisé (jusqu'à une minute sur un gros disque)..."))
  En-Fond "espace" $codeEspace @{} { param($r) $script:lectureEsp = $false; Geler $pages["espace"].Panel $true; try { Remplir-Espace $r } finally { Geler $pages["espace"].Panel $false } }
}
function Remplir-Espace($r) {
  $pg = $pEsp; Vider $pg
  $liste = @($r | Where-Object { $_ -and $_.Taille -ge 0 })
  # résumé des disques
  $y = 0
  $dsk = @([IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq "Fixed" -and $_.IsReady })
  $cD = New-Object LkCard; $cD.Fill = $cCarte; $cD.Radius = S 12; $cD.Location = Pt 0 0; $cD.Size = Sz 920 (24 + 30 * [math]::Max(1, $dsk.Count))
  $yd = 12
  foreach ($d in $dsk) {
    $pc = [int](100 - 100 * $d.AvailableFreeSpace / [math]::Max([long]1, $d.TotalSize))
    [void](Icone $cD "drive" 14 $yd 22 22 16 $cAccentClair $cCarte)
    [void](Lbl $cD ("$($d.Name.TrimEnd('\')) " + $(if ($d.VolumeLabel) { $d.VolumeLabel } else { "" })) 44 ($yd + 2) 220 18 (Police 12.5 "Bold") $cBlanc $cCarte)
    $bD = New-Object LkBar; $bD.Location = Pt 270 ($yd + 9); $bD.Size = Sz 400 5; $bD.Fill = $(if ($pc -ge 90) { $cOrange } else { $cAccent }); $bD.Fill2 = $(if ($pc -ge 90) { [Drawing.Color]::Empty } else { $cCyan }); $bD.Track = $cPiste; $bD.Value = $pc; $cD.Controls.Add($bD)
    $lT = Lbl $cD ((Taille-Txt $d.AvailableFreeSpace) + " " + (T "libres sur") + " " + (Taille-Txt $d.TotalSize)) 690 ($yd + 2) 212 18 (Police 12) $cGris $cCarte; $lT.TextAlign = "TopRight"
    $yd += 30
  }
  $pg.Controls.Add($cD); $y = $cD.Height / $sc + 12
  $bRe = Bouton $pg "Mesurer à nouveau" 0 $y 200 36; $bRe.Icon = "refresh"
  $bRe.Add_Click({ $pages["espace"].Construite = $true; Construire-Espace })
  [void](Lbl $pg "Clique sur une ligne pour ouvrir le dossier. Pour faire de la place : Nettoyage > fichiers temporaires, ou désinstalle les jeux que tu n'utilises plus." 216 ($y + 1) 700 34 (Police 11.5) $cGris $cFond)
  $y += 52
  if (-not $liste.Count) { [void](Lbl $pg "Mesure impossible (voir le Journal)." 2 $y 600 20 (Police 13) $cOrange $cFond); $pages["espace"].Panel.Recalc(); return }
  # v5.15 : les éléments sont des tables (@{}) : Measure-Object ne voyait pas « Taille » (max = 1 -> barres pleines, puis dépassement)
  $max = 0.0; foreach ($e in $liste) { if ([double]$e.Taille -gt $max) { $max = [double]$e.Taille } }; if ($max -le 0) { $max = 1.0 }
  $cats = [ordered]@{ perso = "DOSSIERS PERSONNELS"; steam = "JEUX STEAM (PLUS GROS)"; temp = "TEMPORAIRES ET CORBEILLE"; appdata = "APPDATA (PLUS GROS DOSSIERS)"; systeme = "FICHIERS SYSTÈME (GÉRÉS PAR WINDOWS, NE PAS SUPPRIMER)" }
  $total = 0
  foreach ($k in $cats.Keys) {
    $els = @($liste | Where-Object { $_.Cat -eq $k -and $_.Taille -gt 0 } | Sort-Object { -$_.Taille })
    if (-not $els.Count) { continue }
    Section $pg $y $cats[$k]; $y += 32
    foreach ($el in $els) {
      $c = New-Object LkCard; $c.Fill = $cCarte; $c.HoverFill = $cCarteSurvol; $c.Radius = S 12; $c.Location = Pt 0 $y; $c.Size = Sz 920 56; $c.Cursor = "Hand"
      $t1 = Lbl $c (T $el.Nom) 18 9 560 20 (Police 13.5 "Bold") $cBlanc $cCarte; $t1.AutoEllipsis = $true
      $t2 = Lbl $c $el.Chemin 18 31 560 18 (Police 11.5) $cGris $cCarte; $t2.AutoEllipsis = $true
      $t3 = Lbl $c ((Taille-Txt $el.Taille) + $(if (-not $el.Complet) { " +" } else { "" })) 620 8 282 22 (Police 14 "Bold") $cBlanc $cCarte; $t3.TextAlign = "TopRight"
      $bb = New-Object LkBar; $bb.Location = Pt 642 38; $bb.Size = Sz 260 5; $bb.Fill = $cAccent; $bb.Fill2 = $cCyan; $bb.Track = $cPiste; $bb.Value = [int][math]::Min(100.0, [math]::Max(1.0, 100.0 * $el.Taille / $max)); $c.Controls.Add($bb)
      $aide = $el.Chemin + $(if (-not $el.Complet) { "`n" + (T "Mesure arrêtée avant la fin (dossier énorme ou protégé) : la taille réelle est plus grande.") } else { "" })
      foreach ($x in $c, $t1, $t2, $t3, $bb) {
        $x.Cursor = "Hand"; $x.Tag = $el; $tip.SetToolTip($x, $aide); Survol-Carte $x
        $x.Add_Click({ $e = $this.Tag; if ($e.Fichier) { try { [void][Diagnostics.Process]::Start((Join-Path $env:WINDIR "explorer.exe"), "/select,`"$($e.Chemin)`"") } catch {} } else { Ouvrir-Dossier $e.Chemin } })
      }
      $pg.Controls.Add($c); $y += 64; $total++
    }
    $y += 8
  }
  $pages["espace"].Panel.Recalc()
  Log ((T "Espace disque : {0} élément(s) mesuré(s).") -f $total)
}
$pEsp = NouvellePage "espace" "Espace disque" "Ce qui prend de la place sur tes disques. Lecture seule : rien n'est supprimé ni déplacé." -Defile -Construire { Construire-Espace }

# ===================== SYSTÈME > RÉSEAU =====================
$dnsChoix = [ordered]@{
  auto       = @{ Nom = "Automatique (FAI)"; Srv = @() }
  cloudflare = @{ Nom = "Cloudflare"; Srv = @("1.1.1.1", "1.0.0.1", "2606:4700:4700::1111", "2606:4700:4700::1001") }
  google     = @{ Nom = "Google"; Srv = @("8.8.8.8", "8.8.4.4", "2001:4860:4860::8888", "2001:4860:4860::8844") }
  quad9      = @{ Nom = "Quad9"; Srv = @("9.9.9.9", "149.112.112.112", "2620:fe::fe", "2620:fe::9") }
}
# Cartes réseau connectées : physiques d'abord ; sinon (cartes virtuelles de VM, certains pilotes)
# les cartes matérielles connectées, en écartant VPN, Hyper-V, VirtualBox, VMware, Bluetooth...
function Cartes-Actives {
  $exclues = 'Hyper-V|VirtualBox|VMware Virtual|TAP-|Wintun|WireGuard|Tailscale|ZeroTier|OpenVPN|Loopback|Bluetooth|Teredo|Npcap|vEthernet'
  $l = @(Get-NetAdapter -Physical | Where-Object { $_.Status -eq "Up" })
  if (-not $l.Count) { $l = @(Get-NetAdapter | Where-Object { $_.Status -eq "Up" -and $_.HardwareInterface -and "$($_.InterfaceDescription) $($_.Name)" -notmatch $exclues }) }
  return $l
}
function Texte-DnsActuel {
  $l = @()
  foreach ($a in Cartes-Actives) {
    $srv = @(Get-DnsClientServerAddress -InterfaceIndex $a.ifIndex | ForEach-Object { $_.ServerAddresses }) | Where-Object { $_ -and $_ -notmatch '^fec0:' }
    $manuel = "$(Dns-Manuel $a.InterfaceGuid 'ipv4')$(Dns-Manuel $a.InterfaceGuid 'ipv6')".Trim()   # v5.14 : clé {guid}
    $l += "$($a.Name) : $(if ($srv) { ($srv | Select-Object -First 4) -join ', ' } else { '-' })  ($(if ($manuel) { T 'manuel' } else { T 'automatique' }))"
  }
  if (-not $l.Count) { return (T "Aucune carte réseau physique connectée.") }
  return ($l -join "`n")
}
$pR = NouvellePage "reseau" "Réseau" "DNS, cache DNS et bande passante des mises à jour Windows." -Defile
$cDns = New-Object LkCard; $cDns.Fill = $cCarte; $cDns.Radius = S 12; $cDns.Location = Pt 0 0; $cDns.Size = Sz 936 96
[void](Lbl $cDns "DNS ACTUEL" 18 12 300 16 (Police 10.5 "Bold") $cAccentClair $cCarte)
$lDns = Lbl $cDns "" 18 34 900 56 (Police 13 "Bold") $cBlanc $cCarte
$pR.Controls.Add($cDns)
$script:dnsSel = "cloudflare"; $boutonsDns = @{}; $xd = 0
foreach ($k in $dnsChoix.Keys) {
  $b = New-Object LkButton; $b.Font = Police 13 "Bold"; $b.Radius = S 10; $b.Location = Pt $xd 110; $b.Size = Sz 172 42
  $b.Text = (T $dnsChoix[$k].Nom); $b.Tag = $k; $b.Add_Click({ Choisir-Dns $this.Tag })
  $pR.Controls.Add($b); $boutonsDns[$k] = $b; $xd += 184
}
$lDnsDet = Lbl $pR "" 2 162 900 20 (Police 12) $cGris $cFond
function Choisir-Dns($k) {
  $script:dnsSel = $k
  foreach ($kk in $boutonsDns.Keys) {
    $b = $boutonsDns[$kk]
    if ($kk -eq $k) { $b.Fill = $cAccent; $b.Fill2 = $cAccent2; $b.HoverFill = Hex "#7a40ee"; $b.ForeColor = [Drawing.Color]::White } else { $b.Fill = $cCarte; $b.Fill2 = [Drawing.Color]::Empty; $b.HoverFill = $cCarteSurvol; $b.ForeColor = $cBlanc }
    $b.Invalidate()
  }
  $lDnsDet.Text = if ($dnsChoix[$k].Srv.Count) { (T "Serveurs") + " : " + ($dnsChoix[$k].Srv -join "  ·  ") } else { T "Les serveurs DNS donnés par ta box / ton fournisseur d'accès (réglage d'origine de Windows)." }
}
$bDnsAppl = New-Object LkButton; $bDnsAppl.Text = (T "Appliquer ce DNS"); $bDnsAppl.Font = Police 13 "Bold"; $bDnsAppl.Radius = S 10
$bDnsAppl.Location = Pt 0 196; $bDnsAppl.Size = Sz 220 42; $bDnsAppl.Fill = $cAccent; $bDnsAppl.Fill2 = $cAccent2; $bDnsAppl.HoverFill = Hex "#7a40ee"
$bDnsCache = New-Object LkButton; $bDnsCache.Text = (T "Vider le cache DNS"); $bDnsCache.Font = Police 13 "Bold"; $bDnsCache.Radius = S 10
$bDnsCache.Location = Pt 232 196; $bDnsCache.Size = Sz 220 42; $bDnsCache.Fill = $cCarte; $bDnsCache.HoverFill = $cCarteSurvol; $bDnsCache.ForeColor = $cBlanc
$pR.Controls.Add($bDnsAppl); $pR.Controls.Add($bDnsCache)
[void](Lbl $pR "Les DNS d'origine sont sauvegardés : « Tout annuler » (Système) les remet. IPv4 et IPv6, cartes réseau physiques connectées." 2 252 900 40 (Police 12) $cGris $cFond)
$gR = Grille $pR; $gR.Y = 292
Placer-Optims "reseau" $gR
function Appliquer-Dns($k) {
  $cartes = @(Cartes-Actives)   # v5.15 : @() : avec UNE seule carte, .Count n'existe pas sur l'objet CIM (Windows PowerShell 5.1) -> « aucune carte »
  if (-not $cartes.Count) { [void](Boite (T "Aucune carte réseau physique connectée.")); return $false }
  try { Retenir-Dns $cartes }
  catch {
    Signaler-EchecSauvegarde "DNS" $_.Exception.Message
    return $false
  }
  $srv = $dnsChoix[$k].Srv; $ok = 0
  foreach ($a in $cartes) {
    try {
      if ($srv.Count) { Set-DnsClientServerAddress -InterfaceIndex $a.ifIndex -ServerAddresses $srv -ErrorAction Stop }
      else { Set-DnsClientServerAddress -InterfaceIndex $a.ifIndex -ResetServerAddresses -ErrorAction Stop }
      $ok++
    } catch { Log "DNS : échec sur $($a.Name) : $($_.Exception.Message)" }
  }
  Clear-DnsClientCache
  Log "DNS « $(T $dnsChoix[$k].Nom) » appliqué sur $ok carte(s) réseau."
  Maj-DnsActuel
  return ($ok -gt 0)
}
$bDnsAppl.Add_Click({ [void](Appliquer-Dns $script:dnsSel) })
$bDnsCache.Add_Click({ Clear-DnsClientCache; & ipconfig.exe /flushdns | Out-Null; Log "Cache DNS vidé."; [void](Boite (T "Cache DNS vidé.")) })
# v5.1 : la 1re lecture des cartes réseau peut prendre 30 s (module NetTCPIP) : elle se fait en arrière-plan
# v5.14 : « manuel / automatique » lu avec Dns-Manuel (clé {guid} avec accolades), comme pour « Tout annuler »
$codeDns = [scriptblock]::Create("function Cartes-Actives {`n" + ${function:Cartes-Actives}.ToString() + "`n}`nfunction Ouvrir-Cle {`n" + ${function:Ouvrir-Cle}.ToString() + "`n}`nfunction Dns-Manuel {`n" + ${function:Dns-Manuel}.ToString() + "`n}`n" + {
  $l = @()
  foreach ($a in Cartes-Actives) {
    $srv = @(Get-DnsClientServerAddress -InterfaceIndex $a.ifIndex | ForEach-Object { $_.ServerAddresses }) | Where-Object { $_ -and $_ -notmatch '^fec0:' }
    $manuel = "$(Dns-Manuel $a.InterfaceGuid 'ipv4')$(Dns-Manuel $a.InterfaceGuid 'ipv6')".Trim()
    $l += [pscustomobject]@{ Nom = "$($a.Name)"; Srv = (@($srv | Select-Object -First 4) -join ', '); Manuel = [bool]$manuel }
  }
  , $l
}.ToString())
function Maj-DnsActuel {
  if ($script:lectureDns) { return }
  $script:lectureDns = $true; $lDns.Text = (T "Lecture des cartes réseau...")
  En-Fond "dns" $codeDns @{} { param($r)
    $script:lectureDns = $false
    $l = @(foreach ($a in @($r)) { if ($a) { "$($a.Nom) : $(if ($a.Srv) { $a.Srv } else { '-' })  ($(if ($a.Manuel) { T 'manuel' } else { T 'automatique' }))" } })
    $lDns.Text = if ($l.Count) { $l -join "`n" } elseif ($null -eq $r) { T "Lecture en arrière-plan impossible" } else { T "Aucune carte réseau physique connectée." }
  }
}
$pages["reseau"].Construire = { Maj-DnsActuel; Choisir-Dns $script:dnsSel }

# ===================== MATÉRIEL > SANTÉ =====================
function Carte-Sante($pg, $y, $titre, $details, $etat, $couleur, $icone = "") {
  $c = New-Object LkCard; $c.Fill = $cCarte; $c.Radius = S 12; $c.Location = Pt 0 $y; $c.Size = Sz 920 62
  $xT = 18
  if ($icone) { [void](Icone $c $icone 14 13 36 36 19 $couleur $cCarte -Puce $couleur); $xT = 62 }
  [void](Lbl $c $titre $xT 11 470 22 (Police 14 "Bold") $cBlanc $cCarte)
  [void](Lbl $c $details $xT 33 (678 - $xT) 18 (Police 12) $cGris $cCarte)
  $e = Lbl $c $etat 692 11 212 22 (Police 13 "Bold") $couleur $cCarte; $e.TextAlign = "TopRight"
  $pg.Controls.Add($c)
}
# Lecture de la santé en arrière-plan (disques, SMART, volumes, température, mémoire)
$codeSante = {
  $d = @{ Disques = @(); Volumes = @(); Temp = $null; MemTot = 0; MemLib = 0 }
  foreach ($k in @(Get-PhysicalDisk)) {
    $rc = $null; try { $rc = $k | Get-StorageReliabilityCounter -ErrorAction Stop } catch {}
    $d.Disques += [pscustomobject]@{ Nom = "$($k.FriendlyName)"; Media = "$($k.MediaType)"; Taille = $k.Size; Sante = "$($k.HealthStatus)"
      Smart = [bool]$rc; Temp = $rc.Temperature; Usure = $rc.Wear; Heures = $rc.PowerOnHours; Erreurs = $rc.ReadErrorsTotal }
  }
  foreach ($v in @(Get-Volume | Where-Object { $_.DriveLetter -and $_.DriveType -eq "Fixed" -and $_.Size -gt 0 } | Sort-Object DriveLetter)) {
    $d.Volumes += [pscustomobject]@{ Lettre = "$($v.DriveLetter)"; Label = "$($v.FileSystemLabel)"; Libre = $v.SizeRemaining; Taille = $v.Size; FS = "$($v.FileSystem)" }
  }
  # v5.3 : température processeur / carte graphique, par ordre de préférence (lecture seule, aucun pilote installé)
  $d.TempSource = ""; $d.TempGpu = $null; $d.TempGpuSource = ""
  function Plausible($c, [switch]$Acpi) { if ($null -eq $c) { return $false }; $c = [double]$c; if ($c -lt 15 -or $c -gt 115) { return $false }; if ($Acpi -and [math]::Abs($c - 27.8) -lt 0.15) { return $false }; return $true }
  # 1. LibreHardwareMonitor / OpenHardwareMonitor ouverts (WMI : OHM, LHM <= 0.9.4)
  foreach ($ns in "root/LibreHardwareMonitor", "root/OpenHardwareMonitor") {
    if ($d.Temp -and $d.TempGpu) { break }
    try {
      $cap = @(Get-CimInstance -Namespace $ns -ClassName Sensor -Filter "SensorType='Temperature'" -ErrorAction Stop)
      $nomNs = if ($ns -match "Libre") { "LibreHardwareMonitor" } else { "OpenHardwareMonitor" }
      if (-not $d.Temp) {
        $c = $cap | Where-Object { "$($_.Identifier)" -match 'cpu' -and "$($_.Name)" -match 'Tctl|Tdie|CPU Package|Package|Core Average|CPU Cores' } | Sort-Object { if ("$($_.Name)" -match 'Tctl|Tdie|Package') { 0 } else { 1 } } | Select-Object -First 1
        if ($c -and (Plausible $c.Value)) { $d.Temp = [math]::Round([double]$c.Value); $d.TempSource = "$nomNs ($($c.Name))" }
      }
      if (-not $d.TempGpu) {
        # v5.6 : noms de capteurs EXACTS (avant : « Core » trouvait aussi d'autres capteurs), GPU Core en priorité
        $c = $cap | Where-Object { "$($_.Identifier)" -match 'gpu' -and "$($_.Name)" -match '^(GPU Core|GPU Hot ?Spot|Hot ?Spot|GPU Edge|Edge)$' } | Sort-Object { if ("$($_.Name)" -eq 'GPU Core') { 0 } else { 1 } } | Select-Object -First 1
        if ($c -and (Plausible $c.Value)) { $d.TempGpu = [math]::Round([double]$c.Value); $d.TempGpuSource = "$nomNs ($($c.Name))" }
      }
    } catch {}
  }
  # 2. LibreHardwareMonitor >= 0.9.5 : serveur web local (Options > Remote Web Server > Run), http://localhost:8085/data.json
  if ((-not $d.Temp -or -not $d.TempGpu) -and (Get-Process LibreHardwareMonitor -ErrorAction SilentlyContinue)) {
    try {
      $wc = New-Object Net.WebClient; $wc.Encoding = [Text.Encoding]::UTF8
      $js = $wc.DownloadString("http://localhost:8085/data.json") | ConvertFrom-Json
      $feuilles = New-Object System.Collections.ArrayList
      $pile = New-Object System.Collections.Stack; $pile.Push(@($js, ""))
      while ($pile.Count) {
        $e = $pile.Pop(); $n = $e[0]; $chemin = "$($e[1])/$($n.Text)"
        if ($n.Children -and @($n.Children).Count) { foreach ($ch in $n.Children) { $pile.Push(@($ch, $chemin)) } }
        elseif ("$($n.Value)" -match '°C') { [void]$feuilles.Add([pscustomobject]@{ Nom = "$($n.Text)"; Chemin = $chemin; Id = "$($n.SensorId)"; Valeur = [double](("$($n.Value)" -replace '[^\d,\.\-]', '') -replace ',', '.') }) }
      }
      if (-not $d.Temp) {
        $c = $feuilles | Where-Object { ($_.Id -match 'cpu' -or $_.Chemin -match 'Ryzen|Intel|Core i|CPU') -and $_.Nom -match 'Tctl|Tdie|Package|Core Average|CPU Cores' } | Select-Object -First 1
        if ($c -and (Plausible $c.Valeur)) { $d.Temp = [math]::Round($c.Valeur); $d.TempSource = "LibreHardwareMonitor ($($c.Nom))" }
      }
      if (-not $d.TempGpu) {
        $c = $feuilles | Where-Object { ($_.Id -match 'gpu' -or $_.Chemin -match 'Radeon|GeForce|RTX|GTX|Arc') -and $_.Nom -match '^(GPU Core|GPU Hot ?Spot|Hot ?Spot|GPU Edge|Edge)$' } | Sort-Object { if ($_.Nom -eq 'GPU Core') { 0 } else { 1 } } | Select-Object -First 1
        if ($c -and (Plausible $c.Valeur)) { $d.TempGpu = [math]::Round($c.Valeur); $d.TempGpuSource = "LibreHardwareMonitor ($($c.Nom))" }
      }
    } catch { $d.LhmWebKo = $true }
  }
  $d.LhmOuvert = [bool](Get-Process LibreHardwareMonitor, OpenHardwareMonitor -ErrorAction SilentlyContinue)
  # 3. compteurs Windows des zones thermiques (souvent dispo sans WMI ACPI) : dixièmes de Kelvin ou Kelvin
  if (-not $d.Temp) {
    try {
      $z = @(Get-CimInstance Win32_PerfFormattedData_Counters_ThermalZoneInformation -ErrorAction Stop)
      $vals = foreach ($x in $z) { if ($x.HighPrecisionTemperature) { $x.HighPrecisionTemperature / 10 - 273.15 } elseif ($x.Temperature) { $x.Temperature - 273.15 } }
      $c = @($vals | Where-Object { Plausible $_ -Acpi }) | Measure-Object -Maximum
      if ($c.Count) { $d.Temp = [math]::Round($c.Maximum); $d.TempSource = "Windows (zone thermique)" }
    } catch {}
  }
  # 4. ACPI (root/wmi)
  if (-not $d.Temp) {
    try {
      $z = @(Get-CimInstance -Namespace root/wmi -ClassName MSAcpi_ThermalZoneTemperature -ErrorAction Stop)
      $c = @($z | ForEach-Object { $_.CurrentTemperature / 10 - 273.15 } | Where-Object { Plausible $_ -Acpi }) | Measure-Object -Maximum
      if ($c.Count) { $d.Temp = [math]::Round($c.Maximum); $d.TempSource = "ACPI" }
    } catch {}
  }
  $d.CpuAmd = [bool]((Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1).Manufacturer -match 'AMD')
  try { $o = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop; $d.MemTot = $o.TotalVisibleMemorySize / 1MB; $d.MemLib = $o.FreePhysicalMemory / 1MB } catch {}
  $d
}
# v5.3 : outil de mesure facultatif (dépôt officiel winget). LuKZyR n'installe aucun pilote lui-même.
function Installer-Lhm {
  if ($script:enCours) { [void](Boite (T "Attends la fin de l'opération en cours.")); return }
  $wgLhm = Chemin-Winget
  if (-not $wgLhm) { [void](Boite (T "winget (App Installer) est introuvable sur ce PC. Installe-le depuis le Microsoft Store, ou télécharge LibreHardwareMonitor sur son site officiel.") "OK" "Warning"); return }
  $msg = (T "LibreHardwareMonitor est un outil gratuit et open source qui lit les capteurs (températures, ventilateurs). Il sera installé depuis le dépôt officiel winget.") + "`n`n" +
         (T "Bon à savoir : il utilise son propre pilote de lecture des capteurs, que certains antivirus (dont Microsoft Defender) peuvent signaler. LuKZyR ne l'installe pas lui-même et ne touche pas à l'antivirus.") + "`n`n" +
         (T "Ensuite : ouvre LibreHardwareMonitor, active Options > Remote Web Server > Run, puis Actualiser dans Santé.") + "`n`n" + (T "Installer maintenant ?")
  if (-not $env:LK_TEST) { if ((Boite $msg "YesNo" "Question") -ne "Yes") { return } }
  Log "Installation de LibreHardwareMonitor (winget)."
  Lancer-Plan @(@{ Nom = "Installation de LibreHardwareMonitor"; Fichier = $wgLhm; Args = "install --id LibreHardwareMonitor.LibreHardwareMonitor --exact --source winget --silent --accept-package-agreements --accept-source-agreements --disable-interactivity" }) -Resume @("LibreHardwareMonitor") -Titre "LibreHardwareMonitor" -SansPoint
}
function Construire-Sante {
  if ($script:lectureSante) { return }
  $script:lectureSante = $true
  [void](Chargement $pSante (T "Analyse des disques et de la mémoire..."))
  En-Fond "sante" $codeSante @{} { param($r) $script:lectureSante = $false; Remplir-Sante $r }
}
function Remplir-Sante($r) {
  Geler $pages["sante"].Panel $true
  try { Remplir-Sante2 $r } finally { Geler $pages["sante"].Panel $false }
}
function Remplir-Sante2($r) {
  $pg = $pSante; Vider $pg; $y = 0
  $bMaj = New-Object LkButton; $bMaj.Text = (T "Actualiser"); $bMaj.Font = Police 12 "Bold"; $bMaj.Radius = S 10
  $bMaj.Location = Pt 760 0; $bMaj.Size = Sz 160 34; $bMaj.Fill = $cCarte; $bMaj.HoverFill = $cCarteSurvol; $bMaj.ForeColor = $cBlanc
  $bMaj.Icon = "refresh"; $bMaj.Add_Click({ Construire-Sante }); $pg.Controls.Add($bMaj)
  if (-not $r) { [void](Lbl $pg "L'analyse n'a pas pu être faite (voir le Journal)." 4 6 700 22 (Police 13 "Bold") $cOrange $cFond); return }
  $script:alertes = 0; $y = 40
  Section $pg $y "DISQUES"; $y += 28
  foreach ($k in @($r.Disques)) {
    $det = @("$($k.Media)", "$([math]::Round($k.Taille / 1GB)) $uGo")
    if ($null -ne $k.Temp -and $k.Temp -gt 0) { $det += "$($k.Temp) °C" }
    if ($null -ne $k.Usure) { $det += (T "usure") + " $($k.Usure) %" }
    if ($k.Heures) { $det += "$($k.Heures) h" }
    if ($null -ne $k.Erreurs) { $det += (T "erreurs de lecture") + " : $($k.Erreurs)" }
    if (-not $k.Smart) { $det += (T "compteurs SMART non disponibles") }
    $etat = T "En bonne santé"; $coul = $cVert
    if ($k.Sante -ne "Healthy") { $etat = (T "Problème") + " : $($k.Sante)"; $coul = $cRouge; $script:alertes++ }
    elseif ($null -ne $k.Usure -and $k.Usure -gt 80) { $etat = (T "Usure élevée"); $coul = $cOrange; $script:alertes++ }
    elseif ($k.Temp -gt 60) { $etat = (T "Chaud"); $coul = $cOrange; $script:alertes++ }
    Carte-Sante $pg $y $k.Nom (($det | Where-Object { $_ }) -join " · ") $etat $coul "drive"; $y += 72
  }
  Section $pg $y "ESPACE LIBRE"; $y += 28
  foreach ($v in @($r.Volumes)) {
    $pc = [math]::Round(100 * $v.Libre / $v.Taille)
    $etat = "$pc % " + (T "libre"); $coul = $cVert
    if ($pc -lt 10) { $coul = $cRouge; $script:alertes++ } elseif ($pc -lt 20) { $coul = $cOrange }
    Carte-Sante $pg $y ("$($v.Lettre): $($v.Label)".Trim()) ("$([math]::Round($v.Libre / 1GB)) " + (T "Go libres sur") + " $([math]::Round($v.Taille / 1GB)) $uGo · $($v.FS)") $etat $coul "drive"; $y += 72
  }
  Section $pg $y "PROCESSEUR ET MÉMOIRE"; $y += 28
  $temp = $r.Temp
  if ($temp -and $temp -gt 0 -and $temp -lt 120) {
    $coul = if ($temp -ge 90) { $cRouge } elseif ($temp -ge 80) { $cOrange } else { $cVert }
    if ($temp -ge 80) { $script:alertes++ }
    Carte-Sante $pg $y (T "Température processeur") ((T "Source") + " : " + (T $r.TempSource)) "$temp °C" $coul "cpu"
  } else {
    $expl = if ($r.LhmOuvert) { T "LibreHardwareMonitor ouvert : active Options > Remote Web Server > Run, puis Actualiser." }
            elseif ($r.CpuAmd) { T "Les Ryzen ne donnent pas leur température à Windows : LibreHardwareMonitor peut la lire." }
            else { T "Ce PC ne donne pas sa température à Windows : LibreHardwareMonitor peut la lire." }
    $cs = Carte-Sante $pg $y (T "Température processeur") $expl (T "non disponible") $cGris "cpu"
    if (-not $r.LhmOuvert) {
      $bLhm = Bouton $pg "Installer LibreHardwareMonitor" 600 ($y + 70) 320 34
      $bLhm.Add_Click({ Installer-Lhm }); $y += 44
    }
  }
  $y += 72
  if ($r.TempGpu) {
    $tg = $r.TempGpu; $coul = if ($tg -ge 95) { $cRouge } elseif ($tg -ge 85) { $cOrange } else { $cVert }
    if ($tg -ge 85) { $script:alertes++ }
    Carte-Sante $pg $y (T "Température carte graphique") ((T "Source") + " : " + (T $r.TempGpuSource)) "$tg °C" $coul "monitor"; $y += 72
  }
  if ($r.MemTot -gt 0) {
    $tot = $r.MemTot; $lib = $r.MemLib
    $pcR = [math]::Round(100 * ($tot - $lib) / $tot)
    $coul = if ($pcR -ge 90) { $cOrange } else { $cVert }
    Carte-Sante $pg $y (T "Mémoire vive") (("{0:N1} / {1:N1} $uGo " -f ($tot - $lib), $tot) + (T "utilisés")) "$pcR %" $coul "memory"; $y += 72
  }
  $resume = if ($script:alertes) { "$($script:alertes) " + (T "point(s) à surveiller (en orange / rouge).") } else { T "Tout va bien." }
  $cR = $(if ($script:alertes) { $cOrange } else { $cVert })
  [void](Icone $pg $(if ($script:alertes) { "alert" } else { "check-circle" }) 2 5 24 24 18 $cR $cFond)
  [void](Lbl $pg $resume 30 6 500 22 (Police 13 "Bold") $cR $cFond)
  $pages["sante"].Panel.Recalc()
  Log "Santé du PC analysée : $resume"
}
$pSante = NouvellePage "sante" "Santé" "État des disques, de l'espace libre, de la température et de la mémoire." -Defile -Construire { Construire-Sante }

# ===================== v5.14 : MATÉRIEL > DIAGNOSTIC (lecture seule) =====================
# Vérifications du matériel et de Windows : RIEN n'est modifié. Chaque carte dit ce qui est lu, si c'est bon (vert)
# ou à revoir (orange), et quoi faire. Les vérifications qui ne concernent pas ce PC ne sont pas affichées.
$codeDiagnostic = {
  . $cheminSauvegarde
  $r = [ordered]@{}
  # 1. Mémoire : nombre de barrettes et canaux (lus dans les étiquettes du BIOS)
  try {
    $mods = @(Get-CimInstance Win32_PhysicalMemory -ErrorAction Stop)
    $canaux = @(foreach ($m in $mods) {
      $t = "$($m.BankLabel) $($m.DeviceLocator)"
      if ($t -match '(?i)channel\s*([A-H])\b') { $matches[1].ToUpper() } elseif ($t -match '(?i)DIMM[_\s-]?([A-H])[0-9]') { $matches[1].ToUpper() } elseif ($t -match '(?i)\b([A-H])[0-9]\b') { $matches[1].ToUpper() }
    }) | Select-Object -Unique
    $r.Memoire = [pscustomobject]@{ Barrettes = $mods.Count; Canaux = @($canaux); Go = [math]::Round([double](($mods | Measure-Object Capacity -Sum).Sum) / 1GB) }
  } catch {}
  # 2. Lien PCIe de la carte graphique dédiée (largeur seulement : la vitesse baisse au repos, c'est normal)
  try {
    function Props($id) { $h = @{}; foreach ($p in @(Get-PnpDeviceProperty -InstanceId $id -ErrorAction SilentlyContinue)) { $h["$($p.KeyName)"] = $p.Data }; $h }
    function Val($h, $motif) { foreach ($k in @($h.Keys)) { if ($k -match $motif -and $null -ne $h[$k]) { return $h[$k] } }; $null }
    foreach ($g in @($gpusDedies)) {
      $ven = if ("$($g.Id)" -match 'VEN_([0-9A-Fa-f]{4})') { $matches[1] } else { "????" }
      $chaine = @(); $id = "$($g.Id)"
      for ($i = 0; $i -lt 10 -and $id -like 'PCI\*'; $i++) {
        $h = Props $id
        $chaine += [pscustomobject]@{ Id = $id; Act = (Val $h '(?i)PciDevice_CurrentLinkWidth$|3ab22e31-8264-4b4e-9af5-a8d2d8e33e62\}\s*10$'); Max = (Val $h '(?i)PciDevice_MaxLinkWidth$|3ab22e31-8264-4b4e-9af5-a8d2d8e33e62\}\s*12$') }
        $id = "$(Val $h '(?i)^DEVPKEY_Device_Parent$')"
      }
      if (-not $chaine.Count) { continue }
      # la carte peut contenir son propre « commutateur » PCIe (Radeon) : on remonte tant que c'est le même fabricant
      $k = 0; while ($k + 1 -lt $chaine.Count -and $chaine[$k + 1].Id -match "VEN_$ven") { $k++ }
      $haut = $chaine[$k]; $port = if ($k + 1 -lt $chaine.Count) { $chaine[$k + 1] } else { $null }
      if ($haut.Act -and $haut.Max) {
        $r.Pcie = [pscustomobject]@{ Nom = "$($g.Nom)"; Actuel = [int]$haut.Act; MaxCarte = [int]$haut.Max; MaxPort = $(if ($port -and $port.Max) { [int]$port.Max } else { 0 }) }
        break
      }
    }
  } catch {}
  if ($cpuAmd) {
    # 3. Pilote chipset AMD (gestion d'énergie « PPM Provisioning » = paquet AMD Chipset Drivers installé)
    try {
      $drv = @(Get-CimInstance Win32_PnPSignedDriver -Filter "DriverProviderName LIKE '%Advanced Micro Devices%' OR DriverProviderName = 'AMD'" -ErrorAction Stop)
      $ppm = @($drv | Where-Object { "$($_.DeviceName)" -match 'PPM Provisioning' } | Select-Object -First 1)
      $autres = @($drv | Where-Object { "$($_.DeviceName)" -match 'I2C|GPIO|PSP|SMBus|SFH|Chipset|Power|PCI' }).Count
      $inconnus = @(Get-CimInstance Win32_PnPEntity -Filter "ConfigManagerErrorCode <> 0" -ErrorAction SilentlyContinue | Where-Object { "$($_.DeviceID)" -match '^ACPI\\AMDI' }).Count
      $date = $null; if ($ppm.Count -and $ppm[0].DriverDate) { try { $date = [datetime]$ppm[0].DriverDate } catch {} }
      $r.Chipset = [pscustomobject]@{ Ppm = [bool]$ppm.Count; Version = $(if ($ppm.Count) { "$($ppm[0].DriverVersion)" } else { "" }); Date = $date; Autres = $autres; Inconnus = $inconnus }
    } catch {}
    # 4. Ryzen X3D à 2 groupes de cœurs (7900X3D, 7950X3D, 9900X3D, 9950X3D...) : les jeux doivent aller sur le cache 3D
    if ($coeurs -ge 12 -and "$cpuNom" -match 'X3D') {
      try {
        $vc = @(Get-CimInstance Win32_PnPEntity -Filter "Name LIKE '%V-Cache%'" -ErrorAction SilentlyContinue)
        $svc = Get-Service amd3dvcacheSvc -ErrorAction SilentlyContinue
        $gm = $null; try { $gm = (Get-ItemProperty "HKCU:\Software\Microsoft\GameBar" -Name AutoGameModeEnabled -ErrorAction Stop).AutoGameModeEnabled } catch {}
        $gb = $null; try { $gb = [bool]@(Get-AppxPackage -Name Microsoft.XboxGamingOverlay -ErrorAction Stop).Count } catch {}
        $r.X3D = [pscustomobject]@{ Pilote = [bool]@($vc | Where-Object { $_.ConfigManagerErrorCode -eq 0 }).Count; Service = $(if ($svc) { "$($svc.Status)" } else { "" }); ModeJeu = (($null -eq $gm) -or ($gm -ne 0)); GameBar = $gb }
      } catch {}
    }
  }
  # 5. Version de Windows (optimisation Ryzen : 24H2, ou 23H2 / 22H2 avec la mise à jour d'août 2024)
  try { $cv = Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion" -ErrorAction Stop; $r.Windows = [pscustomobject]@{ Build = [int]$cv.CurrentBuild; Ubr = [int]$cv.UBR; Version = "$($cv.DisplayVersion)" } } catch {}
  # 6. Jeux Steam / Epic installés sur un disque dur
  try {
    $jeux = @(Lister-BibliothequesJeux); $parLettre = @{}
    foreach ($j in $jeux) { $l = "$($j.Dossier)".Substring(0, 1).ToUpper(); if ($l -match '^[A-Z]$') { $parLettre[$l] = 1 + [int]$parLettre[$l] } }
    $hdd = @()
    foreach ($l in @($parLettre.Keys)) {
      $type = ""; try { $type = "$(@(Get-Partition -DriveLetter $l -ErrorAction Stop | Get-Disk | Get-PhysicalDisk)[0].MediaType)" } catch {}
      if ($type -eq "HDD") { $hdd += [pscustomobject]@{ Lettre = $l; Jeux = $parLettre[$l] } }
    }
    $r.Jeux = [pscustomobject]@{ Total = $jeux.Count; Hdd = @($hdd) }
  } catch {}
  [pscustomobject]$r
}
function Vars-Diagnostic {
  $ded = @($tousGpu | Where-Object { "$($_.PNPDeviceID)" -match 'VEN_10DE' -or ("$($_.PNPDeviceID)" -match 'VEN_1002' -and "$($_.Name)" -match '\bRX\s?\d|Radeon Pro|FirePro|Radeon VII|\bR9\s|\bR7\s\d') } | ForEach-Object { [pscustomobject]@{ Id = "$($_.PNPDeviceID)"; Nom = "$($_.Name)" } })
  $nCoeurs = 0; try { $nCoeurs = [int]$cpu.NumberOfCores } catch {}
  @{ cheminSauvegarde = (Join-Path $dir "Sauvegarde-Reglages.ps1"); cpuAmd = [bool]$cpuRyzen; cpuNom = $cpuNom; coeurs = $nCoeurs; gpusDedies = $ded }
}
function Item-Diag($titre, $etat, $statut, $detail, $conseil = "", $bouton = "", $action = $null) { [pscustomobject]@{ Titre = $titre; Etat = $etat; Statut = $statut; Detail = $detail; Conseil = $conseil; Bouton = $bouton; Action = $action } }
$actionAmd = { Start-Process "https://www.amd.com/fr/support/download/drivers.html" }
$actionWU = { Start-Process "ms-settings:windowsupdate" }
# Textes (traduits) à partir de ce qui a été lu
function Items-Diagnostic($r) {
  $l = New-Object System.Collections.ArrayList
  $m = $r.Memoire
  if ($m -and $m.Barrettes) {
    $can = @($m.Canaux); $tit = T "Mémoire en dual channel"
    if ($m.Barrettes -eq 1) {
      if ($script:virtuel) { [void]$l.Add((Item-Diag $tit "info" (T "1 module détecté") ((T "{0} Go sur un seul module (machine virtuelle) : normal, rien à ajouter.") -f $m.Go))) }
      elseif ($ramSoudee -or $portable) { [void]$l.Add((Item-Diag $tit "info" (T "1 module détecté") ((T "{0} Go sur un seul module détecté.") -f $m.Go) $(if ($ramSoudee) { "Mémoire soudée (souvent LPDDR) : on ne peut généralement pas ajouter de barrette." } else { "Sur un portable, une partie de la mémoire peut être soudée : vérifie la fiche technique avant d'ajouter une barrette." }))) }
      else { [void]$l.Add((Item-Diag $tit "alerte" (T "Single channel") ((T "Une seule barrette ({0} Go) : la mémoire n'utilise qu'un canal, débit divisé par deux.") -f $m.Go) "Ajoute une 2e barrette identique (même taille, même vitesse) : gain net en jeu.")) }
    } elseif ($can.Count -ge 2) { [void]$l.Add((Item-Diag $tit "ok" (T "Dual channel") ((T "{0} barrettes sur les canaux {1} ({2} Go).") -f $m.Barrettes, ($can -join ", "), $m.Go))) }
    elseif ($can.Count -eq 1) { [void]$l.Add((Item-Diag $tit "alerte" (T "Même canal") ((T "{0} barrettes, toutes sur le canal {1} : la mémoire n'utilise qu'un canal.") -f $m.Barrettes, $can[0]) "PC éteint : place-les dans les emplacements conseillés par le manuel de la carte mère (souvent A2 et B2, les 2e et 4e en partant du processeur)." "Guide BIOS" { Afficher "bios" })) }
    else { [void]$l.Add((Item-Diag $tit "ok" (T "Dual channel probable") ((T "{0} barrettes ({1} Go). Ce PC n'indique pas les canaux : très probablement en dual channel.") -f $m.Barrettes, $m.Go))) }
  }
  $p = $r.Pcie
  if ($p) {
    $tit = T "Lien PCIe de la carte graphique"
    $att = if ($p.MaxPort -gt 0) { [math]::Min($p.MaxCarte, $p.MaxPort) } else { $p.MaxCarte }
    if ($p.Actuel -lt $att) { [void]$l.Add((Item-Diag $tit "alerte" ((T "x{0} au lieu de x{1}") -f $p.Actuel, $att) ((T "{0} : lien en x{1}, alors que la carte et son emplacement acceptent x{2}.") -f $p.Nom, $p.Actuel, $att) "PC éteint et débranché : vérifie que la carte est bien enfoncée et verrouillée. Certains emplacements partagent leurs lignes avec un SSD M.2 : regarde le manuel de la carte mère.")) }
    elseif ($p.MaxPort -gt 0 -and $p.MaxPort -lt $p.MaxCarte) { [void]$l.Add((Item-Diag $tit "alerte" ((T "Emplacement x{0}") -f $p.MaxPort) ((T "{0} accepte x{1}, mais son emplacement est limité à x{2}.") -f $p.Nom, $p.MaxCarte, $p.MaxPort) "Mets la carte dans le 1er emplacement PCIe x16, le plus proche du processeur.")) }
    else { [void]$l.Add((Item-Diag $tit "ok" ("x$($p.Actuel)") ((T "{0} : lien en x{1}, le maximum possible. La vitesse du lien baisse au repos : c'est normal.") -f $p.Nom, $p.Actuel))) }
  }
  $c = $r.Chipset
  if ($c) {
    $tit = T "Pilote chipset AMD"; $sup = if ($c.Inconnus) { " · " + ((T "{0} périphérique(s) AMD sans pilote.") -f $c.Inconnus) } else { "" }
    $conseil = "Installe le dernier paquet « AMD Chipset Drivers » pour ta carte mère (site AMD ; sur un portable, site du fabricant du PC)."
    if ($c.Ppm -and -not $c.Inconnus) {
      $vieux = $c.Date -and ((Get-Date) - $c.Date).TotalDays -gt 548
      [void]$l.Add((Item-Diag $tit $(if ($vieux) { "info" } else { "ok" }) (T "Installé") (((T "Gestion d'énergie AMD présente (version {0}).") -f $c.Version) + $(if ($c.Date) { " " + ((T "Date : {0}.") -f $c.Date.ToString("dd/MM/yyyy")) } else { "" })) $(if ($vieux) { "Pilote de plus de 18 mois : installe le dernier paquet AMD Chipset Drivers." } else { "" }) $(if ($vieux) { "Site AMD" } else { "" }) $actionAmd))
    }
    elseif ($c.Ppm) { [void]$l.Add((Item-Diag $tit "alerte" (T "Incomplet") ((T "Gestion d'énergie AMD présente.") + $sup) $conseil "Site AMD" $actionAmd)) }
    elseif ($c.Autres) { [void]$l.Add((Item-Diag $tit "alerte" (T "Incomplet") ((T "Pilotes AMD de base présents, mais pas la gestion d'énergie AMD (PPM Provisioning).") + $sup) $conseil "Site AMD" $actionAmd)) }
    else { [void]$l.Add((Item-Diag $tit "alerte" (T "Absent") ((T "Windows utilise des pilotes génériques pour le chipset.") + $sup) $conseil "Site AMD" $actionAmd)) }
  }
  $x = $r.X3D
  if ($x) {
    $tit = T "Ryzen X3D : jeux sur le cache 3D"; $manque = @()
    if (-not $x.Pilote) { $manque += T "pilote AMD 3D V-Cache absent" }
    if ($x.Service -and $x.Service -ne "Running") { $manque += T "service AMD 3D V-Cache arrêté" }
    if (-not $x.ModeJeu) { $manque += T "Mode Jeu désactivé" }
    if ($x.GameBar -eq $false) { $manque += T "Xbox Game Bar désinstallée" }
    if (-not $manque.Count) { [void]$l.Add((Item-Diag $tit "ok" (T "Prêt") (T "Pilote V-Cache, Mode Jeu et Game Bar présents : les jeux vont sur les cœurs avec le cache 3D."))) }
    else { [void]$l.Add((Item-Diag $tit "alerte" (T "À corriger") ($manque -join " · ") "Installe le dernier pilote chipset AMD, laisse le Mode Jeu activé et la Xbox Game Bar installée (même sans l'utiliser). BIOS : « CPPC Dynamic Preferred Cores » sur Driver ou Auto." "Site AMD" $actionAmd)) }
  }
  $w = $r.Windows
  if ($w -and $cpuRyzen -and $w.Build) {
    $tit = T "Windows et Ryzen"; $bu = "$($w.Build).$($w.Ubr)"
    if ($w.Build -ge 26100) { [void]$l.Add((Item-Diag $tit "ok" (T "À jour") ((T "Windows 11 {0} (build {1}) : optimisation Ryzen incluse.") -f $w.Version, $bu))) }
    elseif ($w.Build -ge 22621 -and $w.Ubr -ge 4112) { [void]$l.Add((Item-Diag $tit "ok" (T "À jour") ((T "Windows 11 {0} (build {1}) avec la mise à jour d'août 2024 : optimisation Ryzen incluse.") -f $w.Version, $bu))) }
    elseif ($w.Build -ge 22621) { [void]$l.Add((Item-Diag $tit "alerte" (T "Mise à jour à installer") ((T "Windows 11 {0} (build {1}) sans la mise à jour d'août 2024 (KB5041587) qui accélère les Ryzen.") -f $w.Version, $bu) "Paramètres > Windows Update : installe les mises à jour, ou passe à Windows 11 24H2." "Windows Update" $actionWU)) }
    elseif ($w.Build -ge 22000) { [void]$l.Add((Item-Diag $tit "alerte" (T "Trop ancien") ((T "Windows 11 21H2 (build {0}) : plus mis à jour, sans l'optimisation Ryzen.") -f $bu) "Paramètres > Windows Update : passe à la dernière version de Windows 11." "Windows Update" $actionWU)) }
    else { [void]$l.Add((Item-Diag $tit "alerte" (T "Windows 10") ((T "Windows 10 (build {0}) : pas d'optimisation Ryzen récente, plus suivi depuis octobre 2025.") -f $bu) $(if ($osLtsc) { "Édition LTSC : l'optimisation Ryzen récente est dans Windows 11. La mise à niveau n'est pas proposée de la même façon que sur une édition standard." } else { "Passe à Windows 11 si ton PC est compatible (Paramètres > Windows Update)." }) $(if ($osLtsc) { "" } else { "Windows Update" }) $(if ($osLtsc) { $null } else { $actionWU }))) }
  }
  $j = $r.Jeux
  if ($j -and $j.Total) {
    $tit = T "Jeux sur disque dur"; $h = @($j.Hdd)
    if ($h.Count) {
      $n = 0; foreach ($e in $h) { $n += [int]$e.Jeux }
      [void]$l.Add((Item-Diag $tit "alerte" ((T "{0} jeu(x) sur HDD") -f $n) ((T "Lecteur(s) {0} : disque dur. Chargements plus longs et saccades possibles dans les jeux récents.") -f ((@($h | ForEach-Object { "$($_.Lettre):" })) -join ", ")) "Déplace les jeux récents vers un SSD (Steam : clic droit sur le jeu > Propriétés > Fichiers installés > Déplacer)."))
    } else { [void]$l.Add((Item-Diag $tit "ok" (T "Sur SSD") ((T "{0} jeu(x) Steam / Epic trouvé(s), aucun sur un disque dur.") -f $j.Total))) }
  }
  # 7. Écran à fréquence variable : limite d'images/s conseillée (Hz - 3, ou environ 3 % sous la fréquence au-delà de 240 Hz)
  $hz = 0; try { $fr = [LkNative]::Frequences(); if ($fr) { $hz = [int]$fr[0] } } catch {}
  if ($hz -gt 60 -and -not $script:virtuel -and ($gpus.Count -and (Gpu-Marque $gpus[0]) -match 'NVIDIA|AMD|Intel')) {
    $cap = if ($hz -le 240) { $hz - 3 } else { [int][math]::Floor($hz * 0.97) }
    $marque = "$(@($gpus)[0].Name)"
    $cons = if ($marque -match 'NVIDIA|GeForce|RTX|GTX') { (T "Panneau de configuration NVIDIA : G-SYNC activé et synchronisation verticale activée ; dans le jeu : V-Sync coupé, limite à {0} images/s.") -f $cap }
            elseif ($marque -match 'Radeon|AMD') { (T "Logiciel AMD : FreeSync activé, attente de synchronisation verticale « toujours activée » ; dans le jeu : V-Sync coupé, limite à {0} images/s.") -f $cap }
            else { (T "Active FreeSync / G-Sync dans le menu de l'écran et le logiciel de la carte graphique, puis limite le jeu à {0} images/s.") -f $cap }
    [void]$l.Add((Item-Diag (T "Écran à fréquence variable (FreeSync / G-Sync)") "info" ((T "Conseil : {0} im/s") -f $cap) ((T "Écran à {0} Hz : limiter les images/s à {1} garde la fréquence variable active (moins de latence, pas de déchirure).") -f $hz, $cap) $cons))
  }
  return @($l)
}
# Carte de diagnostic : icône + titre + état à droite + ce qui est lu + quoi faire (+ bouton)
function Carte-Diag($pg, $y, $it) {
  $coul = switch ($it.Etat) { "ok" { $cVert } "alerte" { $cOrange } default { $cAccentClair } }
  $ico = switch ($it.Etat) { "ok" { "check-circle" } "alerte" { "alert" } default { "info" } }
  $h = if ($it.Conseil) { 94 } else { 62 }
  $c = New-Object LkCard; $c.Fill = $cCarte; $c.Radius = S 12; $c.Location = Pt 0 $y; $c.Size = Sz 920 $h
  [void](Icone $c $ico 14 13 36 36 19 $coul $cCarte -Puce $coul)
  [void](Lbl $c $it.Titre 62 11 480 22 (Police 14 "Bold") $cBlanc $cCarte)
  $e = Lbl $c $it.Statut 552 11 352 22 (Police 13) $coul $cCarte; $e.TextAlign = "TopRight"
  $wT = if ($it.Bouton) { 680 } else { 842 }
  [void](Lbl $c $it.Detail 62 33 $wT 18 (Police 12) $cGris $cCarte)
  if ($it.Conseil) { [void](Lbl $c ((T "À faire") + " : " + (T $it.Conseil)) 62 54 $wT 36 (Police 12) $cBlanc $cCarte) }
  if ($it.Bouton) { $b = Bouton $c $it.Bouton 756 ($h - 44) 148 34; $b.Tag = $it.Action; $b.Add_Click({ if ($this.Tag) { & $this.Tag } }) }
  $tip.SetToolTip($c, (T $it.Titre) + "`n" + $it.Detail + $(if ($it.Conseil) { "`n`n" + (T "À faire") + " : " + (T $it.Conseil) } else { "" }))
  $pg.Controls.Add($c)
  return ($h + 8)
}
function Lancer-Diagnostic {
  if ($script:lectureDiag) { return }
  $script:lectureDiag = $true
  En-Fond "diagnostic" $codeDiagnostic (Vars-Diagnostic) { param($r)
    $script:lectureDiag = $false; $script:diagRes = $r
    try { $script:diagItems = @(Items-Diagnostic $r); $script:scoreDiag = @($script:diagItems | Where-Object { $_.Etat -eq "alerte" }).Count } catch { $script:diagItems = @(); Log "Diagnostic : $($_.Exception.Message)" }
    try { Maj-Score } catch {}
    if ($pages["diagnostic"].Construite) { Remplir-Diagnostic $r }
  }
}
function Construire-Diagnostic {
  if ($script:diagRes) { Remplir-Diagnostic $script:diagRes; return }
  [void](Chargement $pDiag (T "Vérification du matériel et de Windows..."))
  Lancer-Diagnostic
}
function Remplir-Diagnostic($r) {
  Geler $pages["diagnostic"].Panel $true
  try { Remplir-Diagnostic2 $r } finally { Geler $pages["diagnostic"].Panel $false }
}
function Remplir-Diagnostic2($r) {
  $pg = $pDiag; Vider $pg
  $bMaj = Bouton $pg "Actualiser" 760 0 160 34; $bMaj.Icon = "refresh"
  $bMaj.Add_Click({ $script:diagRes = $null; [void](Chargement $pDiag (T "Vérification du matériel et de Windows...")); Lancer-Diagnostic })
  if (-not $r) { [void](Lbl $pg "Le diagnostic n'a pas pu être fait (voir le Journal)." 4 6 700 22 (Police 13 "Bold") $cOrange $cFond); return }
  $items = @($script:diagItems)
  $na = @($items | Where-Object { $_.Etat -eq "alerte" }).Count
  $resume = if ($na) { (T "{0} point(s) à revoir (en orange). Rien n'est modifié : suis le conseil de chaque carte.") -f $na } else { T "Rien à signaler." }
  $cR = if ($na) { $cOrange } else { $cVert }
  [void](Icone $pg $(if ($na) { "alert" } else { "check-circle" }) 2 5 24 24 18 $cR $cFond)
  [void](Lbl $pg $resume 30 6 700 22 (Police 13 "Bold") $cR $cFond)
  $y = 44
  Section $pg $y "VÉRIFICATIONS (LECTURE SEULE)"; $y += 28
  foreach ($it in $items) { $y += Carte-Diag $pg $y $it }
  if (-not $items.Count) { [void](Lbl $pg "Aucune vérification ne concerne ce PC." 4 $y 700 22 (Police 12) $cGris $cFond) }
  $pages["diagnostic"].Panel.Recalc()
  Log "Diagnostic du matériel : $resume"
}
$pDiag = NouvellePage "diagnostic" "Diagnostic" "Vérifications du matériel et de Windows, avec quoi faire. Lecture seule : rien n'est modifié." -Defile -Construire { Construire-Diagnostic }

# ===================== SYSTÈME > EXPLORATEUR =====================
$pExplorateur = NouvellePage "explorateur" "Explorateur" "Choisis les listes affichées à l’accueil de l’Explorateur." -Defile
Placer-Optims "explorateur" (Grille $pExplorateur)

# ===================== SYSTÈME > RÉPARATION ET SÉCURITÉ =====================
$pSys = NouvellePage "sysoutils" "Système" "Stockage, réparation, sécurité et raccourcis Windows." -Defile
$gS = Grille $pSys
Placer-Optims "sysoutils" $gS
G-Section $gS "RESTAURATION"
$yS = $gS.Y
# « Tout annuler » : remet les réglages d'origine sauvegardés avant chaque application
$oAnnuler = LigneOption $pSys $yS 0xE7A7 "Tout annuler" "Remet les réglages d'origine (registre, services, alimentation, DNS, démarrage)." $cOrange
$bAnnuler = Bouton $oAnnuler.Carte "Tout annuler" 756 13 148 36 -Couleur $cOrange
foreach ($el in $oAnnuler.Elements) { $el.Add_Click({ Tout-Annuler }) }
$bAnnuler.Add_Click({ Tout-Annuler })
$yS += 70
[void](Lbl $pSys "Non annulables : applis supprimées (débloat, Copilot, OneDrive) ou installées, Edge désinstallé, fichiers temporaires ou caches shaders / miniatures effacés, réparation DISM/SFC. Pour ça : « Restaurer le système » (point de restauration)." 4 $yS 900 36 (Police 11.5) $cOrange $cFond)
$yS += 44
$outils = @(
  @(0xE777, "Restaurer le système", "Revenir à un point de restauration (créé avant chaque application).", { Start-Process rstrui }),
  @(0xE772, "Gestionnaire de périphériques", "Voir les composants et leurs pilotes.", { Start-Process devmgmt.msc }),
  @(0xE72C, "Redémarrer le PC", "Nécessaire après certaines optimisations.", { if ((Boite (T "Redémarrer maintenant ?") "YesNo" "Question") -eq "Yes") { Restart-Computer -Force } })
)
$actionsOutils = @{}
Section $pSys $yS "RACCOURCIS WINDOWS"; $yS += 30
foreach ($o in $outils) {
  $oo = LigneOption $pSys $yS $o[0] $o[1] $o[2]
  $actionsOutils[$o[1]] = $o[3]
  foreach ($el in $oo.Elements) { $el.Tag = $o[1]; $el.Add_Click({ & $actionsOutils[$this.Tag] }) }
  $yS += 70
}

# ===================== v5.14 : SYSTÈME > RÉPARER =====================
# Réglages laissés par d'autres « optimiseurs » (cochés = remis à la valeur de Windows au prochain APPLIQUER),
# état de Windows Update / Defender / Optimisation de la distribution (LU seulement, jamais modifié) et tâches
# planifiées d'autres éditeurs (cochées = désactivées). Tout est décoché par défaut et annulable (« Tout annuler »).
$codeReparer = {
  . $cheminReparer
  [pscustomobject]@{ Problemes = @(Detecter-Problemes); Etats = @(Lire-EtatsProteges); Taches = @(Lister-TachesTierces) }
}
function Vars-Reparer { @{ cheminReparer = (Join-Path $dir "Reparer-Reglages.ps1") } }
$nomsServicesRep = @{ SysMain = "SysMain (lancement rapide des applis)"; WSearch = "Windows Search (recherche du menu Démarrer)"; Spooler = "Spouleur d'impression (pour imprimer)"; bthserv = "Bluetooth (manettes, casques, souris)"; Audiosrv = "Audio Windows (le son)"; AudioEndpointBuilder = "Périphériques audio (le son)"; Themes = "Thèmes (apparence de Windows)" }
# Titre + description (traduits) d'un réglage à réparer
function Texte-Reparation($pb) {
  $v = "$($pb.Valeur)"
  switch -Wildcard ($pb.Id) {
    "bcd:useplatformclock"   { return @((T "Horloge de démarrage forcée (useplatformclock)"), ((T "Valeur : {0}. Horloge lente réservée au débogage : peut faire perdre des images/s. Réparer = valeur de Windows (après redémarrage).") -f $v)) }
    "bcd:useplatformtick"    { return @((T "Minuterie forcée (useplatformtick)"), ((T "Valeur : {0}. Réglage de débogage sans gain prouvé. Réparer = valeur de Windows (après redémarrage).") -f $v)) }
    "bcd:disabledynamictick" { return @((T "Minuterie dynamique coupée (disabledynamictick)"), ((T "Valeur : {0}. Aucun gain prouvé, plus de consommation. Réparer = valeur de Windows (après redémarrage).") -f $v)) }
    "bcd:tscsyncpolicy"      { return @((T "Synchronisation d'horloge forcée (tscsyncpolicy)"), ((T "Valeur : {0}. Réglage de débogage sans gain prouvé. Réparer = valeur de Windows (après redémarrage).") -f $v)) }
    "pagefile" {
      $d = if ($v -eq "0") { T "Aucun fichier d'échange : plantages possibles quand la mémoire est pleine." } else { (T "Limité à {0} Mo : plantages possibles quand la mémoire est pleine.") -f $v }
      return @((T "Fichier d'échange absent ou trop petit"), ($d + " " + (T "Réparer = taille gérée par Windows (après redémarrage).")))
    }
    "svc:*" {
      $s = $pb.Id.Substring(4); $nomS = if ($nomsServicesRep[$s]) { T $nomsServicesRep[$s] } else { $s }
      $d = T "Désactivé, souvent par un autre optimiseur. Réparer = démarrage par défaut de Windows."
      if ($s -eq "Spooler") { $d += " " + (T "Ne répare que si tu imprimes.") }
      return @(((T "Service désactivé : {0}") -f $nomS), $d)
    }
    "mmagent"     { return @((T "Compression de la mémoire coupée"), (T "Windows compresse la mémoire peu utilisée au lieu d'écrire sur le disque : la couper ne fait rien gagner. Réparer = la réactiver.")) }
    "tachedefrag" { return @((T "« Optimiser les lecteurs » désactivé"), (T "Tâche Windows qui garde les SSD rapides (TRIM) chaque semaine. Réparer = la réactiver.")) }
    "reg:nti"     { return @((T "Limitation réseau multimédia modifiée"), ((T "NetworkThrottlingIndex = {0}. Aucun gain prouvé, peut gêner le son et le réseau. Réparer = valeur de Windows (10).") -f $v)) }
    "reg:prio"    { return @((T "Priorité des processus modifiée"), ((T "Win32PrioritySeparation = {0}. Valeur « magique » sans gain mesuré. Réparer = valeur de Windows (2).") -f $v)) }
    "reg:spectre" { return @((T "Protections du processeur coupées (Spectre / Meltdown)"), (T "Risque de sécurité, gain nul ou très faible sur un processeur récent. Réparer = protections rendues à Windows (après redémarrage).")) }
  }
  return @("$($pb.Id)", $v)
}
$quandTaches = @{ logon = "à l'ouverture de session"; boot = "au démarrage du PC"; schedule = "à heure fixe"; idle = "quand le PC est inactif"; time = "à une date ou en boucle"; event = "sur un événement"; other = "autre déclencheur" }
function Texte-StartType($t) { switch ("$t") { "Automatic" { T "automatique" } "Manual" { T "manuel" } "Disabled" { T "désactivé" } default { "$t" } } }
function Lancer-Reparer {
  if ($script:lectureRep) { return }
  $script:lectureRep = $true
  En-Fond "reparer" $codeReparer (Vars-Reparer) { param($r)
    $script:lectureRep = $false; $script:reparRes = $r
    $script:scoreReparer = if ($r) { @($r.Problemes | Where-Object { $_ }).Count } else { $null }
    try { Maj-Score } catch {}
    if ($pages["reparer"].Construite) { Remplir-Reparer $r }
  }
}
function Construire-Reparer {
  if ($script:reparRes) { Remplir-Reparer $script:reparRes; return }
  [void](Chargement $pRep (T "Recherche des réglages laissés par d'autres optimiseurs..."))
  Lancer-Reparer
}
function Remplir-Reparer($r) {
  Geler $pages["reparer"].Panel $true
  try { Remplir-Reparer2 $r } finally { Geler $pages["reparer"].Panel $false }
  MajCompteur
}
function Remplir-Reparer2($r) {
  # les anciens interrupteurs de cette page sont retirés (la page est reconstruite à chaque lecture)
  foreach ($sw in @($toggles)) { if ("$($sw.Tag.Cle)" -like "repar:*" -or "$($sw.Tag.Cle)" -like "tache:*") { $script:toggles.Remove($sw) } }
  $script:index = $null
  $pg = $pRep; Vider $pg
  $bMaj = Bouton $pg "Actualiser" 760 0 160 34; $bMaj.Icon = "refresh"
  $bMaj.Add_Click({ if ($script:enCours) { return }; $script:reparRes = $null; [void](Chargement $pRep (T "Recherche des réglages laissés par d'autres optimiseurs...")); Lancer-Reparer })
  if (-not $r) { [void](Lbl $pg "La recherche n'a pas pu être faite (voir le Journal)." 4 6 700 22 (Police 13 "Bold") $cOrange $cFond); return }
  $probs = @($r.Problemes | Where-Object { $_ })
  $resume = if ($probs.Count) { (T "{0} réglage(s) nuisible(s) trouvé(s) : coche ceux à réparer, puis APPLIQUER.") -f $probs.Count } else { T "Aucun réglage nuisible trouvé." }
  $cR = if ($probs.Count) { $cOrange } else { $cVert }
  [void](Icone $pg $(if ($probs.Count) { "alert" } else { "check-circle" }) 2 5 24 24 18 $cR $cFond)
  [void](Lbl $pg $resume 30 6 700 22 (Police 13 "Bold") $cR $cFond)
  $y = 44
  Section $pg $y "RÉGLAGES LAISSÉS PAR D'AUTRES OPTIMISEURS"; $y += 30
  foreach ($pb in $probs) {
    $tx = Texte-Reparation $pb
    [void](Ligne $pg $y $tx[0] $tx[1] $false $null "repar:$($pb.Id)" -Badge "s"); $y += 84
  }
  if (-not $probs.Count) { $y += Carte-Diag $pg $y (Item-Diag (T "Rien à réparer") "ok" (T "OK") (T "Aucun réglage de démarrage, service, fichier d'échange ou valeur « magique » nuisible trouvé.")) }
  $y += 4
  Section $pg $y "WINDOWS UPDATE, DEFENDER, DISTRIBUTION (LECTURE SEULE, JAMAIS MODIFIÉS)"; $y += 30
  foreach ($e in @($r.Etats | Where-Object { $_ })) {
    switch ($e.Id) {
      "wuauserv" { $tit = T "Windows Update"; $det = if ($e.Ok) { (T "Démarrage : {0}. LuKZyR n'y touche jamais.") -f (Texte-StartType $e.Demarrage) } else { T "Désactivé par un autre outil : plus de mises à jour de sécurité. Réactive-le avec l'outil qui l'a coupé." } }
      "DoSvc"    { $tit = T "Optimisation de la distribution (service)"; $det = if ($e.Ok) { (T "Démarrage : {0}. LuKZyR n'y touche jamais (seul le partage entre PC peut être coupé).") -f (Texte-StartType $e.Demarrage) } else { T "Désactivé par un autre outil : Windows Update et le Store peuvent échouer. Réactive-le avec l'outil qui l'a coupé." } }
      default    {
        $tit = T "Antivirus"
        $det = if ("$($e.Statut)" -eq "Running") { T "Microsoft Defender actif. LuKZyR n'y touche jamais." } elseif ($e.Antivirus) { (T "{0} actif : Defender se met en veille quand un autre antivirus est installé, c'est normal.") -f $e.Antivirus } else { T "Aucun antivirus actif trouvé : ouvre Sécurité Windows et réactive la protection en temps réel." }
      }
    }
    Carte-Sante $pg $y $tit $det $(if ($e.Ok) { T "OK" } else { T "À vérifier" }) $(if ($e.Ok) { $cVert } else { $cOrange }) $(if ($e.Ok) { "check-circle" } else { "alert" }); $y += 70
  }
  $y += 4
  Section $pg $y "TÂCHES PLANIFIÉES D'AUTRES ÉDITEURS"; $y += 28
  [void](Lbl $pg "Décochée = rien ne change. Cochée = désactivée au prochain APPLIQUER (annulable). Les tâches de Microsoft, des navigateurs et des antivirus ne sont jamais proposées." 4 $y 900 36 (Police 11.5) $cGris $cFond); $y += 42
  $taches = @($r.Taches | Where-Object { $_ })
  foreach ($t in $taches) {
    $quand = @(@($t.Quand) | ForEach-Object { if ($quandTaches[$_]) { T $quandTaches[$_] } }) -join ", "
    $desc = ((T "Éditeur : {0}") -f $(if ($t.Editeur) { $t.Editeur } else { T "inconnu" })) + $(if ($quand) { " · " + (T "lancée") + " " + $quand } else { "" }) + $(if ($t.Exe) { " · " + [IO.Path]::GetFileName("$($t.Exe)") } else { "" })
    [void](Ligne $pg $y $t.Nom $desc $false $null "tache:$($t.Plein)" -Badge "s"); $y += 84
  }
  if (-not $taches.Count) { [void](Lbl $pg "Aucune tâche planifiée active d'un autre éditeur." 4 $y 700 22 (Police 12) $cGris $cFond) }
  $pages["reparer"].Panel.Recalc()
  Log "Réparer : $resume ($($taches.Count) tâche(s) planifiée(s) d'autres éditeurs)."
}
$pRep = NouvellePage "reparer" "Réparer" "Réglages laissés par d'autres optimiseurs et tâches planifiées d'autres éditeurs. Coche, puis APPLIQUER." -Defile -Construire { Construire-Reparer }

# ===================== PARAMÈTRES =====================
$pT = NouvellePage "parametres" "Paramètres" "Apparence, langue et mises à jour de LuKZyR Optimisation." -Defile
$yOpt = 0
# v5.12 : signaler un bug sur le serveur Discord (navigateur par défaut ; lien copié si le navigateur ne s'ouvre pas)
function Ouvrir-Discord {
  try { Start-Process $UrlDiscord -ErrorAction Stop; Log "Discord ouvert pour signaler un bug : $UrlDiscord" }
  catch {
    try { [Windows.Forms.Clipboard]::SetText($UrlDiscord) } catch {}
    [void](Boite ((T "Le navigateur ne s'est pas ouvert. Lien copié, colle-le dans ton navigateur :") + "`n`n$UrlDiscord") "OK" "Warning")
  }
}
$cDiscord = Hex "#5865F2"
$oBug = LigneOption $pT $yOpt "bug" "Signaler un bug" "Un souci ? Explique-le sur le serveur Discord (joins le journal : Journal > Exporter)." $cDiscord
$bBug = Bouton $oBug.Carte "Signaler un bug (Discord)" 676 13 228 36 -Couleur $cDiscord
$bBug.Fill2 = $cAccent2; $bBug.ForeColor = [Drawing.Color]::White; $bBug.Icon = "bug"
$oBug.Desc.Width = S 600; $tip.SetToolTip($bBug, $UrlDiscord)
$bBug.Add_Click({ Ouvrir-Discord })
foreach ($el in $oBug.Elements) { $el.Add_Click({ Ouvrir-Discord }) }
$yOpt += 70
# Thème clair
$oTheme = LigneOption $pT $yOpt 0xE706 "Thème clair" "Interface claire au lieu de sombre (l'accent violet reste)."
$swTheme = New-Object LkToggle; $swTheme.Size = Sz 44 24; $swTheme.Location = Pt 858 19; $swTheme.Checked = $script:themeClair; $swTheme.OffColor = $cOff
$oTheme.Carte.Controls.Add($swTheme)
$swTheme.Add_CheckedChanged({ Appliquer-Theme $swTheme.Checked })
foreach ($el in $oTheme.Elements) { $el.Add_Click({ $swTheme.Checked = -not $swTheme.Checked }) }
$bTheme.Add_Click({ $swTheme.Checked = -not $swTheme.Checked })
$yOpt += 70
# Langue
$oLangue = LigneOption $pT $yOpt 0xE774 "Langue" "Français ou English (l'interface redémarre)."
$boutonsLangue = @{}; $xl = 756
foreach ($lg in "fr", "en") {
  $b = Bouton $oLangue.Carte $lg.ToUpper() $xl 13 70 36 -Principal:($lg -eq $script:langue)
  $b.Tag = $lg; $b.Add_Click({ Changer-Langue $this.Tag }); $boutonsLangue[$lg] = $b; $xl += 78
}
$yOpt += 70
# Animations
$oAnim = LigneOption $pT $yOpt 0xE768 "Animations" "Transitions et effets de l'interface. Désactive-les sur un PC lent."
$swAnim = New-Object LkToggle; $swAnim.Size = Sz 44 24; $swAnim.Location = Pt 858 19; $swAnim.Checked = $script:animAppli; $swAnim.OffColor = $cOff
$oAnim.Carte.Controls.Add($swAnim)
if (-not $script:animWindows) { $oAnim.Desc.Text = (T "Coupées par Windows (Accessibilité > Effets visuels > Effets d'animation).") }
$swAnim.Add_CheckedChanged({ $script:animAppli = $swAnim.Checked; [LkAnim]::On = $swAnim.Checked -and $script:animWindows; Enregistrer-Animations $swAnim.Checked; $swRed.Enabled = $swAnim.Checked; Log "Animations : $(if ($swAnim.Checked) { 'activées' } else { 'désactivées' })." })
foreach ($el in $oAnim.Elements) { $el.Add_Click({ $swAnim.Checked = -not $swAnim.Checked }) }
$yOpt += 70
# v5.5 : animations réduites (courtes, sans glissement ni pulsation)
$oRed = LigneOption $pT $yOpt 0xE768 "Animations réduites" "Effets plus courts et plus discrets, sans glissement ni pulsation."
$swRed = New-Object LkToggle; $swRed.Size = Sz 44 24; $swRed.Location = Pt 858 19; $swRed.Checked = [LkAnim]::Reduit; $swRed.OffColor = $cOff; $swRed.Enabled = $swAnim.Checked
$oRed.Carte.Controls.Add($swRed)
$swRed.Add_CheckedChanged({ [LkAnim]::Reduit = $swRed.Checked; Enregistrer-Pref "AnimationsReduites" ([int]$swRed.Checked); Log "Animations réduites : $(if ($swRed.Checked) { 'oui' } else { 'non' })." })
foreach ($el in $oRed.Elements) { $el.Add_Click({ if ($swRed.Enabled) { $swRed.Checked = -not $swRed.Checked } }) }
$yOpt += 70
# v5.7 : rendu lissé (cartes dessinées hors écran = pas de scintillement). À couper seulement si une carte s'affiche mal.
$oLis = LigneOption $pT $yOpt "sparkles" "Rendu lissé" "Cartes sans scintillement. Coupe-le seulement si l'affichage a un souci (prend effet au prochain lancement)."
$swLis = New-Object LkToggle; $swLis.Size = Sz 44 24; $swLis.Location = Pt 858 19; $swLis.Checked = [LkCard]::Compose; $swLis.OffColor = $cOff
$oLis.Carte.Controls.Add($swLis)
$swLis.Add_CheckedChanged({ Enregistrer-Pref "RenduLisse" ([int]$swLis.Checked); Log "Rendu lissé : $(if ($swLis.Checked) { 'oui' } else { 'non' }) (au prochain lancement)." })
foreach ($el in $oLis.Elements) { $el.Add_Click({ $swLis.Checked = -not $swLis.Checked }) }
$yOpt += 70
# Mise à jour de l'appli
$oMaj = LigneOption $pT $yOpt 0xE895 "Mise à jour de l'appli" "Vérification au démarrage..."
$bMajVerif = Bouton $oMaj.Carte "Vérifier" 756 13 148 36
$bMajVerif.Add_Click({ Verifier-MiseAJour })
$yOpt += 70
# À propos
$oInfo = LigneOption $pT $yOpt 0xE946 "À propos" ("LuKZyR Optimisation $(Version-Affichee) · " + (T "journaux dans C:\ProgramData\Lukzyr"))
# v5.5 : le logo à la place de l'icône générique
$apLogo = New-Object Windows.Forms.PictureBox; $apLogo.Location = Pt 13 14; $apLogo.Size = Sz 34 34; $apLogo.SizeMode = "CenterImage"; $apLogo.BackColor = [Drawing.Color]::Transparent
$apLogo.Image = Logo-Net 30; $oInfo.Icone.Visible = $false; $oInfo.Carte.Controls.Add($apLogo); $apLogo.BringToFront()
$bDossier = Bouton $oInfo.Carte "Ouvrir les journaux" 716 13 188 36
$oInfo.Desc.Width = S 640; $tip.SetToolTip($oInfo.Desc, (T "Réglages enregistrés dans HKCU\Software\Lukzyr, journaux et sauvegardes dans C:\ProgramData\Lukzyr."))
$bDossier.Add_Click({ Ouvrir-Dossier (Join-Path $env:ProgramData "Lukzyr") })

# ===================== MATÉRIEL > BIOS =====================
$nomCarte = if ($profilBios) { $profilBios.Nom } else { "ce PC" }
$pB = NouvellePage "bios" "Guide BIOS" ((T "Personnalisé pour {0}.") -f $nomCarte) -Construire { Remplir-Bios }
function BoutonBios($txt, $x, $w, $principal) {
  $b = New-Object LkButton; $b.Text = (T $txt); $b.Font = Police 13 "Bold"; $b.Radius = S 10
  $b.Location = Pt $x 0; $b.Size = Sz $w 40
  if ($principal) { $b.Fill = $cAccent; $b.Fill2 = $cAccent2; $b.HoverFill = Hex "#7a40ee" } else { $b.Fill = $cCarte; $b.HoverFill = $cCarteSurvol; $b.ForeColor = $cBlanc }
  $pB.Controls.Add($b); return $b
}
$bExport  = BoutonBios "Exporter le guide" 0 210 $true
$bSupport = BoutonBios "Page support de ma carte mère" 222 262 $false
$bFw      = BoutonBios "Redémarrer dans le BIOS" 496 228 $false
$bExport.Icon = "download"; $bSupport.Icon = "globe"; $bFw.Icon = "power"
$uefi = $profilBios -and $profilBios.Uefi -eq $true
if (-not $uefi) { $bFw.Enabled = $false; $bFw.Text = (T "Redémarrage BIOS : UEFI requis") }
$cb = New-Object LkCard; $cb.Fill = $cCarte; $cb.Radius = S 12; $cb.Location = Pt 0 52; $cb.Size = Sz 936 360
$pB.Controls.Add($cb)
# La barre de défilement Windows (claire) est masquée : la zone de texte est plus large que son cadre ; la molette fait défiler
$clip = New-Object Windows.Forms.Panel; $clip.BackColor = $cCarte; $clip.Location = Pt 16 12; $clip.Size = Sz 904 336
$cb.Controls.Add($clip)
$rtb = New-Object Windows.Forms.RichTextBox
$rtb.ReadOnly = $true; $rtb.BorderStyle = "None"; $rtb.ScrollBars = "Vertical"; $rtb.WordWrap = $true; $rtb.DetectUrls = $true
$rtb.BackColor = $cCarte; $rtb.ForeColor = $cTexte2; $rtb.Location = New-Object Drawing.Point(0, 0); $rtb.Cursor = "Arrow"
$rtb.Size = New-Object Drawing.Size(((S 904) + [Windows.Forms.SystemInformation]::VerticalScrollBarWidth + 2), (S 336))
$clip.Controls.Add($rtb)
$rtb.Add_LinkClicked({ param($s, $e) try { Start-Process $e.LinkText } catch {} })
# Mise en forme : "=== X ===" titre violet, "/!\" avertissement orange, 1re ligne en grand
$fTitre = Police 15 "Bold"; $fTexte = Police 13; $fGrand = Police 17 "Bold"; $fInfo = Police 13 "Regular" "Consolas"
function Remplir-Bios {
  if (-not $script:texteBios) {
    try { $script:texteBios = Get-GuideBios $matBios }
    catch { $script:texteBios = "Le guide personnalisé n'a pas pu être généré ($($_.Exception.Message)).`r`nUtilise le guide générique : guides\Guide-BIOS.txt" }
  }
  $texte = [Text.StringBuilder]::new()
  $styles = [Collections.Generic.List[object]]::new()
  foreach ($ligne in ($script:texteBios -split "`r?`n")) {
    $policeLigne = $null
    if ($texte.Length -eq 0) { $policeLigne = $fGrand; $couleur = $cBlanc }
    elseif ($ligne -match '^=== (.+) ===$') { $ligne = "`n" + $matches[1]; $policeLigne = $fTitre; $couleur = $cAccentClair }
    elseif ($ligne -match '^/!\\ ') { $ligne = ([string][char]0x26A0) + " " + $ligne.Substring(4); $policeLigne = $fTexte; $couleur = $cOrange }
    elseif ($ligne -match '^[^ /=][^:]{8,18}: ') { $policeLigne = $fInfo; $couleur = $cBlanc }
    if ($policeLigne) { $styles.Add(@{ Debut = $texte.Length; Longueur = $ligne.Length; Police = $policeLigne; Couleur = $couleur }) }
    [void]$texte.Append($ligne).Append("`n")
  }
  $rtb.Text = $texte.ToString()
  $rtb.SelectAll(); $rtb.SelectionFont = $fTexte; $rtb.SelectionColor = $cTexte2
  foreach ($style in $styles) {
    $rtb.Select($style.Debut, $style.Longueur)
    $rtb.SelectionFont = $style.Police; $rtb.SelectionColor = $style.Couleur
  }
  $rtb.Select(0, 0); $rtb.ScrollToCaret()
}
$bExport.Add_Click({
  try { $c = Export-GuideBios $matBios -Ouvrir; Log "Guide BIOS exporté : $c" }
  catch { [void](Boite ((T "Export impossible") + " : $($_.Exception.Message)") "OK" "Error") }
})
$bSupport.Add_Click({ if ($profilBios -and $profilBios.UrlSupport) { Start-Process $profilBios.UrlSupport; Log "Page support ouverte : $($profilBios.UrlSupport)" } })
$bFw.Add_Click({
  if (-not $uefi) { return }
  if ($script:enCours) { [void](Boite (T "Attends la fin de l'opération en cours.")); return }
  $q = T "Le PC va redémarrer MAINTENANT et ouvrir directement le BIOS (UEFI).`n`nEnregistre et ferme tes fichiers ouverts avant de continuer.`nDans le BIOS : F10 pour sauvegarder et quitter.`n`nRedémarrer dans le BIOS ?"
  if ((Boite $q "YesNo" "Warning") -eq "Yes") {
    Log "Redémarrage dans le BIOS (shutdown /r /fw /t 0)."
    $out = & shutdown.exe /r /fw /t 0 2>&1
    if ($LASTEXITCODE -ne 0) { [void](Boite ((T "Windows a refusé le redémarrage direct dans le BIOS ({0}).`nUtilise la touche indiquée dans le guide au démarrage.") -f "$out") "OK" "Warning") }
  }
})

# ===================== PAGE JOURNAL =====================
$pJ = NouvellePage "journal" "Journal" "Tout ce qui a été fait, en direct."
$cj = New-Object LkCard; $cj.Fill = $cCarte; $cj.Radius = S 12; $cj.Location = Pt 0 0; $cj.Size = Sz 936 402
$pJ.Controls.Add($cj)
$log = New-Object Windows.Forms.TextBox
$log.Multiline = $true; $log.ReadOnly = $true; $log.ScrollBars = "Vertical"; $log.BorderStyle = "None"; $log.WordWrap = $true
$log.BackColor = $cCarte; $log.ForeColor = $cTexte2; $log.Font = Police 12 "Regular" "Consolas"
$log.Location = Pt 14 12; $log.Size = Sz 908 378
$cj.Controls.Add($log)
# v5.1 : exporter le journal (fichier texte, à joindre si quelque chose s'est mal passé)
$bExport = Bouton $pJ "Exporter le journal" 0 414 200 40 -Principal; $bExport.Icon = "download"
$bDosJ = Bouton $pJ "Ouvrir le dossier des journaux" 212 414 260 40
$lExport = Lbl $pJ "" 486 424 450 22 (Police 12) $cGris $cFond
function Exporter-Journal {
  $nom = "LuKZyR-journal-" + (Get-Date -Format "yyyyMMdd-HHmm") + ".txt"
  $dest = $null
  if ($env:LK_TEST -or $TestAuto) { try { if (-not (Test-Path -LiteralPath $dossierJournal)) { [void](New-Item -ItemType Directory -Path $dossierJournal -Force) } } catch {}; $dest = Join-Path $dossierJournal $nom }
  else {
    $dlg = New-Object Windows.Forms.SaveFileDialog; $dlg.FileName = $nom; $dlg.Filter = (T "Fichier texte") + " (*.txt)|*.txt"
    $dlg.InitialDirectory = [Environment]::GetFolderPath("Desktop")
    if ($dlg.ShowDialog($f) -eq "OK") { $dest = $dlg.FileName }
  }
  if (-not $dest) { return }
  try {
    $entete = "LuKZyR Optimisation $(Version-Affichee) (build $VersionInterne) - " + (Get-Date -Format "dd/MM/yyyy HH:mm") + "`r`n$cpuNom / $(if ($gpuNom) { $gpuNom } else { '-' }) / $ramGo $uGo / $osNom $osVer`r`n`r`n"
    [IO.File]::WriteAllText($dest, $entete + $log.Text, (New-Object Text.UTF8Encoding $true))
    $lExport.ForeColor = $cVert; $lExport.Text = (T "Enregistré") + " : " + [IO.Path]::GetFileName($dest)
    Log ((T "Journal exporté") + " : $dest")
  } catch {
    $lExport.ForeColor = $cRouge; $lExport.Text = (T "Impossible d'enregistrer") + " : $($_.Exception.Message)"
    Log ((T "Impossible d'enregistrer") + " : $dest - $($_.Exception.Message)")
    if (-not $env:LK_TEST) { [void](Boite ((T "Impossible d'enregistrer") + " :`n$dest`n`n$($_.Exception.Message)") "OK" "Error") }
  }
}
$bExport.Add_Click({ Exporter-Journal })
$bDosJ.Add_Click({ Ouvrir-Dossier $dossierJournal })
$log.Add_HandleCreated({ try { [void][LkNative]::SetWindowTheme($this.Handle, $(if ($script:themeClair) { "Explorer" } else { "DarkMode_Explorer" }), $null) } catch {} })

# ===================== TABLEAU DE BORD =====================
Etape-Chargement 88 95 "Tableau de bord..."
$pAccueil = New-Object LkPanel; $pAccueil.Location = Pt 0 0; $pAccueil.Size = Sz 1000 604; $pAccueil.BackColor = $cFond; $pAccueil.Visible = $false
$main.Controls.Add($pAccueil)
$pages["accueil"] = @{ Panel = $pAccueil; Titre = "Tableau de bord"; Sous = ""; Construire = $null; Construite = $true }
$script:pageParPanneau[$pAccueil] = "accueil"
$transp = [Drawing.Color]::Transparent
# --- v5.8 (interface « barre latérale ») : salutation + état du PC, boutons Rapport / Optimiser ---
$hr = (Get-Date).Hour
$prenom = "$env:USERNAME".Trim(); if ($prenom.Length -gt 1) { $prenom = $prenom.Substring(0, 1).ToUpper() + $prenom.Substring(1) }
$lSalut = Lbl $pAccueil (((T $(if ($hr -ge 5 -and $hr -lt 18) { "Bonjour" } else { "Bonsoir" })) + " $prenom").Trim()) 26 16 540 20 (Police 12.5 "Bold") $cGris $cFond
# Un seul flux de texte : la couleur ne doit pas créer un intervalle entre les mots.
$lEtat = New-Object Windows.Forms.RichTextBox
$lEtat.Location = Pt 24 38; $lEtat.Size = Sz 500 43; $lEtat.Font = Police 25 "Bold"
$lEtat.BorderStyle = "None"; $lEtat.BackColor = $cFond; $lEtat.ForeColor = $cBlanc
$lEtat.ReadOnly = $true; $lEtat.Multiline = $false; $lEtat.ScrollBars = "None"
$lEtat.TabStop = $false; $lEtat.DetectUrls = $false; $lEtat.Cursor = "Default"
$lEtat.AccessibleRole = "StaticText"; $pAccueil.Controls.Add($lEtat)

function Maj-TitreAccueil($debut, $suite) {
  $prefixe = (T $debut).TrimEnd() + " "
  $accent = (T $suite).TrimStart()
  $titre = $prefixe + $accent
  if ($lEtat.Text -ceq $titre -and $lEtat.Tag -eq $script:cVif.ToArgb()) { return }
  $lEtat.Text = $titre
  $lEtat.Select(0, $prefixe.Length); $lEtat.SelectionColor = $script:cBlanc
  $lEtat.Select($prefixe.Length, $accent.Length); $lEtat.SelectionColor = $script:cVif
  $lEtat.Select(0, 0)
  $lEtat.AccessibleName = $titre; $lEtat.Tag = $script:cVif.ToArgb()
}
$bRapH = Bouton $pAccueil "Rapport système" 536 30 176 40; $bRapH.Icon = "file-text"
$bRapH.Add_Click({ Exporter-Rapport }); $tip.SetToolTip($bRapH, (T "Matériel, pilotes, Windows et réglages appliqués dans un fichier HTML + texte sur le Bureau. Rien n'est envoyé."))
$bOpti = Bouton $pAccueil "Voir les réglages recommandés" 720 30 256 40 -Principal; $bOpti.Icon = "zap"
$bOpti.Add_Click({ Optimiser }); $tip.SetToolTip($bOpti, (T "Consulte les changements avant de décider de les appliquer."))
# --- Carte « Score d'optimisation » (anneau) + 4 lignes d'état ---
$hero = New-Object LkHero; $hero.Location = Pt 24 92; $hero.Size = Sz 560 204; $hero.Radius = S 16
$hero.BackColor = $cFond; $hero.Fill = $cCarte; $hero.Border = $cBord
$hero.GlowRect = New-Object Drawing.Rectangle((S 300), (S -170), (S 380), (S 380)); $hero.GlowAlpha = 30
$pAccueil.Controls.Add($hero)
$hT = Lbl $hero "SCORE D'OPTIMISATION" 24 14 300 18 (Police 10.5 "Bold") $cAccentClair $transp
$hD = Lbl $hero "Point de restauration + sauvegarde de tes réglages avant d'appliquer le profil." 24 180 512 16 (Police 11) $cGris2 $transp
$hero.ProgRect = New-Object Drawing.Rectangle((S 24), (S 198), (S 512), (S 3))
$texteHero = $hD.Text
$orb = New-Object LkOrb; $orb.Location = Pt 20 38; $orb.Size = Sz 136 136; $orb.Score = 0; $orb.Cursor = "Default"
$orb.Font = Police 32 "Bold"; $orb.SmallFont = Police 13.5 "Bold"; $orb.SubFont = Police 11; $orb.ForeColor = $cBlanc
$orb.Text = "–"; $orb.Sub = "/ 100"
$hero.Controls.Add($orb)
# --- Carte « Profils en 1 clic » ---
$cProf = New-Object LkCard; $cProf.Fill = $cCarte; $cProf.Radius = S 16; $cProf.Location = Pt 600 92; $cProf.Size = Sz 376 204
$pAccueil.Controls.Add($cProf)
Section $cProf 6 "PROFILS"; $script:derniereSection.Left = S 18; $script:derniereSection.Width = S 340; $script:derniereSection.BackColor = $cCarte
$pillules = [ordered]@{}; $yp = 44
$iconesProfils = @{ gaming = "gamepad"; equilibre = "gauge"; portable = "power" }
foreach ($k in $profils.Keys) {
  $pl = New-Object LkPill; $pl.Font = Police 13.5 "Bold"; $pl.SubFont = Police 11.5; $pl.Radius = S 10; $pl.SubRight = $true; $pl.Icon = $iconesProfils[$k]
  $pl.Text = (T $profils[$k].Nom)
  $n = $profils[$k].On.Count
  $pl.Sub = $(if ($script:langue -eq "en") { "$n settings" } else { "$n réglages" }) + $(if ($k -eq "portable" -and $portable) { " · " + (T "conseillé") } else { "" })
  $pl.Location = Pt 16 $yp; $pl.Size = Sz 344 46; $pl.Tag = $k
  $pl.Add_Click({ Choisir-Profil $this.Tag })
  $cProf.Controls.Add($pl); $pillules[$k] = $pl; $yp += 52
}

# --- v5.7 : moniteur en direct (CPU, GPU, RAM, disque) ---
# CPU et RAM : 2 appels Windows instantanés ; GPU, mémoire vidéo et température : lus par LkMonitor sur un fil
# d'arrière-plan, SEULEMENT quand le Tableau de bord est affiché (rien du tout sur les autres pages ou réduit).
Section $pAccueil 304 "EN DIRECT"; $script:derniereSection.Left = S 26; $script:derniereSection.Width = S 948
function Stat($i, $cle, $valeur, $icone, [switch]$Barre) {
  $c = New-Object LkCard; $c.Fill = $cCarte; $c.Radius = S 14
  $c.Location = Pt (24 + $i * 240) 329; $c.Size = Sz 232 112
  [void](Icone $c $icone 14 14 34 34 18 $cAccentClair $cCarte -Puce $cAccent)
  [void](Lbl $c $cle 56 14 164 18 (Police 11 "Bold") $cGris $cCarte)
  $v = Lbl $c $valeur 56 32 166 18 (Police 11) $cGris2 $cCarte
  $p = Lbl $c "" 14 54 204 40 (Police 27 "Bold") $cBlanc $cCarte; $p.TextAlign = "MiddleLeft"
  $b = $null; $sp = $null
  if ($Barre) { $b = New-Object LkBar; $b.Location = Pt 16 98; $b.Size = Sz 200 6; $b.Fill = $cAccent; $b.Fill2 = $cCyan; $b.Track = $cPiste; $c.Controls.Add($b) }
  else { $sp = New-Object LkSpark; $sp.Location = Pt 10 90; $sp.Size = Sz 212 18; $c.Controls.Add($sp) }
  $pAccueil.Controls.Add($c)
  return @{ Carte = $c; Pct = $p; Val = $v; Barre = $b; Spark = $sp }
}
$stCpu = Stat 0 "PROCESSEUR" $cpuCourt "cpu"
$stGpu = Stat 1 "CARTE GRAPHIQUE" (Gpu-SousTitre) "monitor"
$stRam = Stat 2 "MÉMOIRE" "$ramGo $uGo" "memory"
$stC   = Stat 3 ((T "DISQUE") + " $($env:SystemDrive)") "" "drive" -Barre
foreach ($s in $stCpu, $stGpu, $stRam, $stC) { $tip.SetToolTip($s.Carte, (T "Mesures en direct, mises à jour toutes les 1,5 s quand le Tableau de bord est affiché.")) }
$script:statsVues = $false
$script:tempsLhm = @{ Cpu = $null; Gpu = $null; Lu = [datetime]::MinValue; EnCours = $false }
function Pct($lbl, $v, $sfx = " %") { if ($script:statsVues) { $lbl.Text = "$v$sfx" } else { [LkAnim]::CountTo($lbl, [int]$v, $sfx, 700) } }
function Maj-Moniteur {
  $actif = $f.Visible -and ($script:pageActive -eq "accueil") -and ($f.WindowState -ne "Minimized")
  if ($actif -eq $tStats.Enabled) { return }
  [LkMonitor]::Wanted = $actif
  if ($actif) {
    [LkMonitor]::Start(); $tStats.Start()
    if (-not $script:statsVues) { MajStats }
  } else { $tStats.Stop() }
}
# Températures LibreHardwareMonitor (s'il est ouvert) : lecture en arrière-plan toutes les 10 s au plus
$codeTempsLhm = {
  $r = @{ Cpu = $null; Gpu = $null }
  foreach ($ns in "root/LibreHardwareMonitor", "root/OpenHardwareMonitor") {
    try {
      $cap = @(Get-CimInstance -Namespace $ns -ClassName Sensor -Filter "SensorType='Temperature'" -ErrorAction Stop)
      if (-not $r.Cpu) { $c = $cap | Where-Object { "$($_.Identifier)" -match 'cpu' -and "$($_.Name)" -match 'Tctl|Tdie|Package|Core Average' } | Select-Object -First 1; if ($c -and $c.Value -gt 15 -and $c.Value -lt 115) { $r.Cpu = [math]::Round([double]$c.Value) } }
      if (-not $r.Gpu) { $c = $cap | Where-Object { "$($_.Identifier)" -match 'gpu' -and "$($_.Name)" -match '^(GPU Core|GPU Hot ?Spot|Hot ?Spot|GPU Edge|Edge)$' } | Sort-Object { if ("$($_.Name)" -eq 'GPU Core') { 0 } else { 1 } } | Select-Object -First 1; if ($c -and $c.Value -gt 15 -and $c.Value -lt 115) { $r.Gpu = [math]::Round([double]$c.Value) } }
    } catch {}
  }
  $r
}
function MajStats {
  $cl = [LkNative]::CpuLoad(); if ($cl -ge 0) { $stCpu.Spark.Push($cl); Pct $stCpu.Pct $cl }
  $rl = [LkNative]::RamLoad()
  if ($rl -ge 0) { $stRam.Spark.Push($rl); Pct $stRam.Pct $rl; if ($ramGo) { $stRam.Val.Text = ("{0:N1} / {1} $uGo " -f ($ramGo * $rl / 100.0), $ramGo) + (T "utilisés") + $(if ($ramMhz) { " · $ramMhz MHz" } else { "" }) } }
  $gl = [LkMonitor]::Gpu
  if ($gl -ge 0) { $stGpu.Spark.Push($gl); Pct $stGpu.Pct $gl } elseif (-not $stGpu.Pct.Text) { $stGpu.Pct.Text = "–" }
  # températures : LibreHardwareMonitor (si ouvert), sinon zone thermique Windows (rare sur Ryzen de bureau)
  if (-not $script:tempsLhm.EnCours -and ((Get-Date) - $script:tempsLhm.Lu).TotalSeconds -ge 10) {
    $script:tempsLhm.Lu = Get-Date
    if (@([Diagnostics.Process]::GetProcessesByName("LibreHardwareMonitor")).Count -or @([Diagnostics.Process]::GetProcessesByName("OpenHardwareMonitor")).Count) {
      $script:tempsLhm.EnCours = $true
      En-Fond "temperatures" $codeTempsLhm @{} { param($r) $script:tempsLhm.EnCours = $false; if ($r) { $script:tempsLhm.Cpu = $r.Cpu; $script:tempsLhm.Gpu = $r.Gpu } }
    } else { $script:tempsLhm.Cpu = $null; $script:tempsLhm.Gpu = $null }
  }
  $tc = if ($script:tempsLhm.Cpu) { $script:tempsLhm.Cpu } elseif ([LkMonitor]::Temp -gt 0) { [LkMonitor]::Temp } else { $null }
  $stCpu.Val.Text = $cpuCourt + $(if ($tc) { " · $tc °C" } else { "" })
  # v5.13 : sous-titre = nom court de la carte (plus la VRAM ; elle reste dans Matériel)
  $txtG = Gpu-SousTitre
  if ($script:tempsLhm.Gpu) { $txtG += " · $($script:tempsLhm.Gpu) °C" }
  $stGpu.Val.Text = $txtG
  try {
    $dC = [IO.DriveInfo]::new($env:SystemDrive)
    $libreOctets = $dC.AvailableFreeSpace; $totalOctets = $dC.TotalSize
    $libre = [math]::Round($libreOctets / 1GB); $pc = [int](100 - 100 * $libreOctets / $totalOctets)
    $stC.Val.Text = "$libre " + (T "Go libres sur") + " $([math]::Round($totalOctets / 1GB)) $uGo"
    $stC.Barre.Value = $pc; Pct $stC.Pct $pc
    if (-not $script:statsVues) { $tip.SetToolTip($stC.Pct, (T "Espace utilisé sur le disque système")) }   # v5.15 : une fois (avant : toutes les 1,5 s)
  } catch {}
  $script:statsVues = $true
}
[void][LkNative]::CpuLoad()
$tStats = New-Object Windows.Forms.Timer; $tStats.Interval = 1500
# Maj-Moniteur ne laisse tourner le minuteur que sur le tableau de bord visible.
$tStats.Add_Tick({ MajStats })

# --- Bandeau d'alertes (données réelles) ---
function Alerte($i) {
  # v5.8 : 4 lignes d'état à droite de l'anneau de score
  $a = New-Object LkTint; $a.Radius = S 8; $a.Location = Pt 172 (42 + $i * 33) ; $a.Size = Sz 368 29; $a.BackColor = $transp
  $ic = Icone $a "" 4 0 22 29 15 $cVert $transp
  $tx = Lbl $a "" 30 0 250 29 (Police 12) $cTexte2 $transp; $tx.TextAlign = "MiddleLeft"
  $ln = Lbl $a "" 262 0 100 29 (Police 11.5 "Bold") $cVert $transp; $ln.TextAlign = "MiddleRight"; $ln.Cursor = "Hand"
  $hero.Controls.Add($a)
  $al = @{ Carte = $a; Icone = $ic; Texte = $tx; Lien = $ln; Action = $null }
  $ln.Tag = $al; $ln.Add_Click({ if ($this.Tag.Action) { & $this.Tag.Action } })
  return $al
}
function Regler-Alerte($al, $glyphe, $couleur, $texte, $lien, $action) {
  $neuf = ($al.Texte.Text -ne $texte)
  $al.Carte.Accent = $couleur; $al.Icone.Text = [string][char]$glyphe; $al.Icone.ForeColor = $couleur
  $al.Texte.Text = $texte; $al.Lien.Text = $lien; $al.Lien.ForeColor = $couleur; $al.Action = $action
  $al.Texte.Width = $al.Carte.Width - (S 28) - $(if ($lien) { (Largeur $lien $al.Lien.Font) + (S 16) } else { S 12 })
  $al.Carte.Invalidate()
  if ($neuf -and $al.Carte.Visible -and [LkAnim]::On) {
    # v5.3 : nouvelle alerte = fondu du fond et du texte
    $al.Carte.Apparaitre()
    [LkAnim]::FadeFore($al.Texte, $cFond, $cTexte2, 320); if ($lien) { [LkAnim]::FadeFore($al.Lien, $cFond, $couleur, 320) }; [LkAnim]::FadeFore($al.Icone, $cFond, $couleur, 320)
  }
}
$alScore = Alerte 0; $alDem = Alerte 1; $alOpt = Alerte 2; $alSante = Alerte 3
$cViolet = $cAccentClair   # suit le thème (plus foncé en clair)
# v5.1 : les lectures (démarrage, disques) se font en arrière-plan ; le bandeau se remplit ensuite
$codeDisques = {
  $pb = @(Get-PhysicalDisk | Where-Object { "$($_.HealthStatus)" -ne "Healthy" } | ForEach-Object { "$($_.FriendlyName)" })
  $vols = @(Get-Volume | Where-Object { $_.DriveLetter -and $_.DriveType -eq "Fixed" -and $_.Size -gt 0 } | Sort-Object { $_.SizeRemaining / $_.Size })
  $pire = $vols | Select-Object -First 1
  @{ Problemes = $pb; Lettre = "$($pire.DriveLetter)"; PcLibre = $(if ($pire) { [math]::Round(100 * $pire.SizeRemaining / $pire.Size) } else { 100 }) }
}
function Alerte-Demarrage($r) {
  if (-not $r) { return }
  $l = @($r.Liste | Where-Object { $_.Actif -and -not $_.Protege -and $_.Impact -eq "élevé" })
  $script:scoreDem = $l.Count; try { Maj-Score } catch {}
  if ($l.Count) { Regler-Alerte $alDem 0xE7BA $cOrange ((T "{0} appli(s) lourde(s) au démarrage") -f $l.Count) (T "Voir") { Afficher "demarrage" } }
  else { Regler-Alerte $alDem 0xE73E $cVert (T "Démarrage léger : rien de lourd") (T "Voir") { Afficher "demarrage" } }
}
function Alerte-Disques($d) {
  if ($d) { $script:scoreDisques = -not @($d.Problemes).Count; try { Maj-Score } catch {} }
  if (-not $d) { return }
  if (@($d.Problemes).Count) { Regler-Alerte $alSante 0xE783 $cRouge ((T "Disque à surveiller : {0}") -f @($d.Problemes)[0]) (T "Santé") { Afficher "sante" } }
  elseif ($d.PcLibre -lt 10) { Regler-Alerte $alSante 0xE783 $cRouge ((T "{0}: presque plein ({1} % libre)") -f $d.Lettre, $d.PcLibre) (T "Santé") { Afficher "sante" } }
  elseif ($d.PcLibre -lt 20) { Regler-Alerte $alSante 0xE7BA $cOrange ((T "{0}: {1} % libre seulement") -f $d.Lettre, $d.PcLibre) (T "Santé") { Afficher "sante" } }
  else { Regler-Alerte $alSante 0xE95E $cVert (T "Disques en bonne santé") (T "Santé") { Afficher "sante" } }
}
function Maj-Alertes {
  # 1. Applis lourdes au démarrage (lu en arrière-plan)
  if (-not $script:alertesInit) { $script:alertesInit = $true; Regler-Alerte $alDem 0xE895 $cAccentClair (T "Lecture du démarrage...") "" $null; Regler-Alerte $alSante 0xE895 $cAccentClair (T "Lecture des disques...") "" $null }
  En-Fond "alertes-demarrage" $codeDemarrage (Vars-Demarrage $false) { param($r) Alerte-Demarrage $r }
  # v5.14 : Réparer et Diagnostic lus en arrière-plan (score, rapport système ; pages remplies dès l'ouverture)
  # v5.15 : 6 s plus tard (avant : en même temps que le démarrage, les disques et la mise à jour = 5 lectures d'un coup,
  #         fenêtre moins réactive juste après l'ouverture). Ouvrir l'une de ces pages lance sa lecture tout de suite.
  if (-not $script:reparRes -or -not $script:diagRes) { $tLecturesDifferees.Stop(); $tLecturesDifferees.Start() }
  Maj-AlerteOptim
  En-Fond "alertes-disques" $codeDisques @{} { param($d) Alerte-Disques $d }
}
$tLecturesDifferees = New-Object Windows.Forms.Timer; $tLecturesDifferees.Interval = 6000
$tLecturesDifferees.Add_Tick({ $tLecturesDifferees.Stop(); if (-not $script:reparRes) { try { Lancer-Reparer } catch {} }; if (-not $script:diagRes) { try { Lancer-Diagnostic } catch {} } })
# v5.3 : alerte « dernière optimisation » seule, rafraîchie tout de suite à la fin d'OPTIMISER / Tout annuler
function Maj-AlerteOptim {
  # Dernière optimisation (annulable tant que la sauvegarde existe)
  $sauv = Test-Path (Join-Path $env:ProgramData "Lukzyr\sauvegarde-reglages.json")
  $der = "$((Get-ItemProperty -Path $cleConfig -Name DerniereOptimisation -ErrorAction Ignore).DerniereOptimisation)"
  if (-not $der -and $sauv) { $der = (Get-Item (Join-Path $env:ProgramData "Lukzyr\sauvegarde-reglages.json")).LastWriteTime.ToString("dd/MM HH:mm") }
  if ($der -and $sauv) { Regler-Alerte $alOpt 0xE930 $cVert ((T "Optimisé le {0} · annulable") -f $der) (T "Tout annuler") { Tout-Annuler } }
  elseif ($der) { Regler-Alerte $alOpt 0xE930 $cVert ((T "Dernière optimisation le {0}") -f $der) "" $null }
  else { Regler-Alerte $alOpt 0xE946 $cAccentClair (T "Pas encore optimisé : choisis un profil") "" $null }
}

# ===================== v5.8 : SCORE D'OPTIMISATION (honnête, lecture seule) =====================
# Calculé UNIQUEMENT à partir de ce qui est lu sur ce PC : 10 réglages vérifiés dans le registre (70 points),
# applis lourdes au démarrage (10), espace libre du disque système (10), santé des disques (5), âge du pilote
# graphique (5). Une mesure pas encore lue (démarrage, disques, pilote) n'est pas comptée du tout (ni pour, ni
# contre). VBS n'est pas compté : c'est un compromis sécurité / performance, pas un « mieux ».
# v5.15 : lecture directe (.NET) : plus rapide que Get-ItemProperty et ne remplit plus $Error quand la valeur n'existe pas
function Lire-Reg($chemin, $nom) {
  $k = $null
  try {
    if ($chemin -match '^(HKLM|HKCU):\\(.+)$') {
      $ruche = if ($matches[1] -eq 'HKLM') { [Microsoft.Win32.RegistryHive]::LocalMachine } else { [Microsoft.Win32.RegistryHive]::CurrentUser }
      $k = [Microsoft.Win32.RegistryKey]::OpenBaseKey($ruche, [Microsoft.Win32.RegistryView]::Default).OpenSubKey($matches[2])
      if ($k) { return $k.GetValue($nom) }
      return $null
    }
    if (Test-Path -LiteralPath $chemin) { $p = Get-ItemProperty -LiteralPath $chemin -ErrorAction SilentlyContinue; if ($p) { return $p.$nom } }
    $null
  } catch { $null } finally { if ($k) { $k.Close() } }
}
$script:scoreDem = $null; $script:scoreDisques = $null; $script:scoreDetail = @()
$testsScore = @(
  # v5.14 : valeur réellement présente exigée (absente = pas compté comme réglé)
  @("Mode Jeu", { (Lire-Reg "HKCU:\Software\Microsoft\GameBar" "AutoGameModeEnabled") -eq 1 }),
  @("Captures de jeu en arrière-plan coupées", { (Lire-Reg "HKCU:\System\GameConfigStore" "GameDVR_Enabled") -eq 0 }),
  @("Planification GPU à accélération matérielle", { (Lire-Reg "HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers" "HwSchMode") -eq 2 }),
  # v5.14 : « GPU Priority » n'est plus écrit (inutilisé selon Microsoft) : on vérifie SystemResponsiveness
  @("Priorité aux jeux", { (Lire-Reg "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile" "SystemResponsiveness") -eq 10 }),
  @("Souris sans accélération", { "$(Lire-Reg 'HKCU:\Control Panel\Mouse' 'MouseSpeed')" -eq "0" }),
  @("Optimisations des jeux en fenêtre", { "$(Lire-Reg 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences' 'DirectXUserGlobalSettings')" -match 'SwapEffectUpgradeEnable=1' }),
  @("Télémétrie réduite", { $v = Lire-Reg "HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection" "AllowTelemetry"; ($null -ne $v) -and ($v -le 1) }),
  @("Applis de démarrage sans délai", { (Lire-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Serialize" "StartupDelayInMSec") -eq 0 }),
  @("Edge sans préchargement", { (-not (Test-Path -LiteralPath (Join-Path ${env:ProgramFiles(x86)} "Microsoft\Edge\Application\msedge.exe"))) -or ((Lire-Reg "HKLM:\SOFTWARE\Policies\Microsoft\Edge" "StartupBoostEnabled") -eq 0) }),
  @("Assistant de stockage", { (Lire-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\StorageSense\Parameters\StoragePolicy" "01") -eq 1 })
)
function Calculer-Score {
  $pts = 0.0; $max = 0.0; $det = @(); $ok = 0
  foreach ($ts in $testsScore) {
    $r = $false; try { $r = [bool](& $ts[1]) } catch {}
    if ($r) { $ok++; $pts += 7 }; $max += 7
    $det += , @($r, (T $ts[0]), $(if ($r) { 7 } else { 0 }), 7)
  }
  if ($null -ne $script:scoreDem) { $p = [math]::Max(0, 10 - 3 * $script:scoreDem); $pts += $p; $max += 10; $det += , @(($script:scoreDem -eq 0), ((T "Applis lourdes au démarrage") + " : $($script:scoreDem)"), $p, 10) }
  try {
    $dC = New-Object IO.DriveInfo($env:SystemDrive); $pl = [math]::Round(100 * $dC.AvailableFreeSpace / [math]::Max([long]1, $dC.TotalSize))
    $p = if ($pl -ge 20) { 10 } elseif ($pl -ge 10) { 5 } else { 0 }; $pts += $p; $max += 10
    $det += , @(($p -eq 10), ((T "Espace libre sur {0}") -f $env:SystemDrive) + " : $pl %", $p, 10)
  } catch {}
  if ($null -ne $script:scoreDisques) { $p = if ($script:scoreDisques) { 5 } else { 0 }; $pts += $p; $max += 5; $det += , @([bool]$script:scoreDisques, (T "Disques en bonne santé"), $p, 5) }
  # v5.14 : réglages nuisibles d'autres optimiseurs (Système > Réparer) et diagnostic du matériel, une fois lus
  if ($null -ne $script:scoreReparer) { $p = if ($script:scoreReparer -eq 0) { 5 } else { 0 }; $pts += $p; $max += 5; $det += , @(($p -eq 5), ((T "Aucun réglage nuisible d'un autre optimiseur") + " : $($script:scoreReparer)"), $p, 5) }
  if ($null -ne $script:scoreDiag) { $p = if ($script:scoreDiag -eq 0) { 5 } else { 0 }; $pts += $p; $max += 5; $det += , @(($p -eq 5), ((T "Diagnostic du matériel sans alerte") + " : $($script:scoreDiag)"), $p, 5) }
  $ag = @($script:infosPilotes | Where-Object { $_.Age -ge 0 } | Select-Object -First 1)
  if ($ag.Count) { $p = if ($ag[0].Age -le 180) { 5 } else { 0 }; $pts += $p; $max += 5; $det += , @(($p -eq 5), ((T "Pilote graphique de moins de 6 mois") + " (" + ((T "{0} jours") -f $ag[0].Age) + ")"), $p, 5) }
  $score = if ($max -gt 0) { [int][math]::Round(100 * $pts / $max) } else { 0 }
  return @{ Score = $score; Ok = $ok; Total = $testsScore.Count; Detail = $det }
}
function Maj-Score {
  $r = Calculer-Score; $script:scoreDetail = $r.Detail; $script:score = $r.Score
  if (-not $script:enCours) { $orb.Text = "$($r.Score)"; $orb.Sub = "/ 100"; $orb.SetScore($r.Score / 100.0) }
  $e = if ($r.Score -ge 80) { @("Ton PC est en ", "bonne forme") } elseif ($r.Score -ge 55) { @("Ton PC est ", "presque optimisé") } else { @("Ton PC peut ", "aller plus vite") }
  $script:fragmentsTitreAccueil = $e
  Maj-TitreAccueil $e[0] $e[1]
  $coul = if ($r.Ok -eq $r.Total) { $cVert } elseif ($r.Ok -ge [math]::Ceiling($r.Total / 2)) { $cAccentClair } else { $cOrange }
  Regler-Alerte $alScore $(if ($r.Ok -eq $r.Total) { 0xE73E } else { 0xE945 }) $coul ((T "{0}/{1} réglages recommandés en place") -f $r.Ok, $r.Total) (T "Détails") { Afficher-DetailScore }
  $tip.SetToolTip($orb, (T "Score calculé seulement avec ce qui est lu sur ce PC. Clique sur « Détails » pour voir chaque point."))
}
function Afficher-DetailScore {
  $l = @($script:scoreDetail | ForEach-Object { $(if ($_[0]) { "✓ " } else { "✗ " }) + $_[1] + "   (" + $_[2] + "/" + $_[3] + ")" })
  $msg = ((T "Score d'optimisation : {0}/100") -f $script:score) + "`n`n" + ($l -join "`n") + "`n`n" + (T "Seul ce qui est lu sur ce PC compte. Une mesure pas encore lue n'est pas comptée. VBS n'est pas compté : c'est un compromis sécurité / performance.")
  [void](Boite $msg)
}

function Maj-Tuiles { }   # v5.8 : tuiles supprimées (remplacées par la barre latérale)
# v5.7 : accès rapide aux nouveautés
Section $pAccueil 446 "ACCÈS RAPIDE"; $script:derniereSection.Left = S 26; $script:derniereSection.Width = S 948
$rapides = @{}
$defRapides = @(
  @("session", "gamepad", "Session de jeu", "Ferme les applis en jeu"),
  @("espace", "pie", "Espace disque", "Ce qui prend de la place"),
  @("demarrage", "sliders", "Démarrage", "Applis au démarrage"),
  @("nettoyage", "sparkles", "Nettoyage", "Windows plus léger")
)
for ($i = 0; $i -lt $defRapides.Count; $i++) {
  $d = $defRapides[$i]
  $c = New-Object LkCard; $c.Fill = $cCarte; $c.HoverFill = $cCarteSurvol; $c.Radius = S 12
  $c.Location = Pt (24 + $i * 240) 475; $c.Size = Sz 232 64; $c.Cursor = "Hand"; $c.Tag = $d[0]
  $ic = Icone $c $d[1] 12 14 36 36 20 $cAccentClair $cCarte
  $tt = Lbl $c $d[2] 54 12 150 22 (Police 13.5 "Bold") $cBlanc $cCarte
  $ts = Lbl $c $d[3] 54 34 152 18 (Police 11) $cGris $cCarte
  $ta = Icone $c "chevron" 204 17 22 30 15 $cGris2 $cCarte
  foreach ($el in $c, $ic, $tt, $ts, $ta) {
    $el.Cursor = "Hand"; $el.Tag = $d[0]
    $el.Add_Click({ switch ($this.Tag) { "session" { Afficher "session" } "espace" { Afficher "espace" } "demarrage" { Afficher "demarrage" } "nettoyage" { Afficher-Groupe "nettoyage" } } })
    Survol-Carte $el
  }
  $pAccueil.Controls.Add($c); $rapides[$d[0]] = $ts
}


# ===================== BARRE DU BAS (pages de section) =====================
$barreBas = New-Object LkPanel; $barreBas.Location = Pt 0 548; $barreBas.Size = Sz 1000 56; $barreBas.BackColor = $cTitre
$main.Controls.Add($barreBas)
$trait = New-Object Windows.Forms.Panel; $trait.Location = Pt 32 0; $trait.Size = Sz 936 1; $trait.BackColor = $cPiste
$barreBas.Controls.Add($trait)
$compteur = New-Object Windows.Forms.Label
$compteur.Location = Pt 32 13; $compteur.Size = Sz 540 24; $compteur.BackColor = $cTitre; $compteur.ForeColor = $cTexte2; $compteur.Font = Police 13; $compteur.AutoEllipsis = $true
$compteur.TextAlign = "MiddleLeft"
$barreBas.Controls.Add($compteur)
$fondProg = New-Object LkBar; $fondProg.Location = Pt 32 40; $fondProg.Size = Sz 520 4; $fondProg.Track = $cPiste2; $fondProg.Fill = $cAccent; $fondProg.Fill2 = Hex "#2f9bff"; $fondProg.Visible = $false
$barreBas.Controls.Add($fondProg)
$bAnnulerBas = New-Object LkButton; $bAnnulerBas.Text = (T "Tout annuler"); $bAnnulerBas.Icon = "undo"; $bAnnulerBas.Font = Police 12.5 "Bold"; $bAnnulerBas.Radius = S 10
$bAnnulerBas.Location = Pt 600 7; $bAnnulerBas.Size = Sz 164 42; $bAnnulerBas.Fill = $cCarte; $bAnnulerBas.HoverFill = $cCarteSurvol; $bAnnulerBas.ForeColor = $cBlanc; $bAnnulerBas.Border = $cBord
$bAnnulerBas.Add_Click({ Tout-Annuler })
$barreBas.Controls.Add($bAnnulerBas)
$bAppliquer = New-Object LkButton; $bAppliquer.Text = (T "APPLIQUER"); $bAppliquer.Icon = "check"; $bAppliquer.Font = Police 14 "Bold"; $bAppliquer.Radius = S 10
$bAppliquer.Location = Pt 776 7; $bAppliquer.Size = Sz 192 42; $bAppliquer.Fill = $cAccent; $bAppliquer.Fill2 = $cAccent2; $bAppliquer.HoverFill = Hex "#6436cf"
$barreBas.Controls.Add($bAppliquer)
$tip.SetToolTip($bAppliquer, (T "Affiche les réglages sélectionnés avant de les appliquer."))

$script:enCours = $false
# v5.7 : un clic sur un interrupteur ne recalcule plus tout sur-le-champ : le compteur est mis à jour 80 ms
# plus tard (une seule fois même si 20 interrupteurs changent), l'animation de l'interrupteur reste fluide
$tCompteur = New-Object Windows.Forms.Timer; $tCompteur.Interval = 80
$tCompteur.Add_Tick({ $tCompteur.Stop(); try { MajCompteur-Maintenant } catch {} })
function MajCompteur { $tCompteur.Stop(); $tCompteur.Start() }
function MajCompteur-Maintenant {
  if ($script:enCours) { return }
  $n = 0; $na = 0; $np = 0; $av = 0
  foreach ($sw in $toggles) {
    if (-not $sw.Checked) { continue }
    $k = "$($sw.Tag.Cle)"
    if ($k -like "app:*" -or $k -eq "majtout") { $na++ } elseif ($k -eq "pilote") { $np++ } else { $n++ }
    if ($sw.Tag.Badge -eq "a" -or $sw.Tag.Badge -eq "d") { $av++ }
  }
  $txt = if ($script:langue -eq "en") { "$n setting$(if ($n -ne 1) { 's' })" } else { "$n réglage$(if ($n -gt 1) { 's' })" }
  if ($na) { $txt += " · " + $(if ($script:langue -eq "en") { "$na app$(if ($na -ne 1) { 's' })" } else { "$na appli$(if ($na -gt 1) { 's' })" }) }
  if ($np) { $txt += " · " + $(if ($script:langue -eq "en") { "$np driver$(if ($np -ne 1) { 's' })" } else { "$np pilote$(if ($np -gt 1) { 's' })" }) }
  $txt += $(if ($script:langue -eq "en") { " selected" } else { " sélectionné(s)" })
  if ($av) { $txt += " · " + $(if ($script:langue -eq "en") { "$av advanced / permanent" } else { "$av avancé(s) / définitif(s)" }) }
  $compteur.Text = $txt
}

# ===================== JOURNAL / FICHIER =====================
$dossierJournal = Join-Path $env:ProgramData "Lukzyr"
[void](New-Item -ItemType Directory -Force $dossierJournal)
$fichierJournal = Join-Path $dossierJournal ("journal-" + (Get-Date -Format "yyyyMMdd-HHmmss") + "-$PID.txt")
function Log($t) {
  $prefixe = "[" + (Get-Date -Format HH:mm:ss) + "]  "
  $bloc = $prefixe + ($t -join ("`r`n" + $prefixe)) + "`r`n"
  $log.AppendText($bloc)
  try { [IO.File]::AppendAllText($fichierJournal, $bloc, [Text.Encoding]::UTF8) } catch { try { [void](New-Item -ItemType Directory -Force $dossierJournal); [IO.File]::AppendAllText($fichierJournal, $bloc, [Text.Encoding]::UTF8) } catch {} }
}

# ===================== MOTEUR D'EXÉCUTION =====================
# Chaque étape = un processus PowerShell caché ; sa sortie arrive dans le Journal ligne par ligne.
$ps = Join-Path $env:SystemRoot "System32\WindowsPowerShell\v1.0\powershell.exe"
# v5.6 : chemin complet de winget.exe (CreateProcess ne résout pas toujours l'alias WindowsApps, surtout en administrateur)
function Chemin-Winget {
  $c = Get-Command winget.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($c -and $c.Source -and (Test-Path $c.Source)) { return $c.Source }
  $alias = Join-Path $env:LOCALAPPDATA "Microsoft\WindowsApps\winget.exe"
  if (Test-Path $alias) { return $alias }
  $d = Get-ChildItem "$env:ProgramFiles\WindowsApps\Microsoft.DesktopAppInstaller_*_*__8wekyb3d8bbwe\winget.exe" -ErrorAction SilentlyContinue | Sort-Object { try { [version](($_.Directory.Name -split '_')[1]) } catch { [version]"0.0" } } -Descending | Select-Object -First 1
  if ($d) { return $d.FullName }
  return $null
}
function EtapeScript($nom, $script, $argsTxt) { @{ Nom = $nom; Fichier = $ps; Args = "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $dir $script)`" $argsTxt" } }

function Construire-Plan($Seulement = $null, [string]$ProfilParDefaut = "") {
  $plan = New-Object System.Collections.ArrayList
  $liste = New-Object System.Collections.ArrayList
  $winget = Chemin-Winget
  # Un profil par défaut peut être prévisualisé sans changer les interrupteurs.
  $actifs = @($toggles | Where-Object {
    $_.Enabled -and ($null -eq $Seulement -or $Seulement -contains $_.Tag.Cle) -and
      $(if ($ProfilParDefaut) { $profils[$ProfilParDefaut].On -contains $_.Tag.Cle } else { $_.Checked })
  })
  $on = @{}; foreach ($sw in $actifs) { $on[[string]$sw.Tag.Cle] = $true }
  foreach ($sw in $actifs) {
    if ($sw.Tag.Cle -ne "pilote") { continue }
    $pi = $sw.Tag.Pilote
    if ($pi.Winget -and $winget) {
      [void]$plan.Add(@{ Nom = "Pilote : $($pi.Nom)"; Fichier = $winget; Args = "install --id $($pi.Winget) --exact --source winget --silent --accept-package-agreements --accept-source-agreements --disable-interactivity" })
    } else { [void]$plan.Add(@{ Nom = "Pilote : $($pi.Nom) (page officielle)"; Url = $pi.Url }) }
    [void]$liste.Add("Pilote : $($pi.Nom)")
  }
  if ($on["debloat"] -or $on["telemetrie"] -or $on["copilot"] -or $on["onedrive"] -or $on["logicielstiers"]) {
    $a = "-NonInteractif -SansPointRestauration"
    if ($on["debloat"])    { $a += " -Debloat";    [void]$liste.Add("Débloat Windows") }
    if ($on["telemetrie"]) { $a += " -Telemetrie"; [void]$liste.Add("Réduction de la télémétrie") }
    if ($on["copilot"])    { $a += " -Copilot";    [void]$liste.Add("Suppression de Copilot") }
    if ($on["onedrive"])   { $a += " -OneDrive";   [void]$liste.Add("Désinstallation de OneDrive") }
    if ($on["logicielstiers"]) { $a += " -LogicielsTiers"; [void]$liste.Add("Désinstallation de McAfee, Norton et ExpressVPN") }
    [void]$plan.Add((EtapeScript "Nettoyage de Windows" "Debloat-PC.ps1" $a))
  }
  $apps = @($actifs | Where-Object { "$($_.Tag.Cle)" -like "app:*" } | ForEach-Object { $_.Tag.Cle.Substring(4) })
  if ($apps.Count -or $on["majtout"]) {
    $a = "-NonInteractif -Apps `"$(if ($apps.Count) { $apps -join ',' } else { 'aucune' })`""
    if ($on["majtout"]) { $a += " -MajTout"; [void]$liste.Add("Mise à jour des autres applis") }
    if ($apps.Count) { [void]$liste.Add((T "Installation") + " : " + ($apps -join ", ")) }
    [void]$plan.Add((EtapeScript "Installation des applications" "Installer-Applis.ps1" $a))
  }
  if ($on["edge"]) { [void]$plan.Add((EtapeScript "Désinstallation d'Edge" "Desinstaller-Edge.ps1" "-NonInteractif")); [void]$liste.Add("Désinstallation de Microsoft Edge") }
  $opts = @($actifs | Where-Object { "$($_.Tag.Cle)" -like "optim:*" })
  if ($opts.Count) {
    $a = "-NonInteractif -SansPointRestauration " + (($opts | ForEach-Object { "-" + $_.Tag.Cle.Substring(6) }) -join " ")
    foreach ($o in $opts) { [void]$liste.Add($(if ($o.Tag.ActionPlan) { $o.Tag.ActionPlan } else { $o.Tag.Titre })) }
    [void]$plan.Add((EtapeScript "Optimisation de Windows" "Optimisation-PC.ps1" $a))
  }
  # v5.14 : Système > Réparer (réglages d'autres optimiseurs, tâches planifiées d'autres éditeurs). Le script retient
  # lui-même chaque valeur d'origine avant de la changer (« Tout annuler »).
  $rep = @($actifs | Where-Object { "$($_.Tag.Cle)" -like "repar:*" }); $tch = @($actifs | Where-Object { "$($_.Tag.Cle)" -like "tache:*" })
  if ($rep.Count -or $tch.Count) {
    $fRep = Join-Path $dossierJournal ("a-reparer-" + [guid]::NewGuid().ToString("N") + ".json")
    $etapeRep = EtapeScript "Réparation des réglages" "Reparer-Reglages.ps1" "-NonInteractif -Fichier `"$fRep`""
    $etapeRep.FichierReparation = $fRep
    $etapeRep.Reparations = [ordered]@{
      Reparer = @($rep | ForEach-Object { $_.Tag.Cle.Substring(6) })
      Taches = @($tch | ForEach-Object { $_.Tag.Cle.Substring(6) })
    }
    foreach ($o in $rep) { [void]$liste.Add((T "Réparer") + " : " + (T $o.Tag.Titre)) }
    foreach ($o in $tch) { [void]$liste.Add((T "Désactiver la tâche") + " : " + $o.Tag.Titre) }
    [void]$plan.Add($etapeRep)
  }
  # Sauvegarde des valeurs d'origine (pour « Tout annuler ») AVANT toute modification
  $aSauver = @($opts | ForEach-Object { $_.Tag.Cle })
  foreach ($k in "debloat", "telemetrie", "copilot") { if ($on[$k]) { $aSauver += $k } }
  # Les réparations retiennent leurs valeurs dans leur propre script, mais passent
  # d'abord par cette étape pour valider que la sauvegarde est lisible et inscriptible.
  if ($aSauver.Count -or $rep.Count -or $tch.Count) { $plan.Insert(0, (EtapeScript "Sauvegarde des réglages d'origine" "Sauvegarde-Reglages.ps1" "-Sauvegarder -NonInteractif -Elements `"$($aSauver -join ',')`"")) }
  if ($plan.Count) { $plan.Insert(0, (EtapeScript "Point de restauration" "Point-Restauration.ps1" "-NonInteractif")) }
  $risques = @($actifs | Where-Object { $_.Tag.Badge -in @("a", "d") } | ForEach-Object { "$(if ($_.Tag.Badge -eq 'd') { T 'DÉFINITIF' } else { T 'AVANCÉ' }) : $(T $_.Tag.Titre)" })
  # v5.6 : ce que « Tout annuler » ne pourra PAS défaire (dit avant de commencer)
  $nonRev = @($actifs | Where-Object { $_.Tag.Badge -in @("n", "d") } | ForEach-Object {
    if ("$($_.Tag.Cle)" -like "app:*") { T "Installation des applis" } elseif ($_.Tag.Cle -eq "pilote") { T "Installation des pilotes" } else { T $_.Tag.Titre } } | Select-Object -Unique)
  return @{ Plan = $plan; Liste = $liste; Risques = $risques; NonRev = $nonRev; Edge = [bool]$on["edge"]; Actifs = $actifs }
}
# Fenêtre de confirmation commune (APPLIQUER et OPTIMISER)
function Confirmer-Plan($r, $titre) {
  if ($VerifierInterface) { return $false }
  if (-not $r.Plan.Count) { [void](Boite (T "Aucun réglage n'est activé.")); return $false }
  $msg = $(if ($titre) { "$titre`n`n" } else { "" }) + (T "LuKZyR Optimisation va faire :") + "`n`n - " + (($r.Liste | ForEach-Object { T $_ }) -join "`n - ") + "`n`n" + (T "Un point de restauration est créé avant de commencer, et les réglages d'origine sont sauvegardés (bouton « Tout annuler »).")
  if ($r.NonRev.Count) { $msg += "`n`n" + (T "Non annulable avec « Tout annuler » :") + " " + ($r.NonRev -join ", ") + "." }
  if ($r.Risques.Count) { $msg += "`n`n" + (T "Options avancées ou définitives :") + "`n - " + ($r.Risques -join "`n - ") }
  if ($r.Edge) { $msg += "`n`n" + (T "ATTENTION : Edge sera désinstallé. Garde un autre navigateur (Brave).") }
  if (@($r.Liste | Where-Object { $_ -eq "Désactiver VBS / intégrité de la mémoire" }).Count) { $msg += "`n`n" + (T "ATTENTION : désactiver VBS réduit un peu la sécurité de Windows.") }
  if ($TestAuto -or $env:LK_TEST) { Log "[Test] Confirmation acceptée automatiquement :"; foreach ($ligne in ($msg -split "`n")) { if ($ligne.Trim()) { Log "   $ligne" } }; return $true }
  return (Afficher-ApercuReglages $r $titre)
}
# Comparaison en lecture seule. Les états non vérifiés ne sont jamais déduits des interrupteurs.
function Creer-LignesApercu($actifs) {
  foreach ($sw in $actifs) {
    $tag = $sw.Tag
    $cle = [string]$tag.Cle
    $nom = if ($tag.ActionPlan) { $tag.ActionPlan } else { $tag.Titre }
    $avant = "État non vérifié"; $apres = "À appliquer"; $note = ""
    $inchange = $null
    $attire = $tag.Badge -in @("a","d","n")
    switch ($cle) {
      "optim:ModeJeu" {
        $mode = Lire-Reg "HKCU:\Software\Microsoft\GameBar" "AutoGameModeEnabled"
        $autorise = Lire-Reg "HKCU:\Software\Microsoft\GameBar" "AllowAutoGameMode"
        $dvr = Lire-Reg "HKCU:\System\GameConfigStore" "GameDVR_Enabled"
        $capture = Lire-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR" "AppCaptureEnabled"
        if (@($mode,$autorise,$dvr,$capture) -notcontains $null) {
          $inchange = $mode -eq 1 -and $autorise -eq 1 -and $dvr -eq 0 -and $capture -eq 0
        }
        $avant = if ($inchange) { "Déjà configuré" } elseif (@($mode,$autorise,$dvr,$capture) -contains $null) { "État inconnu" } else { "Configuration différente" }
        $apres = "Activation + capture coupée"
        if ($inchange) { $note = "Réapplication possible" }
      }
      "optim:PlanifGPU" {
        $v = Lire-Reg "HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers" "HwSchMode"
        if ($v -in 1,2) { $inchange = $v -eq 2 }
        $avant = if ($inchange) { "Activation demandée" } elseif ($v -eq 1) { "Désactivation demandée" } else { "État inconnu" }
        $apres = "Activation demandée"; $note = "Redémarrage si pris en charge"
      }
      "optim:Transparence" {
        $v = Lire-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize" "EnableTransparency"
        if ($v -in 0,1) { $inchange = $v -eq 0 }
        $avant = if ($null -eq $inchange) { "État inconnu" } elseif ($inchange) { "Désactivée" } else { "Activée" }
        $apres = "Désactivée"
      }
      "optim:Hibernation" {
        $nom = "Hibernation"
        $v = Lire-Reg "HKLM:\SYSTEM\CurrentControlSet\Control\Power" "HibernateEnabled"
        $avant = if ($null -eq $v) { "État inconnu" } elseif ($v -eq 0) { "Désactivée" } else { "Activée" }
        $apres = "Désactivée"; $note = "Coupe aussi le démarrage rapide."
        if ($null -ne $v) { $inchange = $v -eq 0 }
      }
      "optim:VBS" {
        # Ne pas assimiler une valeur de configuration à l’état effectif de la protection Windows.
        $avant = "État non vérifié"; $apres = "Demande de désactivation"; $note = "Redémarrage requis pour la demande"
      }
      "optim:NettoyageTemp" { $apres = "Vider" }
    }
    $details = @()
    if ($tag.Badge -eq "a") { $details += (T "Réglage avancé") }
    if ($tag.Badge -in @("d","n")) { $details += (T "Non annulable") }
    if ($note) { $details += (T $note) }
    $groupe = if ($null -eq $inchange) { "inconnu" } elseif ($inchange) { "identique" } else { "change" }
    @{ Groupe = $groupe; Reglage = (T $nom); Avant = (T $avant); Apres = (T $apres); Note = ($details -join " · "); Inchange = $inchange; Attire = $attire }
  }
}

function Avertissements-Apercu($r) {
  $vbs = @($r.Actifs | Where-Object { $_.Tag.Cle -eq "optim:VBS" })
  if ($vbs.Count) { T "Désactiver VBS réduit la protection de Windows." }
  if ($r.Edge) { T "ATTENTION : Edge sera désinstallé. Garde un autre navigateur (Brave)." }
  if ($r.NonRev.Count) { (T "Non annulable avec « Tout annuler » :") + " " + ($r.NonRev -join ", ") + "." }
  # VBS est déjà expliqué en tête. Conserver tous les autres avertissements.
  $doublonVbs = @($vbs | ForEach-Object { (T "AVANCÉ") + " : " + (T $_.Tag.Titre) })
  $risques = @($r.Risques | Where-Object { $_ -and $_ -notin $doublonVbs })
  if ($risques.Count) { (T "Options avancées ou définitives :") + " " + ($risques -join " · ") }
}

function Maj-VueApercu($ui, [string]$groupe) {
  $grille = $ui.Grille
  $grille.Rows.Clear()
  $courantes = @($ui.Lignes | Where-Object { $_.Groupe -eq $groupe })
  foreach ($e in $courantes) {
    $i = $grille.Rows.Add([object[]]@($e.Reglage, $e.Avant, $e.Apres, $e.Note))
    $row = $grille.Rows[$i]
    $row.Cells[1].Style.ForeColor = $cGris
    $row.Cells[2].Style.ForeColor = $(if ($e.Attire) { $cOrange } else { $cVif })
    $row.Cells[2].Style.Font = Police 13 "Bold"
    $row.Cells[3].Style.ForeColor = $(if ($e.Attire) { $cOrange } else { $cGris })
    foreach ($cellule in $row.Cells) { $cellule.ToolTipText = [string]$cellule.Value }
  }
  $grille.ClearSelection()
  $ui.Vide.Visible = -not $courantes.Count
  foreach ($b in $ui.Filtres) {
    $actif = $b.Tag -eq $groupe
    $b.ForeColor = $(if ($actif) { $cBlanc } else { $cGris })
    if ($actif) { $ui.Indicateur.Left = $b.Left; $ui.Indicateur.Width = $b.Width }
  }
}

function Creer-FenetreApercu($titre, $lignes, $avertissements) {
  $d = New-Object Windows.Forms.Form
  try {
    $d.Text = T "Aperçu des réglages"
    $d.StartPosition = "CenterParent"; $d.FormBorderStyle = "FixedDialog"
    $d.MinimizeBox = $false; $d.MaximizeBox = $false; $d.ShowInTaskbar = $false; $d.BackColor = $cFond
    $d.AutoScaleMode = "None"; $d.Icon = $f.Icon
    $zone = [Windows.Forms.Screen]::FromControl($f).WorkingArea
    $w = [int][math]::Min(940, [math]::Floor($zone.Width / $sc) - 42)
    $h = [int][math]::Min(566, [math]::Floor($zone.Height / $sc) - 58)
    $d.ClientSize = Sz $w $h
    [void](Lbl $d "Aperçu des réglages" 20 15 ($w-40) 29 (Police 24 "Bold") $cBlanc $cFond)
    $largeurCompteur = [int](($w-48) / 2)
    $libProfil = Lbl $d $titre 20 49 ($w-48-$largeurCompteur) 21 (Police 13) $cGris $cFond
    $stat = (T "{0} réglage(s) sélectionné(s)") -f @($lignes).Count
    $lStat = Lbl $d $stat ($w-20-$largeurCompteur) 49 $largeurCompteur 21 (Police 11.5) $cGris $cFond
    $lStat.TextAlign = "MiddleRight"
    $filtres = @(foreach ($entree in @(@("change","Changements"), @("identique","Réglages inchangés"), @("inconnu","État non vérifié"))) {
      $nb = @($lignes | Where-Object { $_.Groupe -eq $entree[0] }).Count
      $libelle = "$(T $entree[1]) ($nb)"
      if ($entree[0] -eq "change") { $xFiltre = 20 }
      $largeurFiltre = [int][math]::Min(164, [math]::Floor(($w-52)/3))
      $filtre = Bouton $d $libelle $xFiltre 77 $largeurFiltre 32
      $filtre.Tag = $entree[0]; $filtre.Fill = $cFond; $filtre.HoverFill = $cCarteSurvol
      $xFiltre += $largeurFiltre + 6
      $filtre
    })
    $trait = New-Object Windows.Forms.Panel; $trait.BackColor = $cAccent
    $trait.Location = Pt 20 110; $trait.Size = Sz 126 2; $d.Controls.Add($trait)

    $pied = $h - 55
    $avertir = @($avertissements | Where-Object { $_ }).Count -gt 0
    $ha = 23; $haTexte = 0
    if ($avertir) {
      $policeAvertissement = Police 12.5
      $wTexte = S ($w-102)
      $flags = [Windows.Forms.TextFormatFlags]::WordBreak -bor [Windows.Forms.TextFormatFlags]::NoPrefix
      $lignesAvertissement = @(foreach ($phrase in $avertissements) {
        if (-not $phrase) { continue }
        $mesure = [Windows.Forms.TextRenderer]::MeasureText($phrase, $policeAvertissement, [Drawing.Size]::new($wTexte, 8192), $flags)
        @{ Texte = $phrase; Hauteur = ($mesure.Height + (S 3)) }
      })
      foreach ($ligne in $lignesAvertissement) { $haTexte += $ligne.Hauteur }
      # L'encadré épouse le texte ; sur un très petit écran, seul son contenu peut défiler.
      $ha = [int][math]::Min([math]::Min(138, [math]::Max(64, $h-302)), [math]::Max(58, [math]::Ceiling($haTexte/$sc)+38))
    }
    $posAvertissement = $pied - $ha - 12
    $g = New-Object Windows.Forms.DataGridView
    $g.Location = Pt 20 124; $g.Size = Sz ($w - 40) ($posAvertissement - 137)
    $g.ReadOnly = $true; $g.AllowUserToAddRows = $false; $g.AllowUserToDeleteRows = $false; $g.AllowUserToOrderColumns = $false
    $g.AllowUserToResizeRows = $false; $g.AllowUserToResizeColumns = $false; $g.MultiSelect = $false; $g.RowHeadersVisible = $false
    $g.SelectionMode = "FullRowSelect"; $g.AutoSizeColumnsMode = "Fill"; $g.ScrollBars = "Vertical"; $g.StandardTab = $true
    $g.BorderStyle = "FixedSingle"; $g.CellBorderStyle = "SingleHorizontal"; $g.GridColor = $cPiste2
    $g.EnableHeadersVisualStyles = $false; $g.ColumnHeadersBorderStyle = "Single"
    $g.ColumnHeadersHeightSizeMode = "DisableResizing"; $g.ColumnHeadersHeight = S 35; $g.RowTemplate.Height = S 36
    $g.Font = Police 13; $g.BackgroundColor = $cCarte; $g.DefaultCellStyle.BackColor = $cCarte
    $g.AlternatingRowsDefaultCellStyle.BackColor = $cFond
    $g.DefaultCellStyle.ForeColor = $cBlanc; $g.DefaultCellStyle.SelectionBackColor = $cNavActif; $g.DefaultCellStyle.SelectionForeColor = $cBlanc
    $g.DefaultCellStyle.Padding = [Windows.Forms.Padding]::new((S 8), 0, (S 6), 0)
    $g.ColumnHeadersDefaultCellStyle.BackColor = $cCarteSurvol; $g.ColumnHeadersDefaultCellStyle.ForeColor = $cTexte2
    $g.ColumnHeadersDefaultCellStyle.Font = Police 12 "Bold"; $g.ColumnHeadersDefaultCellStyle.Padding = [Windows.Forms.Padding]::new((S 8), 0, (S 6), 0)
    $g.AccessibleName = T "Aperçu des réglages"
    $indice = 0
    foreach ($col in @("Réglage","Avant","Après application","À savoir")) {
      $c = New-Object Windows.Forms.DataGridViewTextBoxColumn
      $c.HeaderText = T $col; $c.Name = "apercu$indice"; $c.SortMode = "NotSortable"
      $c.FillWeight = @(33,19,23,25)[$indice]
      [void]$g.Columns.Add($c); $indice++
    }
    $d.Controls.Add($g)
    $vide = Lbl $d "Aucun élément dans cette vue." 34 170 ($w-84) 30 (Police 13) $cGris $cCarte
    $vide.BringToFront()
    $defileAvertissements = $null; $lireAvertissements = $null
    if ($avertir) {
      $fondA = if ($script:themeClair) { Hex "#fff4e9" } else { Hex "#29231f" }
      $bordA = if ($script:themeClair) { Hex "#d7ad82" } else { Hex "#605044" }
      $carte = New-Object LkCard; $carte.Location = Pt 20 $posAvertissement; $carte.Size = Sz ($w - 40) $ha
      $carte.Fill = $fondA; $carte.Border = $bordA; $carte.Radius = S 8; $d.Controls.Add($carte)
      [void](Icone $carte "alert" 10 8 20 20 16 $cOrange $fondA)
      [void](Lbl $carte "À vérifier" 36 8 ($w-90) 19 (Police 12.5 "Bold") $cOrange $fondA)
      $defileAvertissements = New-Object LkScroll; $defileAvertissements.BackColor = $fondA
      $defileAvertissements.Bar = S 8; $defileAvertissements.Thumb = $cPouce; $defileAvertissements.Step = S 24
      $defileAvertissements.Location = Pt 36 28; $defileAvertissements.Size = Sz ($w-88) ($ha-33)
      $defileAvertissements.AccessibleName = T "À vérifier"; $defileAvertissements.AccessibleDescription = $avertissements -join "`n"
      $defileAvertissements.TabStop = $false
      $carte.Controls.Add($defileAvertissements)
      $y = 0
      foreach ($ligne in $lignesAvertissement) {
        $lib = Lbl $defileAvertissements.Content $ligne.Texte 0 0 1 1 $policeAvertissement $cBlanc $fondA
        $lib.Location = [Drawing.Point]::new(0, $y); $lib.Size = [Drawing.Size]::new($wTexte, $ligne.Hauteur)
        $lib.AutoEllipsis = $false
        $y += $ligne.Hauteur
      }
      $defileAvertissements.Recalc()
      if ($haTexte + (S 4) -gt $defileAvertissements.Height) {
        $lireAvertissements = Bouton $carte "Lire les avertissements" ($w-246) 3 184 24
        $lireAvertissements.Tag = $defileAvertissements.AccessibleDescription
        $lireAvertissements.Add_Click({ [void](Boite $this.Tag "OK" "Warning") })
      }
    } else {
      [void](Lbl $d "Les réglages déjà en place peuvent être réappliqués." 20 $posAvertissement ($w-40) 21 (Police 12) $cGris $cFond)
    }
    $sep = New-Object Windows.Forms.Panel; $sep.Location = Pt 0 $pied; $sep.Size = Sz $w 1; $sep.BackColor = $cPiste2; $d.Controls.Add($sep)
    $rappel = Lbl $d "Aucun changement avant de cliquer sur Appliquer." 20 ($pied+10) ($w-306) 36 (Police 12) $cGris $cFond
    $rappel.TextAlign = "MiddleLeft"
    $annuler = Bouton $d "Annuler" ($w-260) ($pied+10) 110 35
    $appliquer = Bouton $d "Appliquer" ($w-140) ($pied+10) 120 35 -Principal
    $annuler.Add_Click({ $this.FindForm().DialogResult = [Windows.Forms.DialogResult]::Cancel })
    $appliquer.Add_Click({ $this.FindForm().DialogResult = [Windows.Forms.DialogResult]::OK })
    $d.Add_KeyDown({ if ($_.KeyCode -eq [Windows.Forms.Keys]::Escape) { $this.DialogResult = [Windows.Forms.DialogResult]::Cancel; $_.SuppressKeyPress = $true } })
    $d.KeyPreview = $true; $d.ActiveControl = $annuler
    $ui = @{ Fenetre = $d; Grille = $g; Vide = $vide; Annuler = $annuler; Filtres = $filtres; Profil = $libProfil; Compteur = $lStat; Indicateur = $trait; Lignes = @($lignes); Avertissements = $defileAvertissements; LireAvertissements = $lireAvertissements }
    $d.Tag = $ui
    foreach ($b in $filtres) { $b.Add_Click({ $fenetre = $this.FindForm(); Maj-VueApercu $fenetre.Tag $this.Tag }) }
    $premier = $filtres | Where-Object { $_.Tag -in $ui.Lignes.Groupe } | Select-Object -First 1
    Maj-VueApercu $ui $(if ($premier) { $premier.Tag } else { "change" })
    $tip.SetToolTip($lStat, (T "Les réglages déjà en place peuvent être réappliqués."))
    return $ui
  } catch { $d.Dispose(); throw }
}

function Afficher-ApercuReglages($r, $titre) {
  $ui = Creer-FenetreApercu $titre @(Creer-LignesApercu $r.Actifs) @(Avertissements-Apercu $r)
  try {
    return ($ui.Fenetre.ShowDialog($f) -eq [Windows.Forms.DialogResult]::OK)
  } finally { $ui.Fenetre.Dispose() }
}

# Accueil : affiche le profil choisi (ou conseillé) avant l’exécution.
function Optimiser {
  if ($script:enCours) { return }
  $k = if ($script:profilChoisi) { $script:profilChoisi } elseif ($portable) { "portable" } elseif (-not $energieConnue) { "equilibre" } else { "gaming" }
  $profilParDefaut = if ($script:profilChoisi) { "" } else { $k }
  $r = Construire-Plan $cles -ProfilParDefaut $profilParDefaut
  if (-not (Confirmer-Plan $r ((T "Profil") + " : " + (T $profils[$k].Nom)))) { return }
  if ($profilParDefaut) { Choisir-Profil $k }
  Lancer-Plan $r.Plan -Ici -Resume $r.Liste -Titre ((T "Profil") + " " + (T $profils[$k].Nom))
}

$script:plan = $null; $script:idx = -1; $script:proc = $null; $script:nbEtapes = 0
$tMoteur = New-Object Windows.Forms.Timer; $tMoteur.Interval = 250
$script:occupe = $false

# Toute impossibilité de disposer d'un point de restauration (erreur du script ou
# échec de son lancement) passe par la même confirmation avant l'étape suivante.
function Confirmer-ContinuationSansPoint {
  $msgPR = (T "Le point de restauration n'a pas pu être créé (détail dans le Journal).") + "`n`n" + (T "Continuer quand même, SANS point de restauration ?") + "`n" + (T "Non = tout arrêter : rien n'a encore été modifié.")
  $repPR = if ($TestAuto -or $env:LK_TEST) { if ($env:LK_POINT -eq "non") { "No" } else { "Yes" } } else { "$(Boite $msgPR "YesNo" "Warning")" }
  Log ("Point de restauration impossible : " + $(if ($repPR -eq "Yes") { "l'utilisateur continue sans." } else { "arrêt demandé, rien n'a été modifié." }))
  return ($repPR -eq "Yes")
}

# La sauvegarde des valeurs d'origine est un prérequis : sans elle, aucune
# modification ne doit commencer et l'utilisateur ne peut pas forcer la suite.
function Arreter-EchecSauvegarde($detail) {
  $script:raisonArret = (T "Impossible d'enregistrer") + " : " + (T "Sauvegarde des réglages d'origine") + "."
  Signaler-EchecSauvegarde "Optimisation" $detail
  Log "Arrêt avant toute modification."
  $script:arrete = $true; $script:proc = $null; $script:idx = $script:nbEtapes
  Fin-Execution
}

$tMoteur.Add_Tick({
  # Garde anti ré-entrance : ouvrir une page web peut traiter des messages et relancer le minuteur
  if ($script:occupe) { return }
  $script:occupe = $true
  try { Tick-Moteur } finally { $script:occupe = $false }
})
function Tick-Moteur {
  if ($script:proc) {
    $l = $null
    $lot = New-Object 'System.Collections.Generic.List[string]'
    while ($lot.Count -lt 100 -and $script:proc.Lines.TryDequeue([ref]$l)) {
      $lot.Add("   $l")
      if ($l -match '==>\s*(.+)$') {
        $et = $script:plan[$script:idx].Nom
        $compteur.Text = if ($matches[1].Trim() -eq $et) { "$et..." } else { "$et : $($matches[1].Trim())" }
      }
    }
    if ($lot.Count) { Log $lot }
    if (-not $script:proc.Done -or -not $script:proc.Lines.IsEmpty) { return }
    $code = $script:proc.ExitCode
    $script:proc.Close()
    Log ("Fin : " + $script:plan[$script:idx].Nom + $(if ($code -ne 0) { " (code $code)" } else { "" }))
    $nomEt = $script:plan[$script:idx].Nom
    if ($nomEt -eq "Point de restauration") {
      # v5.6 : sans point de restauration, on demande avant de toucher à quoi que ce soit
      # v5.14 : code 2 = point récent (moins de 10 min) réutilisé, dit tel quel (pas « créé »)
      $script:pointOk = ($code -eq 0 -or $code -eq 2); $script:pointReutilise = ($code -eq 2)
      if ($code -eq 2) { $code = 0; Log "   Point de restauration récent réutilisé (aucun nouveau point créé)." }
      if ($code -eq 3) {
        $script:nbErreurs++; $script:etapesErreur += (T $nomEt)
        Arreter-EchecSauvegarde "contrôle préalable impossible dans l'étape de restauration (code 3)"
        return
      }
      if ($code -eq 4) {
        $script:nbErreurs++; $script:etapesErreur += (T $nomEt)
        $script:raisonArret = T "Impossible de rétablir la fréquence des points de restauration. Consulte le Journal."
        $script:arrete = $true; $script:proc = $null; $script:idx = $script:nbEtapes; Fin-Execution; return
      }
      if (-not $script:pointOk) {
        if (-not (Confirmer-ContinuationSansPoint)) {
          $script:raisonArret = T "Le point de restauration n'a pas pu être créé : tu as choisi de tout arrêter."
          $script:arrete = $true; $script:proc = $null; $script:idx = $script:nbEtapes; Fin-Execution; return
        }
      }
    }
    if ($nomEt -eq "Sauvegarde des réglages d'origine" -and $code -ne 0) {
      $script:nbErreurs++; $script:etapesErreur += (T $nomEt)
      Arreter-EchecSauvegarde "code de sortie $code"
      return
    }
    if ($code -ne 0) {
      $script:nbErreurs++; $script:etapesErreur += (T $script:plan[$script:idx].Nom)
      Log ("   /!\ " + ((T "L'étape « {0} » s'est terminée avec une erreur (code {1}). Les autres étapes continuent ; le détail est juste au-dessus. Bouton « Exporter le journal » pour le garder.") -f (T $script:plan[$script:idx].Nom), $code))
    }
    $script:proc = $null
  }
  $script:idx++
  $fondProg.Value = [int](100 * $script:idx / [math]::Max(1, $script:nbEtapes))
  if ($script:idx -ge $script:nbEtapes) { Fin-Execution; return }
  $e = $script:plan[$script:idx]
  $compteur.Text = ((T "Étape {0}/{1}") -f ($script:idx + 1), $script:nbEtapes) + " : $(T $e.Nom)..."
  $orb.Sub = (T "Étape {0}/{1}") -f ($script:idx + 1), $script:nbEtapes
  $hero.SetProg([float](100 * $script:idx / [math]::Max(1, $script:nbEtapes)))
  try { $orb.SetProgress([float]($script:idx / [math]::Max(1, $script:nbEtapes))) } catch {}
  $hD.Text = ((T "Étape {0}/{1}") -f ($script:idx + 1), $script:nbEtapes) + " · " + (T $e.Nom) + "..."
  Log "=== $($e.Nom) ==="
  try {
    if ($e.Url) {
      Start-Process $e.Url -ErrorAction Stop
      Log "   Page officielle ouverte : $($e.Url)"
      return
    }
    if ($e.FichierReparation) {
      [void][IO.Directory]::CreateDirectory($dossierJournal)
      [IO.File]::WriteAllText($e.FichierReparation, ($e.Reparations | ConvertTo-Json -Depth 3))
    }
    $script:proc = New-Object LkProc -ErrorAction Stop
    $script:proc.Start($e.Fichier, $e.Args)
  }
  catch {
    # v5.6 : une étape qui ne démarre pas compte comme une erreur (avant : comptée comme réussie)
    $detailLancement = $_.Exception.Message
    Log "   Impossible de lancer : $detailLancement"
    if ($script:proc) { $script:proc.Close(); $script:proc = $null }
    $script:nbErreurs++; $script:etapesErreur += (T $e.Nom)
    if ($e.Nom -eq "Point de restauration") {
      $script:pointOk = $false
      if (-not (Confirmer-ContinuationSansPoint)) {
        $script:raisonArret = T "Le point de restauration n'a pas pu être créé : tu as choisi de tout arrêter."
        $script:arrete = $true; $script:idx = $script:nbEtapes; Fin-Execution; return
      }
    }
    elseif ($e.Nom -eq "Sauvegarde des réglages d'origine") {
      Arreter-EchecSauvegarde ("erreur de lancement : " + $detailLancement)
      return
    }
  }
}

function Fin-Execution {
  $tMoteur.Stop(); $script:enCours = $false
  $fondProg.Value = 100
  if ($script:arrete) { Log ("Exécution arrêtée : " + $script:raisonArret) }
  else { Log "Exécution terminée. Journal : $fichierJournal" }
  $vue = Etat-Resume ((Get-Date) - $script:debut)
  $compteur.ForeColor = if ($vue.Ok) { $cVert } else { $cOrange }
  $compteur.Text = if ($script:arrete) { $script:raisonArret } else { $vue.Titre }
  $bAppliquer.Busy = $false; $fondProg.Busy = $false
  $bAppliquer.Text = (T "TERMINÉ"); $bAppliquer.Enabled = $true
  $orb.Busy = $false; $bOpti.Busy = $false; $orb.Text = (T "TERMINÉ"); $orb.Sub = $(if ($vue.Redemarrer -and $vue.Ok) { T "Redémarre le PC" } else { "" })
  # après « Tout annuler », le bouton redevient OPTIMISER (l'appli n'est plus « optimisée »)
  if ($script:estRestauration) { $orb.Text = (T "OPTIMISER") }
  foreach ($pl in $pillules.Values) { $pl.Enabled = $true }
  # v5.14 : un réglage indisponible sur ce PC (Edge absent, hibernation sur batterie...) reste grisé
  foreach ($sw in $toggles) { $sw.Enabled = -not $sw.Tag.Indispo }
  if ($vue.Ok) {
    if ($script:estRestauration) { Enregistrer-Pref "DerniereOptimisation" "" }
    elseif (-not $script:sansPoint) { Enregistrer-Pref "DerniereOptimisation" (Get-Date -Format "dd/MM HH:mm") }
  }
  try { Maj-EtatHibernation } catch {}
  try { Maj-AlerteOptim } catch { Log "Alerte optimisation : $($_.Exception.Message)" }
  try { Maj-Alertes } catch {}
  # Après « Tout annuler » : relire Démarrage et Réseau au prochain affichage (état d'origine remis)
  if ($script:estRestauration) { foreach ($pn in "demarrage", "reseau") { $script:pages[$pn].Construite = $false }; if ($script:pageActive -in @("demarrage", "reseau")) { try { Afficher $script:pageActive -Forcer } catch {} } }
  # v5.14 : Réparer et Diagnostic relus après chaque opération (ce qui a été réparé disparaît de la liste)
  if (-not $script:arrete) { $script:reparRes = $null; $script:diagRes = $null; foreach ($pn in "reparer", "diagnostic") { $script:pages[$pn].Construite = $false }; if ($script:pageActive -in @("reparer", "diagnostic")) { try { Afficher $script:pageActive -Forcer } catch {} } }
  $hero.SetProg(100); try { $orb.SetProgress(1) } catch {}; $hD.Text = $texteHero; $tCacheProg.Start()
  Log ("Résumé : " + $vue.Meta)
  if ($TestAuto) { [IO.File]::WriteAllText((Join-Path $dossierJournal "test-termine.txt"), $fichierJournal) }
  else { Afficher-Resume $vue }
}
$tCacheProg = New-Object Windows.Forms.Timer; $tCacheProg.Interval = 4000
$tCacheProg.Add_Tick({ $tCacheProg.Stop(); if (-not $script:enCours) { $hero.SetProg(-1); try { $orb.SetProgress(-1) } catch {}; try { Maj-Score } catch {} } })

# Fenêtre de résumé après OPTIMISER / APPLIQUER / Tout annuler : ce qui a été fait + redémarrage
function Etat-Resume([TimeSpan]$duree) {
  $s = [int][Math]::Max(0, [Math]::Ceiling($duree.TotalSeconds))
  $temps = if ($s -lt 60) { "$s s" }
    elseif ($s -lt 3600) { "{0} min {1:00} s" -f ([Math]::Floor($s / 60)), ($s % 60) }
    else { "{0} h {1:00} min" -f ([Math]::Floor($s / 3600)), ([Math]::Floor(($s % 3600) / 60)) }
  $ok = (-not $script:arrete -and $script:nbErreurs -eq 0)
  $titre = if ($script:arrete) { T "Exécution arrêtée" }
    elseif (-not $ok) { T "Terminé, avec des erreurs" }
    elseif ($script:estRestauration) { T "Réglages d'origine remis" }
    elseif ($script:sansPoint) { T "Opération terminée" }
    else { T "Optimisation terminée" }
  $lignes = @()
  $legende = ""; $raison = ""; $point = ""; $meta = $temps
  if ($script:arrete) { $raison = $script:raisonArret }
  elseif (-not $ok) {
    $lignes = @($script:etapesErreur | Where-Object { $_ })
    $legende = T "Étapes en échec"
    $info = if ($script:nbErreurs -eq 1) { T "{0} étape en échec" } else { T "{0} étapes en échec" }
    $meta = ($info -f $script:nbErreurs) + " · $temps"
  } else {
    $lignes = @($script:resume | ForEach-Object { T $_ })
    $legende = if ($script:estRestauration) { T "Réglages restaurés" } else { T "Éléments traités" }
    $info = if ($lignes.Count -eq 1) { T "{0} élément traité" } else { T "{0} éléments traités" }
    $meta = ($info -f $lignes.Count) + " · $temps"
  }
  if (-not ($script:arrete -or $script:estRestauration -or $script:sansPoint)) {
    $point = if ($script:pointReutilise) { T "Point de restauration récent réutilisé." }
      elseif ($script:pointOk) { T "Point de restauration créé." }
      else { T "Exécution sans point de restauration." }
  }
  return @{
    Titre = $titre; Ok = $ok; Meta = $meta; Legende = $legende; Lignes = $lignes; Raison = $raison; Point = $point
    Contexte = if ($lignes -notcontains $script:titreResume) { $script:titreResume } else { "" }
    Redemarrer = (-not ($script:arrete -or $script:sansRedemarrage))
  }
}

function Texte-Resume($parent, $texte, $x, $y, $w, $min, $font, $couleur, $fond) {
  $l = Lbl $parent $texte $x $y $w $min $font $couleur $fond
  $l.UseCompatibleTextRendering = $true; $l.AutoEllipsis = $false
  $l.Height = [Math]::Max((S $min), $l.GetPreferredSize((Sz $w 0)).Height)
  return $l
}

function Afficher-Resume($vue) {
  $fr = New-Object Windows.Forms.Form; $fr.FormBorderStyle = "None"; $fr.StartPosition = "CenterParent"; $fr.ShowInTaskbar = $false
  $fr.Text = $vue.Titre; $fr.BackColor = $cBord; $fr.Font = Police 13; $fr.KeyPreview = $true; $fr.AutoScaleMode = "None"
  DoubleTampon $fr
  $cd = New-Object LkCard; $cd.Fill = $cCarte; $cd.Radius = S 16; $cd.Location = Pt 1 1; $fr.Controls.Add($cd)
  $colR = if ($vue.Ok) { $cVert } else { $cOrange }
  $ic = Icone $cd $(if ($vue.Ok) { "check-circle" } else { "alert" }) 22 20 50 50 25 $colR $cCarte -Puce $colR
  $ic.ShowChip = $true; $ic.Radius = S 13
  [void](Texte-Resume $cd $vue.Titre 84 19 398 32 (Police 22 "Bold") $cBlanc $cCarte)
  [void](Lbl $cd $vue.Meta 86 54 397 20 (Police 13) $cGris $cCarte)
  $fermer = Bouton $cd "" 496 24 38 34
  $fermer.Icon = "x"; $fermer.AccessibleName = T "Fermer"; $fermer.TabStop = $false
  $fermer.Add_Click({ $this.FindForm().Close() })
  $y = 89
  if ($vue.Contexte) {
    $contexte = Texte-Resume $cd $vue.Contexte 22 $y 512 20 (Police 13 "Bold") $cTexte2 $cCarte
    $y = [Math]::Ceiling($contexte.Bottom / $sc) + 8
  }
  if ($vue.Raison) {
    $motif = Texte-Resume $cd $vue.Raison 22 $y 512 22 (Police 13) $cOrange $cCarte
    $y = [Math]::Ceiling($motif.Bottom / $sc) + 10
  }
  if ($vue.Lignes.Count) {
    [void](Lbl $cd $vue.Legende 22 $y 510 20 (Police 12 "Bold") $cGris $cCarte)
    $y += 24
    $liste = New-Object LkScroll; $liste.Location = Pt 22 $y; $liste.Size = Sz 512 32
    $liste.BackColor = $cCarte; $liste.Thumb = $cPouce; $liste.Bar = S 8; $liste.Step = S 48
    $yl = 0
    foreach ($ligne in $vue.Lignes) {
      $ligneCarte = New-Object LkCard; $ligneCarte.Location = Pt 0 $yl; $ligneCarte.Fill = $cCarteSurvol; $ligneCarte.Radius = S 8
      $texte = Texte-Resume $ligneCarte $ligne 34 6 451 20 (Police 13) $cBlanc $cCarteSurvol
      $hl = [Math]::Ceiling($texte.Height / $sc) + 12
      $ligneCarte.Size = Sz 496 $hl
      [void](Icone $ligneCarte $(if ($vue.Ok) { "check" } else { "alert" }) 8 4 21 24 14 $colR $cCarteSurvol)
      $liste.Content.Controls.Add($ligneCarte); $yl += $hl + 5
    }
    $vueListe = [Math]::Min(172, $yl)
    $liste.Height = S $vueListe
    $cd.Controls.Add($liste); $liste.Recalc()
    $y += $vueListe + 12
  }
  if ($vue.Point) {
    $point = Texte-Resume $cd $vue.Point 22 $y 512 20 (Police 12) $cGris $cCarte
    $y = [Math]::Ceiling($point.Bottom / $sc) + 10
  }
  if ($vue.Redemarrer -and $vue.Ok) {
    $note = Texte-Resume $cd (T "Certains réglages prennent effet au redémarrage.") 22 $y 512 20 (Police 12) $cGris $cCarte
    $y = [Math]::Ceiling($note.Bottom / $sc) + 8
  }
  $trait = New-Object Windows.Forms.Panel; $trait.Location = Pt 22 $y; $trait.Size = Sz 512 1; $trait.BackColor = $cPiste
  $cd.Controls.Add($trait); $y += 14
  $bJ = Bouton $cd "Voir le journal" 22 $y 150 42 -Principal:(-not $vue.Ok)
  $bJ.Icon = "nav-journal"
  $bJ.Add_Click({ $fen = $this.FindForm(); $fen.Tag = "journal"; $fen.Close() })
  $bP = Bouton $cd $(if ($vue.Redemarrer -and $vue.Ok) { "Plus tard" } else { "Fermer" }) 420 $y 114 42 -Principal:($vue.Ok -and -not $vue.Redemarrer)
  $bP.Add_Click({ $this.FindForm().Close() })
  if ($vue.Redemarrer) {
    $bP.Left = S 188
    $bR = Bouton $cd "Redémarrer maintenant" 312 $y 222 42 -Principal:$vue.Ok
    $bR.Icon = "refresh"
    $bR.Add_Click({ $fen = $this.FindForm(); $fen.Tag = "redemarrer"; $fen.Close() })
  }
  $fr.ClientSize = Sz 558 ($y + 60); $cd.Size = Sz 556 ($y + 58)
  $fr.Add_KeyDown({ if ($_.KeyCode -eq "Escape") { $_.Handled = $true; $this.Close() } })
  $cd.Add_MouseDown({ if ($_.Button -eq "Left") { [LkNative]::Drag($this.FindForm()) } })
  $fr.ActiveControl = $bP
  Log ("Résumé affiché : " + $vue.Titre)
  foreach ($l in $vue.Lignes) { Log "   $l" }
  if ($env:LK_TEST) {
    # En mode test, la fenêtre reste accessible à l'automatisation et n'exécute aucun redémarrage.
    $fr.StartPosition = "Manual"; $fr.Location = New-Object Drawing.Point(($f.Left + [int](($f.Width - $fr.Width) / 2)), ($f.Top + [int](($f.Height - $fr.Height) / 2)))
    $script:frResume = $fr
    $tR = New-Object Windows.Forms.Timer; $tR.Interval = 30000; $tR.Tag = $fr
    $tR.Add_Tick({ $this.Stop(); if (-not $this.Tag.IsDisposed) { $this.Tag.Close() } })
    $fr.Add_FormClosed({
      $tR.Dispose()
      if ($this.Tag -eq "journal") { Afficher "journal" }
    }.GetNewClosure())
    $fr.Show($f); $tR.Start()
    return
  }
  try { [void]$fr.ShowDialog($f); $choix = $fr.Tag } finally { $fr.Dispose() }
  if ($choix -eq "journal") { Afficher "journal" }
  if ($choix -eq "redemarrer" -and (Boite (T "Enregistre ton travail avant de redémarrer le PC. Redémarrer maintenant ?") "YesNo" "Question") -eq "Yes") {
    try { Log "Redémarrage demandé."; Restart-Computer -ErrorAction Stop }
    catch { Log "Redémarrage impossible : $($_.Exception.Message)"; [void](Boite (T "Le PC n'a pas pu redémarrer. Consulte le Journal.") "OK" "Error") }
  }
}

function Appliquer-Accueil($r) {
  if ($script:enCours) { return }
  if (Confirmer-Plan $r (T "Réglages sélectionnés")) { Lancer-Plan $r.Plan -Ici -Resume $r.Liste }
}
function Appliquer-Selection {
  if ($script:enCours) { return }
  $r = Construire-Plan
  if ($script:pageActive -eq "accueil") { Appliquer-Accueil $r; return }
  # v5.6 : APPLIQUER prend les cases cochées de TOUTES les pages : on le dit, et on propose « seulement cette page »
  $pg = $script:pageActive
  $coches = @($toggles | Where-Object { $_.Checked -and $_.Enabled })
  $ici = @($coches | Where-Object { (Page-De $_) -eq $pg })
  $ailleurs = @($coches | Where-Object { (Page-De $_) -ne $pg })
  if ($ailleurs.Count) {
    $nomP = if ($nomsSousPages[$pg]) { T $nomsSousPages[$pg] } else { T $pages[$pg].Titre }
    $autres = @($ailleurs | ForEach-Object { $p2 = Page-De $_; if ($nomsSousPages[$p2]) { T $nomsSousPages[$p2] } elseif ($p2) { T $pages[$p2].Titre } } | Where-Object { $_ } | Select-Object -Unique)
    if (-not $ici.Count) {
      $question = (T "Aucun réglage sélectionné sur cette page. Voir les {0} réglage(s) de {1} ?") -f $ailleurs.Count, ($autres -join ", ")
      if (-not ($TestAuto -or $env:LK_TEST) -and (Boite $question "YesNo" "Question") -ne "Yes") { return }
    } else {
      $msgP = (T "APPLIQUER prend en compte les cases cochées de TOUTES les pages.") + "`n`n" +
        ((T "Sur cette page (« {0} ») : {1} élément(s).") -f $nomP, $ici.Count) + "`n" +
        ((T "Sur d'autres pages ({0}) : {1} élément(s).") -f ($autres -join ", "), $ailleurs.Count) + "`n`n" +
        (T "Oui = tout appliquer") + "`n" + (T "Non = seulement cette page") + "`n" + (T "Annuler = ne rien faire")
      $rep = if ($TestAuto -or $env:LK_TEST) { if ($env:LK_APPLIQUER -eq "page") { "No" } else { "Yes" } } else { "$(Boite $msgP "YesNoCancel" "Question")" }
      if ($env:LK_TEST) { Log "[Test] Choix APPLIQUER : $rep ($($ici.Count) ici, $($ailleurs.Count) ailleurs)" }
      if ($rep -eq "Cancel") { return }
      if ($rep -eq "No") { $r = Construire-Plan @($ici | ForEach-Object { $_.Tag.Cle } | Select-Object -Unique) }
    }
  }
  if (Confirmer-Plan $r (T "Réglages sélectionnés")) { Lancer-Plan $r.Plan -Resume $r.Liste }
}
$bAppliquer.Add_Click({ Appliquer-Selection })
# v5.16 : bouton « Nettoyer » de la page Nettoyage (le même travail que la case, tout de suite)
function Nettoyer-CachesMaintenant {
  if ($script:enCours) { [void](Boite (T "Attends la fin de l'opération en cours.")); return }
  $msg = (T "Vide les caches de shaders (DirectX, NVIDIA, AMD, Intel) et les caches d'icônes / miniatures de l'Explorateur.") + "`n`n" +
    (T "Les premiers lancements de jeu peuvent recompiler les shaders (un court gel).") + "`n`n" +
    (T "Cache uniquement : sans risque pour Windows, mais « Tout annuler » ne peut pas le défaire.") + "`n`n" +
    (T "Les fichiers en cours d'utilisation sont laissés en place.") + "`n`n" + (T "Continuer ?")
  $ok = if ($TestAuto -or $env:LK_TEST) { $true } else { (Boite $msg "YesNo" "Question") -eq "Yes" }
  if (-not $ok) { return }
  $et = EtapeScript "Nettoyage des caches shaders et miniatures" "Optimisation-PC.ps1" "-NonInteractif -SansPointRestauration -CachesShaders"
  Lancer-Plan @($et) -SansPoint -SansRedemarrage -Resume @("Nettoyage des caches shaders et miniatures")
}
function Lancer-Plan($plan, [switch]$Ici, $Resume = $null, $Titre = "", [switch]$SansPoint, [switch]$SansRedemarrage) {
  if ($VerifierInterface) { return }
  if ((Session-Active) -and -not $TestAuto) { [void](Boite (T "Une session de jeu est en cours : termine-la d'abord (Performance > Session de jeu), elle a fermé des applis et peut avoir changé le plan d'alimentation.")); return }
  $script:sansPoint = [bool]$SansPoint
  $script:sansRedemarrage = [bool]$SansRedemarrage
  $script:enCours = $true; $script:plan = @($plan); $script:nbEtapes = $script:plan.Count; $script:idx = -1; $script:estRestauration = $false
  $script:resume = @($Resume | Where-Object { $_ }); $script:titreResume = $Titre; $script:nbErreurs = 0; $script:etapesErreur = @(); $script:debut = Get-Date
  $script:pointOk = $false; $script:pointReutilise = $false; $script:arrete = $false; $script:raisonArret = ""
  $tCacheProg.Stop(); $hero.SetProg(0); try { $orb.SetProgress(0) } catch {}
  foreach ($e in $script:plan) { if ("$($e.Args)" -match '-Restaurer') { $script:estRestauration = $true } }
  foreach ($sw in $toggles) { $sw.Enabled = $false }
  $bAppliquer.Enabled = $false; $bAppliquer.Text = $(if ([LkAnim]::On) { T "EN COURS" } else { (T "EN COURS") + "..." }); $bAppliquer.Busy = $true
  $orb.Text = (T "EN COURS"); $orb.Sub = ""; $orb.Busy = $true; $bOpti.Busy = $true
  foreach ($pl in $pillules.Values) { $pl.Enabled = $false }
  $compteur.ForeColor = $cBlanc; $fondProg.Value = 0; $fondProg.Visible = $true; $fondProg.Busy = $true
  Log "Début : $($script:nbEtapes) étape(s)."
  if (-not $Ici) { Afficher "journal" }
  $tMoteur.Start()
}

# ===================== THÈME EN DIRECT =====================
# Remplace chaque couleur de l'ancienne palette par son équivalent dans la nouvelle, dans toute la fenêtre
function Appliquer-Theme([bool]$clair) {
  if ($clair -eq $script:themeClair) { return }
  $de = $palettes[$(if ($script:themeClair) { "clair" } else { "sombre" })]; $vers = $palettes[$(if ($clair) { "clair" } else { "sombre" })]
  $map = @{}; foreach ($k in $de.Keys) { $map[(Hex $de[$k]).ToArgb()] = Hex $vers[$k] }
  function M($col) { if ($col.IsEmpty) { return $col }; $n = $map[$col.ToArgb()]; if ($n) { return $n } else { return $col } }
  [LkCard]::Instant = $true; Geler $f $true
  try {
  $pile = New-Object System.Collections.Stack; $pile.Push($f)
  if ($script:frResume -and -not $script:frResume.IsDisposed) { $pile.Push($script:frResume) }   # fenêtre de résumé ouverte : suit le thème aussi
  while ($pile.Count) {
    $c = $pile.Pop()
    if ($c -is [LkCard]) { $c.HoverFill = M $c.HoverFill; $c.Border = M $c.Border; $c.HoverBorder = M $c.HoverBorder; $c.SetFill((M $c.Fill)) }
    elseif ($c -is [LkHero]) { $c.Fill = M $c.Fill; $c.Border = M $c.Border; $c.BackColor = M $c.BackColor; $c.Invalidate() }
    elseif ($c -is [LkSection]) { $c.Line = M $c.Line; $c.BackColor = M $c.BackColor; $c.Invalidate() }
    elseif ($c -is [LkToggle]) { $c.OffColor = M $c.OffColor; $c.Invalidate() }
    elseif ($c -is [LkBar]) { $c.Track = M $c.Track; $c.Invalidate() }
    elseif ($c -is [LkButton]) { $c.Fill = M $c.Fill; $c.HoverFill = M $c.HoverFill; $c.ForeColor = M $c.ForeColor; $c.Border = M $c.Border; $c.Invalidate() }
    elseif ($c -is [LkIndicator]) { $c.Fill = M $c.Fill; $c.Invalidate() }
    elseif ($c -is [LkNav]) { $c.HoverFill = M $c.HoverFill; $c.ActiveFill = M $c.ActiveFill; $c.ActiveFore = M $c.ActiveFore; $c.Invalidate() }
    elseif ($c -is [LkSearchResult]) { $c.Accent = M $c.Accent; $c.Secondary = M $c.Secondary; $c.SelectedFill = M $c.SelectedFill; $c.SelectedBorder = M $c.SelectedBorder; $c.Invalidate() }
    else {
      if ($c -is [LkScroll]) { $c.Thumb = M $c.Thumb }
      if ($c -is [LkIcon]) { $c.Chip = M $c.Chip }
      $c.BackColor = M $c.BackColor
    }
    if (-not ($c -is [LkButton])) { $c.ForeColor = M $c.ForeColor }
    foreach ($e in $c.Controls) { $pile.Push($e) }
  }
  $bMini.Tag = M $bMini.Tag
  $script:themeClair = $clair
  Charger-Palette $clair
  if ($script:fragmentsTitreAccueil) { Maj-TitreAccueil $script:fragmentsTitreAccueil[0] $script:fragmentsTitreAccueil[1] }
  [LkCard]::BordDefaut = $cBord; [LkCard]::BordSurvolDefaut = $cBordSurvol
  $pages["bios"].Construite = $false
  try { [void][LkNative]::SetWindowTheme($log.Handle, $(if ($clair) { "Explorer" } else { "DarkMode_Explorer" }), $null) } catch {}
  [LkBadge]::Light = $clair
  if ($script:pageActive) { Afficher $script:pageActive -Forcer }
  try { Maj-Alertes } catch {}
  Enregistrer-Pref "Theme" $(if ($clair) { "clair" } else { "sombre" })
  } finally { [LkCard]::Instant = $false; Geler $f $false }
  $f.Invalidate($true)
  Log "Thème $(if ($clair) { 'clair' } else { 'sombre' }) activé."
}

# ===================== LANGUE =====================
function Changer-Langue($lg) {
  if ($lg -eq $script:langue) { return }
  if ($script:enCours) { [void](Boite (T "Attends la fin de l'opération en cours.")); return }
  Enregistrer-Pref "Langue" $lg
  Log "Langue : $lg (redémarrage de l'interface)."
  Start-Process powershell "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`""
  [LkAnim]::Closing = $true; $f.Close()
}

# ===================== TOUT ANNULER =====================
function Tout-Annuler {
  if ($script:enCours) { [void](Boite (T "Attends la fin de l'opération en cours.")); return }
  try { $liste = @(Resume-Sauvegarde) }
  catch {
    $detailSauvegarde = $_.Exception.Message
    Signaler-EchecSauvegarde "Tout annuler" $detailSauvegarde
    return
  }
  if (-not $liste.Count) { [void](Boite (T "Rien à annuler : aucun réglage n'a encore été modifié par LuKZyR Optimisation (ou tout a déjà été restauré).")); return }
  $aff = @($liste | Select-Object -First 22)
  $msg = (T "Ces réglages vont retrouver leur valeur d'origine :") + "`n`n - " + ($aff -join "`n - ")
  if ($liste.Count -gt $aff.Count) { $msg += "`n - ... " + ((T "et {0} autre(s)") -f ($liste.Count - $aff.Count)) }
  $msg += "`n`n" + (T "Ne peuvent PAS être annulés : applis supprimées ou installées, Edge, fichiers temporaires ou caches shaders / miniatures effacés. Pour ça, utilise « Restaurer le système ».")
  if (-not $TestAuto -and -not $env:LK_TEST) { if ((Boite ($msg + "`n`n" + (T "Tout annuler maintenant ?")) "YesNo" "Warning") -ne "Yes") { return } }
  Log "Tout annuler : $($liste.Count) élément(s) à restaurer."
  Lancer-Plan @((EtapeScript "Restauration des réglages d'origine" "Sauvegarde-Reglages.ps1" "-Restaurer -NonInteractif")) -Ici:($script:pageActive -eq "accueil") -Resume $liste
}

# ===================== MISE À JOUR DE L'APPLI =====================
# Vérification en arrière-plan (jamais bloquante, jamais d'erreur au démarrage si hors ligne)
$etatMaj = [hashtable]::Synchronized(@{ Statut = ""; Version = ""; Build = ""; Source = ""; Url = ""; Notes = ""; Fichier = ""; Erreur = ""; Sha256 = "" })
# v5.6 : https obligatoire (version.json ET zip), délai court, empreinte SHA-256 vérifiée si version.json la donne,
# toutes les erreurs restent dans le fil d'arrière-plan (jamais d'exception sur l'interface)
function Url-Https($u) { $x = $null; return ([Uri]::TryCreate("$u".Trim(), [UriKind]::Absolute, [ref]$x) -and $x.Scheme -eq "https") }
function Url-MiseAJour {
  $u = $UrlMiseAJourDefaut
  try { $cf = Join-Path $env:ProgramData "Lukzyr\config.json"; if (Test-Path $cf) { $j = Get-Content $cf -Raw | ConvertFrom-Json; if ($j.urlMiseAJour) { $u = "$($j.urlMiseAJour)" } } } catch {}
  return "$u".Trim()
}
$script:travauxMaj = New-Object System.Collections.ArrayList
function Lancer-Arriere($bloc, $arguments) {
  try {
    $rs = [runspacefactory]::CreateRunspace(); $rs.Open(); $rs.SessionStateProxy.SetVariable("etat", $etatMaj)
    $psA = [powershell]::Create(); $psA.Runspace = $rs; [void]$psA.AddScript($bloc)
    foreach ($arg in $arguments) { [void]$psA.AddArgument($arg) }
    [void]$script:travauxMaj.Add(@{ PS = $psA; H = $psA.BeginInvoke() })
    $tMaj.Start()
  } catch {
    $etatMaj.Erreur = $_.Exception.Message
    $etatMaj.Statut = if ($etatMaj.Statut -eq "telechargement") { "interrompu" } else { "erreur" }
    if ($psA) { $psA.Dispose() }
    if ($rs) { $rs.Dispose() }
    Maj-AffichageMaj
  }
}
# v5.7 : fonctions communes aux deux lectures (exécutées dans le fil d'arrière-plan)
$codeReseauMaj = {
  # TLS 1.2 ajouté (sans retirer TLS 1.3 s'il existe) : PowerShell 5.1 propose parfois encore TLS 1.0 seul
  try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 }
  function Chemin-ZipMaj($url, $version, $bureau) {
    $nom = [IO.Path]::GetFileName(([uri]$url).AbsolutePath) -replace '[^\w.\-]', '_'
    if ($nom -notmatch '\.zip$') { $nom = "LuKZyR-Optimisation-v$($version -replace '[^\w.\-]', '_').zip" }
    Join-Path -ErrorAction Stop $bureau $nom
  }
  function Confirmer-ZipMaj($chemin) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction Stop
    $zip = [IO.Compression.ZipFile]::OpenRead($chemin)
    try { if (-not $zip.Entries.Count) { throw "archive ZIP vide" } } finally { $zip.Dispose() }
  }
  function Destination-ZipMaj($base, $sha) {
    $dossier = [IO.Path]::GetDirectoryName($base)
    $nom = [IO.Path]::GetFileNameWithoutExtension($base)
    $chemin = $base
    for ($i = 1; Test-Path -LiteralPath $chemin -ErrorAction Stop; $i++) {
      if ($sha -and [IO.File]::Exists($chemin)) {
        try {
          if ((Get-FileHash -LiteralPath $chemin -Algorithm SHA256 -ErrorAction Stop).Hash -eq $sha) {
            Confirmer-ZipMaj $chemin
            return @{ Chemin = $chemin; Identique = $true }
          }
        } catch { } # Un fichier illisible reste en place.
      }
      $chemin = [IO.Path]::Combine($dossier, "$nom ($i).zip")
    }
    return @{ Chemin = $chemin; Identique = $false }
  }
  function Recevoir-ZipMaj($url, $tmp) {
    $rq = [Net.HttpWebRequest]::Create($url); $rq.Timeout = 15000; $rq.ReadWriteTimeout = 30000; $rq.UserAgent = "LuKZyR-Optimisation"
    try { $rq.Proxy = [Net.WebRequest]::GetSystemWebProxy(); $rq.Proxy.Credentials = [Net.CredentialCache]::DefaultCredentials } catch {}
    $rp = $rq.GetResponse()
    try {
      if ($rp.ResponseUri.Scheme -ne "https") { throw "redirection hors https refusée" }
      $flux = $rp.GetResponseStream()
      try {
        $sortie = [IO.File]::Open($tmp, [IO.FileMode]::CreateNew)
        try { $flux.CopyTo($sortie) } finally { $sortie.Dispose() }
      } finally { $flux.Dispose() }
    } finally { $rp.Close() }
  }
  function Lire-Https($url, $accept) {
    $rq = [Net.HttpWebRequest]::Create($url); $rq.Timeout = 10000; $rq.ReadWriteTimeout = 10000; $rq.AllowAutoRedirect = $true
    $rq.UserAgent = "LuKZyR-Optimisation"   # obligatoire pour l'API GitHub
    if ($accept) { $rq.Accept = $accept }
    $rq.Headers.Add("Cache-Control", "no-cache")
    try { $rq.Proxy = [Net.WebRequest]::GetSystemWebProxy(); $rq.Proxy.Credentials = [Net.CredentialCache]::DefaultCredentials } catch {}
    $rp = $rq.GetResponse()
    try {
      if ($rp.ResponseUri.Scheme -ne "https") { throw "redirection hors https refusée" }
      $sr = New-Object IO.StreamReader($rp.GetResponseStream(), [Text.Encoding]::UTF8); $txt = $sr.ReadToEnd(); $sr.Close()
    } finally { $rp.Close() }
    if ($txt.Length -gt 262144) { throw "réponse trop grosse" }
    return $txt
  }
  # message clair en français à partir de l'erreur réseau
  function Raison($ex) {
    $e = $ex; while ($e.InnerException -and -not ($e -is [Net.WebException])) { $e = $e.InnerException }
    if ($e -is [Net.WebException]) {
      $code = 0; try { if ($e.Response) { $code = [int]$e.Response.StatusCode } } catch {}
      switch ("$($e.Status)") {
        "NameResolutionFailure" { return "pas de connexion Internet (adresse introuvable)" }
        "Timeout" { return "le serveur n'a pas répondu en 10 s" }
        "ConnectFailure" { return "serveur injoignable (pare-feu, proxy ou antivirus ?)" }
        "TrustFailure" { return "connexion sécurisée refusée (date et heure du PC, ou antivirus qui inspecte le HTTPS ?)" }
        "SecureChannelFailure" { return "connexion sécurisée (TLS 1.2) impossible" }
        "ProtocolError" {
          if ($code -eq 404) { return "fichier introuvable sur GitHub (404)" }
          if ($code -eq 403 -or $code -eq 429) { return "GitHub limite les vérifications pour l'instant ($code), réessaie dans une heure" }
          return "réponse du serveur : erreur $code"
        }
      }
    }
    for ($x = $ex; $x; $x = $x.InnerException) {
      if ($x -is [Net.Sockets.SocketException]) { return "pas de connexion Internet ou serveur injoignable" }
      if ($x -is [Security.Authentication.AuthenticationException]) { return "connexion sécurisée (TLS) impossible : date et heure du PC, ou antivirus qui inspecte le HTTPS ?" }
      if ($x -is [TimeoutException]) { return "le serveur n'a pas répondu en 10 s" }
    }
    if ($e -is [Net.WebException]) { return "$($e.Message)" }
    return "$($ex.Message)"
  }
  # versions « 0.1 », « 0.1.2 », « v0.2 bêta », « LuKZyR Optimisation v0.1 beta » ; une finale passe avant la bêta du même numéro
  function Num($v) { $m = [regex]::Match("$v", '\d+(\.\d+){0,3}'); if (-not $m.Success) { return $null }; $x = $m.Value; while (($x -split '\.').Count -lt 3) { $x += ".0" }; try { [version]$x } catch { $null } }
  function Beta($v) { "$v" -match '(?i)b[eêè]ta|alpha|\brc\d*\b|pre' }
  function Comparer($vd, $bd, $vl, $bl, $betaL) {
    $nd = Num $vd; $nl = Num $vl
    if (-not $nd) { return "illisible" }
    if ($nd -gt $nl) { return "dispo" }
    if ($nd -lt $nl) { return "ajour" }
    if ($betaL -and -not (Beta $vd)) { return "dispo" }          # 0.1 finale > 0.1 bêta
    if (-not $betaL -and (Beta $vd)) { return "ajour" }
    # v5.7 : même version publique (v0.1 bêta pour tous les builds) : on compare le build interne (5.6, 5.7...)
    $bD = Num $bd; $bL = Num $bl
    if ($bD -and $bL -and $bD -gt $bL) { return "dispo" }
    return "ajour"
  }
}
function Verifier-MiseAJour {
  $u = Url-MiseAJour
  if (-not $u) { $etatMaj.Statut = "aucun"; Maj-AffichageMaj; return }
  if (-not (Url-Https $u)) { $etatMaj.Statut = "erreur"; $etatMaj.Erreur = "adresse refusée (https obligatoire) : $u"; Maj-AffichageMaj; return }
  if ($etatMaj.Statut -in @("verif", "telechargement")) { return }
  $etatMaj.Statut = "verif"; $etatMaj.Erreur = ""; $etatMaj.Build = ""; $etatMaj.Source = ""; Maj-AffichageMaj
  $bloc = [scriptblock]::Create($codeReseauMaj.ToString() + "`n" + {
    $url, $urlRel, $versionApp, $betaApp, $buildApp, $bureau = $args   # (param() impossible : le bloc commence par les fonctions communes)
    $raisons = @()
    function Verifier-Lien($l) { $ux = $null; return ([Uri]::TryCreate("$l", [UriKind]::Absolute, [ref]$ux) -and $ux.Scheme -eq "https" -and $ux.AbsolutePath -match '\.zip$') }
    # 1. version.json du dépôt
    try {
      $j = (Lire-Https $url "application/json") | ConvertFrom-Json
      $v = "$($j.version)"; $b = "$($j.build)"; $lien = "$($j.url)".Trim(); $sha = ("$($j.sha256)" -replace '\s', '').ToLower()
      if (-not (Verifier-Lien $lien)) { throw "lien de téléchargement refusé dans version.json (https et .zip obligatoires)" }
      if ($sha -and $sha -notmatch '^[0-9a-f]{64}$') { throw "empreinte sha256 illisible dans version.json" }
      $r = Comparer $v $b $versionApp $buildApp $betaApp
      if ($r -eq "illisible") { throw "numéro de version illisible dans version.json : $v" }
      $etat.Version = $v; $etat.Build = $b; $etat.Url = $lien; $etat.Notes = "$($j.notes)"; $etat.Sha256 = $sha; $etat.Source = "version.json"
      if ($r -eq "dispo" -and $sha) {
        try {
          $base = Chemin-ZipMaj $lien $v $bureau
          $local = Destination-ZipMaj $base $sha
          if ($local.Identique) { $etat.Fichier = $local.Chemin; $r = "telecharge" }
        } catch { } # Une lecture locale impossible ne masque pas l’offre distante.
      }
      $etat.Statut = $r
      return
    } catch { $raisons += "version.json : " + (Raison $_.Exception) }
    # 2. releases GitHub (titre ou tag « v0.1 beta », fichier .zip joint)
    if ($urlRel) {
      try {
        $rels = @((Lire-Https $urlRel "application/vnd.github+json") | ConvertFrom-Json) | Where-Object { $_ -and -not $_.draft }
        $rel = $null; foreach ($x in $rels) { if (Num "$($x.name) $($x.tag_name)") { $rel = $x; break } }
        if (-not $rel) { throw "aucune release avec un numéro de version" }
        $nomV = if (Num "$($rel.name)") { "$($rel.name)" } else { "$($rel.tag_name)" }
        $zip = @($rel.assets | Where-Object { "$($_.name)" -match '\.zip$' -and "$($_.browser_download_url)" -match '^https://' }) | Select-Object -First 1
        $r = Comparer $nomV "" $versionApp $buildApp $betaApp
        $etat.Version = ("$nomV" -replace '(?i)^.*?(v?\d+(\.\d+){0,3}.*)$', '$1').Trim(); $etat.Build = ""; $etat.Notes = "$($rel.body)"; $etat.Sha256 = ""; $etat.Source = "releases"
        $etat.Url = if ($zip) { "$($zip.browser_download_url)" } else { "" }
        if ($r -eq "dispo" -and -not $etat.Url) { $r = "ajour"; $raisons += "release sans fichier .zip" }
        $etat.Statut = $r
        return
      } catch { $raisons += "releases GitHub : " + (Raison $_.Exception) }
    }
    $etat.Statut = "erreur"; $etat.Erreur = ($raisons -join " ; ")
  }.ToString())
  Lancer-Arriere $bloc @($u, $(if ($u -eq $UrlMiseAJourDefaut) { $UrlReleasesDefaut } else { "" }), $VersionApp, $VersionBeta, $VersionInterne, [Environment]::GetFolderPath("Desktop"))
}
$codeTelechargementMaj = {
  $url, $version, $bureau, $sha = $args
  $tmp = $null
  try {
    $base = Chemin-ZipMaj $url $version $bureau
    $destination = Destination-ZipMaj $base $sha
    if (-not $destination.Identique) {
      $tmp = [IO.Path]::Combine($bureau, ("LuKZyR-" + [guid]::NewGuid().ToString("N") + ".part"))
      Recevoir-ZipMaj $url $tmp
      if ($sha -and (Get-FileHash -LiteralPath $tmp -Algorithm SHA256 -ErrorAction Stop).Hash -ne $sha) { throw "empreinte SHA-256 différente : fichier supprimé" }
      Confirmer-ZipMaj $tmp
      while (-not $destination.Identique) {
        try { [IO.File]::Move($tmp, $destination.Chemin); break }
        catch [IO.IOException] {
          if (-not (Test-Path -LiteralPath $destination.Chemin -ErrorAction Stop)) { throw }
          $destination = Destination-ZipMaj $base $sha
        }
      }
    }
    $etat.Fichier = $destination.Chemin
    $etat.Erreur = ""; $etat.Statut = "telecharge"
  } catch {
    $etat.Erreur = Raison $_.Exception; $etat.Statut = "interrompu"
  } finally { if ($tmp) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue } }
}
function Telecharger-MiseAJour {
  if ($etatMaj.Statut -notin @("dispo","interrompu")) { return }
  if (-not (Url-Https $etatMaj.Url)) { return }
  $etatMaj.Erreur = ""; $etatMaj.Statut = "telechargement"; Maj-AffichageMaj
  $bloc = [scriptblock]::Create($codeReseauMaj.ToString() + "`n" + $codeTelechargementMaj.ToString())
  Lancer-Arriere $bloc @($etatMaj.Url, $etatMaj.Version, [Environment]::GetFolderPath("Desktop"), $etatMaj.Sha256)
}
function Action-CarteMaj {
  if ($etatMaj.Statut -ne "telecharge") { Telecharger-MiseAJour; return }
  if (-not [IO.File]::Exists($etatMaj.Fichier)) {
    $etatMaj.Erreur = T "Le ZIP a été déplacé ou supprimé."; $etatMaj.Statut = "interrompu"; Maj-AffichageMaj; return
  }
  try { Start-Process explorer.exe "/select,`"$($etatMaj.Fichier)`"" -ErrorAction Stop }
  catch { [void](Boite ($etatMaj.Fichier + "`n" + $_.Exception.Message) "OK" "Warning") }
}
function Afficher-NotesMaj {
  $texte = [string]$etatMaj.Notes
  if ([string]::IsNullOrWhiteSpace($texte)) { return }
  $dlg = New-Object Windows.Forms.Form
  try {
    $dlg.Text = (T "Notes de version") + " · " + $lVersionBan.Text; $dlg.Icon = $f.Icon
    $dlg.StartPosition = "CenterParent"; $dlg.ClientSize = Sz 480 300; $dlg.BackColor = $cCarte
    $dlg.MinimizeBox = $false; $dlg.MaximizeBox = $false
    $lecture = New-Object Windows.Forms.TextBox
    $lecture.Multiline = $true; $lecture.ReadOnly = $true; $lecture.ScrollBars = "Vertical"; $lecture.Dock = "Fill"
    $lecture.Text = $texte -replace '\r?\n', [Environment]::NewLine
    $lecture.BackColor = $cCarte; $lecture.ForeColor = $cBlanc; $lecture.Font = Police 14; $lecture.BorderStyle = "None"
    $dlg.Padding = [Windows.Forms.Padding]::new((S 16)); $dlg.Controls.Add($lecture)
    $dlg.KeyPreview = $true; $dlg.Add_KeyDown({ if ($_.KeyCode -eq "Escape") { $this.Close() } })
    $dlg.Add_Shown({ $this.Controls[0].Select(0,0) })
    [void]$dlg.ShowDialog($f)
  } finally { $dlg.Dispose() }
}
# Carte de mise à jour dans l’en-tête des sections, au-dessus des sous-onglets.
$banniere = New-Object LkCard
$banniere.Location = Pt 688 0; $banniere.Size = Sz 280 82
$banniere.Fill = $cCarte; $banniere.Border = $cBord; $banniere.Radius = S 12
$banniere.Visible = $false
$main.Controls.Add($banniere)
$iconeMaj = Icone $banniere "package" 12 7 34 34 22 ([Drawing.Color]::White) $cCarte -Puce (Hex "#7952ee")
$iconeMaj.ShowChip = $true; $iconeMaj.ChipAlpha = 255; $iconeMaj.Radius = S 17; $iconeMaj.Stroke = 1.8
$lBan = Lbl $banniere "" 56 5 212 20 (Police 14 "Bold") $cBlanc $cCarte
$lVersionBan = Lbl $banniere "" 56 25 212 17 (Police 12) $cGris $cCarte
$bBan = Bouton $banniere "Télécharger" 12 46 256 28 -Principal
$bBan.Fill2 = Hex "#594bce"; $bBan.Fill = Hex "#7549df"; $bBan.Radius = S 8
$bBan.Add_Click({ Action-CarteMaj })
$lienNotes = New-Object Windows.Forms.LinkLabel
$lienNotes.Location = Pt 56 34; $lienNotes.Size = Sz 212 17
$lienNotes.Text = T "Voir les nouveautés"; $lienNotes.Font = Police 11; $lienNotes.BackColor = $cCarte
$lienNotes.TabStop = $true; $lienNotes.Visible = $false
$lienNotes.Add_LinkClicked({ Afficher-NotesMaj }); $banniere.Controls.Add($lienNotes)
$bMajAccueil = Bouton $pAccueil "Télécharger la mise à jour" 720 0 256 26
$bMajAccueil.Icon = "package"; $bMajAccueil.Visible = $false; $bMajAccueil.Add_Click({ Action-CarteMaj })
$script:statutVu = ""
# v5.7 : raisons d'échec de la mise à jour traduites morceau par morceau (elles viennent du fil d'arrière-plan)
$fragmentsMaj = @(
  'connexion sécurisée (TLS) impossible : date et heure du PC, ou antivirus qui inspecte le HTTPS ?',
  'connexion sécurisée refusée (date et heure du PC, ou antivirus qui inspecte le HTTPS ?)',
  'lien de téléchargement refusé dans version.json (https et .zip obligatoires)',
  'pas de connexion Internet ou serveur injoignable',
  'serveur injoignable (pare-feu, proxy ou antivirus ?)',
  'pas de connexion Internet (adresse introuvable)',
  'numéro de version illisible dans version.json',
  'empreinte sha256 illisible dans version.json',
  'GitHub limite les vérifications pour l''instant',
  'aucune release avec un numéro de version',
  'connexion sécurisée (TLS 1.2) impossible',
  'le serveur n''a pas répondu en 10 s',
  'fichier introuvable sur GitHub (404)',
  'adresse refusée (https obligatoire)',
  'réponse du serveur : erreur',
  'réessaie dans une heure',
  'release sans fichier .zip',
  'réponse trop grosse',
  'releases GitHub',
  'téléchargement'
)
function Trad-Raison($s) { $s = "$s"; if ($script:langue -ne "en") { return $s }; foreach ($k in $fragmentsMaj) { $s = $s.Replace($k, (T $k)) }; return $s }
function Maj-CarteMiseAJour($etat = $etatMaj) {
  if (-not $banniere) { return }
  $st = $etat.Statut
  # Le raccourci de l’accueil utilise aussi ce bouton, même quand la carte est masquée.
  $offre = $st -in @("dispo", "telechargement", "interrompu", "telecharge")
  $bBan.Enabled = $st -in @("dispo", "interrompu", "telecharge")
  $visible = $offre -and $script:pageActive -ne "accueil"
  $h1.Width = if ($visible) { $banniere.Left - $h1.Left - (S 14) } else { S 760 }
  $sub.Width = if ($visible) { $banniere.Left - $sub.Left - (S 14) } else { S 871 }
  $sub.Height = if ($visible) { S 32 } else { S 22 }
  if ($offre) {
    $lBan.Text = switch ($st) {
      "dispo" { T "Mise à jour disponible" }
      "telechargement" { T "Téléchargement en cours" }
      "telecharge" { T "ZIP téléchargé" }
      "interrompu" { T "Téléchargement interrompu" }
    }
    $version = ([string]$etat.Version).Trim() -replace '^v?(?=\d)', 'v'
    $version = $version -replace '\bb[eê]ta\b', (T "bêta")
    if ($etat.Build -and $version -notmatch '(?i)\bbuild\s') { $version += " · build $($etat.Build)" }
    $lVersionBan.Text = $version
    $tip.SetToolTip($lVersionBan, $version)
    $bBan.Text = switch ($st) {
      "dispo" { T "Télécharger" }
      "telechargement" { T "En cours…" }
      "telecharge" { T "Afficher dans le dossier" }
      "interrompu" { T "Réessayer" }
    }
    $notes = -not [string]::IsNullOrWhiteSpace($etat.Notes)
    $lBan.Top = if ($notes) { S 1 } else { S 5 }
    $lVersionBan.Top = if ($notes) { S 19 } else { S 25 }
    $lBan.Height = if ($notes) { S 18 } else { S 20 }
    $lVersionBan.Height = if ($notes) { S 15 } else { S 17 }
    $lienNotes.Visible = $notes; $lienNotes.LinkColor = $cAccentClair; $lienNotes.ActiveLinkColor = $cVif
    $bBan.Top = if ($notes) { S 53 } else { S 46 }
    $bBan.Height = if ($notes) { S 25 } else { S 28 }
    $tip.SetToolTip($lBan, $(if ($st -eq "interrompu") { Trad-Raison $etat.Erreur } else { $lBan.Text }))
    $bMajAccueil.Text = if ($st -eq "dispo") { T "Télécharger la mise à jour" } elseif ($st -eq "interrompu") { T "Réessayer le téléchargement" } else { $bBan.Text }
    $bMajAccueil.AccessibleName = $bMajAccueil.Text
    $bBan.AccessibleName = $bBan.Text
    $bBan.AccessibleDescription = "$($lBan.Text) · $version"
  }
  $bMajAccueil.Enabled = $bBan.Enabled
  $bMajAccueil.Visible = $offre -and $script:pageActive -eq "accueil"
  if ($visible -and -not $banniere.Visible) { $banniere.BringToFront() }
  $banniere.Visible = $visible
}
function Maj-AffichageMaj {
  $st = $etatMaj.Statut
  $txt = switch ($st) {
    "aucun" { T "Aucun serveur de mise à jour configuré." }
    "verif" { T "Vérification en cours..." }
    "ajour" { (T "Tu as la dernière version") + " ($(Version-Affichee), build $VersionInterne)." }
    "dispo" { (T "Nouvelle version disponible") + " : $($etatMaj.Version)" + $(if ($etatMaj.Build) { " (build $($etatMaj.Build))" } else { "" }) }
    "telechargement" { T "Téléchargement en cours..." }
    "telecharge" { (T "Téléchargée sur le Bureau") + " : $([IO.Path]::GetFileName($etatMaj.Fichier))" }
    "interrompu" { (T "Téléchargement interrompu") + " · " + (Trad-Raison $etatMaj.Erreur) }
    "erreur" { (T "Vérification impossible") + " : $(Trad-Raison $etatMaj.Erreur). " + (T "L'appli marche normalement.") }
    default { "" }
  }
  if ($txt) { $oMaj.Desc.Text = $txt; $oMaj.Desc.ForeColor = $(switch ($st) { "dispo" { $cAccentClair } "erreur" { $cOrange } "interrompu" { $cOrange } "ajour" { $cVert } default { $cGris } }); $tip.SetToolTip($oMaj.Desc, $txt) }
  $bMajVerif.Enabled = ($st -notin @("verif", "telechargement"))
  # v5.7 : runspaces terminés libérés ; minuteur arrêté quand rien n'est en cours (avant : 1 tic par seconde, à vie)
  foreach ($j in @($script:travauxMaj)) { if ($j.H.IsCompleted) { try { $j.PS.Runspace.Close(); $j.PS.Dispose() } catch {}; [void]$script:travauxMaj.Remove($j) } }
  if ($st -notin @("verif", "telechargement") -and -not $script:travauxMaj.Count) { $tMaj.Stop() }
  Maj-CarteMiseAJour
  if ($st -ne $script:statutVu) {
    $script:statutVu = $st
    if ($txt -and $st -ne "verif") { Log ("Mise à jour · " + $txt) }
  }
}
$tMaj = New-Object Windows.Forms.Timer; $tMaj.Interval = 1000; $tMaj.Add_Tick({ Maj-AffichageMaj })

# ===================== RECHERCHE =====================
function Sans-Accents($t) {
  $n = "$t".ToLowerInvariant().Normalize([Text.NormalizationForm]::FormD).Replace([char]0x2019, [char]0x27)
  return (-join ($n.ToCharArray() | Where-Object { [Globalization.CharUnicodeInfo]::GetUnicodeCategory($_) -ne "NonSpacingMark" }))
}
$rech = New-Object LkCard; $rech.Fill = $cCarte; $rech.Radius = S 11; $rech.Location = Pt 12 72; $rech.Size = Sz 208 42
$nav.Controls.Add($rech)
$rIc = Icone $rech "search" 7 6 29 30 17 $cGris $cCarte
$tbRech = New-Object LkSearchBox; $tbRech.BorderStyle = "None"; $tbRech.BackColor = $cCarte; $tbRech.ForeColor = $cBlanc; $tbRech.Font = Police 13
$tbRech.Location = Pt 39 12; $tbRech.Size = Sz 109 22; $tbRech.MaxLength = 128
$tbRech.Prompt = T "Rechercher"
$tbRech.AccessibleName = T "Rechercher un réglage (Ctrl+F)"
$rech.Controls.Add($tbRech)
$rCle = Bouton $rech "Ctrl+F" 152 9 48 24
$rCle.Font = Police 10.5 "Bold"; $rCle.Radius = S 6; $rCle.ForeColor = $cGris; $rCle.TabStop = $false
$rCle.Border = $cBord
foreach ($el in $rech, $rIc, $rCle) { $el.Add_Click({ Ouvrir-Recherche }) }
$bEffRech = Bouton $rech "" 163 7 33 28
$bEffRech.Icon = "x"; $bEffRech.Radius = S 7; $bEffRech.Visible = $false; $bEffRech.TabStop = $false
$bEffRech.AccessibleName = T "Effacer la recherche"
$bEffRech.Add_Click({ $tbRech.Clear(); $tbRech.Focus() })

$script:listeRech = New-Object LkCard; $script:listeRech.Fill = $cCarte
$script:listeRech.Radius = S 14; $script:listeRech.Location = Pt 12 16; $script:listeRech.Size = Sz 470 80
$script:listeRech.Border = $cBordSurvol; $script:listeRech.Visible = $false
$main.Controls.Add($script:listeRech)
$script:resultats = @(); $script:lignesRecherche = @(); $script:selectionRech = -1; $script:requeteRech = $null
function Page-De($ctrl) {
  $c = $ctrl
  while ($c) {
    if ($script:pageParPanneau.ContainsKey($c)) { return $script:pageParPanneau[$c] }
    $c = $c.Parent
  }
  return $null
}
function Fil-Recherche($page) {
  $nom = if ($nomsSousPages[$page]) { T $nomsSousPages[$page] } else { T $pages[$page].Titre }
  if ($groupeDe -and $groupeDe[$page] -and $nomsSousPages[$page]) {
    $groupe = T $groupes[$groupeDe[$page]].Nom
    return "$groupe › $nom"
  }
  return $nom
}
function Index-Recherche {
  $l = New-Object 'System.Collections.Generic.List[hashtable]'
  foreach ($k in $pages.Keys) {
    if ($k -eq "accueil") { continue }
    $nomP = T $pages[$k].Titre
    $titre = Sans-Accents $nomP
    $fil = Fil-Recherche $k
    $l.Add(@{ Texte = $nomP; Info = $fil; Titre = $titre; Cle = "$titre $(Sans-Accents $fil) $(Sans-Accents (T $pages[$k].Sous))"; Page = $k; Ctrl = $null })
  }
  foreach ($sw in $toggles) {
    if ($sw.IsDisposed) { continue }
    $pg = Page-De $sw; if (-not $pg) { continue }
    $fil = Fil-Recherche $pg
    $texte = T $sw.Tag.Titre
    $titre = Sans-Accents $texte
    $l.Add(@{ Texte = $texte; Info = $fil; Titre = $titre; Cle = "$titre $(Sans-Accents $fil) $(Sans-Accents (T $sw.Tag.Desc))"; Page = $pg; Ctrl = $sw })
  }
  foreach ($action in $oRap, $oCleanmgr, $oAnnuler, $oBug, $oTheme, $oLangue, $oAnim, $oRed, $oLis, $oMaj, $oInfo) {
    if (-not $action -or $action.Titre.IsDisposed) { continue }
    $pg = Page-De $action.Titre; if (-not $pg) { continue }
    $fil = Fil-Recherche $pg
    $texte = $action.Titre.Text; $titre = Sans-Accents $texte
    $l.Add(@{ Texte = $texte; Info = $fil; Titre = $titre; Cle = "$titre $(Sans-Accents $fil) $(Sans-Accents $action.Desc.Text)"; Page = $pg; Ctrl = $action.Titre })
  }
  return $l
}
function Correspond-Recherche([string]$cle, [string[]]$mots) {
  foreach ($mot in $mots) {
    if ($cle.IndexOf($mot, [StringComparison]::OrdinalIgnoreCase) -lt 0) { return $false }
  }
  return $true
}
function Classer-Recherche($entrees, [string]$q) {
  if ($q.Length -lt 2) { return }
  $mots = $q -split '\s+'
  $entrees | Where-Object { Correspond-Recherche $_.Cle $mots } | Sort-Object @{
    Expression = {
      if ($_.Titre -eq $q) { 0 }
      elseif ($_.Titre.StartsWith($q, [StringComparison]::Ordinal)) { 1 }
      elseif (Correspond-Recherche $_.Titre $mots) { 2 }
      else { 3 }
    }
  }, @{ Expression = { if ($_.Ctrl) { 0 } else { 1 } } }, Titre
}
function Fermer-Recherche {
  $tRecherche.Stop()
  $script:listeRech.Visible = $false
}
function Maj-ChampRecherche {
  $vide = $tbRech.Text.Length -eq 0
  $rCle.Visible = $vide
  $bEffRech.Visible = -not $vide
  $tbRech.Width = S $(if ($vide) { 109 } else { 121 })
  $rech.Border = if ($tbRech.Focused) { $cAccentClair } else { [Drawing.Color]::Empty }
  $rIc.ForeColor = if ($tbRech.Focused) { $cAccentClair } else { $cGris }
  $rech.Invalidate()
}
function Ouvrir-Recherche {
  [void]$tbRech.Focus(); $tbRech.SelectAll()
  if ($tbRech.Text.Trim().Length -ge 2 -and -not $script:listeRech.Visible) { Chercher $tbRech.Text }
}
function Selection-Recherche([int]$index, [switch]$Annoncer) {
  if (-not $script:lignesRecherche.Count) { return }
  $index = [Math]::Max(0, [Math]::Min($script:lignesRecherche.Count - 1, $index))
  if ($script:selectionRech -ge 0) { $script:lignesRecherche[$script:selectionRech].Selected = $false }
  $script:selectionRech = $index
  $ligne = $script:lignesRecherche[$index]
  $ligne.Selected = $true
  if ($Annoncer) { $tbRech.AccessibleDescription = $ligne.AccessibleName }
}
function Chercher($texte) {
  $tRecherche.Stop()
  $script:requeteRech = $texte
  $lr = $script:listeRech
  $script:resultats = @(); $script:lignesRecherche = @(); $script:selectionRech = -1
  $q = ((Sans-Accents $texte).Trim() -replace '\s+', ' ')
  if ($q.Length -lt 2) { $lr.Visible = $false; Vider $lr; $tbRech.AccessibleDescription = ""; return }
  if ($null -eq $script:index) { $script:index = @(Index-Recherche) }
  $tr = @(Classer-Recherche $script:index $q)
  $script:resultats = @($tr | Select-Object -First 7)
  Vider $lr
  [void](Lbl $lr "Résultats" 16 12 230 21 (Police 15 "Bold") $cBlanc $cCarte)
  $format = if ($tr.Count -eq 1) { T "{0} résultat" }
    elseif ($tr.Count -gt $script:resultats.Count) { T "{0} sur {1} résultats" }
    else { T "{0} résultats" }
  $total = if ($tr.Count -gt $script:resultats.Count) { $format -f $script:resultats.Count, $tr.Count } else { $format -f $tr.Count }
  $lTotal = Lbl $lr $total 248 12 204 21 (Police 11.5) $cGris $cCarte; $lTotal.TextAlign = "MiddleRight"
  $y = 40
  $lignes = New-Object 'System.Collections.Generic.List[LkSearchResult]'
  for ($i = 0; $i -lt $script:resultats.Count; $i++) {
    $e = $script:resultats[$i]
    $row = New-Object LkSearchResult; $row.Location = Pt 8 $y; $row.Size = Sz 454 48
    $row.Text = $e.Texte; $row.Detail = $e.Info; $row.Tag = $i; $row.TabStop = $false
    $row.Icon = if ($e.Ctrl) { "sliders" } else { "file-text" }
    $row.Font = Police 13.5 "Bold"; $row.DetailFont = Police 11.5; $row.ForeColor = $cBlanc
    $row.Accent = $cAccentClair; $row.Secondary = $cGris; $row.SelectedFill = $cNavActif; $row.SelectedBorder = $cBordSurvol
    $row.AccessibleName = "$($e.Texte) · $($e.Info)"
    $row.Add_MouseEnter({ Selection-Recherche ([int]$this.Tag) })
    $row.Add_Click({ Aller-A $script:resultats[[int]$this.Tag] })
    $lr.Controls.Add($row); $lignes.Add($row); $y += 50
  }
  $script:lignesRecherche = $lignes.ToArray()
  if ($script:resultats.Count) {
    Selection-Recherche 0 -Annoncer
    [void](Lbl $lr "↑ ↓ Naviguer    Entrée Ouvrir    Échap Fermer" 17 ($y + 4) 430 21 (Police 11) $cGris $cCarte)
    $y += 33
  } else {
    $tbRech.AccessibleDescription = T "Aucun réglage trouvé."
    [void](Lbl $lr "Aucun réglage trouvé." 16 $y 422 30 (Police 13) $cGris $cCarte)
    $y += 40
  }
  $lr.Height = S $y; $lr.Visible = $true; $lr.BringToFront()
}
function Restaurer-CarteRecherche {
  $tFlash.Stop()
  if ($script:carteFlash -and -not $script:carteFlash.IsDisposed) { $script:carteFlash.SetFill($cCarte) }
  $script:carteFlash = $null
}
function Aller-A($e) {
  if (-not $e) { return }
  if ($e.Ctrl -and $e.Ctrl.IsDisposed) { $script:index = $null; Chercher $tbRech.Text; return }
  Restaurer-CarteRecherche
  Fermer-Recherche
  $tbRech.Clear()
  Afficher $e.Page
  if ($e.Ctrl -and -not $e.Ctrl.IsDisposed) {
    $carte = $e.Ctrl.Parent; $panneau = $pages[$e.Page].Panel
    if ($panneau -is [LkScroll]) { $panneau.ScrollTo([math]::Max(0, $carte.Top - (S 36))) }
    $carte.SetFill($cNavActif); $script:carteFlash = $carte; $tFlash.Start()
  }
  Log ((T "Recherche : aller à") + " « $($e.Texte) » ($($e.Info))")
}
$tFlash = New-Object Windows.Forms.Timer; $tFlash.Interval = 1400
$tFlash.Add_Tick({ Restaurer-CarteRecherche })
$tRecherche = New-Object Windows.Forms.Timer; $tRecherche.Interval = 90
$tRecherche.Add_Tick({ $tRecherche.Stop(); if ($tbRech.Focused) { Chercher $tbRech.Text } })
$tCacheRech = New-Object Windows.Forms.Timer; $tCacheRech.Interval = 170
$tCacheRech.Add_Tick({ $tCacheRech.Stop(); if (-not ($tbRech.Focused -or $script:listeRech.ContainsFocus)) { Fermer-Recherche } })
$tbRech.Add_TextChanged({
  Maj-ChampRecherche
  $tRecherche.Stop()
  if ($tbRech.Text.Trim().Length -lt 2) { Chercher $tbRech.Text }
  else { $tRecherche.Start() }
})
$tbRech.Add_GotFocus({
  $tCacheRech.Stop(); Maj-ChampRecherche
  if ($tbRech.Text.Trim().Length -ge 2) { Chercher $tbRech.Text }
})
$tbRech.Add_LostFocus({ Maj-ChampRecherche; $tCacheRech.Stop(); $tCacheRech.Start() })
$tbRech.Add_KeyDown({
  param($sender, $e)
  $touche = $e.KeyCode
  if ($touche -eq [Windows.Forms.Keys]::Escape) { $e.SuppressKeyPress = $true; $tbRech.Clear(); Fermer-Recherche; return }
  if ($touche -notin @([Windows.Forms.Keys]::Up, [Windows.Forms.Keys]::Down, [Windows.Forms.Keys]::Enter)) { return }
  $e.SuppressKeyPress = $true
  if ($script:requeteRech -cne $tbRech.Text -or $null -eq $script:index -or -not $script:listeRech.Visible) { Chercher $tbRech.Text }
  if ($touche -eq [Windows.Forms.Keys]::Enter) {
    if ($script:selectionRech -ge 0) { Aller-A $script:resultats[$script:selectionRech] }
  } elseif ($touche -eq [Windows.Forms.Keys]::Up) { Selection-Recherche ($script:selectionRech - 1) -Annoncer }
  else { Selection-Recherche ($script:selectionRech + 1) -Annoncer }
})
$f.Add_KeyDown({
  if ($_.Control -and $_.KeyCode -eq "F") { $_.SuppressKeyPress = $true; Ouvrir-Recherche }
  elseif ($_.KeyCode -eq "Escape" -and $script:listeRech.ContainsFocus) {
    $_.SuppressKeyPress = $true; $tbRech.Clear(); Fermer-Recherche; [void]$tbRech.Focus()
  }
})

# ===================== DÉMARRAGE =====================
Etape-Chargement 95 99 "Finitions..."
# LkScroll ajuste la page quand elle devient visible. Les pages cachées attendent leur première ouverture.
$f.Add_FormClosing({
  if ([LkAnim]::Closing) { return }   # 2e passage, après le fondu
  if ((Session-Active) -and -not $TestAuto -and -not $env:LK_TEST -and -not $VerifierInterface) {
    $rs = Boite ((T "Une session de jeu est en cours.") + "`n`n" + (T "La terminer maintenant (relancer les applis fermées, remettre le plan d'alimentation) ?") + "`n`n" + (T "Non = la garder : elle sera proposée au prochain lancement.")) "YesNoCancel" "Question"
    if ("$rs" -eq "Cancel") { $_.Cancel = $true; return }
    if ("$rs" -eq "Yes") { try { Terminer-Session } catch {} }
  }
  if (-not $env:LK_TEST -and -not $TestAuto -and -not $VerifierInterface) {
    if ($script:pageActive) { Enregistrer-Pref "DernierePage" $script:pageActive }
    if ($f.WindowState -eq "Normal") { Enregistrer-Pref "FenetreX" "$($f.Left)"; Enregistrer-Pref "FenetreY" "$($f.Top)" }
  }
  if ($script:enCours -and -not $TestAuto) {
    if ((Boite ((T "Une opération est en cours. Quitter quand même ?") + "`n`n" + (T "L'étape en cours sera arrêtée (avec tout ce qu'elle a lancé) et peut rester à moitié faite.")) "YesNo" "Warning") -ne "Yes") { $_.Cancel = $true; return }
  }
  # v5.6 : fermer l'appli arrête aussi le script en cours et ses processus enfants (winget, DISM, installeurs...)
  if ($script:proc) { $tMoteur.Stop(); Log "Fermeture : arrêt de l'étape en cours."; try { $script:proc.KillTree() } catch {}; $script:proc = $null; $script:enCours = $false }
  # Fermeture en fondu court, puis vraie fermeture.
  if ([LkAnim]::Boucles -and -not [LkAnim]::Pause -and $_.CloseReason -eq "UserClosing") { $_.Cancel = $true; [LkAnim]::FadeClose($f, 120) }
})
# Le rappel passe par la file WinForms pour laisser les autres gestionnaires Shown se terminer.
if ([LkAnim]::On -and -not [LkAnim]::Reduit) { $f.Opacity = 0.86 }
$tRelaiFenetre = New-Object Windows.Forms.Timer; $tRelaiFenetre.Interval = 3500
function Confirmer-FenetrePrete {
  $tRelaiFenetre.Stop()
  if ($script:fenetrePrete -or $f.IsDisposed -or -not $f.Visible -or [LkAnim]::Closing) { return }
  $f.Opacity = 1.0; $f.Refresh()
  Pret-Chargement
  $script:fenetrePrete = $true
}
$tRelaiFenetre.Add_Tick({ Confirmer-FenetrePrete })
$f.Add_Shown({
  $script:fenetreVue = $true
  $f.Activate()
  $tRelaiFenetre.Start()
  [LkAnim]::FadeIn($f, 125, [Action]{ Confirmer-FenetrePrete })
  foreach ($lecture in $lecturesDemarrage) {
    if ($lecture.Stop) { Terminer-LectureMateriel $lecture }
  }
  # v5.15 : temps de démarrage mesuré (journal), pour suivre les optimisations
  try { $script:msDemarrage = [int]((Get-Date) - [Diagnostics.Process]::GetCurrentProcess().StartTime).TotalMilliseconds; Log ("Fenêtre affichée {0:N1} s après le lancement (composants de l'interface : {1}, {2} ms)." -f ($script:msDemarrage / 1000), $script:sourceUi, $script:msCompil) } catch {} })
$f.Add_FormClosed({ $tRelaiFenetre.Dispose(); [LkMonitor]::Wanted = $false; $tStats.Dispose(); Fermer-Chargement })
# v5.5 : fenêtre réduite ou inactive => pulsations en pause (reprennent au retour)
$script:fActive = $true
function Maj-PauseAnim { [LkAnim]::Pause = ($f.WindowState -eq "Minimized") -or -not $script:fActive }
$f.Add_Activated({ $script:fActive = $true; Maj-PauseAnim })
$f.Add_Deactivate({ $script:fActive = $false; Maj-PauseAnim })
$f.Add_Resize({ Maj-PauseAnim; try { Maj-Moniteur } catch {} })
$tSessionRestee = New-Object Windows.Forms.Timer; $tSessionRestee.Interval = 1800
$tSessionRestee.Add_Tick({
  $tSessionRestee.Stop()
  if (-not (Session-Active) -or $TestAuto -or $env:LK_TEST -or $VerifierInterface) { return }
  $e = Lire-Session
  $msg = (T "Une session de jeu n'a pas été terminée") + $(if ($e.Debut) { " (" + ((T "démarrée le {0}") -f ([datetime]"$($e.Debut)").ToString("dd/MM HH:mm")) + ")" } else { "" }) + ".`n`n" + (T "La terminer maintenant (relancer les applis fermées, remettre le plan d'alimentation) ?")
  if ((Boite $msg "YesNo" "Question") -eq "Yes") { Terminer-Session } else { Maj-Session }
})
$f.Add_Shown({ $tSessionRestee.Start(); try { Maj-Moniteur } catch {} })
# Mise à jour : vérifiée 1,5 s après l'ouverture, en arrière-plan
$f.Add_Shown({ if (-not $VerifierInterface) { $tMaj.Start(); Verifier-MiseAJour } })
# Alertes du Tableau de bord : lues juste après l'ouverture (sans retarder l'affichage)
$tAlertes = New-Object Windows.Forms.Timer; $tAlertes.Interval = 400
$tAlertes.Add_Tick({ $tAlertes.Stop(); try { Maj-Alertes } catch { Log "Alertes : $($_.Exception.Message)" }; try { Maj-Score } catch { Log "Score : $($_.Exception.Message)" } })
$f.Add_Shown({ if (-not $VerifierInterface) { $tAlertes.Start() } })
MajCompteur
Log "LuKZyR Optimisation $(Version-Affichee) (build $VersionInterne) - matériel détecté : $(if ($cpuNom) { $cpuNom } else { 'CPU non détecté' }) / $(if ($gpuNom) { $gpuNom } else { if ($tousGpu.Count) { 'Carte d''affichage de base' } else { 'GPU non détecté' } })$(if ($script:virtuel) { ' (PC virtuel)' })$(if ($script:archiArm) { ' (ARM64)' })"
Log ("Écran de chargement : " + $(if ($script:modeChargement) { $script:modeChargement } else { "aucun" }) + $(if ($script:erreurChargement) { " ($($script:erreurChargement))" } else { "" }))
foreach ($x in $script:erreursDetection) { Log ("/!\ " + (T "Détection incomplète (l'appli reste utilisable)") + " - $x") }
# v5.1 : rouvre la dernière page et à la même position (si elle est toujours sur un écran)
$pageDepart = "accueil"
if (-not $env:LK_TEST -and -not $TestAuto -and -not $VerifierInterface) {
  $dp = "$($prefs.DernierePage)"; if ($dp -and $pages.Contains($dp)) { $pageDepart = $dp }
  try {
    $fx = [int]"$($prefs.FenetreX)"; $fy = [int]"$($prefs.FenetreY)"
    if ("$($prefs.FenetreX)" -ne "") {
      $rect = New-Object Drawing.Rectangle($fx, $fy, $f.Width, $f.Height)
      if (@([Windows.Forms.Screen]::AllScreens | Where-Object { $_.WorkingArea.Contains($rect) }).Count) { $f.StartPosition = "Manual"; $f.Location = New-Object Drawing.Point($fx, $fy) }
    }
  } catch {}
}
Afficher $pageDepart
if ($VerifierInterface) {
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
  $script:codeVerification = 1
  $dureeVerification = [Diagnostics.Stopwatch]::new()
  $tVerification = New-Object Windows.Forms.Timer; $tVerification.Interval = 150
  $tVerification.Add_Tick({
    try {
      if ($dureeVerification.Elapsed.TotalSeconds -ge 12) { throw "La fenêtre n'a pas confirmé son premier rendu." }
      if (-not $script:fenetrePrete) { return }
      if (-not $f.Visible -or $f.Opacity -lt 0.999) { throw "La fenêtre principale n'est pas lisible." }
      $tVerification.Stop()
      [LkAnim]::Reduit = $true
      if ($script:sourceUi -ne "précompilé") { throw "La DLL d’interface livrée n’a pas été chargée." }
      if ($DossierTests) {
        & (Join-Path $DossierTests "Tester-Rendu.ps1") -Recherche $tbRech -Loupe $rIc -Fermer $bFermer -Reduire $bMini -Theme $bTheme -Indication (T "Rechercher")
      }
      Maj-TitreAccueil "Ton PC peut " "aller plus vite"
      if (-not $lEtat.Visible -or $lEtat.Text -match '\s{2,}' -or $lEtat.Text -cne $lEtat.AccessibleName -or (Largeur $lEtat.Text $lEtat.Font) -gt $lEtat.Width) { throw "Le titre de l’Accueil est mal disposé." }
      $controle04 = Creer-FenetreApercu (T "Profil") @(
        @{ Reglage = "Mode Jeu"; Groupe = "change" },
        @{ Reglage = "Hibernation"; Groupe = "identique" },
        @{ Reglage = "VBS"; Groupe = "inconnu" }
      ) @("Avertissement de test")
      try {
        if ($controle04.Grille.Rows.Count -ne 1 -or $controle04.Grille.Columns.Count -ne 4 -or -not $controle04.Grille.ReadOnly) { throw "Le tableau de l’aperçu est incorrect." }
        if ($controle04.LireAvertissements -or $controle04.Avertissements.Content.Controls.Count -ne 1) { throw "Un avertissement court ne doit pas nécessiter de défilement." }
        if ($controle04.Profil.Bounds.IntersectsWith($controle04.Compteur.Bounds)) { throw "Compteur masqué par le titre." }
        $controle04.Fenetre.Add_Shown({
          $u = $this.Tag
          try {
            foreach ($i in 1,2,0) {
              $u.Filtres[$i].PerformClick()
              if ($u.Grille.Rows.Count -ne 1 -or $u.Grille.Rows[0].Cells[0].Value -ne $u.Lignes[$i].Reglage) { $u.ErreurFiltre = "Filtre $i incorrect."; break }
            }
          } catch { $u.ErreurFiltre = $_.Exception.Message } finally { $u.Annuler.PerformClick() }
        })
        if ($controle04.Fenetre.ShowDialog($f) -ne [Windows.Forms.DialogResult]::Cancel) { throw "L’aperçu n’a pas confirmé l’annulation du plan." }
        if ($controle04.ErreurFiltre) { throw $controle04.ErreurFiltre }
      } finally { $controle04.Fenetre.Dispose() }
      if (-not $barreBas.Visible -or -not $bAnnulerBas.Visible -or -not $bAppliquer.Visible) { throw "Les actions du bas manquent sur l’Accueil." }
      foreach ($carteRapide in $rapides.Values) { if ($carteRapide.Parent.Bottom -gt $barreBas.Top) { throw "La barre d’actions masque un raccourci de l’Accueil." } }
      if ($pages["bios"].Construite -or $rtb.TextLength -or -not $tStats.Enabled) { throw "État initial du guide BIOS ou du suivi en direct incorrect." }
      Afficher "bios"
      if (-not $pages["bios"].Panel.Visible -or $rtb.TextLength -le 0 -or $tStats.Enabled) { throw "La première consultation du guide BIOS a échoué." }
      Afficher-Groupe "performance"
      if (-not $pages["perf"].Panel.Visible) { throw "Performance inaccessible." }
      if ($DossierTests) {
        & (Join-Path $DossierTests "Tester-CarteMaj.ps1")
      }
      if ($script:lRedemarrageGPU.Text -cne (T "Redémarrage requis") -or -not $script:lRedemarrageGPU.Visible) { throw "Le statut de redémarrage GPU manque." }
      if ($swHiber.Parent.Tag.Titre -ne "Hibernation" -or -not $script:lEtatHibernation.Visible) { throw "L’état d’hibernation est absent." }
      Afficher "session"
      if (-not $pages["session"].Panel.Visible) { throw "Session de jeu inaccessible." }
      if (-not $energieConnue -and ($swSePlan.Enabled -or $swOpt["optim:Hibernation"].Enabled)) { throw "Un état de batterie inconnu a déverrouillé une option." }
      Afficher "accueil"
      Afficher-Groupe "performance"
      if ($script:pageActive -ne "perf" -or -not $pages["perf"].Panel.Visible -or $pages["session"].Panel.Visible) { throw "Retour sur Performance incorrect." }

      $pages["sante"].Construite = $true  # La réponse retardée est déclenchée ci-dessous.
      Afficher "sante"
      $poigneeSante = $pages["sante"].Panel.Handle
      if (-not [LkNative]::IsWindowVisible($poigneeSante)) { throw "Santé inaccessible." }
      Afficher-Groupe "performance"
      Remplir-Sante $null
      if ([LkNative]::IsWindowVisible($poigneeSante)) { throw "Le résultat tardif de Santé a rendu une page cachée visible." }
      if (-not [LkNative]::IsWindowVisible($pages["perf"].Panel.Handle)) { throw "Le résultat tardif a caché Performance." }

      $toucheFormulaire = $f.GetType().GetMethod("OnKeyDown", [Reflection.BindingFlags]"Instance,NonPublic")
      [void]$toucheFormulaire.Invoke($f, @([Windows.Forms.KeyEventArgs]::new([Windows.Forms.Keys]::Control -bor [Windows.Forms.Keys]::F)))
      if (-not $tbRech.Focused -or [LkTestChamp]::Indication($tbRech.Handle) -cne (T "Rechercher")) { throw "Ctrl+F n'a pas activé le champ avec son indication." }
      $tbRech.Text = T "Masquer les fichiers récents"
      Chercher $tbRech.Text
      for ($i = 0; $i -lt $script:resultats.Count; $i++) {
        if ($script:resultats[$i].Ctrl.Tag.Cle -eq "optim:ExplorateurRecents") { break }
      }
      if ($i -ge $script:resultats.Count) { throw "Le réglage Explorateur est absent de la recherche." }
      Selection-Recherche $i
      $declencher = $tbRech.GetType().GetMethod("OnKeyDown", [Reflection.BindingFlags]"Instance,NonPublic")
      [void]$declencher.Invoke($tbRech, @([Windows.Forms.KeyEventArgs]::new([Windows.Forms.Keys]::Enter)))
      if ($script:pageActive -ne "explorateur") { throw "Entrée n'ouvre pas la page du résultat." }
      if ($tbRech.Text.Length -or [LkTestChamp]::Indication($tbRech.Handle) -cne (T "Rechercher")) { throw "Indication perdue après effacement de la recherche." }
      Afficher "infos"
      if (-not $pages["infos"].Panel.Visible -or -not $bRap.Enabled) { throw "Matériel ou Rapport système inaccessible." }

      if ([LkSafe]::Erreurs -or [LkAnim]::Erreurs) { throw ("Rendu ou animation : " + [LkSafe]::Derniere + [LkAnim]::DerniereErreur) }
      [Console]::WriteLine("PASS interface Windows, pictogrammes, champ de recherche, navigation, lecture tardive et mode réduit.")
      $script:codeVerification = 0
      $f.Close()
    } catch {
      [Console]::Error.WriteLine($_.ToString())
      $tVerification.Stop(); $f.Close()
    }
  })
  $f.Add_Shown({ $dureeVerification.Start(); $tVerification.Start() })
  $f.Add_FormClosed({ $tVerification.Dispose() })
} elseif ($TestAuto) {
  $f.Add_Shown({ foreach ($sw in $toggles) { if ($sw.Tag.Cle -ne "logicielstiers") { $sw.Checked = $true } }; $bAppliquer.PerformClick() })
}
try { [void]$f.ShowDialog() } catch { if (-not $script:fenetreVue) { Plantage-Demarrage $_.Exception.Message } else { Noter-Plantage $_.Exception.Message } }
Fermer-Chargement
if ($VerifierInterface) { exit $script:codeVerification }
exit 0
