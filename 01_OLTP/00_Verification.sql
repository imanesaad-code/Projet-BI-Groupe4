-- Lecture seule. Utiliser le moteur localhost.
SELECT @@SERVERNAME AS Serveur, SUSER_SNAME() AS Compte, IS_SRVROLEMEMBER('sysadmin') AS Administrateur;
SELECT name AS Bases_deja_presentes FROM sys.databases WHERE name IN ('WAN_OLTP','WAN_ODS','WAN_DW');
