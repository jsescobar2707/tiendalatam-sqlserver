/* =============================================================================
   TiendaLatam | 08_administracion/01_backup_restore.sql
   Estrategia de respaldo FULL + DIFERENCIAL + LOG y secuencia de restauración.
   GUÍA: ejecuta cada bloque por separado y ajusta las rutas a tu equipo.

   Conceptos:
   - RPO (Recovery Point Objective): cuántos datos, como máximo, se pueden perder.
   - RTO (Recovery Time Objective): cuánto tiempo, como máximo, para volver a operar.
   - FULL: copia completa; es el punto de partida de toda restauración.
   - DIFERENCIAL: cambios desde el último FULL.
   - LOG: transacciones desde el último backup de log. Requiere modelo FULL o BULK_LOGGED.
   Restauración = último FULL + último DIFERENCIAL + todos los LOG posteriores.
   ============================================================================= */

USE master;
GO

/* 0. Verificar el modelo de recuperación ------------------------------------- */
SELECT name, recovery_model_desc
FROM sys.databases
WHERE name = N'TiendaLatam';
-- ALTER DATABASE TiendaLatam SET RECOVERY FULL;

/* 1. Backups ------------------------------------------------------------------
   En ediciones Standard/Enterprise conviene agregar COMPRESSION.
   SQL Server Express no admite backups comprimidos.
   ----------------------------------------------------------------------------- */
BACKUP DATABASE TiendaLatam
    TO DISK = N'C:\Backups\TiendaLatam_Full.bak'
    WITH CHECKSUM, INIT, STATS = 10;
GO

BACKUP DATABASE TiendaLatam
    TO DISK = N'C:\Backups\TiendaLatam_Diff.bak'
    WITH DIFFERENTIAL, CHECKSUM, INIT, STATS = 10;
GO

BACKUP LOG TiendaLatam
    TO DISK = N'C:\Backups\TiendaLatam_Log_01.trn'
    WITH CHECKSUM, INIT;
GO

/* 2. Verificar los archivos antes de necesitarlos ---------------------------- */
RESTORE VERIFYONLY  FROM DISK = N'C:\Backups\TiendaLatam_Full.bak' WITH CHECKSUM;
RESTORE HEADERONLY  FROM DISK = N'C:\Backups\TiendaLatam_Full.bak';
RESTORE FILELISTONLY FROM DISK = N'C:\Backups\TiendaLatam_Full.bak';   -- nombres lógicos para MOVE
GO

/* 3. Restauración completa ----------------------------------------------------
   ATENCIÓN: REPLACE sobrescribe la base existente. Ensáyalo primero en un
   entorno de prueba o restaurando con otro nombre (TiendaLatam_QA).
   ----------------------------------------------------------------------------- */

-- Expulsa las conexiones activas y revierte sus transacciones
ALTER DATABASE TiendaLatam SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
GO

RESTORE DATABASE TiendaLatam
    FROM DISK = N'C:\Backups\TiendaLatam_Full.bak'
    WITH REPLACE,
         NORECOVERY,            -- queda en "Restoring", lista para más backups
         -- MOVE N'TiendaLatam'     TO N'C:\Data\TiendaLatam.mdf',
         -- MOVE N'TiendaLatam_log' TO N'C:\Data\TiendaLatam_log.ldf',
         STATS = 10;
GO

RESTORE DATABASE TiendaLatam
    FROM DISK = N'C:\Backups\TiendaLatam_Diff.bak'
    WITH NORECOVERY, STATS = 10;
GO

RESTORE LOG TiendaLatam
    FROM DISK = N'C:\Backups\TiendaLatam_Log_01.trn'
    WITH NORECOVERY, STATS = 10;
-- Para volver a un momento exacto: WITH STOPAT = '2026-12-14T10:30:00', NORECOVERY
GO

-- Cierra la secuencia y deja la base en línea
RESTORE DATABASE TiendaLatam WITH RECOVERY;
GO

ALTER DATABASE TiendaLatam SET MULTI_USER;
GO

/* 4. Comprobar el estado final ----------------------------------------------- */
SELECT name AS BaseDatos, state_desc AS Estado, user_access_desc AS Acceso
FROM sys.databases
WHERE name = N'TiendaLatam';
GO

-- Historial de backups registrado en msdb
SELECT TOP (10)
    bs.database_name,
    CASE bs.type WHEN 'D' THEN 'FULL' WHEN 'I' THEN 'DIFERENCIAL' WHEN 'L' THEN 'LOG' END AS Tipo,
    bs.backup_finish_date,
    CAST(bs.compressed_backup_size / 1048576.0 AS DECIMAL(10,2)) AS TamanoMB,
    bmf.physical_device_name
FROM msdb.dbo.backupset bs
INNER JOIN msdb.dbo.backupmediafamily bmf ON bs.media_set_id = bmf.media_set_id
WHERE bs.database_name = N'TiendaLatam'
ORDER BY bs.backup_finish_date DESC;
GO
