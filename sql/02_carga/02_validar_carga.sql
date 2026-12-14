/* =============================================================================
   TiendaLatam | 02_carga/02_validar_carga.sql
   Controles después de la carga: conteos, integridad y calidad de datos.
   Solo lee; no modifica nada.
   ============================================================================= */

USE TiendaLatam;
GO

/* 1. Conteo por tabla (valores esperados según los CSV) ----------------------- */
SELECT t.Tabla, t.Esperado, t.Cargado,
       CASE WHEN t.Esperado = t.Cargado THEN 'OK' ELSE 'REVISAR' END AS Resultado
FROM (
    SELECT 'Paises'         AS Tabla, 12  AS Esperado, (SELECT COUNT(*) FROM dbo.Paises)         AS Cargado UNION ALL
    SELECT 'Categorias',              8,               (SELECT COUNT(*) FROM dbo.Categorias)               UNION ALL
    SELECT 'TiposCliente',            4,               (SELECT COUNT(*) FROM dbo.TiposCliente)             UNION ALL
    SELECT 'Sucursales',              20,              (SELECT COUNT(*) FROM dbo.Sucursales)               UNION ALL
    SELECT 'Empleados',               40,              (SELECT COUNT(*) FROM dbo.Empleados)                UNION ALL
    SELECT 'Clientes',                100,             (SELECT COUNT(*) FROM dbo.Clientes)                 UNION ALL
    SELECT 'Productos',               39,              (SELECT COUNT(*) FROM dbo.Productos)                UNION ALL
    SELECT 'Pedidos',                 200,             (SELECT COUNT(*) FROM dbo.Pedidos)                  UNION ALL
    SELECT 'DetallePedidos',          597,             (SELECT COUNT(*) FROM dbo.DetallePedidos)
) AS t;

/* 2. Los IDs coinciden con el archivo ----------------------------------------
   Control del error de IDs desplazados: si se recarga Productos sin KEEPIDENTITY,
   el producto 1 deja de ser la laptop y los reportes muestran nombres equivocados. */
SELECT ProductoID, CodigoProducto, NombreProducto,
       CASE WHEN CodigoProducto = N'ELEC-001' THEN 'OK' ELSE 'IDs DESPLAZADOS' END AS Resultado
FROM dbo.Productos
WHERE ProductoID = 1;

/* 3. El total de cada pedido cuadra con la suma de su detalle ----------------- */
SELECT COUNT(*) AS PedidosDescuadrados      -- esperado: 0
FROM dbo.Pedidos p
CROSS APPLY (
    SELECT SUM(dp.Cantidad * dp.PrecioUnitario) AS TotalDetalle
    FROM dbo.DetallePedidos dp
    WHERE dp.PedidoID = p.PedidoID
) AS d
WHERE d.TotalDetalle IS NULL OR ABS(p.Total - d.TotalDetalle) > 0.01;

/* 4. Restricciones confiables (cargadas con CHECK_CONSTRAINTS) ---------------- */
SELECT name AS Restriccion, OBJECT_NAME(parent_object_id) AS Tabla, 'NO CONFIABLE' AS Estado
FROM sys.foreign_keys  WHERE is_not_trusted = 1
UNION ALL
SELECT name, OBJECT_NAME(parent_object_id), 'NO CONFIABLE'
FROM sys.check_constraints WHERE is_not_trusted = 1;   -- esperado: sin filas

/* 5. Hallazgos de calidad de datos (datos sintéticos del curso) --------------- */

-- 5a. Pedidos registrados en una sucursal distinta a la del empleado que los atendió
SELECT COUNT(*) AS PedidosConSucursalDistintaAlEmpleado
FROM dbo.Pedidos p
INNER JOIN dbo.Empleados e ON e.EmpleadoID = p.EmpleadoID
WHERE p.SucursalID <> e.SucursalID;

-- 5b. Correos con tildes o ñ (no válidos en la parte local de un email estándar)
SELECT 'Clientes'  AS Tabla, COUNT(*) AS EmailsConTilde
FROM dbo.Clientes  WHERE Email LIKE N'%[áéíóúñ]%' COLLATE Latin1_General_CS_AS
UNION ALL
SELECT 'Empleados', COUNT(*)
FROM dbo.Empleados WHERE Email LIKE N'%[áéíóúñ]%' COLLATE Latin1_General_CS_AS;

-- 5c. Clientes registrados que nunca compraron
SELECT COUNT(*) AS ClientesSinPedidos
FROM dbo.Clientes c
WHERE NOT EXISTS (SELECT 1 FROM dbo.Pedidos p WHERE p.ClienteID = c.ClienteID);

-- 5d. Distribución de estados
SELECT Estado, COUNT(*) AS Pedidos
FROM dbo.Pedidos
GROUP BY Estado
ORDER BY Pedidos DESC;
GO
