/* Captures C24 a C28 du rapport. Lecture seule.
   Executer UN bloc a la fois : selectionner le bloc puis F5.
   Commencer par la ligne USE. */
USE WAN_DW;
GO

/* C24 - Q1 : debit entrant moyen par site et par mois, avec variation */
WITH m AS (
 SELECT l.NomSiteSource site, d.MoisKey mois, AVG(f.DebitEntrant_Mbps) debit
 FROM Fait_Trafic f
 JOIN Dim_Date d ON d.DateKey = f.DateKey
 JOIN Dim_Liaison l ON l.LiaisonKey = f.LiaisonKey
 GROUP BY l.NomSiteSource, d.MoisKey)
SELECT *, debit - LAG(debit) OVER(PARTITION BY site ORDER BY mois) AS variation
FROM m ORDER BY site, mois;
-- Repere : Tizi Ouzou environ 118,92 (janvier) et 130,33 (juin)

/* C25 - Q2 : classement des liaisons par utilisation */
WITH u AS (
 SELECT l.CodeLiaison code,
        100.0 * f.DebitEntrant_Mbps / NULLIF(i.BandePassante, 0) taux
 FROM Fait_Trafic f
 JOIN Dim_Interface i ON i.InterfaceKey = f.InterfaceKey
 JOIN Dim_Liaison l ON l.LiaisonKey = f.LiaisonKey)
SELECT code, AVG(taux) moyenne, MAX(taux) pic,
       DENSE_RANK() OVER(ORDER BY AVG(taux) DESC) AS rang
FROM u GROUP BY code ORDER BY rang, code;
-- Repere : LNK-011 en tete (26,00) ; pic de LNK-017 = 53,84

/* C26 - Q3 : occupation declaree par liaison et par mois */
SELECT l.CodeLiaison, d.MoisKey, COUNT(*) n,
       MIN(p.Capacite_Mbps) capMin, MAX(p.Capacite_Mbps) capMax,
       AVG(p.Occupation_Pct) occ, MAX(p.Perte_Pct) perte
FROM Fait_Prestataire p
JOIN Dim_Date d ON d.DateKey = p.DateKey
JOIN Dim_Liaison l ON l.LiaisonKey = p.LiaisonKey
GROUP BY l.CodeLiaison, d.MoisKey
ORDER BY l.CodeLiaison, d.MoisKey;

/* C27 - Q4 : liste des alertes, puis repartition (un seul bloc) */
WITH a AS (
 SELECT LiaisonKey, MAX(Occupation_Pct) occ, MAX(Perte_Pct) perte
 FROM Fait_Prestataire GROUP BY LiaisonKey)
SELECT l.CodeLiaison, a.occ, a.perte,
 CASE WHEN occ >= 80 AND perte >= 3 THEN 'Double'
      WHEN occ >= 80 THEN 'Occupation' ELSE 'Perte' END AS alerte
FROM a JOIN Dim_Liaison l ON l.LiaisonKey = a.LiaisonKey
WHERE occ >= 80 OR perte >= 3
ORDER BY l.CodeLiaison;

WITH a AS (
 SELECT LiaisonKey, MAX(Occupation_Pct) occ, MAX(Perte_Pct) perte
 FROM Fait_Prestataire GROUP BY LiaisonKey),
b AS (
 SELECT CASE WHEN occ >= 80 AND perte >= 3 THEN 'Double'
             WHEN occ >= 80 THEN 'Occupation seule'
             ELSE 'Perte seule' END AS alerte
 FROM a WHERE occ >= 80 OR perte >= 3)
SELECT ISNULL(alerte, 'Total') AS alerte, COUNT(*) AS liaisons
FROM b GROUP BY ROLLUP(alerte);
-- Repere : Double 6, Occupation seule 12, Perte seule 9, Total 27

/* C28 - Q5 : rapprochement des deux sources pour LNK-017 */
WITH t AS (
 SELECT f.LiaisonKey, d.MoisKey,
        AVG(100.0 * f.DebitEntrant_Mbps / NULLIF(i.BandePassante, 0)) utilisation
 FROM Fait_Trafic f
 JOIN Dim_Date d ON d.DateKey = f.DateKey
 JOIN Dim_Interface i ON i.InterfaceKey = f.InterfaceKey
 GROUP BY f.LiaisonKey, d.MoisKey),
p AS (
 SELECT f.LiaisonKey, d.MoisKey, AVG(f.Occupation_Pct) occupation,
        MAX(f.Capacite_Mbps) capacite, COUNT(*) n
 FROM Fait_Prestataire f
 JOIN Dim_Date d ON d.DateKey = f.DateKey
 GROUP BY f.LiaisonKey, d.MoisKey)
SELECT l.CodeLiaison, t.MoisKey, t.utilisation, p.occupation, p.capacite, p.n
FROM t
JOIN Dim_Liaison l ON l.LiaisonKey = t.LiaisonKey
LEFT JOIN p ON p.LiaisonKey = t.LiaisonKey AND p.MoisKey = t.MoisKey
WHERE l.CodeLiaison = 'LNK-017'
ORDER BY t.MoisKey;
-- Repere : fevrier 25,72 / 83 / 500 ; avril 26,09 / 88 / 200
