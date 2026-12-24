USE WAN_ODS;
GO
-- C09 et C23 : comparer deux lots. Les lignes en erreur restent visibles.
SELECT TOP (12) LotWAN,IDExecution,NomPackage,StatutExecution,DateDebut,DateFin,
 LignesLues,NbCorriges,LignesRejetees,LignesQuarantaine,LignesChargees,NbDoublons,
 CASE WHEN StatutExecution='SUCCES' THEN LignesLues-LignesRejetees-LignesQuarantaine-LignesChargees END AS Ecart,
 Commentaire
FROM dbo.etl_Journal_Execution WHERE LotWAN IS NOT NULL ORDER BY IDExecution DESC;
DECLARE @id int=(SELECT MAX(IDExecution) FROM dbo.etl_Journal_Execution
WHERE NomPackage='03_Chargement_DW' AND StatutExecution='SUCCES' AND LotWAN IS NOT NULL);
SELECT IDExecution,COUNT(*) AS DoublonsConservesPourAudit FROM dbo.etl_Doublons_Trafic
 GROUP BY IDExecution ORDER BY IDExecution DESC;
SELECT * FROM dbo.etl_Doublons_Trafic WHERE IDExecution=@id ORDER BY ReleveEcarte;
-- Sur la V2, aucun doublon écarté ne doit rejoindre le fait.
SELECT COUNT(*) AS EcartesPresentsDansLeFait FROM dbo.etl_Doublons_Trafic d
JOIN WAN_DW.dbo.Fait_Trafic f ON f.ReleveID=d.ReleveEcarte WHERE d.IDExecution=@id;
-- C32 : sommes techniques pour rapprochement, pas des volumes en Mbit/s.
WITH r AS (SELECT t.*,i.BandePassante,
 ROW_NUMBER() OVER(PARTITION BY t.InterfaceID,t.DateHeureReleve ORDER BY ReleveID) AS rn
 FROM dbo.ods_ReleveTrafic t JOIN dbo.ods_InterfaceReseau i ON i.InterfaceID=t.InterfaceID)
SELECT 'ODS admissible' AS SourceFlux,COUNT(*) AS N,SUM(DebitEntrant_Mbps) AS Entrant,
 SUM(DebitSortant_Mbps) AS Sortant,SUM(OctetsEntrants) AS OctetsIn,SUM(OctetsSortants) AS OctetsOut
FROM r WHERE rn=1 AND DebitEntrant_Mbps<=BandePassante AND DebitSortant_Mbps<=BandePassante
 AND TauxErreur_Pct<=50 AND NOT(DebitEntrant_Mbps=0 AND DebitSortant_Mbps=0)
UNION ALL
SELECT 'DW',COUNT(*),SUM(DebitEntrant_Mbps),SUM(DebitSortant_Mbps),SUM(OctetsEntrants),SUM(OctetsSortants)
FROM WAN_DW.dbo.Fait_Trafic;
SELECT 'ODS' AS Flux,COUNT(*) AS N,SUM(Occupation_Pct) AS ControleOcc,SUM(Perte_Pct) AS ControlePerte
FROM dbo.ods_RelevePrestataire UNION ALL
SELECT 'DW',COUNT(*),SUM(Occupation_Pct),SUM(Perte_Pct) FROM WAN_DW.dbo.Fait_Prestataire;
GO
USE WAN_DW;
GO
-- C29
SELECT ROUND(AVG(100.0*f.DebitEntrant_Mbps/NULLIF(i.BandePassante,0)),2) AS KPI1,
 ROUND(100.0*SUM(f.DebitEntrant_Mbps)/NULLIF(SUM(CAST(i.BandePassante AS bigint)),0),2) AS TauxPondere
FROM dbo.Fait_Trafic f JOIN dbo.Dim_Interface i ON i.InterfaceKey=f.InterfaceKey;
-- C31. Modifier NULL en 202601 pour tester janvier. Le LEFT JOIN conserve le Sud.
DECLARE @Mois int=NULL;
WITH p AS (
 SELECT f.LiaisonKey,MAX(f.Occupation_Pct) AS Pic
 FROM dbo.Fait_Prestataire f JOIN dbo.Dim_Date d ON d.DateKey=f.DateKey
 WHERE @Mois IS NULL OR d.MoisKey=@Mois GROUP BY f.LiaisonKey
)
SELECT CASE WHEN GROUPING(l.NomRegion)=1 THEN N'Total' ELSE l.NomRegion END AS Region,
 COUNT(CASE WHEN p.Pic>=80 THEN 1 END) AS Saturees,COUNT(p.LiaisonKey) AS Observees,
 CAST(100.0*COUNT(CASE WHEN p.Pic>=80 THEN 1 END)/NULLIF(COUNT(p.LiaisonKey),0) AS decimal(6,2)) AS KPI4
FROM dbo.Dim_Liaison l LEFT JOIN p ON p.LiaisonKey=l.LiaisonKey
GROUP BY ROLLUP(l.NomRegion) ORDER BY GROUPING(l.NomRegion),l.NomRegion;
GO
-- C22 : exemples avant/après, comparaison binaire (casse et espaces inclus).
USE WAN_ODS;
WITH Libelles AS (
 SELECT 'Site' AS Famille,a.SiteID AS Id,a.NomSite AS Avant,b.NomSite AS Apres
 FROM WAN_OLTP.dbo.Site a JOIN dbo.ods_Site b ON a.SiteID=b.SiteID
 UNION ALL SELECT 'Commune',a.IDCommune,a.NomCommune,b.NomCommune FROM WAN_OLTP.dbo.Commune a JOIN dbo.ods_Commune b ON a.IDCommune=b.IDCommune
 UNION ALL SELECT 'Wilaya',a.IDWilaya,a.NomWilaya,b.NomWilaya FROM WAN_OLTP.dbo.Wilaya a JOIN dbo.ods_Wilaya b ON a.IDWilaya=b.IDWilaya
 UNION ALL SELECT 'Operateur',a.LiaisonID,a.Operateur,b.Operateur FROM WAN_OLTP.dbo.LiaisonWAN a JOIN dbo.ods_LiaisonWAN b ON a.LiaisonID=b.LiaisonID
)
SELECT Famille,Id,CONCAT('[',Avant,']') AS AvantODS,CONCAT('[',Apres,']') AS ApresODS,
 COUNT(*) OVER(PARTITION BY Famille) AS Changements
FROM Libelles WHERE CONVERT(varbinary(500),Avant)<>CONVERT(varbinary(500),Apres)
ORDER BY Famille,Id;
GO
-- C30 : somme à chaque horodatage, puis indicateurs par mois.
USE WAN_DW;
WITH t AS (
 SELECT DateHeureReleve AS InstantMesure, SUM(DebitEntrant_Mbps) AS DebitTotal,
 COUNT(DISTINCT InterfaceKey) AS InterfacesVues
 FROM dbo.Fait_Trafic GROUP BY DateHeureReleve
), m AS (
 SELECT *, YEAR(InstantMesure)*100+MONTH(InstantMesure) AS Mois FROM t
), z AS (
 SELECT *, AVG(DebitTotal) OVER(PARTITION BY Mois) AS Moyenne,
 ROW_NUMBER() OVER(PARTITION BY Mois ORDER BY DebitTotal DESC,InstantMesure) AS rn FROM m
)
SELECT Mois,Moyenne,DebitTotal AS Pic,InstantMesure,InterfacesVues FROM z WHERE rn=1 ORDER BY Mois;
GO
