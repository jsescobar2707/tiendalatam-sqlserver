/* =============================================================================
   TiendaLatam | analisis/05_paginacion.sql
   Paginación de resultados: OFFSET/FETCH frente a keyset (seek).
   ============================================================================= */

USE TiendaLatam;
GO

/* 1. OFFSET / FETCH: simple, pero lee y descarta todas las filas anteriores ----
   Para llegar a la página 5 000 de 20 filas, SQL Server recorre 99 980 filas.
   ORDER BY es obligatorio y debe ser único (por eso el desempate por PedidoID). */
DECLARE @Pagina    INT = 2;
DECLARE @TamanoPag INT = 20;

SELECT
    p.PedidoID,
    c.Nombre + N' ' + c.Apellido AS Cliente,
    p.FechaPedido,
    p.Total
FROM dbo.Pedidos  p
INNER JOIN dbo.Clientes c ON p.ClienteID = c.ClienteID
WHERE p.Estado = N'Completado'
ORDER BY p.FechaPedido DESC, p.PedidoID DESC
OFFSET (@Pagina - 1) * @TamanoPag ROWS
FETCH NEXT @TamanoPag ROWS ONLY;

SELECT CEILING(COUNT(*) * 1.0 / @TamanoPag) AS TotalPaginas
FROM dbo.Pedidos
WHERE Estado = N'Completado';
GO

/* 2. Keyset (seek): la siguiente página empieza donde terminó la anterior ------
   La aplicación guarda la última fecha y el último ID mostrados.
   Con el índice filtrado IX_Pedidos_Completados_Fecha, SQL Server salta
   directo a esa posición: el costo no crece con el número de página.         */
DECLARE @UltimaFecha  DATETIME = '2024-06-15T10:30:00';
DECLARE @UltimoPedido INT      = 100;

SELECT TOP (20) PedidoID, FechaPedido, Total
FROM dbo.Pedidos
WHERE Estado = N'Completado'
  AND (FechaPedido < @UltimaFecha
       OR (FechaPedido = @UltimaFecha AND PedidoID < @UltimoPedido))
ORDER BY FechaPedido DESC, PedidoID DESC;
GO
