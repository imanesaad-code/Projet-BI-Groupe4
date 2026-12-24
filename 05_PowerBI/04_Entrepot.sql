USE master;
GO
IF DB_ID(N'WAN_DW') IS NOT NULL THROW 50001, N'Arrêt : WAN_DW existe déjà.', 1;
EXEC(N'CREATE DATABASE WAN_DW');
EXEC(N'USE WAN_DW;
SET XACT_ABORT ON;
BEGIN TRAN;


/* ---------- 1. DIMENSIONS ---------- */
CREATE TABLE dbo.Dim_Date (
    DateKey       INT          NOT NULL PRIMARY KEY,      -- AAAAMMJJ
    DateComplete  DATE         NOT NULL,
    Jour          TINYINT      NOT NULL,
    NumMois       TINYINT      NOT NULL,
    NomMois       NVARCHAR(10) NOT NULL,
    Trimestre     TINYINT      NOT NULL,
    Annee         SMALLINT     NOT NULL,
    MoisKey       INT          NOT NULL                   -- AAAAMM (tri des mois)
);

CREATE TABLE dbo.Dim_Liaison (                            -- DIMENSION CONFORME
    LiaisonKey      INT IDENTITY(1,1) PRIMARY KEY,
    LiaisonID       INT          NOT NULL UNIQUE,         -- clé métier OLTP
    CodeLiaison     VARCHAR(10)  NOT NULL UNIQUE,         -- LNK-001 ... (clé de rapprochement CSV)
    Capacite_Mbps   INT          NULL,
    Operateur       NVARCHAR(50) NULL,
    NomSiteSource   NVARCHAR(100) NULL,
    TypeSiteSource  NVARCHAR(25) NULL,
    NomSiteCible    NVARCHAR(100) NULL,
    IDCommune       INT          NULL,
    NomCommune      NVARCHAR(80) NULL,
    IDWilaya        INT          NULL,
    NomWilaya       NVARCHAR(50) NULL,
    IDRegion        INT          NULL,
    NomRegion       NVARCHAR(30) NULL
);

CREATE TABLE dbo.Dim_Interface (
    InterfaceKey    INT IDENTITY(1,1) PRIMARY KEY,
    InterfaceID     INT          NOT NULL UNIQUE,
    BandePassante   INT          NULL,
    RouterID        INT          NULL,
    NomSiteRouteur  NVARCHAR(100) NULL
);

/* ---------- 2. FAITS ---------- */
CREATE TABLE dbo.Fait_Trafic (                            -- grain : 1 relevé de trafic (ReleveID) d''une interface
    ReleveID          BIGINT        NOT NULL PRIMARY KEY, -- dimension dégénérée
    DateKey           INT           NOT NULL REFERENCES dbo.Dim_Date(DateKey),
    LiaisonKey        INT           NOT NULL REFERENCES dbo.Dim_Liaison(LiaisonKey),
    InterfaceKey      INT           NOT NULL REFERENCES dbo.Dim_Interface(InterfaceKey),
    DateHeureReleve   DATETIME2(0)  NOT NULL,
    DebitEntrant_Mbps DECIMAL(12,3) NULL,
    DebitSortant_Mbps DECIMAL(12,3) NULL,
    OctetsEntrants    BIGINT        NULL,
    OctetsSortants    BIGINT        NULL,
    TauxErreur_Pct    DECIMAL(8,3)  NULL                  -- non additive : AVG/MAX
);

CREATE TABLE dbo.Fait_Prestataire (                       -- grain : 1 relevé prestataire par liaison et par jour
    LiaisonKey        INT           NOT NULL REFERENCES dbo.Dim_Liaison(LiaisonKey),
    DateKey           INT           NOT NULL REFERENCES dbo.Dim_Date(DateKey),
    RefReleveExterne  NVARCHAR(50)  NOT NULL,             -- ex. PRE-001 (traçabilité)
    Prestataire       NVARCHAR(100) NULL,
    Capacite_Mbps     INT           NULL,
    Occupation_Pct    DECIMAL(5,2)  NULL,                 -- non additive : AVG/MAX
    Perte_Pct         DECIMAL(5,2)  NULL,                 -- non additive : AVG/MAX
    CONSTRAINT PK_Fait_Prestataire PRIMARY KEY (LiaisonKey, DateKey)   -- évite le double comptage
);

COMMIT;');
PRINT N'WAN_DW OK';
