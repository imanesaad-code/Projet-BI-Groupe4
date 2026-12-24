-- Lecture seule après le package 03
SELECT * FROM (VALUES
('Sites', (SELECT COUNT(*) FROM WAN_OLTP.dbo.Site),31),
('Trafic source',(SELECT COUNT(*) FROM WAN_OLTP.dbo.ReleveTrafic),65150),
('Trafic ODS',(SELECT COUNT(*) FROM WAN_ODS.dbo.ods_ReleveTrafic),65150),
('CSV brut',(SELECT COUNT(*) FROM WAN_ODS.dbo.stg_Releves_Prestataire),100),
('CSV - anomalies',(SELECT COUNT(*) FROM WAN_ODS.dbo.ods_Rejet_Prestataire),4),
('CSV - conflits',(SELECT COUNT(*) FROM WAN_ODS.dbo.ods_Rejet),2),
('Trafic - anomalies',(SELECT COUNT(*) FROM WAN_ODS.dbo.ods_Rejet_Trafic),35),
('Dates',(SELECT COUNT(*) FROM WAN_DW.dbo.Dim_Date),365),
('Liaisons',(SELECT COUNT(*) FROM WAN_DW.dbo.Dim_Liaison),60),
('Interfaces',(SELECT COUNT(*) FROM WAN_DW.dbo.Dim_Interface),60),
('Doublons trafic',(SELECT COUNT(*)-COUNT(DISTINCT CONCAT(InterfaceID,'/',CONVERT(varchar(30),DateHeureReleve,126))) FROM WAN_ODS.dbo.ods_ReleveTrafic),30),
('Liaisons observées CSV',(SELECT COUNT(DISTINCT LiaisonKey) FROM WAN_DW.dbo.Fait_Prestataire),57),
('Trafic final',(SELECT COUNT(*) FROM WAN_DW.dbo.Fait_Trafic),65085),
('Prestataire final',(SELECT COUNT(*) FROM WAN_DW.dbo.Fait_Prestataire),94)
) AS bilan(Indicateur,Obtenu,Attendu);
SELECT MotifQuarantaine, Ref_Releve_Externe FROM WAN_ODS.dbo.ods_Rejet_Prestataire;
SELECT MotifRejet, RefExterne, LigneBrute FROM WAN_ODS.dbo.ods_Rejet;
SELECT Motif,COUNT(*) AS Nombre FROM WAN_ODS.dbo.ods_Rejet_Trafic GROUP BY Motif;
SELECT l.CodeLiaison, COUNT(*) AS Observations, MIN(p.Occupation_Pct) AS OccupationMin
FROM WAN_DW.dbo.Fait_Prestataire p JOIN WAN_DW.dbo.Dim_Liaison l ON l.LiaisonKey=p.LiaisonKey
GROUP BY l.CodeLiaison HAVING COUNT(*)>=2 AND MIN(p.Occupation_Pct)>=80;

SELECT AVG(DebitEntrant_Mbps) AS EntrantMoyen, AVG(DebitSortant_Mbps) AS SortantMoyen,
 AVG(TauxErreur_Pct) AS ErreurMoyenne FROM WAN_DW.dbo.Fait_Trafic;
SELECT COUNT(DISTINCT CASE WHEN Occupation_Pct>=80 THEN LiaisonKey END) AS LiaisonsSaturees,
 COUNT(DISTINCT LiaisonKey) AS LiaisonsObservees,
 100.0*COUNT(DISTINCT CASE WHEN Occupation_Pct>=80 THEN LiaisonKey END)/NULLIF(COUNT(DISTINCT LiaisonKey),0) AS KPI4
 FROM WAN_DW.dbo.Fait_Prestataire;
