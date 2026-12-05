"""Crée ou vérifie le ZIP portable de LuKZyR Optimisation."""

import argparse
import re
from pathlib import Path
from tempfile import NamedTemporaryFile
from zipfile import ZIP_DEFLATED, ZipFile

DOSSIER = "LuKZyR-Optimisation/"
FICHIERS = {
    "LuKZyR Optimisation.exe",
    "LANCER - LuKZyR Optimisation.bat",
    "assets/logo.png",
    "assets/lukzyr.ico",
    "assets/source-lanceur/LkIdentiteAppli.cs",
    "guides/Guide-BIOS.txt",
    "scripts/Chargement.ps1",
    "scripts/Debloat-PC.ps1",
    "scripts/Desinstaller-Edge.ps1",
    "scripts/Detection-Materiel.ps1",
    "scripts/Guide-BIOS.ps1",
    "scripts/Installer-Applis.ps1",
    "scripts/LkChargement.dll",
    "scripts/LuKZyR-Optimisation.ps1",
    "scripts/Mode-console.bat",
    "scripts/Optimisation-PC.ps1",
    "scripts/Point-Restauration.ps1",
    "scripts/Reparer-Reglages.ps1",
    "scripts/Sauvegarde-Reglages.ps1",
    "scripts/Traductions.ps1",
}


def dll_interface(noms):
    fichiers = [n for n in noms if re.fullmatch(r"scripts/LkUi-[0-9A-F]{20}\.dll", n)]
    if len(fichiers) != 1:
        raise ValueError("Une seule DLL d’interface précompilée est attendue.")
    return fichiers[0]


def verifier(chemin):
    with ZipFile(chemin) as archive:
        noms = archive.namelist()
        ui = dll_interface(n.removeprefix(DOSSIER) for n in noms)
        attendus = {DOSSIER + n for n in FICHIERS | {ui}}
        if sorted(noms) != sorted(attendus):
            raise ValueError(f"Contenu incorrect. Manquants {attendus - set(noms)}, "
                             f"supplémentaires {set(noms) - attendus}, "
                             f"doublons {len(noms) - len(set(noms))}.")
        erreur = archive.testzip()
        if erreur:
            raise ValueError(f"Fichier ZIP endommagé : {erreur}")


def creer(racine, chemin):
    ui = dll_interface(p.relative_to(racine).as_posix()
                       for p in (racine / "scripts").glob("LkUi-*.dll"))
    with NamedTemporaryFile(dir=chemin.parent, delete=False) as fichier:
        temporaire = Path(fichier.name)
    try:
        with ZipFile(temporaire, "w", ZIP_DEFLATED, compresslevel=9) as archive:
            for nom in sorted(FICHIERS | {ui}):
                source = racine / nom
                if not source.is_file():
                    raise FileNotFoundError(f"Fichier de distribution absent : {nom}")
                archive.write(source, DOSSIER + nom)
        verifier(temporaire)
        temporaire.replace(chemin)
    finally:
        temporaire.unlink(missing_ok=True)


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    commandes = cli.add_subparsers(dest="action", required=True)
    creation = commandes.add_parser("creer")
    creation.add_argument("racine", type=Path)
    creation.add_argument("zip", type=Path)
    commandes.add_parser("verifier").add_argument("zip", type=Path)
    args = cli.parse_args()
    if args.action == "creer":
        creer(args.racine, args.zip)
    else:
        verifier(args.zip)
    print(f"{len(FICHIERS) + 1} fichiers vérifiés dans {args.zip.name}.")
