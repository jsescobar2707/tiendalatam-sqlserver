/* =============================================================================
   TiendaLatam | 05_procedimientos/01_sp_consultar_ventas_por_pais.sql
   Reporte de ventas por país con parámetros opcionales.

   Parámetros (todos opcionales):
     @CodigoPais     NULL = todos los países
     @FechaFin       NULL = hoy
     @FechaInicio    NULL = un año antes de @FechaFin
     @HayResultados  OUTPUT: 1 si hubo ventas en el período, 0 si no
   ============================================================================= */

USE TiendaLatam;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE dbo.SP_ConsultarVentasPorPais
    @CodigoPais     NVARCHAR(2) = NULL,
    @FechaInicio    DATE        = NULL,
    @FechaFin       DATE        = NULL,
    @HayResultados  BIT         = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;   -- no envía el mensaje "(n filas afectadas)" al cliente

    DECLARE @ConteoPedidos INT;
    DECLARE @TotalVentas   DECIMAL(18,2);

    -- Valores por defecto calculados (no se puede usar GETDATE() en la firma)
    SET @FechaFin    = ISNULL(@FechaFin,    CAST(GETDATE() AS DATE));
    SET @FechaInicio = ISNULL(@FechaInicio, DATEADD(YEAR, -1, @FechaFin));

    IF @FechaInicio > @FechaFin
        THROW 50010, N'@FechaInicio no puede ser posterior a @FechaFin.', 1;

    -- 1. ¿Hay ventas en el período?
    SELECT
        @ConteoPedidos = COUNT(*),
        @TotalVentas   = ISNULL(SUM(p.Total), 0)
    FROM dbo.Pedidos  p
    INNER JOIN dbo.Clientes c  ON p.ClienteID = c.ClienteID
    INNER JOIN dbo.Paises   pa ON c.PaisID    = pa.PaisID
    WHERE (@CodigoPais IS NULL OR pa.CodigoPais = @CodigoPais)
      AND p.FechaPedido >= @FechaInicio
      AND p.FechaPedido <  DATEADD(DAY, 1, @FechaFin)   -- incluye el último día completo
      AND p.Estado       = N'Completado';

    IF @ConteoPedidos = 0
    BEGIN
        SET @HayResultados = 0;
        PRINT N'No se encontraron ventas en el período indicado.';
        RETURN;
    END;

    SET @HayResultados = 1;
    PRINT N'Total de ventas del período: ' + FORMAT(@TotalVentas, 'N2');

    IF @TotalVentas > 1000000
        PRINT N'Aviso: período de alto volumen.';

    -- 2. Detalle por país
    SELECT
        pa.NombrePais,
        pa.CodigoPais,
        COUNT(p.PedidoID) AS TotalPedidos,
        SUM(p.Total)      AS VentasTotales,
        AVG(p.Total)      AS TicketPromedio
    FROM dbo.Pedidos  p
    INNER JOIN dbo.Clientes c  ON p.ClienteID = c.ClienteID
    INNER JOIN dbo.Paises   pa ON c.PaisID    = pa.PaisID
    WHERE (@CodigoPais IS NULL OR pa.CodigoPais = @CodigoPais)
      AND p.FechaPedido >= @FechaInicio
      AND p.FechaPedido <  DATEADD(DAY, 1, @FechaFin)
      AND p.Estado       = N'Completado'
    GROUP BY pa.NombrePais, pa.CodigoPais
    ORDER BY VentasTotales DESC
    OPTION (RECOMPILE);   -- plan acorde a los parámetros de cada llamada ("catch-all query")
END;
GO

/* Ejemplos de uso ----------------------------------------------------------- */
-- EXEC dbo.SP_ConsultarVentasPorPais @FechaInicio = '2024-01-01', @FechaFin = '2024-12-31';
-- EXEC dbo.SP_ConsultarVentasPorPais @CodigoPais = 'MX', @FechaInicio = '2023-01-01', @FechaFin = '2024-12-31';
--
-- DECLARE @Hay BIT;
-- EXEC dbo.SP_ConsultarVentasPorPais @CodigoPais = 'PE', @FechaInicio = '2024-01-01',
--      @FechaFin = '2024-12-31', @HayResultados = @Hay OUTPUT;
-- SELECT @Hay AS HayResultados;

PRINT N'SP_ConsultarVentasPorPais creado.';
GO
