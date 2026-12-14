/* =============================================================================
   TiendaLatam | 08_administracion/02_transacciones_y_aislamiento.sql
   Transacciones explícitas, savepoints y niveles de aislamiento.
   GUÍA: ejecuta bloque por bloque. Todas las pruebas terminan en ROLLBACK,
   así que no dejan cambios en los datos.
   ============================================================================= */

USE TiendaLatam;
GO

/* 1. Venta atómica: stock, pedido y detalle se graban juntos o no se graban --- */
BEGIN TRY
    BEGIN TRANSACTION;

    DECLARE @ProductoID INT = 1, @Cantidad INT = 2, @Precio DECIMAL(10,2), @PedidoID INT;

    SELECT @Precio = Precio FROM dbo.Productos WITH (UPDLOCK) WHERE ProductoID = @ProductoID;

    UPDATE dbo.Productos
    SET Stock = Stock - @Cantidad
    WHERE ProductoID = @ProductoID;            -- si el stock queda negativo, CK_Productos_Stock falla

    INSERT INTO dbo.Pedidos (ClienteID, SucursalID, EmpleadoID, Estado, Total)
    VALUES (1, 1, 1, N'Completado', @Precio * @Cantidad);

    SET @PedidoID = SCOPE_IDENTITY();          -- ID generado en este ámbito (no @@IDENTITY)

    INSERT INTO dbo.DetallePedidos (PedidoID, ProductoID, Cantidad, PrecioUnitario)
    VALUES (@PedidoID, @ProductoID, @Cantidad, @Precio);

    SELECT @PedidoID AS PedidoCreado, @@TRANCOUNT AS TransaccionesAbiertas;

    ROLLBACK TRANSACTION;                      -- en un caso real: COMMIT TRANSACTION
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO

/* 2. Transacciones anidadas: un ROLLBACK interno revierte TODO -------------- */
BEGIN TRANSACTION;                 -- @@TRANCOUNT = 1
    BEGIN TRANSACTION;             -- @@TRANCOUNT = 2 (no es una transacción independiente)
    SELECT @@TRANCOUNT AS Nivel;
    COMMIT;                        -- solo baja el contador a 1
SELECT @@TRANCOUNT AS Nivel;
ROLLBACK;                          -- revierte todo lo hecho desde el primer BEGIN
GO

/* 3. SAVE TRANSACTION: deshacer solo una parte ------------------------------- */
BEGIN TRANSACTION;

    UPDATE dbo.Productos SET Stock = Stock + 10 WHERE ProductoID = 1;

    SAVE TRANSACTION AntesDeLimpiarLog;

    DELETE FROM dbo.LogCierres WHERE FechaHora < DATEADD(YEAR, -1, GETDATE());

    IF @@ROWCOUNT > 1000
    BEGIN
        ROLLBACK TRANSACTION AntesDeLimpiarLog;   -- revierte solo el DELETE
        PRINT N'Limpieza revertida: demasiadas filas afectadas.';
    END;

ROLLBACK TRANSACTION;   -- en un caso real: COMMIT
GO

/* 4. Niveles de aislamiento -------------------------------------------------
   Fenómenos:
   - Lectura sucia: leer datos que otra sesión cambió y aún no confirmó.
   - Lectura no repetible: leer dos veces la misma fila y obtener valores distintos.
   - Fila fantasma: repetir una consulta y obtener una cantidad distinta de filas.

   Nivel              | Sucia | No repetible | Fantasma
   READ UNCOMMITTED   |  sí   |     sí       |   sí
   READ COMMITTED (*) |  no   |     sí       |   sí
   REPEATABLE READ    |  no   |     no       |   sí
   SERIALIZABLE       |  no   |     no       |   no
   SNAPSHOT           |  no   |     no       |   no   (con versiones de filas, sin bloquear)
   (*) nivel por defecto de SQL Server

   Prueba con dos ventanas de SSMS:
   Sesión A:  BEGIN TRAN; UPDATE dbo.Pedidos SET Total = 0 WHERE PedidoID = 1;   -- sin COMMIT
   Sesión B:  SELECT Total FROM dbo.Pedidos WITH (NOLOCK) WHERE PedidoID = 1;    -- ve el 0 (lectura sucia)
              SELECT Total FROM dbo.Pedidos WHERE PedidoID = 1;                  -- queda esperando el bloqueo
   Sesión A:  ROLLBACK;
   ----------------------------------------------------------------------------- */
SET TRANSACTION ISOLATION LEVEL READ COMMITTED;   -- volver al valor por defecto
GO

-- NOLOCK equivale a READ UNCOMMITTED: puede leer datos sucios, duplicados o saltarse filas.
-- No es una "optimización gratuita": úsalo solo si un resultado aproximado es aceptable.

-- Alternativa recomendada para reportes: READ COMMITTED SNAPSHOT (RCSI).
-- Los lectores ven la última versión confirmada y no bloquean a los escritores.
-- Costo: más uso de tempdb para guardar las versiones de filas.
-- ALTER DATABASE TiendaLatam SET READ_COMMITTED_SNAPSHOT ON WITH ROLLBACK IMMEDIATE;
-- SELECT name, is_read_committed_snapshot_on FROM sys.databases WHERE name = N'TiendaLatam';
GO
