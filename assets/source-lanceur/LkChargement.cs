// Ecran de chargement WinForms partage entre le lanceur et PowerShell.
using System;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.Globalization;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

#if !LK_LANCEUR
[assembly: AssemblyTitle("LuKZyR Optimisation - chargement")]
[assembly: AssemblyProduct("LuKZyR Optimisation")]
[assembly: AssemblyCompany("Lukzyr")]
[assembly: AssemblyCopyright("Copyright © 2026 Lukzyr")]
[assembly: AssemblyVersion("0.2.0.0")]
[assembly: AssemblyFileVersion("0.2.0.11")]
[assembly: AssemblyInformationalVersion("0.2.0-beta+6.11")]
#endif

internal sealed class ProgressionChargement {
  internal float Valeur { get; private set; }
  internal ProgressionChargement(float valeur) { Valeur = valeur; }
  internal void Avancer(float cible, double secondes, bool reduit) {
    cible = Math.Max(Valeur, Math.Min(cible, 100f));
    Valeur = reduit ? cible : Valeur + (cible - Valeur) * (float)(1 - Math.Exp(-15 * Math.Max(0, secondes)));
    if (cible - Valeur < 0.15f) Valeur = cible;
  }
  internal static double Opacite(double secondes) {
    double reste = Math.Max(0, Math.Min(1, 1 - secondes / 0.12));
    return reste * reste * (3 - 2 * reste);
  }
  internal static int Intervalle(float affiche, float cible, bool fermeture) {
    if (fermeture) return 16;
    return cible - affiche >= 0.15f ? 25 : 750;
  }
}

internal class LkSurfaceChargement : Form {
  [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int a, ref int v, int s);
  [DllImport("user32.dll")] static extern bool SystemParametersInfo(int action, int param, ref int valeur, int flags);
  readonly string racine, version;
  readonly bool anglais;
  const int Largeur = 600, Hauteur = 240;
  readonly Color fond, bord, texte, gris, acc, piste, attente;
  readonly Color panneauDebut, panneauFin, motif, barreDebut, barreFin;
  readonly string[] phases, indications;
  readonly float s;
  readonly Font titre, etiquette, categorie, statut;
  readonly Icon iconeFenetre;
  Bitmap decor;
  float pourcent;
  int phase;
  string etape = "", libelle = "";
  int secondes = -1;
  bool attenteLongue;
  protected bool ImageDessinee { get; private set; }

  internal static bool ReduireMouvement(bool preference) {
    int active = 1;
    try { if (SystemParametersInfo(0x1042, 0, ref active, 0) && active == 0) return true; } catch { }
    return preference;
  }
  internal LkSurfaceChargement(bool clair, string version, string racine, bool anglais) {
    this.racine = racine; this.version = version; this.anglais = anglais;
    fond = C(clair ? "#f5f7fc" : "#141723"); bord = C(clair ? "#d8deeb" : "#303851");
    texte = C(clair ? "#171c30" : "#f2f4ff"); gris = C(clair ? "#475371" : "#aab3ca");
    acc = C(clair ? "#493294" : "#a9e5ff"); piste = C(clair ? "#e0e4f0" : "#343c54");
    attente = C(clair ? "#8b4b06" : "#ffd286");
    panneauDebut = C(clair ? "#edf5ff" : "#181d36"); panneauFin = C(clair ? "#e3dbfa" : "#30254c");
    motif = C(clair ? "#d0cdea" : "#394262");
    barreDebut = C(clair ? "#286dc8" : "#45bdf0"); barreFin = C(clair ? "#704adc" : "#a485ff");
    phases = anglais ? new[] { "STEP 1 OF 3 · STARTUP", "STEP 2 OF 3 · HARDWARE", "STEP 3 OF 3 · INTERFACE" }
                     : new[] { "ÉTAPE 1 SUR 3 · DÉMARRAGE", "ÉTAPE 2 SUR 3 · MATÉRIEL", "ÉTAPE 3 SUR 3 · INTERFACE" };
    indications = anglais ? new[] { "Loading PowerShell components.", "Reading your PC’s hardware.", "Preparing the dashboard." }
                          : new[] { "Chargement des composants PowerShell.", "Lecture des composants de votre PC.", "Mise en place du tableau de bord." };
    using (Graphics g = Graphics.FromHwnd(IntPtr.Zero)) {
      Screen ecran = Screen.PrimaryScreen;
      float dpi = Math.Max(1f, g.DpiX / 96f);
      Rectangle bureau = ecran == null ? Rectangle.Empty : ecran.WorkingArea;
      s = bureau.IsEmpty ? dpi : Math.Min(dpi, Math.Min(bureau.Width / (Largeur + 32f), bureau.Height / (Hauteur + 32f)));
    }
    FormBorderStyle = FormBorderStyle.None; StartPosition = FormStartPosition.CenterScreen;
    AutoScaleMode = AutoScaleMode.None; ClientSize = new Size(S(Largeur), S(Hauteur)); BackColor = fond;
    DoubleBuffered = true; ShowInTaskbar = true;
    AccessibleName = anglais ? "LuKZyR startup" : "Démarrage de LuKZyR";
    titre = Police(16, FontStyle.Bold);
    etiquette = Police(13, FontStyle.Regular);
    categorie = Police(11, FontStyle.Bold);
    statut = Police(22, FontStyle.Bold);
    try {
      string chemin = Path.Combine(racine, "assets", "lukzyr.ico");
      if (File.Exists(chemin)) iconeFenetre = new Icon(chemin);
      else {
        string lanceur = LkIdentiteAppli.Lanceur(racine);
        if (File.Exists(lanceur)) iconeFenetre = Icon.ExtractAssociatedIcon(lanceur);
      }
      if (iconeFenetre != null) Icon = iconeFenetre;
    } catch { }
  }
  static Color C(string h) { return ColorTranslator.FromHtml(h); }
  int S(float n) { return (int)Math.Round(n * s); }
  Rectangle Zone(int x, int y, int w, int h) { return Rectangle.FromLTRB(S(x), S(y), S(x + w), S(y + h)); }
  Rectangle BarreProgression { get { return Zone(152, 179, 424, 7); } }
  Font Police(float taille, FontStyle style) { return new Font("Segoe UI", taille * s, style, GraphicsUnit.Pixel); }
  protected void ReprendrePosition(string position) {
    if (string.IsNullOrEmpty(position)) return;
    string[] parties = position.Split(new char[] { ',' });
    int x, y;
    if (parties.Length != 2 || !int.TryParse(parties[0], NumberStyles.Integer, CultureInfo.InvariantCulture, out x)
        || !int.TryParse(parties[1], NumberStyles.Integer, CultureInfo.InvariantCulture, out y)) return;
    Point origine = new Point(x, y);
    Rectangle fenetre = new Rectangle(origine, Size);
    foreach (Screen ecran in Screen.AllScreens) {
      Rectangle zone = ecran.WorkingArea;
      if (!zone.Contains(origine) || !zone.Contains(fenetre)) continue;
      StartPosition = FormStartPosition.Manual;
      Location = origine;
      return;
    }
  }
  internal static double TempsLanceur(string valeur) {
    long debut;
    if (!long.TryParse(valeur, NumberStyles.None, CultureInfo.InvariantCulture, out debut)) return 0;
    double age = (Stopwatch.GetTimestamp() - (double)debut) / Stopwatch.Frequency;
    return age >= 0 && age <= 600 ? age : 0;
  }
  internal static string FormaterTemps(int secondes, bool anglais) {
    string duree = secondes < 60 ? secondes + " s" : string.Format("{0} min {1:00} s", secondes / 60, secondes % 60);
    return (anglais ? "Elapsed · " : "Temps écoulé · ") + duree;
  }
  static GraphicsPath Arrondi(RectangleF r, float rayon) {
    GraphicsPath p = new GraphicsPath();
    float d = Math.Min(rayon * 2, Math.Min(r.Width, r.Height));
    if (d < 1) { p.AddRectangle(r); return p; }
    p.AddArc(r.Left, r.Top, d, d, 180, 90);
    p.AddArc(r.Right - d, r.Top, d, d, 270, 90);
    p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
    p.AddArc(r.Left, r.Bottom - d, d, d, 90, 90);
    p.CloseFigure(); return p;
  }
  const TextFormatFlags Ligne = TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine | TextFormatFlags.NoPadding |
    TextFormatFlags.NoPrefix | TextFormatFlags.PreserveGraphicsClipping;
  const TextFormatFlags Texte = Ligne | TextFormatFlags.Left | TextFormatFlags.EndEllipsis;
  Bitmap CreerDecor() {
    Bitmap bm = new Bitmap(ClientSize.Width, ClientSize.Height);
    using (Graphics g = Graphics.FromImage(bm)) {
      g.Clear(fond); g.SmoothingMode = SmoothingMode.AntiAlias;
      Rectangle panneau = Zone(0, 0, 128, Hauteur);
      using (var b = new LinearGradientBrush(panneau, panneauDebut, panneauFin, 45f)) g.FillRectangle(b, panneau);
      using (Pen pen = new Pen(motif)) {
        g.DrawLine(pen, 0, S(58), S(58), 0);
        g.DrawLine(pen, S(85), S(Hauteur), S(128), S(197));
      }
      using (Pen pen = new Pen(bord)) {
        g.DrawLine(pen, S(128), 0, S(128), bm.Height - 1);
        g.DrawRectangle(pen, 0, 0, bm.Width - 1, bm.Height - 1);
      }
      Rectangle signe = Zone(28, 78, 72, 72);
      try {
        using (Image logo = Image.FromFile(Path.Combine(racine, "assets", "logo.png"))) {
          g.InterpolationMode = InterpolationMode.HighQualityBicubic;
          g.DrawImage(logo, signe);
        }
      } catch {
        if (iconeFenetre != null) g.DrawIcon(iconeFenetre, signe);
        else TextRenderer.DrawText(g, "L", titre, signe, acc, Ligne | TextFormatFlags.HorizontalCenter);
      }
      TextRenderer.DrawText(g, "LuKZyR Optimisation", titre, Zone(152, 21, 250, 27), texte, Texte);
      TextRenderer.DrawText(g, version, etiquette, Zone(6, 201, 116, 22), gris,
        Ligne | TextFormatFlags.HorizontalCenter | TextFormatFlags.EndEllipsis);
      using (GraphicsPath p = Arrondi(BarreProgression, S(4)))
      using (var b = new SolidBrush(piste)) g.FillPath(b, p);
    }
    return bm;
  }
  protected void AfficherProgression(float valeur, string message) {
    AfficherEtape(valeur, valeur, message);
  }
  protected void AfficherEtape(float affiche, float cible, string message) {
    message = message ?? "";
    int nouvellePhase = cible >= 70f ? 2 : cible >= 20f ? 1 : 0;
    if (nouvellePhase != phase) {
      phase = nouvellePhase;
      Invalidate(Zone(152, 69, 424, 21));
      Invalidate(Zone(152, 133, 424, 27));
    }
    bool nouveauTexte = message != etape;
    if (nouveauTexte) {
      etape = message; libelle = message.TrimEnd('.', '…');
      AccessibleDescription = message;
    }
    int largeur = BarreProgression.Width;
    if (nouveauTexte || (int)affiche != (int)pourcent) Invalidate(Zone(152, 94, 424, 34));
    if (Math.Round(affiche * largeur / 100f) != Math.Round(pourcent * largeur / 100f)) Invalidate(BarreProgression);
    pourcent = affiche;
  }
  protected void AfficherTemps(double ecoule, bool longAttente) {
    int nouveau = Math.Max(0, (int)ecoule);
    if (nouveau != secondes && (nouveau >= 8 || secondes >= 8)) Invalidate(Zone(398, 22, 178, 24));
    if (longAttente != attenteLongue) Invalidate(Zone(152, 196, 424, 24));
    secondes = nouveau; attenteLongue = longAttente;
  }
  protected override void OnHandleCreated(EventArgs e) {
    base.OnHandleCreated(e);
    LkIdentiteAppli.EnregistrerFenetre(Handle, racine);
    try { int v = 2; DwmSetWindowAttribute(Handle, 33, ref v, 4); } catch { }
  }
  protected override void OnPaintBackground(PaintEventArgs e) { }
  protected override void OnPaint(PaintEventArgs e) {
    if (decor == null) decor = CreerDecor();
    Graphics g = e.Graphics;
    Rectangle clip = Rectangle.Intersect(e.ClipRectangle, ClientRectangle);
    if (clip.IsEmpty) return;
    g.DrawImage(decor, clip, clip, GraphicsUnit.Pixel);
    if (clip.IntersectsWith(Zone(152, 69, 424, 21)))
      TextRenderer.DrawText(g, phases[phase], categorie, Zone(152, 69, 424, 21), acc, Texte);
    if (clip.IntersectsWith(Zone(152, 94, 424, 34))) {
      TextRenderer.DrawText(g, libelle, statut, Zone(152, 94, 347, 34), texte, Texte);
      TextRenderer.DrawText(g, (int)pourcent + " %", statut, Zone(498, 94, 78, 34), acc, Ligne | TextFormatFlags.Right);
    }
    if (clip.IntersectsWith(Zone(152, 133, 424, 27)))
      TextRenderer.DrawText(g, indications[phase], etiquette, Zone(152, 133, 424, 27), gris, Texte);
    Rectangle barre = BarreProgression;
    float avance = barre.Width * pourcent / 100f;
    if (avance >= 1 && clip.IntersectsWith(barre)) {
      RectangleF partie = new RectangleF(barre.X, barre.Y, avance, barre.Height);
      g.SmoothingMode = SmoothingMode.AntiAlias;
      using (GraphicsPath p = Arrondi(partie, S(4)))
      using (var b = new LinearGradientBrush(partie, barreDebut, barreFin, 0f)) g.FillPath(b, p);
    }
    if (secondes >= 8 && clip.IntersectsWith(Zone(398, 22, 178, 24)))
      TextRenderer.DrawText(g, FormaterTemps(secondes, anglais), etiquette, Zone(398, 22, 178, 24), gris,
        Ligne | TextFormatFlags.Right | TextFormatFlags.EndEllipsis);
    if (attenteLongue && clip.IntersectsWith(Zone(152, 196, 424, 24)))
      TextRenderer.DrawText(g, anglais ? "This step is taking longer…" : "Cette étape prend du temps…", etiquette,
        Zone(152, 196, 424, 24), attente, Texte);
    ImageDessinee = true;
    base.OnPaint(e);
  }
  protected override void Dispose(bool disposing) {
    if (disposing) {
      if (decor != null) { decor.Dispose(); decor = null; }
      if (iconeFenetre != null) iconeFenetre.Dispose();
      titre.Dispose(); etiquette.Dispose(); categorie.Dispose(); statut.Dispose();
    }
    base.Dispose(disposing);
  }
}

internal sealed class EtatChargement {
  internal readonly float Pct;
  internal readonly string Etape;
  internal readonly bool Termine;
  internal EtatChargement(float pct, string etape, bool termine) { Pct = pct; Etape = etape; Termine = termine; }
}

public static class LkChargement {
  [DllImport("user32.dll")] static extern bool PostMessage(IntPtr h, int m, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
  static readonly object verrou = new object();
  static readonly ManualResetEventSlim lance = new ManualResetEventSlim(false);
  static Thread fil;
  internal static volatile EtatChargement Etat = new EtatChargement(0, "", false);
  internal static volatile bool Ferme, Pret, Visible;
  internal const int MessageProgression = 0x8000 + 37;
  internal static volatile IntPtr Hwnd;
  public static volatile string DerniereErreur = "";

  // Signature conservee pour le chargement depuis les versions precedentes.
  public static bool Start(bool clair, string version, string racine, string etape, float pct, float max) {
    return Start(clair, version, racine, etape, pct, max, false);
  }
  public static bool Start(bool clair, string version, string racine, string etape, float pct, float max, bool reduit) {
    return Start(clair, version, racine, etape, pct, max, reduit, CultureInfo.CurrentUICulture.TwoLetterISOLanguageName != "fr");
  }
  public static bool Start(bool clair, string version, string racine, string etape, float pct, float max, bool reduit, bool anglais) {
    if (!StartAsync(clair, version, racine, etape, pct, reduit, anglais)) return false;
    if (lance.Wait(1200) && Active) return true;
    if (!AnnulerInitialisation() && Active) return true;
    if (DerniereErreur.Length == 0) DerniereErreur = "La fenêtre de chargement n'a pas répondu.";
    return false;
  }
  public static bool InitialisationTerminee { get { return lance.IsSet; } }
  public static bool StartAsync(bool clair, string version, string racine, string etape, float pct, bool reduit, bool anglais) {
    lock (verrou) {
      if (fil != null && fil.IsAlive) return !Ferme;
      DerniereErreur = "";
      Etat = new EtatChargement(float.IsNaN(pct) ? 0 : Math.Max(0, Math.Min(pct, 99f)), etape ?? "", false);
      Ferme = Pret = Visible = false;
      lance.Reset();
      try {
        try { SetProcessDPIAware(); } catch { }
        fil = new Thread(() => Executer(clair, version, racine, reduit, anglais));
        fil.IsBackground = true; fil.Name = "LkChargement";
        fil.SetApartmentState(ApartmentState.STA);
        fil.Start();
        return true;
      } catch (Exception ex) {
        DerniereErreur = ex.Message;
        lance.Set();
        return false;
      }
    }
  }
  static void Executer(bool clair, string version, string racine, bool reduit, bool anglais) {
    try {
      Application.SetUnhandledExceptionMode(UnhandledExceptionMode.ThrowException, true);
      using (var ecran = new LkEcranChargement(clair, version, racine, LkSurfaceChargement.ReduireMouvement(reduit), anglais)) {
        if (!Ferme && !Pret) Application.Run(ecran);
      }
    } catch (Exception ex) { DerniereErreur = ex.Message; }
    finally {
      lock (verrou) { Hwnd = IntPtr.Zero; Visible = false; lance.Set(); }
    }
  }
  internal static void Affiche() {
    lock (verrou) {
      if (Ferme || Pret || Visible) return;
      Visible = true;
      lance.Set();
      SignalerLanceur();
    }
  }
  internal static string NomEvenement(bool principal, string id) {
    return (principal ? @"Local\LuKZyR-Pret-" : @"Local\LuKZyR-Chargement-") + id;
  }
  public static void SignalerLanceur() { SignalerLanceur(false); }
  static void SignalerLanceur(bool principal) {
    Guid id;
    if (!Guid.TryParseExact(Environment.GetEnvironmentVariable("LK_SPLASH_READY"), "N", out id)) return;
    try {
      using (EventWaitHandle relai = EventWaitHandle.OpenExisting(NomEvenement(principal, id.ToString("N")))) relai.Set();
    } catch { }
  }
  public static void Step(float pct, float max, string etape) {
    if (float.IsNaN(pct) || float.IsInfinity(pct)) return;
    lock (verrou) {
      EtatChargement avant = Etat;
      float nouveau = Math.Min(99f, pct);
      string texte = etape ?? avant.Etape;
      if (!avant.Termine && nouveau >= avant.Pct && (nouveau != avant.Pct || texte != avant.Etape)) {
        Etat = new EtatChargement(nouveau, texte, false);
        Poster(MessageProgression);
      }
    }
  }
  public static void Finish(string etape) {
    lock (verrou) {
      EtatChargement avant = Etat;
      if (!avant.Termine || etape != null) {
        Etat = new EtatChargement(100, etape ?? avant.Etape, true);
        Poster(MessageProgression);
      }
    }
  }
  public static void Ready() {
    lock (verrou) {
      if (Pret) return;
      if (!Etat.Termine) Etat = new EtatChargement(100, Etat.Etape, true);
      Pret = true;
    }
    Poster(MessageProgression);
    SignalerLanceur(true);
  }
  // Après ce point, un rendu tardif de la DLL ne peut plus masquer le lanceur.
  public static bool AnnulerInitialisation() {
    lock (verrou) {
      if (Visible || Pret || Ferme) return false;
      Ferme = true;
    }
    Poster(0x0010);
    return true;
  }
  public static void Close() {
    lock (verrou) { Ferme = true; }
    Poster(0x0010);
  }
  static void Poster(int message) {
    IntPtr h = Hwnd;
    if (h != IntPtr.Zero) { try { PostMessage(h, message, IntPtr.Zero, IntPtr.Zero); } catch { } }
  }
  public static bool Active { get { return Visible && !Ferme; } }
}

sealed class LkEcranChargement : LkSurfaceChargement {
  readonly Stopwatch horloge = Stopwatch.StartNew();
  readonly System.Windows.Forms.Timer minuteur = new System.Windows.Forms.Timer();
  readonly ProgressionChargement progression;
  readonly bool reduit;
  readonly double ageInitial;
  double precedent, changement, fin = -1, fondu = -1;
  EtatChargement dernierEtat;

  internal LkEcranChargement(bool clair, string version, string racine, bool reduit, bool anglais) : base(clair, version, racine, anglais) {
    this.reduit = reduit;
    dernierEtat = LkChargement.Etat;
    progression = new ProgressionChargement(dernierEtat.Pct);
    Text = "LuKZyR Optimisation - chargement";
    ReprendrePosition(Environment.GetEnvironmentVariable("LK_SPLASH_POSITION"));
    ageInitial = Math.Max(0, TempsLanceur(Environment.GetEnvironmentVariable("LK_SPLASH_DEBUT")) - horloge.Elapsed.TotalSeconds);
    AfficherProgression(progression.Valeur, dernierEtat.Etape);
    AfficherTemps(ageInitial + horloge.Elapsed.TotalSeconds, false);
    minuteur.Interval = 60; minuteur.Tick += Tick;
  }
  protected override void OnHandleCreated(EventArgs e) { base.OnHandleCreated(e); LkChargement.Hwnd = Handle; }
  protected override void OnShown(EventArgs e) {
    base.OnShown(e);
    if (LkChargement.Ferme || LkChargement.Pret) { BeginInvoke((MethodInvoker)Close); return; }
    minuteur.Start();
    Refresh();
  }
  protected override void OnPaint(PaintEventArgs e) {
    base.OnPaint(e);
    if (Visible && ImageDessinee && !LkChargement.Visible) LkChargement.Affiche();
  }
  protected override void WndProc(ref Message message) {
    if (message.Msg == LkChargement.MessageProgression) {
      if (Visible && minuteur.Enabled) Tick(this, EventArgs.Empty);
      return;
    }
    base.WndProc(ref message);
  }
  void Tick(object o, EventArgs e) {
    try {
      double t = horloge.Elapsed.TotalSeconds;
      if (LkChargement.Ferme || t > 600) { Close(); return; }
      EtatChargement etat = LkChargement.Etat;
      bool pret = LkChargement.Pret;
      if (pret && reduit) { Close(); return; }
      if (etat.Pct != dernierEtat.Pct || etat.Etape != dernierEtat.Etape) changement = t;
      if (etat.Termine && fin < 0) fin = t;
      if (pret && fondu < 0) fondu = t;
      // L'intervalle écoulé avant un nouvel objectif appartient à l'étape précédente.
      float cible = !reduit && !pret && etat.Pct != dernierEtat.Pct ? dernierEtat.Pct : etat.Pct;
      progression.Avancer(cible, t - precedent, reduit || pret);
      precedent = t; dernierEtat = etat;
      AfficherEtape(progression.Valeur, etat.Pct, etat.Etape);
      AfficherTemps(ageInitial + (fin < 0 ? t : fin), fin < 0 && t - changement >= 12);
      int intervalle = ProgressionChargement.Intervalle(progression.Valeur, etat.Pct, pret);
      if (minuteur.Interval != intervalle) minuteur.Interval = intervalle;
      if (fondu >= 0) {
        double opacite = ProgressionChargement.Opacite(t - fondu);
        if (opacite <= 0.02) { Close(); return; }
        Opacity = opacite;
      }
    } catch (Exception ex) { LkChargement.DerniereErreur = ex.Message; Close(); }
  }
  protected override void Dispose(bool disposing) {
    if (disposing) minuteur.Dispose();
    base.Dispose(disposing);
  }
}
