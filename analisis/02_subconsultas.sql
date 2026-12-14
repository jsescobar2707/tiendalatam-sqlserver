/* =============================================================================
   TiendaLatam | analisis/02_subconsultas.sql
   Subconsultas en WHERE, FROM y SELECT; IN, NOT IN y EXISTS.
   ============================================================================= */

USE TiendaLatam;
GO

/* P1. Pedidos por encima del ticket promedio (subconsulta escalar en WHERE) -- */
SELECT
    c.Nombre + N' ' + c.Apellido AS Cliente,
    p.PedidoID,
    p.Total,
    p.FechaPedido
FROM dbo.Pedidos  p
INNER JOIN dbo.Clientes c ON c.ClienteID = p.ClienteID
WHERE p.Estado = N'Completado'
  AND p.Total > (SELECT AVG(Total) FROM dbo.Pedidos WHERE Estado = N'Completado')
ORDER BY p.Total DESC;

/* P2. Productos vendidos a clientes de Argentina (IN) ----------------------- */
SELECT ProductoID, NombreProducto, Precio, Stock
FROM dbo.Productos
WHERE ProductoID IN (
    SELECT dp.ProductoID
    FROM dbo.DetallePedidos dp
    INNER JOIN dbo.Pedidos  p  ON dp.PedidoID = p.PedidoID
    INNER JOIN dbo.Clientes c  ON p.ClienteID = c.ClienteID
    INNER JOIN dbo.Paises   pa ON c.PaisID    = pa.PaisID
    WHERE pa.CodigoPais = 'AR'
)
ORDER BY NombreProducto;

/* P3. Productos que nunca se vendieron (NOT IN vs NOT EXISTS) ----------------
   Trampa de NOT IN: si la subconsulta devuelve un solo NULL, el resultado
   es vacío. NOT EXISTS no tiene ese problema y es la opción más segura.      */
SELECT pr.ProductoID, pr.NombreProducto, pr.Stock
FROM dbo.Productos pr
WHERE NOT EXISTS (SELECT 1 FROM dbo.DetallePedidos dp WHERE dp.ProductoID = pr.ProductoID)
ORDER BY pr.NombreProducto;

/* P4. Clientes con al menos una compra mayor a 500 (EXISTS correlacionado) --- */
SELECT c.ClienteID, c.Nombre, c.Apellido, c.Email
FROM dbo.Clientes c
WHERE EXISTS (
    SELECT 1
    FROM dbo.Pedidos p
    WHERE p.ClienteID = c.ClienteID     -- referencia a la consulta exterior
      AND p.Total     > 500
      AND p.Estado    = N'Completado'
)
ORDER BY c.Nombre;

/* P5. Top 3 países por ticket promedio (tabla derivada en FROM) ------------- */
SELECT TOP (3)
    r.CodigoPais, r.NombrePais, r.TicketPromedio, r.TotalPedidos
FROM (
    SELECT pa.CodigoPais, pa.NombrePais,
           AVG(p.Total)      AS TicketPromedio,
           COUNT(p.PedidoID) AS TotalPedidos
    FROM dbo.Pedidos  p
    INNER JOIN dbo.Clientes c  ON p.ClienteID = c.ClienteID
    INNER JOIN dbo.Paises   pa ON c.PaisID    = pa.PaisID
    WHERE p.Estado = N'Completado'
    GROUP BY pa.CodigoPais, pa.NombrePais
) AS r
ORDER BY r.TicketPromedio DESC;

/* P6. Participación de cada categoría en las ventas (subconsulta en SELECT) -- */
SELECT
    cat.NombreCategoria,
    SUM(dp.Cantidad * dp.PrecioUnitario) AS VentasCategoria,
    CAST(SUM(dp.Cantidad * dp.PrecioUnitario) * 100.0 / (
        SELECT SUM(dp2.Cantidad * dp2.PrecioUnitario)
        FROM dbo.DetallePedidos dp2
        INNER JOIN dbo.Pedidos p2 ON p2.PedidoID = dp2.PedidoID
        WHERE p2.Estado = N'Completado'
    ) AS DECIMAL(5,2)) AS PorcentajeDelTotal
FROM dbo.Pedidos p
INNER JOIN dbo.DetallePedidos dp  ON p.PedidoID     = dp.PedidoID
INNER JOIN dbo.Productos      pr  ON pr.ProductoID  = dp.ProductoID
INNER JOIN dbo.Categorias     cat ON cat.CategoriaID = pr.CategoriaID
WHERE p.Estado = N'Completado'
GROUP BY cat.NombreCategoria
ORDER BY VentasCategoria DESC;
GO
