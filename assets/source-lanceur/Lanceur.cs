// LuKZyR Optimisation - lanceur .exe
// Demande les droits administrateur (manifeste requireAdministrator) puis lance l'interface PowerShell
// scripts\LuKZyR-Optimisation.ps1 située à côté de l'exe. Aucune dépendance (.NET Framework 4.x de Windows).
// v5.2 : affiche TOUT DE SUITE un écran de chargement (même look que celui de l'appli) pendant que
// PowerShell démarre ; il reste en veille jusqu'à l'affichage de la fenêtre principale.
using System;
using System.ComponentModel;
using System.Diagnostics;
using System.Drawing;
using System.Globalization;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Windows.Forms;
using EventWaitHandle = System.Threading.EventWaitHandle;
using EventResetMode = System.Threading.EventResetMode;
using RegisteredWaitHandle = System.Threading.RegisteredWaitHandle;
using ThreadPool = System.Threading.ThreadPool;
using Microsoft.Win32;

[assembly: AssemblyTitle("LuKZyR Optimisation")]
[assembly: AssemblyProduct("LuKZyR Optimisation")]
[assembly: AssemblyDescription("Lanceur de LuKZyR Optimisation")]
[assembly: AssemblyCompany("Lukzyr")]
[assembly: AssemblyCopyright("Copyright © 2026 Lukzyr")]
[assembly: AssemblyVersion("0.2.0.0")]
[assembly: AssemblyFileVersion("0.2.0.12")]
[assembly: AssemblyInformationalVersion("0.2.0-beta+6.12")]

sealed class Chargement : LkSurfaceChargement {
  readonly Timer minuteur = new Timer();
  readonly EventWaitHandle relai, pret;
  readonly Func<Point?, long, Process> lancer;
  readonly long debut = Stopwatch.GetTimestamp();
  Process proc;
  RegisteredWaitHandle attenteRelai, attenteFenetre;

  internal int CodeSortie { get; private set; }

  internal Chargement(bool clair, bool en, string racine, string version, EventWaitHandle relai, EventWaitHandle pret, Func<Point?, long, Process> lancer)
      : base(clair, version, racine, en) {
    this.relai = relai; this.pret = pret; this.lancer = lancer;
    Text = "LuKZyR Optimisation - lanceur";
    AfficherProgression(0f, en ? "Starting the application…" : "Démarrage de l’application…");
    AfficherTemps(0, false);
    minuteur.Interval = 1000; minuteur.Tick += Tick;
  }
  protected override void OnShown(EventArgs e) {
    base.OnShown(e);
    Refresh();
    try {
      proc = lancer(Location, debut);
      if (proc == null) throw new InvalidOperationException("PowerShell n'a pas été lancé.");
      // Les signaux sont mémorisés, même si le premier rendu a précédé l’abonnement.
      try {
        attenteRelai = ThreadPool.RegisterWaitForSingleObject(relai, Signale, null, -1, true);
        attenteFenetre = ThreadPool.RegisterWaitForSingleObject(pret, Signale, null, -1, true);
      } catch (NotSupportedException) { minuteur.Interval = 120; }
        catch (System.Security.SecurityException) { minuteur.Interval = 120; }
      minuteur.Start();
    } catch (Exception ex) {
      CodeSortie = 2;
      Hide();
      MessageBox.Show("Impossible de lancer PowerShell :\n" + ex.Message, "LuKZyR Optimisation", MessageBoxButtons.OK, MessageBoxIcon.Error);
      Close();
    }
  }
  void Signale(object state, bool timeout) {
    try { BeginInvoke((MethodInvoker)TraiterRelai); } catch (InvalidOperationException) { }
  }
  void TraiterRelai() {
    if (IsDisposed || Disposing) return;
    if (pret.WaitOne(0)) Close();
    else if (Visible && relai.WaitOne(0)) Hide();
  }
  void Tick(object o, EventArgs e) {
    if (attenteRelai == null || attenteFenetre == null) {
      TraiterRelai();
      if (IsDisposed || Disposing) return;
    }
    int? sortie = LireSortie();
    if (sortie.HasValue) {
      CodeSortie = sortie.Value;
      if (CodeSortie != 0 && CodeSortie != 3) { minuteur.Stop(); Hide(); Lanceur.SignalerPlantage(CodeSortie); }
      Close();
      return;
    }
    double ecoule = (Stopwatch.GetTimestamp() - (double)debut) / Stopwatch.Frequency;
    if (ecoule >= 600) { Close(); return; }
    if (!Visible) return;
    AfficherTemps(ecoule, ecoule >= 12);
  }
  int? LireSortie() {
    try { return proc.HasExited ? (int?)proc.ExitCode : null; }
    catch (Win32Exception) { return null; }
    catch (InvalidOperationException) { return null; }
  }
  protected override void Dispose(bool disposing) {
    if (disposing) {
      if (attenteRelai != null) { attenteRelai.Unregister(null); attenteRelai = null; }
      if (attenteFenetre != null) { attenteFenetre.Unregister(null); attenteFenetre = null; }
      minuteur.Dispose();
      if (proc != null) proc.Dispose();
    }
    base.Dispose(disposing);
  }
}


static class Lanceur {
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int MessageBoxW(IntPtr h, string texte, string titre, uint type);
  [DllImport("user32.dll")] static extern bool SetProcessDPIAware();

  static string dossierDonnees = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "Lukzyr");
  static readonly string FichierErreurs = Path.Combine(dossierDonnees, "erreurs-powershell-" + Guid.NewGuid().ToString("N") + ".txt");
  // v5.6 : message visible + journal quand l'appli s'arrête au démarrage
  public static void SignalerPlantage(int code) {
    string detail = "";
    try { if (File.Exists(FichierErreurs)) { detail = File.ReadAllText(FichierErreurs).Trim(); if (detail.Length > 1200) detail = "..." + detail.Substring(detail.Length - 1200); } } catch { }
    string journal = Path.Combine(dossierDonnees, "plantage-demarrage.txt");
    try { File.AppendAllText(journal, "[" + DateTime.Now.ToString("s") + "] code " + code + "\r\n" + detail + "\r\n"); } catch { }
    MessageBoxW(IntPtr.Zero, "LuKZyR Optimisation n'a pas pu démarrer (code " + code + ").\n\n" + (detail.Length > 0 ? detail + "\n\n" : "") + "Détails enregistrés dans :\n" + journal, "LuKZyR Optimisation", 0x10);
  }

  static bool PreparerJournal() {
    try {
      Directory.CreateDirectory(dossierDonnees);
      using (File.Open(FichierErreurs, FileMode.CreateNew, FileAccess.Write)) { }
      return true;
    } catch { return false; }
  }

  [STAThread]
  static int Main() {
    LkIdentiteAppli.EnregistrerProcessus();
    string dossier = AppDomain.CurrentDomain.BaseDirectory;
    string script = Path.Combine(dossier, "scripts", "LuKZyR-Optimisation.ps1");
    if (!File.Exists(script)) {
      MessageBoxW(IntPtr.Zero, "Fichier introuvable :\n" + script + "\n\nGarde l'exe dans le dossier LuKZyR-Optimisation (avec le dossier scripts).", "LuKZyR Optimisation", 0x10);
      return 1;
    }
    string ps = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), @"WindowsPowerShell\v1.0\powershell.exe");
    if (!File.Exists(ps)) ps = "powershell.exe";
    string idChargement = Guid.NewGuid().ToString("N");
    bool lance = false;
    Func<Point?, long, Process> lancer = (position, debut) => {
      if (lance) return null;
      const string arguments = "-NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File ";
      ProcessStartInfo si;
      if (PreparerJournal()) {
        // Le fichier reste lisible après la fermeture du lanceur, sans dépendre d'un tuyau ouvert.
        string cmd = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), "cmd.exe");
        si = new ProcessStartInfo(cmd, "/d /s /v:off /c \"\"%LK_START_POWERSHELL%\" " + arguments + "\"%LK_START_SCRIPT%\" 2>\"%LK_START_ERRORS%\"\"");
        si.EnvironmentVariables["LK_START_POWERSHELL"] = ps;
        si.EnvironmentVariables["LK_START_SCRIPT"] = script;
        si.EnvironmentVariables["LK_START_ERRORS"] = FichierErreurs;
      } else {
        // Un dossier ProgramData inaccessible ne doit pas empêcher l'application de démarrer.
        si = new ProcessStartInfo(ps, arguments + "\"" + script + "\"");
      }
      si.UseShellExecute = false; si.CreateNoWindow = true; si.WorkingDirectory = dossier;
      si.EnvironmentVariables["LK_SPLASH_READY"] = idChargement;
      si.EnvironmentVariables["LK_SPLASH_DEBUT"] = debut.ToString(CultureInfo.InvariantCulture);
      if (position.HasValue) {
        Point p = position.Value;
        si.EnvironmentVariables["LK_SPLASH_POSITION"] = p.X.ToString(CultureInfo.InvariantCulture) + "," + p.Y.ToString(CultureInfo.InvariantCulture);
      } else { si.EnvironmentVariables.Remove("LK_SPLASH_POSITION"); }
      Process processus = Process.Start(si);
      if (processus == null) throw new InvalidOperationException("PowerShell n'a pas été lancé.");
      lance = true;
      return processus;
    };
    // Préférences de l'appli (thème, langue) pour un écran de chargement identique
    bool clair = false, en = false;
    try {
      using (RegistryKey k = Registry.CurrentUser.OpenSubKey(@"Software\Lukzyr")) {
        if (k != null) { clair = string.Equals(k.GetValue("Theme") as string, "clair"); string l = k.GetValue("Langue") as string; en = l == "en" || (l != "fr" && System.Globalization.CultureInfo.CurrentUICulture.TwoLetterISOLanguageName != "fr"); }
        else en = System.Globalization.CultureInfo.CurrentUICulture.TwoLetterISOLanguageName != "fr";
      }
    } catch { }
    string version = "v0.2" + (en ? " beta" : " bêta");
    try {
      SetProcessDPIAware();
      Application.EnableVisualStyles();
      using (var relai = new EventWaitHandle(false, EventResetMode.ManualReset, LkChargement.NomEvenement(false, idChargement)))
      using (var pret = new EventWaitHandle(false, EventResetMode.ManualReset, LkChargement.NomEvenement(true, idChargement)))
      using (var ecran = new Chargement(clair, en, dossier, version, relai, pret, lancer)) {
        Application.Run(ecran);
        return ecran.CodeSortie;
      }
    } catch (Exception) {
      // Écran de chargement impossible : on lance quand même l'appli
      if (lance) return 0;
      try {
        using (lancer(null, Stopwatch.GetTimestamp())) { }
        return 0;
      } catch (Exception ex2) {
        MessageBoxW(IntPtr.Zero, "Impossible de lancer PowerShell :\n" + ex2.Message, "LuKZyR Optimisation", 0x10);
        return 2;
      }
    }
  }
}
