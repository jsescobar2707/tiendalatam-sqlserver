/* =============================================================================
   TiendaLatam | analisis/03_ctes.sql
   CTEs (WITH): dividir una consulta compleja en pasos con nombre.
   ============================================================================= */

USE TiendaLatam;
GO

/* P1. Top 3 vendedores de cada país, solo en países que superan 10 000 en ventas
   Misma lógica escrita de dos formas: con subconsultas anidadas (difícil de leer)
   y con CTEs (cada paso tiene nombre y se lee de arriba hacia abajo).
   El país es el de la sucursal del empleado.                                   */

-- Versión con subconsultas anidadas
SELECT *
FROM (
    SELECT base.NombrePais, base.Empleado, base.VentasTotales,
           RANK() OVER (PARTITION BY base.NombrePais ORDER BY base.VentasTotales DESC) AS Ranking
    FROM (
        SELECT pa.NombrePais, e.Nombre + N' ' + e.Apellido AS Empleado, SUM(p.Total) AS VentasTotales
        FROM dbo.Pedidos    p
        INNER JOIN dbo.Empleados  e  ON p.EmpleadoID = e.EmpleadoID
        INNER JOIN dbo.Sucursales s  ON e.SucursalID = s.SucursalID
        INNER JOIN dbo.Paises     pa ON s.PaisID     = pa.PaisID
        WHERE p.Estado = N'Completado'
        GROUP BY pa.NombrePais, e.EmpleadoID, e.Nombre, e.Apellido
    ) AS base
) AS conRanking
WHERE conRanking.Ranking <= 3
  AND conRanking.NombrePais IN (
        SELECT pa.NombrePais
        FROM dbo.Pedidos    p
        INNER JOIN dbo.Empleados  e  ON p.EmpleadoID = e.EmpleadoID
        INNER JOIN dbo.Sucursales s  ON e.SucursalID = s.SucursalID
        INNER JOIN dbo.Paises     pa ON s.PaisID     = pa.PaisID
        WHERE p.Estado = N'Completado'
        GROUP BY pa.NombrePais
        HAVING SUM(p.Total) > 10000
  )
ORDER BY conRanking.NombrePais, conRanking.Ranking;

-- Versión con CTEs: la base se calcula una sola vez y se reutiliza
WITH VentasPorEmpleado AS (                 -- Paso 1: ventas por empleado y país
    SELECT
        pa.NombrePais,
        e.EmpleadoID,
        e.Nombre + N' ' + e.Apellido AS Empleado,
        SUM(p.Total)                 AS VentasTotales
    FROM dbo.Pedidos    p
    INNER JOIN dbo.Empleados  e  ON p.EmpleadoID = e.EmpleadoID
    INNER JOIN dbo.Sucursales s  ON e.SucursalID = s.SucursalID
    INNER JOIN dbo.Paises     pa ON s.PaisID     = pa.PaisID
    WHERE p.Estado = N'Completado'
    GROUP BY pa.NombrePais, e.EmpleadoID, e.Nombre, e.Apellido
),
ConRanking AS (                             -- Paso 2: ranking dentro de cada país
    SELECT *, RANK() OVER (PARTITION BY NombrePais ORDER BY VentasTotales DESC) AS Ranking
    FROM VentasPorEmpleado
),
PaisesRelevantes AS (                       -- Paso 3: países con más de 10 000 en ventas
    SELECT NombrePais
    FROM VentasPorEmpleado
    GROUP BY NombrePais
    HAVING SUM(VentasTotales) > 10000
)
SELECT cr.NombrePais, cr.Empleado, cr.VentasTotales, cr.Ranking
FROM ConRanking cr
INNER JOIN PaisesRelevantes pr ON pr.NombrePais = cr.NombrePais
WHERE cr.Ranking <= 3
ORDER BY cr.NombrePais, cr.Ranking;

/* P2. Calendario de meses sin huecos (CTE recursiva) -------------------------
   Genera todos los meses del período, incluso los que no tuvieron ventas,
   para que un gráfico de tendencia no "salte" meses vacíos.                  */
WITH Meses AS (
    SELECT CAST('2023-01-01' AS DATE) AS InicioMes      -- ancla
    UNION ALL
    SELECT DATEADD(MONTH, 1, InicioMes)                 -- parte recursiva
    FROM Meses
    WHERE InicioMes < '2024-12-01'
)
SELECT
    m.InicioMes,
    COUNT(p.PedidoID)        AS Pedidos,
    ISNULL(SUM(p.Total), 0)  AS Ventas
FROM Meses m
LEFT JOIN dbo.Pedidos p
       ON p.FechaPedido >= m.InicioMes
      AND p.FechaPedido <  DATEADD(MONTH, 1, m.InicioMes)
      AND p.Estado = N'Completado'
GROUP BY m.InicioMes
ORDER BY m.InicioMes
OPTION (MAXRECURSION 100);   -- límite de seguridad (por defecto 100)
GO
