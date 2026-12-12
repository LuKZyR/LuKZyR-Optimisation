# Développement et distribution

## Publication d’un nouveau build

1. Depuis le dépôt, indique le dossier qui contient les fichiers compilés et crée le ZIP avec Python 3.9 ou ultérieur.
   `python outils/distribution.py creer . downloads/LuKZyR-Optimisation-v0.2-beta-build-6.14.zip`
2. Remplace les **Notes de version** de ce README et de `LISEZ-MOI.txt` par
   celles du build publié. Mets le numéro public, le build et les changements
   dans chaque note, puis actualise le lien de la section **Installation**.
3. Après le dépôt du ZIP, le workflow **Validation Windows** exécute
   les tests sur Windows Server 2022 et 2025.
4. Renseigne le build, le lien HTTPS du ZIP, le résumé et l’empreinte SHA-256
   dans `version.json`. Vérifie le téléchargement et son empreinte avant de
   publier la mise à jour.

Pour tester un ZIP extrait, ouvre Windows PowerShell dans le dépôt et lance
`.\tests\Tester-Windows.ps1 -ProjectRoot "C:\chemin\LuKZyR-Optimisation"`
en indiquant le dossier qui contient l’EXE extrait. Dans une console ouverte
en administrateur, le test vérifie aussi le lanceur EXE.

## Depuis les sources

Télécharge ou clone le dépôt pour obtenir les sources et les outils de compilation. Le [mode d’emploi détaillé](../LISEZ-MOI.txt) y est également disponible.

Recompile le lanceur et la DLL de chargement avec le compilateur C# fourni
avec Windows (.NET Framework 4) en exécutant cette commande.

```bat
assets\source-lanceur\Compiler-Lanceur.bat
```

Il produit l'exe du lanceur à la racine et `scripts\LkChargement.dll` (écran de
chargement). Le fichier .bat « LANCER » sait aussi lancer le script en
administrateur avec l’écran de chargement PowerShell. Si tu modifies le
code C# de l’interface, l’application le compile au prochain démarrage.

## Structure du dépôt

```
scripts\                  Interface et scripts PowerShell (Windows PowerShell 5.1)
assets\                   Logo et icône
assets\source-lanceur\    Source C# du lanceur et de l'écran de chargement, Compiler-Lanceur.bat, logo d'origine
guides\                   Guide BIOS générique
docs\                     Captures d'écran
downloads\                Archives ZIP versionnées
version.json              Dernière version publiée (vérification des mises à jour)
LISEZ-MOI.txt             Mode d'emploi détaillé
```

