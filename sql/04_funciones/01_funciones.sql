/* =============================================================================
   TiendaLatam | 04_funciones/01_funciones.sql
   Tres tipos de funciones definidas por el usuario:
   - Escalar                       -> FN_CalcularMargen
   - Tabla en línea (inline TVF)   -> FN_VentasPorPais
   - Tabla multi-sentencia (MSTVF) -> FN_ClientesPorCategoria, FN_VentasMensualesPorPais

   Regla práctica: preferir las inline TVF. El optimizador las expande como una
   vista parametrizada; las escalares y multi-sentencia se evalúan fila por fila
   o con estimaciones de cardinalidad pobres.
   ============================================================================= */

USE TiendaLatam;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* -----------------------------------------------------------------------------
   FN_CalcularMargen: margen porcentual a partir de precio y costo
   ----------------------------------------------------------------------------- */
CREATE OR ALTER FUNCTION dbo.FN_CalcularMargen
(
    @Precio DECIMAL(10,2),
    @Costo  DECIMAL(10,2)
)
RETURNS DECIMAL(7,2)
AS
BEGIN
    IF @Precio IS NULL OR @Precio = 0 OR @Costo IS NULL
        RETURN NULL;

    RETURN CAST((@Precio - @Costo) / @Precio * 100 AS DECIMAL(7,2));
END;
GO

/* -----------------------------------------------------------------------------
   FN_VentasPorPais: resumen de ventas de un país en un rango de fechas
   El filtro "< DATEADD(DAY, 1, @FechaFin)" incluye el último día completo
   sin incluir la medianoche del día siguiente.
   ----------------------------------------------------------------------------- */
CREATE OR ALTER FUNCTION dbo.FN_VentasPorPais
(
    @CodigoPais   NVARCHAR(2),
    @FechaInicio  DATE,
    @FechaFin     DATE
)
RETURNS TABLE
AS
RETURN (
    SELECT
        pa.NombrePais,
        pa.CodigoPais,
        COUNT(p.PedidoID) AS TotalPedidos,
        SUM(p.Total)      AS VentasTotales,
        AVG(p.Total)      AS TicketPromedio
    FROM dbo.Pedidos  p
    INNER JOIN dbo.Clientes c  ON p.ClienteID = c.ClienteID
    INNER JOIN dbo.Paises   pa ON c.PaisID    = pa.PaisID
    WHERE pa.CodigoPais  = @CodigoPais
      AND p.FechaPedido >= @FechaInicio
      AND p.FechaPedido <  DATEADD(DAY, 1, @FechaFin)
      AND p.Estado       = N'Completado'
    GROUP BY pa.NombrePais, pa.CodigoPais
);
GO

/* -----------------------------------------------------------------------------
   FN_ClientesPorCategoria: clientes que compraron una categoría y cuánto gastaron
   ----------------------------------------------------------------------------- */
CREATE OR ALTER FUNCTION dbo.FN_ClientesPorCategoria
(
    @NombreCategoria NVARCHAR(100)
)
RETURNS @Resultado TABLE
(
    ClienteID     INT,
    Nombre        NVARCHAR(100),
    Apellido      NVARCHAR(100),
    TotalCompras  DECIMAL(18,2),
    UltimaCompra  DATE
)
AS
BEGIN
    INSERT INTO @Resultado (ClienteID, Nombre, Apellido, TotalCompras, UltimaCompra)
    SELECT
        c.ClienteID,
        c.Nombre,
        c.Apellido,
        SUM(dp.Cantidad * dp.PrecioUnitario),
        MAX(p.FechaPedido)
    FROM dbo.Clientes c
    INNER JOIN dbo.Pedidos        p    ON c.ClienteID    = p.ClienteID
    INNER JOIN dbo.DetallePedidos dp   ON p.PedidoID     = dp.PedidoID
    INNER JOIN dbo.Productos      prod ON dp.ProductoID  = prod.ProductoID
    INNER JOIN dbo.Categorias     cat  ON prod.CategoriaID = cat.CategoriaID
    WHERE cat.NombreCategoria = @NombreCategoria
      AND p.Estado = N'Completado'
    GROUP BY c.ClienteID, c.Nombre, c.Apellido;

    RETURN;
END;
GO

/* -----------------------------------------------------------------------------
   FN_VentasMensualesPorPais: ventas por país y mes de un año
   Si el año es anterior al inicio de operaciones, devuelve una tabla vacía.
   ----------------------------------------------------------------------------- */
CREATE OR ALTER FUNCTION dbo.FN_VentasMensualesPorPais
(
    @Anio INT
)
RETURNS @Resultado TABLE
(
    PaisID           INT,
    NombrePais       NVARCHAR(100),
    Mes              INT,
    VentasMensuales  DECIMAL(18,2)
)
AS
BEGIN
    IF @Anio IS NULL OR @Anio < 2022
        RETURN;

    INSERT INTO @Resultado (PaisID, NombrePais, Mes, VentasMensuales)
    SELECT
        pa.PaisID,
        pa.NombrePais,
        MONTH(p.FechaPedido),
        SUM(p.Total)
    FROM dbo.Pedidos  p
    INNER JOIN dbo.Clientes c  ON p.ClienteID = c.ClienteID
    INNER JOIN dbo.Paises   pa ON c.PaisID    = pa.PaisID
    WHERE p.FechaPedido >= DATEFROMPARTS(@Anio, 1, 1)
      AND p.FechaPedido <  DATEFROMPARTS(@Anio + 1, 1, 1)   -- filtro por rango: aprovecha el índice
      AND p.Estado = N'Completado'
    GROUP BY pa.PaisID, pa.NombrePais, MONTH(p.FechaPedido);

    RETURN;
END;
GO

/* Ejemplos de uso ----------------------------------------------------------- */
-- SELECT dbo.FN_CalcularMargen(2299.99, 1650.00) AS MargenPct;
-- SELECT * FROM dbo.FN_VentasPorPais('AR', '2024-01-01', '2024-12-31');
-- Combinar una TVF con otra tabla, fila por fila:
-- SELECT pa.NombrePais, v.TotalPedidos, v.VentasTotales
-- FROM dbo.Paises pa
-- CROSS APPLY dbo.FN_VentasPorPais(pa.CodigoPais, '2024-01-01', '2024-12-31') v
-- ORDER BY v.VentasTotales DESC;
-- SELECT * FROM dbo.FN_ClientesPorCategoria(N'Electrónica') ORDER BY TotalCompras DESC;
-- SELECT * FROM dbo.FN_VentasMensualesPorPais(2024) ORDER BY NombrePais, Mes;

PRINT N'Funciones creadas.';
GO
