/* =============================================================================
   TiendaLatam | analisis/01_joins.sql
   Preguntas de negocio resueltas con INNER, LEFT, FULL OUTER y CROSS JOIN.
   ============================================================================= */

USE TiendaLatam;
GO

/* P1. ¿Cuánto compró cada cliente? (incluye a los que nunca compraron) --------
   Error típico: usar INNER JOIN. Los clientes sin pedidos desaparecen y el
   reporte parece decir "todos los clientes" cuando no es así.
   LEFT JOIN conserva a todos; ISNULL convierte el SUM vacío (NULL) en 0.
   El filtro de estado va en el ON, no en el WHERE: en el WHERE eliminaría
   las filas sin pedidos y el LEFT JOIN se comportaría como un INNER JOIN.   */
SELECT
    c.ClienteID,
    c.Nombre + N' ' + c.Apellido  AS Cliente,
    COUNT(p.PedidoID)             AS CantidadPedidos,
    ISNULL(SUM(p.Total), 0)       AS TotalCompras
FROM dbo.Clientes c
LEFT JOIN dbo.Pedidos p
       ON p.ClienteID = c.ClienteID
      AND p.Estado    = N'Completado'
GROUP BY c.ClienteID, c.Nombre, c.Apellido
ORDER BY TotalCompras DESC;

/* P2. ¿Qué clientes se registraron y nunca compraron? (anti-join) ----------- */
SELECT c.ClienteID, c.Nombre, c.Apellido, c.Email, c.FechaRegistro
FROM dbo.Clientes c
LEFT JOIN dbo.Pedidos p ON p.ClienteID = c.ClienteID
WHERE p.PedidoID IS NULL
ORDER BY c.FechaRegistro DESC;

/* P3. Desempeño de los empleados activos en diciembre de 2024 ---------------
   Se parte de Empleados (LEFT JOIN) para que también aparezcan quienes no
   vendieron. Es equivalente a un RIGHT JOIN con las tablas invertidas, pero
   más fácil de leer: tabla principal a la izquierda.                         */
SELECT
    e.EmpleadoID,
    e.Nombre + N' ' + e.Apellido  AS Empleado,
    e.Cargo,
    COUNT(p.PedidoID)             AS PedidosDiciembre,
    ISNULL(SUM(p.Total), 0)       AS VentasDiciembre
FROM dbo.Empleados e
LEFT JOIN dbo.Pedidos p
       ON p.EmpleadoID   = e.EmpleadoID
      AND p.Estado       = N'Completado'
      AND p.FechaPedido >= '2024-12-01'
      AND p.FechaPedido <  '2025-01-01'
WHERE e.Activo = 1
GROUP BY e.EmpleadoID, e.Nombre, e.Apellido, e.Cargo
ORDER BY VentasDiciembre DESC;

/* P4. ¿Qué países ganamos o perdimos entre 2023 y 2024? (FULL OUTER JOIN) ----
   FULL OUTER JOIN conserva las filas de ambos lados: sirve para comparar dos
   períodos y detectar altas y bajas.                                         */
WITH Ventas2023 AS (
    SELECT pa.CodigoPais, pa.NombrePais, SUM(p.Total) AS Total2023
    FROM dbo.Pedidos  p
    INNER JOIN dbo.Clientes c  ON p.ClienteID = c.ClienteID
    INNER JOIN dbo.Paises   pa ON c.PaisID    = pa.PaisID
    WHERE p.Estado = N'Completado'
      AND p.FechaPedido >= '2023-01-01' AND p.FechaPedido < '2024-01-01'
    GROUP BY pa.CodigoPais, pa.NombrePais
),
Ventas2024 AS (
    SELECT pa.CodigoPais, pa.NombrePais, SUM(p.Total) AS Total2024
    FROM dbo.Pedidos  p
    INNER JOIN dbo.Clientes c  ON p.ClienteID = c.ClienteID
    INNER JOIN dbo.Paises   pa ON c.PaisID    = pa.PaisID
    WHERE p.Estado = N'Completado'
      AND p.FechaPedido >= '2024-01-01' AND p.FechaPedido < '2025-01-01'
    GROUP BY pa.CodigoPais, pa.NombrePais
)
SELECT
    COALESCE(v23.CodigoPais, v24.CodigoPais) AS CodigoPais,
    COALESCE(v23.NombrePais, v24.NombrePais) AS NombrePais,
    ISNULL(v23.Total2023, 0)                 AS Total2023,
    ISNULL(v24.Total2024, 0)                 AS Total2024,
    CASE
        WHEN v23.CodigoPais IS NULL THEN N'Nuevo en 2024'
        WHEN v24.CodigoPais IS NULL THEN N'Sin ventas en 2024'
        ELSE N'Activo en ambos años'
    END AS Situacion
FROM Ventas2023 v23
FULL OUTER JOIN Ventas2024 v24 ON v23.CodigoPais = v24.CodigoPais
ORDER BY Situacion, CodigoPais;

/* P5. ¿Qué combinaciones país-categoría nunca vendieron? (CROSS JOIN) --------
   CROSS JOIN arma todas las combinaciones posibles (12 países x 8 categorías
   = 96 filas); luego se buscan las que no tienen ventas.
   Calcula el tamaño antes de usar CROSS JOIN con tablas grandes.             */
SELECT
    pa.NombrePais,
    cat.NombreCategoria
FROM dbo.Paises pa
CROSS JOIN dbo.Categorias cat
WHERE NOT EXISTS (
    SELECT 1
    FROM dbo.Pedidos        p
    INNER JOIN dbo.Clientes       c  ON p.ClienteID   = c.ClienteID
    INNER JOIN dbo.DetallePedidos dp ON dp.PedidoID   = p.PedidoID
    INNER JOIN dbo.Productos      pr ON pr.ProductoID = dp.ProductoID
    WHERE c.PaisID       = pa.PaisID
      AND pr.CategoriaID = cat.CategoriaID
      AND p.Estado       = N'Completado'
)
ORDER BY pa.NombrePais, cat.NombreCategoria;
GO
