/* =============================================================================
   TiendaLatam | 03_vistas/01_vistas.sql
   Vistas de reporte. Todas consideran solo pedidos con Estado = 'Completado'
   (las ventas canceladas, enviadas o en proceso aún no son ingreso).
   ============================================================================= */

USE TiendaLatam;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* -----------------------------------------------------------------------------
   VW_VentasPorPais: ventas mensuales por país del cliente
   ----------------------------------------------------------------------------- */
CREATE OR ALTER VIEW dbo.VW_VentasPorPais
AS
SELECT
    pa.CodigoPais,
    pa.NombrePais,
    YEAR(p.FechaPedido)  AS Anio,
    MONTH(p.FechaPedido) AS Mes,
    COUNT(p.PedidoID)    AS CantidadPedidos,
    SUM(p.Total)         AS VentasTotales,
    AVG(p.Total)         AS TicketPromedio,
    MIN(p.Total)         AS VentaMinima,
    MAX(p.Total)         AS VentaMaxima
FROM dbo.Pedidos  p
INNER JOIN dbo.Clientes c  ON p.ClienteID = c.ClienteID
INNER JOIN dbo.Paises   pa ON c.PaisID    = pa.PaisID
WHERE p.Estado = N'Completado'
GROUP BY pa.CodigoPais, pa.NombrePais, YEAR(p.FechaPedido), MONTH(p.FechaPedido);
GO

/* -----------------------------------------------------------------------------
   VW_ProductosTop: ranking de productos por monto vendido
   Se reemplazó el TOP 20 + ORDER BY dentro de la vista: SQL Server no garantiza
   el orden de una vista. Ahora la vista expone el Ranking y quien consulta filtra
   y ordena:  SELECT * FROM VW_ProductosTop WHERE Ranking <= 20 ORDER BY Ranking;
   ----------------------------------------------------------------------------- */
CREATE OR ALTER VIEW dbo.VW_ProductosTop
AS
SELECT
    pr.ProductoID,
    pr.CodigoProducto,
    pr.NombreProducto,
    c.NombreCategoria,
    SUM(dp.Cantidad)                                   AS UnidadesVendidas,
    SUM(dp.Cantidad * dp.PrecioUnitario)               AS VentaPorProducto,
    RANK() OVER (ORDER BY SUM(dp.Cantidad * dp.PrecioUnitario) DESC) AS Ranking
FROM dbo.DetallePedidos dp
INNER JOIN dbo.Pedidos    p  ON dp.PedidoID   = p.PedidoID
INNER JOIN dbo.Productos  pr ON dp.ProductoID = pr.ProductoID
INNER JOIN dbo.Categorias c  ON pr.CategoriaID = c.CategoriaID
WHERE p.Estado = N'Completado'
GROUP BY pr.ProductoID, pr.CodigoProducto, pr.NombreProducto, c.NombreCategoria;
GO

/* -----------------------------------------------------------------------------
   VW_ClientesSinPedido: clientes registrados que nunca compraron
   Patrón anti-join: LEFT JOIN + WHERE <columna derecha> IS NULL
   ----------------------------------------------------------------------------- */
CREATE OR ALTER VIEW dbo.VW_ClientesSinPedido
AS
SELECT
    c.ClienteID,
    c.Nombre,
    c.Apellido,
    c.Email,
    pa.NombrePais,
    c.FechaRegistro
FROM dbo.Clientes c
INNER JOIN dbo.Paises  pa ON c.PaisID    = pa.PaisID
LEFT  JOIN dbo.Pedidos p  ON c.ClienteID = p.ClienteID
WHERE p.PedidoID IS NULL;
GO

/* -----------------------------------------------------------------------------
   VW_ResumenVentasPais: vista indexada (materializada)
   SCHEMABINDING + índice clustered único = SQL Server guarda el resultado en disco
   y lo mantiene al día con cada INSERT/UPDATE/DELETE en Pedidos.
   Requisitos: nombres de dos partes (dbo.), COUNT_BIG(*), sin OUTER JOIN ni AVG.
   ----------------------------------------------------------------------------- */
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO

IF OBJECT_ID(N'dbo.VW_ResumenVentasPais', N'V') IS NOT NULL
    DROP VIEW dbo.VW_ResumenVentasPais;
GO

CREATE VIEW dbo.VW_ResumenVentasPais
WITH SCHEMABINDING
AS
SELECT
    c.PaisID,
    pa.NombrePais,
    YEAR(p.FechaPedido)  AS Anio,
    MONTH(p.FechaPedido) AS Mes,
    COUNT_BIG(*)         AS CantidadPedidos,
    SUM(p.Total)         AS VentasTotales
FROM dbo.Pedidos  p
INNER JOIN dbo.Clientes c  ON p.ClienteID = c.ClienteID
INNER JOIN dbo.Paises   pa ON c.PaisID    = pa.PaisID
WHERE p.Estado = N'Completado'
GROUP BY c.PaisID, pa.NombrePais, YEAR(p.FechaPedido), MONTH(p.FechaPedido);
GO

CREATE UNIQUE CLUSTERED INDEX IX_VW_ResumenVentasPais
    ON dbo.VW_ResumenVentasPais (PaisID, Anio, Mes);
GO

/* Ejemplos de uso ----------------------------------------------------------- */
-- SELECT * FROM dbo.VW_VentasPorPais WHERE CodigoPais = 'AR' ORDER BY Anio, Mes;
-- SELECT * FROM dbo.VW_ProductosTop WHERE Ranking <= 20 ORDER BY Ranking;
-- SELECT * FROM dbo.VW_ClientesSinPedido ORDER BY FechaRegistro DESC;
-- En ediciones distintas de Enterprise, NOEXPAND obliga a leer la vista indexada:
-- SELECT PaisID, Anio, Mes, VentasTotales FROM dbo.VW_ResumenVentasPais WITH (NOEXPAND);
-- SCHEMABINDING protege las columnas usadas; esto falla a propósito:
-- ALTER TABLE dbo.Pedidos DROP COLUMN Total;

PRINT N'Vistas creadas.';
GO
