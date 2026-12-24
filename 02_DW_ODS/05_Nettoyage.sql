USE WAN_ODS;
GO
-- Proposition pour le CSV du TP. Le package 02 vide les destinations avant cet appel.
CREATE PROCEDURE dbo.usp_Charger_Releves_Prestataire AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF (SELECT COUNT(*) FROM dbo.stg_Releves_Prestataire)<>100
 THROW 50010, N'Le fichier attendu contient 100 relevés. Vérifier chemin et séparateurs.', 1;
 BEGIN TRAN;
 WITH s AS (
 SELECT *, TRIM(Ref_Releve_Externe) AS RefExt, UPPER(TRIM(Code_Liaison)) AS CodeNet,
 CASE WHEN SUBSTRING(Date_Releve,5,1)='-' THEN TRY_CONVERT(date,Date_Releve,23)
      WHEN Date_Releve LIKE '%/%' THEN TRY_CONVERT(date,Date_Releve,103)
      ELSE TRY_CONVERT(date,Date_Releve,105) END AS JourNet,
 TRY_CONVERT(int,NULLIF(TRIM(Capacite_Mbps),'')) AS Cap,
 TRY_CONVERT(decimal(9,2),NULLIF(TRIM(Occupation_Pct),'')) AS Occ,
 TRY_CONVERT(decimal(9,2),NULLIF(TRIM(Perte_Pct),'')) AS Perte
 FROM dbo.stg_Releves_Prestataire),
 r AS (SELECT *,ROW_NUMBER() OVER(PARTITION BY RefExt ORDER BY IDLigne) AS rang,
 MIN(CodeNet) OVER(PARTITION BY RefExt) AS cmin, MAX(CodeNet) OVER(PARTITION BY RefExt) AS cmax FROM s)
 SELECT r.*,CASE WHEN cmin<>cmax THEN N'Conflit de référence'
 WHEN rang>1 THEN N'Doublon'
 WHEN NOT EXISTS(SELECT 1 FROM dbo.ods_LiaisonWAN l WHERE l.CodeLiaison=r.CodeNet) THEN N'Liaison inconnue'
 WHEN Perte IS NULL OR Perte NOT BETWEEN 0 AND 100 THEN N'Perte absente ou invalide'
 WHEN JourNet IS NULL OR Cap IS NULL OR Cap<=0 OR Occ IS NULL OR Occ NOT BETWEEN 0 AND 100 THEN N'Valeur invalide'
 END AS Motif INTO #tri FROM r;
 INSERT dbo.ods_Rejet(NomFichier,RefExterne,LigneBrute,MotifRejet,Source)
 SELECT NomFichier,RefExt,CONCAT(Ref_Releve_Externe,';',Code_Liaison,';',Date_Releve,';',Prestataire,';',Capacite_Mbps,';',Occupation_Pct,';',Perte_Pct,';',Statut_Releve),Motif,'CSV'
 FROM #tri WHERE Motif=N'Conflit de référence';
 INSERT dbo.ods_Rejet_Prestataire(Ref_Releve_Externe,Code_Liaison,Date_Releve_Brute,Capacite_Brute,Occupation_Brute,Perte_Brute,MotifQuarantaine,NomFichier)
 SELECT RefExt,Code_Liaison,Date_Releve,Capacite_Mbps,Occupation_Pct,Perte_Pct,Motif,NomFichier
 FROM #tri WHERE Motif<>N'Conflit de référence';
 INSERT dbo.ods_RelevePrestataire(RefReleveExterne,CodeLiaison,DateReleve,Prestataire,Capacite_Mbps,Occupation_Pct,Perte_Pct,StatutReleve,NomFichier)
 SELECT RefExt,CodeNet,JourNet,TRIM(Prestataire),Cap,Occ,Perte,
 CASE WHEN LOWER(TRIM(Statut_Releve))=N'validé' THEN N'Validé' ELSE TRIM(Statut_Releve) END,NomFichier
 FROM #tri WHERE Motif IS NULL;
 COMMIT;
END;
GO
