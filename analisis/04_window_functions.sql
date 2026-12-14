/* =============================================================================
   TiendaLatam | analisis/04_window_functions.sql
   Funciones de ventana: cálculos sobre un grupo de filas sin colapsarlas.

   ROW_NUMBER: numeración única, sin empates      (1, 2, 3, 4, 5)
   RANK:       con empates, salta posiciones       (1, 2, 2, 4, 5)
   DENSE_RANK: con empates, no salta posiciones    (1, 2, 2, 3, 4)
   ============================================================================= */

USE TiendaLatam;
GO

/* P1. Historial de cada cliente: número de compra y ranking por monto -------- */
SELECT
    c.Nombre + N' ' + c.Apellido AS Cliente,
    p.PedidoID,
    p.FechaPedido,
    p.Total,
    ROW_NUMBER() OVER (PARTITION BY p.ClienteID ORDER BY p.FechaPedido) AS NumeroDeCompra,
    RANK()       OVER (PARTITION BY p.ClienteID ORDER BY p.Total DESC)  AS RankingPorMonto
FROM dbo.Pedidos  p
INNER JOIN dbo.Clientes c ON p.ClienteID = c.ClienteID
WHERE p.Estado = N'Completado'
ORDER BY Cliente, p.FechaPedido;

/* P2. Los 3 productos más vendidos (en unidades) de cada categoría ----------- */
WITH ProductosRankeados AS (
    SELECT
        cat.NombreCategoria,
        pr.NombreProducto,
        SUM(dp.Cantidad) AS UnidadesVendidas,
        DENSE_RANK() OVER (PARTITION BY cat.CategoriaID ORDER BY SUM(dp.Cantidad) DESC) AS Ranking
    FROM dbo.DetallePedidos dp
    INNER JOIN dbo.Pedidos    p   ON dp.PedidoID    = p.PedidoID
    INNER JOIN dbo.Productos  pr  ON dp.ProductoID  = pr.ProductoID
    INNER JOIN dbo.Categorias cat ON pr.CategoriaID = cat.CategoriaID
    WHERE p.Estado = N'Completado'
    GROUP BY cat.CategoriaID, cat.NombreCategoria, pr.ProductoID, pr.NombreProducto
)
SELECT NombreCategoria, NombreProducto, UnidadesVendidas, Ranking
FROM ProductosRankeados
WHERE Ranking <= 3
ORDER BY NombreCategoria, Ranking;

/* P3. Crecimiento mes a mes por país (LAG) ------------------------------------
   Se agrega primero por mes en una CTE y la ventana se aplica después:
   evita repetir LAG(SUM(...)) varias veces y es más fácil de leer.
   NULLIF(..., 0) evita la división por cero.
   Nota: LAG compara con el mes anterior CON ventas, no con el mes calendario.
   Para comparar contra meses vacíos, combinar con el calendario de 03_ctes.sql. */
WITH VentasMensuales AS (
    SELECT
        pa.PaisID,
        pa.NombrePais,
        DATEFROMPARTS(YEAR(p.FechaPedido), MONTH(p.FechaPedido), 1) AS Mes,
        SUM(p.Total) AS VentasMes
    FROM dbo.Pedidos  p
    INNER JOIN dbo.Clientes c  ON p.ClienteID = c.ClienteID
    INNER JOIN dbo.Paises   pa ON c.PaisID    = pa.PaisID
    WHERE p.Estado = N'Completado'
    GROUP BY pa.PaisID, pa.NombrePais, DATEFROMPARTS(YEAR(p.FechaPedido), MONTH(p.FechaPedido), 1)
),
ConAnterior AS (
    SELECT *, LAG(VentasMes) OVER (PARTITION BY PaisID ORDER BY Mes) AS VentasMesAnterior
    FROM VentasMensuales
)
SELECT
    NombrePais,
    Mes,
    VentasMes,
    VentasMesAnterior,
    VentasMes - VentasMesAnterior AS DiferenciaAbsoluta,
    CAST((VentasMes - VentasMesAnterior) * 100.0 / NULLIF(VentasMesAnterior, 0) AS DECIMAL(10,2)) AS CrecimientoPct
FROM ConAnterior
ORDER BY NombrePais, Mes;

/* P4. Participación y acumulado por país (análisis de Pareto) ---------------- */
SELECT
    pa.NombrePais,
    SUM(p.Total)                                        AS VentasPais,
    SUM(SUM(p.Total)) OVER ()                           AS TotalGlobal,
    CAST(SUM(p.Total) * 100.0 / SUM(SUM(p.Total)) OVER () AS DECIMAL(5,2)) AS PctDelTotal,
    CAST(SUM(SUM(p.Total)) OVER (ORDER BY SUM(p.Total) DESC ROWS UNBOUNDED PRECEDING) * 100.0
         / SUM(SUM(p.Total)) OVER () AS DECIMAL(5,2))  AS PctAcumulado
FROM dbo.Pedidos  p
INNER JOIN dbo.Clientes c  ON p.ClienteID = c.ClienteID
INNER JOIN dbo.Paises   pa ON c.PaisID    = pa.PaisID
WHERE p.Estado = N'Completado'
GROUP BY pa.PaisID, pa.NombrePais
ORDER BY VentasPais DESC;
-- SUM(SUM(x)) OVER (): la ventana se aplica sobre el resultado ya agrupado.
-- ROWS UNBOUNDED PRECEDING: desde la primera fila hasta la fila actual.

/* P5. Promedio móvil de 3 meses de las ventas totales ------------------------ */
WITH VentasMes AS (
    SELECT DATEFROMPARTS(YEAR(FechaPedido), MONTH(FechaPedido), 1) AS Mes, SUM(Total) AS Ventas
    FROM dbo.Pedidos
    WHERE Estado = N'Completado'
    GROUP BY DATEFROMPARTS(YEAR(FechaPedido), MONTH(FechaPedido), 1)
)
SELECT
    Mes,
    Ventas,
    CAST(AVG(Ventas) OVER (ORDER BY Mes ROWS BETWEEN 2 PRECEDING AND CURRENT ROW) AS DECIMAL(12,2)) AS PromedioMovil3M
FROM VentasMes
ORDER BY Mes;
GO
