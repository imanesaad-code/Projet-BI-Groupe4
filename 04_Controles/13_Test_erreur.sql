USE WAN_ODS;
GO
-- Test synthétique de l'écriture du statut, hors ETL. Aucune ligne de test conservée.
-- Un trou dans la séquence IDENTITY est normal après ROLLBACK.
SET XACT_ABORT ON;
BEGIN TRY
 BEGIN TRAN;
 DECLARE @l uniqueidentifier=NEWID(),@id int;
 DECLARE @ids table(id int);
 INSERT INTO @ids EXEC dbo.usp_WAN_Debut @l,N'01_Extraction_OLTP';
 SELECT @id=id FROM @ids;
 EXEC dbo.usp_WAN_Echec @id,N'TEST SIMULE - aucun package lance';
 IF NOT EXISTS(SELECT 1 FROM dbo.etl_Journal_Execution WHERE IDExecution=@id AND StatutExecution='ERREUR')
 THROW 51102,'Echec de la verification.',1;
 SELECT * FROM dbo.etl_Journal_Execution WHERE IDExecution=@id;
 ROLLBACK;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK;
 THROW;
END CATCH;
GO
