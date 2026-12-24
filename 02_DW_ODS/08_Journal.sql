USE WAN_ODS;
GO
SET XACT_ABORT ON;
IF OBJECT_ID('dbo.etl_Journal_Execution','U') IS NULL
 THROW 51000, 'Installer 03_Preparation.sql dans WAN_ODS avant ce correctif.',1;
BEGIN TRAN;
IF COL_LENGTH('dbo.etl_Journal_Execution','LotWAN') IS NULL
 ALTER TABLE dbo.etl_Journal_Execution ADD LotWAN uniqueidentifier NULL;
IF COL_LENGTH('dbo.etl_Journal_Execution','NbDoublons') IS NULL
 ALTER TABLE dbo.etl_Journal_Execution ADD NbDoublons int NULL;
IF COL_LENGTH('dbo.etl_Journal_Execution','NbCorriges') IS NULL
 ALTER TABLE dbo.etl_Journal_Execution ADD NbCorriges int NULL;
IF OBJECT_ID('dbo.etl_Doublons_Trafic','U') IS NULL
 CREATE TABLE dbo.etl_Doublons_Trafic(
   IDExecution int NOT NULL REFERENCES dbo.etl_Journal_Execution(IDExecution),
   ReleveEcarte bigint NOT NULL, ReleveConserve bigint NOT NULL,
   InterfaceID int NOT NULL, DateHeureReleve datetime2(0) NOT NULL,
   RangDansGroupe bigint NOT NULL CHECK(RangDansGroupe>1),
   PRIMARY KEY(IDExecution,ReleveEcarte));
COMMIT;
GO
CREATE OR ALTER PROCEDURE dbo.usp_WAN_Debut
 @Lot uniqueidentifier, @Nom nvarchar(100)
AS
BEGIN
 SET NOCOUNT ON;
 IF @Lot IS NULL OR @Nom IS NULL OR @Nom NOT IN
 (N'01_Extraction_OLTP',N'02_Staging_Nettoyage_CSV',N'03_Chargement_DW')
 THROW 51001,'Lot ou package inconnu.',1;
 -- DateFin est NOT NULL en V2. Elle reste provisoire tant que le statut est EN_COURS.
 DECLARE @debut datetime2(0)=SYSDATETIME();
 INSERT dbo.etl_Journal_Execution(LotWAN,NomPackage,DateDebut,DateFin,StatutExecution,Commentaire)
 OUTPUT inserted.IDExecution
 VALUES(@Lot,@Nom,@debut,@debut,'EN_COURS',N'Compteurs et fin provisoires');
END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_WAN_Echec @Id int,@Message nvarchar(300)
AS
BEGIN
 SET NOCOUNT ON;
 UPDATE dbo.etl_Journal_Execution
 SET StatutExecution='ERREUR',DateFin=SYSDATETIME(),Commentaire=LEFT(@Message,300)
 WHERE IDExecution=@Id AND StatutExecution='EN_COURS';
END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_WAN_Fin @Id int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 DECLARE @nom nvarchar(100),@lus int=0,@ok int=0,@q int=0,@r int=0,
 @d int=0,@c int=0,@info nvarchar(300),@e nvarchar(300),@lot uniqueidentifier;
 BEGIN TRY
 BEGIN TRAN;
 SELECT @nom=NomPackage,@lot=LotWAN FROM dbo.etl_Journal_Execution WITH(UPDLOCK,HOLDLOCK)
 WHERE IDExecution=@Id AND StatutExecution='EN_COURS';
 IF @nom IS NULL THROW 51002,'Execution introuvable ou deja terminee.',1;

 IF @nom=N'01_Extraction_OLTP'
 BEGIN
  -- Compteurs de toutes les tables extraites. Les corrections portent sur les référentiels.
  SELECT * INTO #vol FROM (VALUES
  ('Region',(SELECT COUNT(*) FROM WAN_OLTP.dbo.Region),(SELECT COUNT(*) FROM dbo.ods_Region)),
  ('Wilaya',(SELECT COUNT(*) FROM WAN_OLTP.dbo.Wilaya),(SELECT COUNT(*) FROM dbo.ods_Wilaya)),
  ('Commune',(SELECT COUNT(*) FROM WAN_OLTP.dbo.Commune),(SELECT COUNT(*) FROM dbo.ods_Commune)),
  ('Site',(SELECT COUNT(*) FROM WAN_OLTP.dbo.Site),(SELECT COUNT(*) FROM dbo.ods_Site)),
  ('Routeur',(SELECT COUNT(*) FROM WAN_OLTP.dbo.Routeur),(SELECT COUNT(*) FROM dbo.ods_Routeur)),
  ('Liaison',(SELECT COUNT(*) FROM WAN_OLTP.dbo.LiaisonWAN),(SELECT COUNT(*) FROM dbo.ods_LiaisonWAN)),
  ('Interface',(SELECT COUNT(*) FROM WAN_OLTP.dbo.InterfaceReseau),(SELECT COUNT(*) FROM dbo.ods_InterfaceReseau)),
  ('Trafic',(SELECT COUNT(*) FROM WAN_OLTP.dbo.ReleveTrafic),(SELECT COUNT(*) FROM dbo.ods_ReleveTrafic))
  ) AS v(Objet,Lus,Charges);
  SELECT @lus=SUM(Lus),@ok=SUM(Charges) FROM #vol;
  IF EXISTS(SELECT 1 FROM #vol WHERE Lus<>Charges) THROW 51003,'Ecart OLTP / ODS.',1;
  SELECT @c=COUNT(*) FROM (
    SELECT a.NomSite AS avant,b.NomSite AS apres FROM WAN_OLTP.dbo.Site a JOIN dbo.ods_Site b ON a.SiteID=b.SiteID
    UNION ALL SELECT a.NomCommune,b.NomCommune FROM WAN_OLTP.dbo.Commune a JOIN dbo.ods_Commune b ON a.IDCommune=b.IDCommune
    UNION ALL SELECT a.NomWilaya,b.NomWilaya FROM WAN_OLTP.dbo.Wilaya a JOIN dbo.ods_Wilaya b ON a.IDWilaya=b.IDWilaya
    UNION ALL SELECT a.Operateur,b.Operateur FROM WAN_OLTP.dbo.LiaisonWAN a JOIN dbo.ods_LiaisonWAN b ON a.LiaisonID=b.LiaisonID
  ) x WHERE CONVERT(varbinary(500),avant)<>CONVERT(varbinary(500),apres);
  SET @info=CONCAT(N'Extraction 8 tables et normalisation. Dont trafic : ',(SELECT Charges FROM #vol WHERE Objet='Trafic'));
 END
 ELSE IF @nom=N'02_Staging_Nettoyage_CSV'
 BEGIN
  SELECT @lus=COUNT(*) FROM dbo.stg_Releves_Prestataire;
  SELECT @ok=COUNT(*) FROM dbo.ods_RelevePrestataire;
  SELECT @q=COUNT(*),@d=COUNT(CASE WHEN MotifQuarantaine=N'Doublon' THEN 1 END)
    FROM dbo.ods_Rejet_Prestataire;
  SELECT @r=COUNT(*) FROM dbo.ods_Rejet WHERE Source='CSV';
  ;WITH s AS (SELECT *,ROW_NUMBER() OVER(PARTITION BY TRIM(Ref_Releve_Externe) ORDER BY IDLigne) AS rn
             FROM dbo.stg_Releves_Prestataire)
  SELECT @c=COUNT(*) FROM s JOIN dbo.ods_RelevePrestataire p
   ON TRIM(s.Ref_Releve_Externe)=p.RefReleveExterne
    AND UPPER(TRIM(s.Code_Liaison))=p.CodeLiaison
  WHERE s.rn=1 AND (
    CONVERT(varbinary(200),s.Code_Liaison)<>CONVERT(varbinary(200),CONVERT(nvarchar(50),p.CodeLiaison))
    OR CONVERT(varbinary(200),s.Statut_Releve)<>CONVERT(varbinary(200),p.StatutReleve)
    OR CONVERT(varbinary(200),s.Date_Releve)<>CONVERT(varbinary(200),CONVERT(nvarchar(10),p.DateReleve,23))
    OR CONVERT(varbinary(200),s.Prestataire)<>CONVERT(varbinary(200),p.Prestataire)
    OR CONVERT(varbinary(200),s.Ref_Releve_Externe)<>CONVERT(varbinary(200),CONVERT(nvarchar(50),p.RefReleveExterne)));
  SET @info=N'CSV vers ODS. Doublons compris dans la quarantaine. Corrections parmi les lignes chargees.';
 END
 ELSE IF @nom=N'03_Chargement_DW'
 BEGIN
  SELECT @lus=COUNT(*) FROM dbo.ods_ReleveTrafic;
  SELECT @ok=COUNT(*) FROM WAN_DW.dbo.Fait_Trafic;
  SELECT @q=COUNT(*) FROM dbo.ods_Rejet_Trafic;
  ;WITH r AS (
   SELECT ReleveID,InterfaceID,DateHeureReleve,
    MIN(ReleveID) OVER(PARTITION BY InterfaceID,DateHeureReleve) AS Premier,
    ROW_NUMBER() OVER(PARTITION BY InterfaceID,DateHeureReleve ORDER BY ReleveID) AS rn
   FROM dbo.ods_ReleveTrafic)
  INSERT dbo.etl_Doublons_Trafic(IDExecution,ReleveEcarte,ReleveConserve,InterfaceID,DateHeureReleve,RangDansGroupe)
  SELECT @Id,ReleveID,Premier,InterfaceID,DateHeureReleve,rn FROM r WHERE rn>1;
  SET @d=@@ROWCOUNT;
  SET @r=@d;
  IF EXISTS (SELECT 1 FROM dbo.etl_Doublons_Trafic d JOIN WAN_DW.dbo.Fait_Trafic f
       ON f.ReleveID=d.ReleveEcarte WHERE d.IDExecution=@Id)
    THROW 51004,'Doublon charge dans le fait.',1;
  DECLARE @p int=(SELECT COUNT(*) FROM WAN_DW.dbo.Fait_Prestataire);
  IF @p<>(SELECT COUNT(*) FROM dbo.ods_RelevePrestataire)
    THROW 51005,'Ecart ODS / fait prestataire.',1;
  ;WITH r AS (
   SELECT t.*,i.BandePassante,ROW_NUMBER() OVER(PARTITION BY t.InterfaceID,t.DateHeureReleve ORDER BY t.ReleveID) AS rn
   FROM dbo.ods_ReleveTrafic t JOIN dbo.ods_InterfaceReseau i ON i.InterfaceID=t.InterfaceID)
  SELECT * INTO #admis FROM r WHERE rn=1 AND DebitEntrant_Mbps<=BandePassante
    AND DebitSortant_Mbps<=BandePassante AND TauxErreur_Pct<=50
    AND NOT(DebitEntrant_Mbps=0 AND DebitSortant_Mbps=0);
  IF EXISTS(SELECT ReleveID,DebitEntrant_Mbps,DebitSortant_Mbps,OctetsEntrants,OctetsSortants,TauxErreur_Pct FROM #admis
    EXCEPT SELECT ReleveID,DebitEntrant_Mbps,DebitSortant_Mbps,OctetsEntrants,OctetsSortants,TauxErreur_Pct FROM WAN_DW.dbo.Fait_Trafic)
    OR (SELECT COUNT(*) FROM #admis)<>@ok THROW 51006,'Ecart de mesures entre ODS admissible et DW.',1;
  SET @info=CONCAT(N'Compteurs du trafic seul. Doublons inclus dans les rejets. Prestataire DW : ',@p,
   N'. Dates / liaisons / interfaces : ',(SELECT COUNT(*) FROM WAN_DW.dbo.Dim_Date),N'/',
   (SELECT COUNT(*) FROM WAN_DW.dbo.Dim_Liaison),N'/',(SELECT COUNT(*) FROM WAN_DW.dbo.Dim_Interface));
 END
 ELSE THROW 51007,'Package inconnu.',1;
 IF @lus<>@ok+@r+@q OR @lus=0 THROW 51008,'Bilan vide ou non rapproche.',1;
 UPDATE dbo.etl_Journal_Execution SET StatutExecution='SUCCES',DateFin=SYSDATETIME(),
  LignesLues=@lus,LignesChargees=@ok,LignesQuarantaine=@q,LignesRejetees=@r,
  NbDoublons=@d,NbCorriges=@c,Commentaire=@info WHERE IDExecution=@Id;
 COMMIT;
 END TRY
 BEGIN CATCH
  IF XACT_STATE()<>0 ROLLBACK;
  SET @e=LEFT(ERROR_MESSAGE(),300);
  EXEC dbo.usp_WAN_Echec @Id,@e;
  THROW;
 END CATCH
END;
GO
