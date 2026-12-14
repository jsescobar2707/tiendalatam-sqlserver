/* =============================================================================
   TiendaLatam | 06_triggers/01_triggers.sql
   Auditoría de cambios con triggers AFTER y protección de una vista con INSTEAD OF.

   Las tablas virtuales del trigger:
     inserted = filas nuevas (INSERT) o valores después del cambio (UPDATE)
     deleted  = filas borradas (DELETE) o valores antes del cambio (UPDATE)
   Un trigger se ejecuta una vez por sentencia, no por fila: todo el código
   trabaja por conjuntos para soportar actualizaciones masivas.

   Se crean después de la carga inicial para no auditar los 200 pedidos del CSV.
   ============================================================================= */

USE TiendaLatam;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* -----------------------------------------------------------------------------
   TR_Pedidos_Auditoria: registra INSERT, UPDATE y DELETE sobre Pedidos
   ----------------------------------------------------------------------------- */
CREATE OR ALTER TRIGGER dbo.TR_Pedidos_Auditoria
ON dbo.Pedidos
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    -- Sentencias que no tocaron filas (p. ej. UPDATE con WHERE sin coincidencias)
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted)
        RETURN;

    DECLARE @Accion NVARCHAR(10) =
        CASE
            WHEN EXISTS (SELECT 1 FROM inserted) AND EXISTS (SELECT 1 FROM deleted) THEN N'UPDATE'
            WHEN EXISTS (SELECT 1 FROM inserted)                                    THEN N'INSERT'
            ELSE                                                                         N'DELETE'
        END;

    INSERT INTO dbo.AuditoriaPedidos (PedidoID, Accion, EstadoAntes, EstadoDespues, TotalAntes, TotalDespues)
    SELECT
        COALESCE(i.PedidoID, d.PedidoID),
        @Accion,
        d.Estado,
        i.Estado,
        d.Total,
        i.Total
    FROM inserted i
    FULL OUTER JOIN deleted d ON i.PedidoID = d.PedidoID
    -- En un UPDATE, solo se audita si cambió algo relevante
    WHERE @Accion <> N'UPDATE'
       OR i.Estado <> d.Estado
       OR i.Total  <> d.Total;
END;
GO

/* -----------------------------------------------------------------------------
   TR_Clientes_Auditoria: registra cambios de nombre, activación y bajas
   ----------------------------------------------------------------------------- */
CREATE OR ALTER TRIGGER dbo.TR_Clientes_Auditoria
ON dbo.Clientes
AFTER UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM deleted)
        RETURN;

    INSERT INTO dbo.AuditoriaClientes (ClienteID, Accion, NombreAntes, NombreDespues, ActivoAntes, ActivoDespues)
    SELECT
        d.ClienteID,
        CASE WHEN i.ClienteID IS NULL THEN N'DELETE' ELSE N'UPDATE' END,
        d.Nombre + N' ' + d.Apellido,
        i.Nombre + N' ' + i.Apellido,
        d.Activo,
        i.Activo
    FROM deleted d
    LEFT JOIN inserted i ON i.ClienteID = d.ClienteID
    WHERE i.ClienteID IS NULL                                        -- DELETE
       OR i.Nombre   <> d.Nombre
       OR i.Apellido <> d.Apellido
       OR i.Activo   <> d.Activo;
END;
GO

/* -----------------------------------------------------------------------------
   TR_VW_VentasPorPais_SoloLectura: la vista de reporte no acepta escrituras
   ----------------------------------------------------------------------------- */
CREATE OR ALTER TRIGGER dbo.TR_VW_VentasPorPais_SoloLectura
ON dbo.VW_VentasPorPais
INSTEAD OF INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    THROW 50020, N'VW_VentasPorPais es de solo lectura. Modifica las tablas base.', 1;
END;
GO

/* Prueba ---------------------------------------------------------------------
BEGIN TRANSACTION;
    UPDATE dbo.Pedidos  SET Estado = N'Cancelado' WHERE PedidoID = 1;
    UPDATE dbo.Clientes SET Activo = 0           WHERE ClienteID = 1;
    SELECT * FROM dbo.AuditoriaPedidos;
    SELECT * FROM dbo.AuditoriaClientes;
ROLLBACK TRANSACTION;   -- deshace la prueba (y su auditoría)
----------------------------------------------------------------------------- */

PRINT N'Triggers creados.';
GO
