/* =============================================================================
   TiendaLatam | 01_esquema/01_crear_base_datos.sql
   Crea la base de datos TiendaLatam.

   Si la base ya existe, el script se detiene sin tocar nada.
   Para reconstruirla desde cero, haz primero un backup y ejecuta el bloque
   comentado "Reconstruir desde cero".
   ============================================================================= */

USE master;
GO

/* --- Reconstruir desde cero (opcional, borra la base existente) -------------
IF DB_ID(N'TiendaLatam') IS NOT NULL
BEGIN
    ALTER DATABASE TiendaLatam SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE TiendaLatam;
END;
GO
----------------------------------------------------------------------------- */

IF DB_ID(N'TiendaLatam') IS NOT NULL
BEGIN
    RAISERROR(N'La base TiendaLatam ya existe. Para recrearla usa .\construir.ps1 -Reconstruir (o el bloque "Reconstruir desde cero" en SSMS).', 16, 1);
    SET NOEXEC ON;   -- evita que se ejecute el resto del script en esta sesión
END;
GO

CREATE DATABASE TiendaLatam;
GO

-- Modelo de recuperación FULL: necesario para los backups de log (ver 08_administracion)
ALTER DATABASE TiendaLatam SET RECOVERY FULL;
ALTER DATABASE TiendaLatam SET AUTO_CLOSE OFF;
GO

PRINT N'Base de datos TiendaLatam creada.';
GO

SET NOEXEC OFF;
GO
