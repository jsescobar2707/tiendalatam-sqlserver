/* =============================================================================
   TiendaLatam | 08_administracion/03_diagnostico_rendimiento.sql
   Metadatos (INFORMATION_SCHEMA y vistas de catálogo), DMVs y diagnóstico
   de consultas lentas. Solo lectura.
   ============================================================================= */

USE TiendaLatam;
GO

/* 1. Inventario de la base ---------------------------------------------------- */
SELECT
    DB_NAME()                                                          AS BaseDeDatos,
    (SELECT COUNT(*) FROM sys.tables     WHERE is_ms_shipped = 0)      AS Tablas,
    (SELECT COUNT(*) FROM sys.views      WHERE is_ms_shipped = 0)      AS Vistas,
    (SELECT COUNT(*) FROM sys.procedures WHERE is_ms_shipped = 0)      AS Procedimientos,
    (SELECT COUNT(*) FROM sys.objects    WHERE type IN ('FN','IF','TF')) AS Funciones,
    (SELECT COUNT(*) FROM sys.triggers   WHERE parent_class = 1)       AS Triggers;

-- Filas y espacio por tabla
SELECT
    t.name                                              AS Tabla,
    SUM(CASE WHEN i.index_id IN (0, 1) THEN p.rows END) AS Filas,
    CAST(SUM(a.total_pages) * 8 / 1024.0 AS DECIMAL(10,2)) AS EspacioMB   -- incluye índices
FROM sys.tables t
INNER JOIN sys.indexes          i ON t.object_id = i.object_id
INNER JOIN sys.partitions       p ON i.object_id = p.object_id AND i.index_id = p.index_id
INNER JOIN sys.allocation_units a ON p.partition_id = a.container_id
WHERE t.is_ms_shipped = 0
GROUP BY t.name
ORDER BY Filas DESC;

-- Columnas de una tabla
SELECT COLUMN_NAME, DATA_TYPE, CHARACTER_MAXIMUM_LENGTH, NUMERIC_PRECISION, NUMERIC_SCALE,
       IS_NULLABLE, COLUMN_DEFAULT
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_NAME = N'Pedidos'
ORDER BY ORDINAL_POSITION;

-- Mapa de claves foráneas
SELECT
    fk.name                                                       AS NombreFK,
    OBJECT_NAME(fk.parent_object_id)                              AS TablaHija,
    COL_NAME(fkc.parent_object_id, fkc.parent_column_id)          AS ColumnaHija,
    OBJECT_NAME(fk.referenced_object_id)                          AS TablaPadre,
    COL_NAME(fkc.referenced_object_id, fkc.referenced_column_id)  AS ColumnaPadre,
    fk.is_not_trusted                                             AS NoConfiable
FROM sys.foreign_keys fk
INNER JOIN sys.foreign_key_columns fkc ON fk.object_id = fkc.constraint_object_id
ORDER BY TablaHija, NombreFK;
GO

/* 2. Medir una consulta: STATISTICS IO / TIME ---------------------------------
   - logical reads: páginas leídas del buffer. Alto = falta un índice adecuado.
   - CPU time mayor que elapsed time: la consulta usó paralelismo.
   Activa también "Incluir plan de ejecución real" (Ctrl+M) y busca:
   Table/Index Scan en tablas grandes, Key Lookup, Sort costoso y avisos de
   "Implicit conversion" o "Missing index".
   ----------------------------------------------------------------------------- */
SET STATISTICS IO, TIME ON;

SELECT pa.NombrePais, COUNT(p.PedidoID) AS TotalPedidos, SUM(p.Total) AS VentasTotales
FROM dbo.Pedidos  p
INNER JOIN dbo.Clientes c  ON p.ClienteID = c.ClienteID
INNER JOIN dbo.Paises   pa ON c.PaisID    = pa.PaisID
WHERE p.Estado = N'Completado'
  AND p.FechaPedido >= '2024-01-01' AND p.FechaPedido < '2025-01-01'
GROUP BY pa.NombrePais
ORDER BY VentasTotales DESC;

SET STATISTICS IO, TIME OFF;
GO

-- Función sobre la columna = el índice no se puede usar para buscar (no "sargable")
--   WHERE YEAR(FechaPedido) = 2024                                -- Index Scan
--   WHERE FechaPedido >= '2024-01-01' AND FechaPedido < '2025-01-01'  -- Index Seek

/* 3. Consultas más costosas desde el último reinicio (DMVs) ------------------ */
SELECT TOP (10)
    SUBSTRING(st.text, (qs.statement_start_offset / 2) + 1,
        ((CASE qs.statement_end_offset WHEN -1 THEN DATALENGTH(st.text)
          ELSE qs.statement_end_offset END - qs.statement_start_offset) / 2) + 1) AS Consulta,
    qs.execution_count                                    AS Ejecuciones,
    qs.total_worker_time  / qs.execution_count / 1000     AS PromedioCPU_ms,
    qs.total_logical_reads / qs.execution_count           AS PromedioLecturas,
    qs.total_elapsed_time / qs.execution_count / 1000     AS PromedioDuracion_ms
FROM sys.dm_exec_query_stats qs
CROSS APPLY sys.dm_exec_sql_text(qs.sql_handle) st
WHERE st.dbid = DB_ID()
ORDER BY qs.total_logical_reads DESC;

/* 4. Uso de índices ------------------------------------------------------------
   Índices con muchas actualizaciones y ninguna lectura: candidatos a eliminar
   (cuestan en cada INSERT/UPDATE y no ayudan a ninguna consulta).
   Las estadísticas se reinician cuando se reinicia el servicio.
   ----------------------------------------------------------------------------- */
SELECT
    OBJECT_NAME(i.object_id)      AS Tabla,
    i.name                        AS Indice,
    i.type_desc                   AS Tipo,
    ISNULL(us.user_seeks,   0)    AS Seeks,
    ISNULL(us.user_scans,   0)    AS Scans,
    ISNULL(us.user_lookups, 0)    AS Lookups,
    ISNULL(us.user_updates, 0)    AS Actualizaciones
FROM sys.indexes i
LEFT JOIN sys.dm_db_index_usage_stats us
       ON us.object_id = i.object_id
      AND us.index_id  = i.index_id
      AND us.database_id = DB_ID()
WHERE OBJECTPROPERTY(i.object_id, 'IsUserTable') = 1
  AND i.type_desc = N'NONCLUSTERED'
ORDER BY (ISNULL(us.user_seeks, 0) + ISNULL(us.user_scans, 0) + ISNULL(us.user_lookups, 0)), Actualizaciones DESC;

/* 5. Sesiones activas y esperas ---------------------------------------------- */
SELECT
    s.session_id, s.login_name, s.host_name, s.program_name,
    r.status, r.wait_type, r.wait_time / 1000 AS EsperaSegundos, r.blocking_session_id,
    SUBSTRING(st.text, (r.statement_start_offset / 2) + 1, 200) AS ConsultaActual
FROM sys.dm_exec_sessions s
LEFT JOIN sys.dm_exec_requests r ON s.session_id = r.session_id
OUTER APPLY sys.dm_exec_sql_text(r.sql_handle) st
WHERE s.is_user_process = 1
ORDER BY r.wait_time DESC;

/* 6. Estadísticas ------------------------------------------------------------- */
-- DBCC SHOW_STATISTICS ('dbo.Pedidos', 'IX_Pedidos_FechaPedido');
-- UPDATE STATISTICS dbo.Pedidos WITH FULLSCAN;   -- tras cargas masivas
GO
