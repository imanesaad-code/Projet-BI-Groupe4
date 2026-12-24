# BI 04 — Analyse du trafic et de la bande passante WAN

Université Mouloud Mammeri de Tizi Ouzou · Département Informatique · 5e année ingénieur en réseaux informatiques · Module Business Intelligence · 2026–2027

**Équipe** — REMDANI Mayas, SAAD Imane, SOUTTOU Zineddine et SIDI AHMED Aghiles.  
**Enseignantes** — Mme Samia Lazib et Mme Roza Lachi.

[Rapport du projet](Rapport/BI04_WAN.pdf) · [Requêtes Q1 à Q5](08_Requetes/14_Captures.sql) · [Tableau de bord](07_Tab/TableauDeBord_WAN.pbix)

Nous rapprochons les mesures simulées des interfaces WAN et les déclarations d'un prestataire sur le premier semestre 2026. Nous cherchons à repérer les liaisons sous charge et à distinguer les problèmes de capacité des problèmes de qualité. Pour éviter de multiplier les déclarations, nous agrégeons les deux sources séparément par liaison et par mois avant de les comparer.

## Organisation

| Emplacement | Contenu |
|---|---|
| [01_OLTP](01_OLTP/) | Vérification, base opérationnelle, générateur Python et journal des anomalies injectées |
| [02_DW_ODS](02_DW_ODS/) | Base de préparation, règles de nettoyage et journalisation |
| [03_Sources_CSV](03_Sources_CSV/) | [Relevés du prestataire](03_Sources_CSV/releves_prestataire_liaisons.csv) |
| [04_Controles](04_Controles/) | Contrôles de qualité, rapprochements et test facultatif du journal |
| [05_PowerBI](05_PowerBI/) | Création de l'entrepôt relationnel WAN_DW |
| [06_CUBE](06_CUBE/) | Solution SSAS et scripts MDX |
| [07_Tab](07_Tab/) | Rapport Power BI en connexion active |
| [08_Requetes](08_Requetes/) | Cinq analyses SQL |
| [PROJET-BI04](PROJET-BI04/) | [Solution SSIS](PROJET-BI04/PROJET-BI04.sln) et trois packages |
| [Rapport](Rapport/) | PDF, [source LaTeX](Rapport/BI04_WAN.tex) et [figures](Rapport/figs/) |
| [09_Executer.py](09_Executer.py) | Lancement et suivi des lots à la racine |

## Environnement

- Windows, SQL Server et SSMS. Le moteur relationnel et Analysis Services en mode multidimensionnel sont sur `localhost`. Utiliser une instance de TP et l'authentification Windows. Le compte d'installation doit pouvoir créer les bases et les procédures. Le compte de traitement SSAS doit pouvoir lire WAN_DW.
- SSIS et DTExec 64 bits. La solution cible SQL Server 2025. Installer Visual Studio avec les extensions Integration Services et Analysis Services, ainsi que Power BI Desktop.
- Python 3 avec le lanceur Windows `py`, pyodbc, ODBC Driver 18 for SQL Server et le fournisseur MSOLEDBSQL.

Pour un nouveau clone, exécuter dans PowerShell les commandes suivantes. Si le dépôt est déjà présent, passer directement à la commande Set-Location.

```powershell
git clone https://github.com/imanesaad-code/Projet-BI-Groupe4.git D:\WAN_V2
Set-Location D:\WAN_V2
py -m pip install pyodbc
```

Le lanceur et les packages supposent que la racine est `D:\WAN_V2`. Si vous partez du ZIP, placer le contenu de son dossier principal directement à cette racine. Le fichier doit se trouver dans `D:\WAN_V2\03_Sources_CSV\releves_prestataire_liaisons.csv`. Le paramètre --racine du lanceur ne change pas les connexions des packages.

## Première installation

1. Ouvrir [00_Verification.sql](01_OLTP/00_Verification.sql) dans SSMS sur le moteur relationnel. Contrôler le serveur et les bases présentes. Si les trois bases et les procédures sont déjà installées, passer au précontrôle du lot. Sur une instance vierge, exécuter [01_Source.sql](01_OLTP/01_Source.sql).
2. Depuis la racine, lancer [02_Donnees.py](01_OLTP/02_Donnees.py). La première commande travaille en mémoire. La seconde alimente WAN_OLTP et écrit [le journal des anomalies](01_OLTP/anomalies_oltp_injectees.csv). Conserver le mode par défaut pour reproduire les chiffres du rapport.

```powershell
py .\01_OLTP\02_Donnees.py --dry-run
py .\01_OLTP\02_Donnees.py
```

3. Dans SSMS, exécuter dans cet ordre [03_Preparation.sql](02_DW_ODS/03_Preparation.sql), [04_Entrepot.sql](05_PowerBI/04_Entrepot.sql), [05_Nettoyage.sql](02_DW_ODS/05_Nettoyage.sql) et [08_Journal.sql](02_DW_ODS/08_Journal.sql). Le dernier installe les procédures de suivi et la table des doublons.

## Exécuter un lot ETL

Le rafraîchissement complet remplace les données de travail et les faits. Sauvegarder les données utiles avant de lancer le lot. Depuis la racine, vérifier les prérequis puis lancer les packages.

```powershell
py .\09_Executer.py
py .\09_Executer.py --executer
```

Le lanceur appelle [l'extraction OLTP](PROJET-BI04/01_Extraction_OLTP.dtsx), [le traitement du CSV](PROJET-BI04/02_Staging_Nettoyage_CSV.dtsx) puis [le chargement du DW](PROJET-BI04/03_Chargement_DW.dtsx). Il enregistre les états des exécutions dans etl_Journal_Execution et les identifiants des doublons dans etl_Doublons_Trafic. Ces tables conservent la trace des lots. Elles ne permettent pas de restaurer les anciennes données de l'ODS ou du cube.

Un lancement direct par F5 dans Visual Studio ne renseigne pas le journal. Si DTExec est introuvable, fournir son chemin avec --dtexec ou utiliser le mode --manuel --executer et suivre les indications du lanceur. Le mode automatique crée ses fichiers de diagnostic à l'exécution. Ne pas lancer plusieurs lots en parallèle.

## Contrôles et résultats attendus

Exécuter [06_Controles.sql](04_Controles/06_Controles.sql) puis [10_Controles.sql](04_Controles/10_Controles.sql). Pour comparer deux lots, relancer uniquement la commande avec --executer, puis les contrôles. [13_Test_erreur.sql](04_Controles/13_Test_erreur.sql) est un test facultatif dans une transaction annulée. Il peut laisser un saut dans les identifiants.

| Contrôle | Valeur attendue sur le jeu du projet |
|---|---|
| Source | 31 sites, 62 routeurs, 60 liaisons, 60 interfaces, 65 150 relevés et 147 anomalies injectées |
| Normalisation | 32 libellés corrigés |
| Trafic | 65 150 lus, 30 doublons écartés, 35 en quarantaine, 65 085 chargés |
| Prestataire | 100 lus, 4 en quarantaine, 2 en conflit de référence, 94 chargés dont 4 corrigés |
| Journal | 3 succès et un écart nul par lot, 30 doublons tracés par lot |
| Alertes | 12 liaisons pour occupation seule, 9 pour perte seule et 6 doubles, soit 27 distinctes |
| Pointe cumulée entrante | 4 076,48 Mbit/s le 12 juin 2026 à 16 h, sur 60 interfaces |

Les corrections font partie des lignes chargées. Dix compteurs entrants nuls associés à un débit positif limitent l'interprétation des volumes.

## Analyses et indicateurs

Dans [14_Captures.sql](08_Requetes/14_Captures.sql), exécuter USE WAN_DW et GO puis une question à la fois. Q1 compare les mois par site, Q2 classe les liaisons, Q3 décrit les déclarations, Q4 fournit la liste des alertes et leur répartition en deux grilles, Q5 rapproche les sources pour LNK-017.

| Indicateur | Calcul | Semestre |
|---|---|---|
| KPI1 | Moyenne des taux individuels débit entrant / bande passante | 12,14 % |
| KPI2 | Moyenne des taux d'erreur des interfaces | 0,751 % |
| KPI3 | Moyenne des occupations déclarées | 61,06 % |
| KPI4 | Liaisons ayant atteint 80 % d'occupation / liaisons observées | 18 sur 57, soit 31,6 % |

KPI1 est une moyenne simple. Le seuil de perte est de 3 %. Les 20 relevés saturés et les 16 relevés à pertes élevées correspondent respectivement à 18 et 15 liaisons distinctes.

## Cube et tableau de bord

1. Dans Visual Studio, ouvrir [WAN_Cube.sln](06_CUBE/WAN_Cube/WAN_Cube.sln). Vérifier la source WAN_DW sur localhost. Définir la cible de déploiement SSAS sur localhost et le nom de base sur **Cube_WAN**, conformément à la connexion du PBIX. Déployer et traiter le cube. Après un nouveau lot ETL, retraiter le cube avant d'actualiser les visuels.
2. Dans SSMS connecté à Analysis Services, choisir Cube_WAN. Ouvrir une requête MDX et lancer les analyses de [07_Test_cube.mdx](06_CUBE/07_Test_cube.mdx) puis [11A_Verification.mdx](06_CUBE/11A_Verification.mdx) pour le semestre et [11B_Verification.mdx](06_CUBE/11B_Verification.mdx) pour janvier. [12_KPI4_Calcul.mdx](06_CUBE/12_KPI4_Calcul.mdx) contient le calcul déjà intégré au cube, à consulter séparément des requêtes.
3. Comparer les résultats avec le contrôle régional SQL en utilisant @Mois = NULL puis 202601. En janvier, 5 liaisons sur 16 sont saturées. Le Sud reste vide faute de déclaration. EXISTING limite les liaisons au contexte de chaque cellule.
4. Ouvrir [TableauDeBord_WAN.pbix](07_Tab/TableauDeBord_WAN.pbix) avec le serveur local accessible. Depuis **Accueil**, consulter **Vue d'ensemble**, **Analyse géographique**, **Trafic et capacité** et **Qualité de service**. Pour retrouver le semestre, effacer les sélections temporaires. La matrice donne 43,8 % au Centre, 40,0 % à l'Est, 30,8 % à l'Ouest et 7,7 % au Sud.

## Compiler le rapport

Depuis la racine, avec une distribution LaTeX complète comprenant TikZ, Latin Modern et upquote, lancer trois passes pour stabiliser les renvois.

```powershell
Set-Location .\Rapport
1..3 | ForEach-Object { pdflatex -interaction=nonstopmode -halt-on-error BI04_WAN.tex }
```
