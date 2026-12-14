/* =============================================================================
   TiendaLatam | 07_seguridad/01_usuarios_roles_permisos.sql
   Principio de mínimo privilegio: el analista de ventas lee reportes y ejecuta
   el procedimiento de ventas, pero no puede leer ni modificar las tablas base.

   ANTES DE EJECUTAR: cambia @Password. Nunca subas una contraseña real a GitHub.
   ============================================================================= */

USE master;
GO

DECLARE @Password NVARCHAR(128) = N'CAMBIAR_ESTA_CONTRASENA';   -- <-- CAMBIAR

IF @Password = N'CAMBIAR_ESTA_CONTRASENA'
BEGIN
    RAISERROR(N'Define una contraseña propia en @Password antes de ejecutar este script.', 16, 1);
    SET NOEXEC ON;   -- no ejecuta el resto del script
END
ELSE IF SUSER_ID(N'Analista_Ventas') IS NULL
BEGIN
    DECLARE @Sql NVARCHAR(400) =
        N'CREATE LOGIN Analista_Ventas WITH PASSWORD = ' + QUOTENAME(@Password, N'''') +
        N', CHECK_POLICY = ON, DEFAULT_DATABASE = TiendaLatam;';
    EXEC sys.sp_executesql @Sql;
END;
GO

USE TiendaLatam;
GO

-- Usuario de base de datos vinculado al login
IF USER_ID(N'Analista_Ventas') IS NULL
    CREATE USER Analista_Ventas FOR LOGIN Analista_Ventas WITH DEFAULT_SCHEMA = dbo;
GO

-- Los permisos se asignan al rol, no a la persona
IF DATABASE_PRINCIPAL_ID(N'Rol_Reportes') IS NULL
    CREATE ROLE Rol_Reportes;
GO

GRANT SELECT  ON dbo.VW_VentasPorPais          TO Rol_Reportes;
GRANT SELECT  ON dbo.VW_ProductosTop           TO Rol_Reportes;
GRANT SELECT  ON dbo.VW_ClientesSinPedido      TO Rol_Reportes;
GRANT EXECUTE ON dbo.SP_ConsultarVentasPorPais TO Rol_Reportes;

DENY  SELECT  ON dbo.Pedidos  TO Rol_Reportes;
DENY  SELECT  ON dbo.Clientes TO Rol_Reportes;
GO

ALTER ROLE Rol_Reportes ADD MEMBER Analista_Ventas;
GO

/* Prueba: suplantar al analista ----------------------------------------------
   Las vistas y el SP funcionan aunque haya DENY sobre Pedidos: como vista, SP y
   tablas tienen el mismo dueño (dbo), SQL Server no vuelve a revisar permisos
   sobre las tablas (ownership chaining).
------------------------------------------------------------------------------- */
EXECUTE AS USER = N'Analista_Ventas';
    SELECT USER_NAME() AS UsuarioActual;
    SELECT TOP (5) * FROM dbo.VW_VentasPorPais;                         -- permitido
    EXEC dbo.SP_ConsultarVentasPorPais @CodigoPais = 'AR',
         @FechaInicio = '2024-01-01', @FechaFin = '2024-12-31';          -- permitido
    BEGIN TRY
        SELECT TOP (5) * FROM dbo.Pedidos;                              -- denegado
    END TRY
    BEGIN CATCH
        PRINT N'Acceso denegado, como se esperaba: ' + ERROR_MESSAGE();
    END CATCH;
REVERT;
GO

-- Permisos efectivos del rol
SELECT
    pr.name                    AS Principal,
    pe.state_desc              AS Estado,
    pe.permission_name         AS Permiso,
    OBJECT_NAME(pe.major_id)   AS Objeto
FROM sys.database_permissions pe
INNER JOIN sys.database_principals pr ON pe.grantee_principal_id = pr.principal_id
WHERE pr.name = N'Rol_Reportes'
ORDER BY Objeto, Permiso;
GO

SET NOEXEC OFF;
GO
