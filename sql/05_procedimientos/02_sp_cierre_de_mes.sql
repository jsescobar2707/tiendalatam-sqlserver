/* =============================================================================
   TiendaLatam | 05_procedimientos/02_sp_cierre_de_mes.sql
   Cierre contable mensual: consolida las ventas completadas de un mes en
   ResumenMensual y deja constancia de cada intento en LogCierres.

   Garantías:
   - Atómico: el resumen se graba completo o no se graba (TRANSACTION + TRY/CATCH).
   - Idempotente: un mes ya cerrado no se vuelve a cerrar (THROW 50002 + UNIQUE).
   - Trazable: éxito y error quedan registrados en LogCierres. El log de error se
     escribe DESPUÉS del ROLLBACK para que no se revierta junto con el cierre.

   @Resultado (OUTPUT): SUCCESS | ALREADY_CLOSED | NO_DATA | ERROR
   ============================================================================= */

USE TiendaLatam;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE dbo.SP_CierreDeMes
    @Anio        INT,
    @Mes         INT,
    @CodigoPais  NVARCHAR(2)  = NULL,   -- NULL = todos los países
    @Resultado   NVARCHAR(20) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;   -- ante errores de ejecución, la transacción queda marcada para rollback

    DECLARE @PaisLog            NVARCHAR(3)   = ISNULL(@CodigoPais, N'ALL');
    DECLARE @Desde              DATE;
    DECLARE @Hasta              DATE;
    DECLARE @PaisesProcesados   INT           = 0;
    DECLARE @VentasConsolidadas DECIMAL(18,2) = 0;
    DECLARE @NumeroError        INT;
    DECLARE @MensajeError       NVARCHAR(4000);

    BEGIN TRY
        /* Validaciones -------------------------------------------------------- */
        IF @Anio IS NULL OR @Mes IS NULL
           OR @Anio < 2000 OR @Anio > YEAR(GETDATE())
           OR @Mes  < 1    OR @Mes  > 12
            THROW 50001, N'Parámetros de fecha inválidos.', 1;

        SET @Desde = DATEFROMPARTS(@Anio, @Mes, 1);
        SET @Hasta = DATEADD(MONTH, 1, @Desde);

        IF @Desde > CAST(GETDATE() AS DATE)
            THROW 50001, N'No se puede cerrar un mes que aún no empieza.', 1;

        IF @CodigoPais IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM dbo.Paises WHERE CodigoPais = @CodigoPais)
            THROW 50001, N'El código de país no existe.', 1;

        IF EXISTS (
            SELECT 1
            FROM dbo.ResumenMensual
            WHERE (@CodigoPais IS NULL OR CodigoPais = @CodigoPais)
              AND Anio = @Anio
              AND Mes  = @Mes
        )
            THROW 50002, N'El período ya fue cerrado anteriormente.', 1;

        /* Cierre --------------------------------------------------------------- */
        BEGIN TRANSACTION;

        INSERT INTO dbo.ResumenMensual (CodigoPais, Anio, Mes, TotalPedidos, VentasTotales, TicketPromedio)
        SELECT
            pa.CodigoPais,
            @Anio,
            @Mes,
            COUNT(p.PedidoID),
            SUM(p.Total),
            AVG(p.Total)
        FROM dbo.Pedidos  p
        INNER JOIN dbo.Clientes c  ON p.ClienteID = c.ClienteID
        INNER JOIN dbo.Paises   pa ON c.PaisID    = pa.PaisID
        WHERE p.FechaPedido >= @Desde       -- rango de fechas en lugar de YEAR()/MONTH():
          AND p.FechaPedido <  @Hasta       -- permite usar IX_Pedidos_Completados_Fecha
          AND p.Estado = N'Completado'
          AND (@CodigoPais IS NULL OR pa.CodigoPais = @CodigoPais)
        GROUP BY pa.CodigoPais;

        SET @PaisesProcesados = @@ROWCOUNT;   -- se lee justo después del INSERT

        IF @PaisesProcesados = 0
            THROW 50003, N'No hay pedidos completados en el período.', 1;

        SELECT @VentasConsolidadas = ISNULL(SUM(VentasTotales), 0)
        FROM dbo.ResumenMensual
        WHERE Anio = @Anio AND Mes = @Mes
          AND (@CodigoPais IS NULL OR CodigoPais = @CodigoPais);

        INSERT INTO dbo.LogCierres (CodigoPais, Anio, Mes, Estado, VentasConsolidadas, Mensaje)
        VALUES (@PaisLog, @Anio, @Mes, N'SUCCESS', @VentasConsolidadas,
                N'Cierre exitoso. Países procesados: ' + CAST(@PaisesProcesados AS NVARCHAR(10)));

        COMMIT TRANSACTION;
        SET @Resultado = N'SUCCESS';
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;

        SET @NumeroError  = ERROR_NUMBER();
        SET @MensajeError = ERROR_MESSAGE();
        SET @Resultado    = CASE @NumeroError
                                WHEN 50002 THEN N'ALREADY_CLOSED'
                                WHEN 50003 THEN N'NO_DATA'
                                ELSE N'ERROR'
                            END;

        -- Fuera de la transacción: este registro sobrevive al ROLLBACK
        INSERT INTO dbo.LogCierres (CodigoPais, Anio, Mes, Estado, VentasConsolidadas, Mensaje)
        VALUES (@PaisLog, ISNULL(@Anio, 0), ISNULL(@Mes, 0), @Resultado, 0,
                LEFT(N'Error ' + CAST(@NumeroError AS NVARCHAR(10)) + N': ' + @MensajeError, 500));

        -- Los errores de negocio (5000x) se informan por @Resultado;
        -- los errores inesperados se relanzan para que el llamador se entere.
        IF @NumeroError NOT IN (50001, 50002, 50003)
            THROW;
    END CATCH;
END;
GO

/* Ejemplos de uso ----------------------------------------------------------- */
-- DECLARE @Res NVARCHAR(20);
-- EXEC dbo.SP_CierreDeMes @Anio = 2024, @Mes = 12, @Resultado = @Res OUTPUT;               -- SUCCESS
-- EXEC dbo.SP_CierreDeMes @Anio = 2024, @Mes = 12, @Resultado = @Res OUTPUT;               -- ALREADY_CLOSED
-- EXEC dbo.SP_CierreDeMes @Anio = 2024, @Mes = 13, @Resultado = @Res OUTPUT;               -- ERROR (validación)
-- EXEC dbo.SP_CierreDeMes @Anio = 2022, @Mes = 6,  @CodigoPais = 'AR', @Resultado = @Res OUTPUT;  -- NO_DATA
-- SELECT @Res AS Resultado;
-- SELECT * FROM dbo.ResumenMensual ORDER BY Anio, Mes, CodigoPais;
-- SELECT * FROM dbo.LogCierres     ORDER BY FechaHora DESC;

PRINT N'SP_CierreDeMes creado.';
GO
