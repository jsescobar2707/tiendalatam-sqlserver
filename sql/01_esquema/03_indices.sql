/* =============================================================================
   TiendaLatam | 01_esquema/03_indices.sql
   Índices no agrupados sobre claves foráneas y columnas de filtro frecuente.

   Criterio:
   - Toda FK lleva índice: acelera los JOIN y evita bloqueos al borrar en la tabla padre.
   - INCLUDE agrega columnas a la hoja del índice para "cubrir" consultas frecuentes
     (ventas por cliente, por fecha o por estado) sin volver a la tabla (Key Lookup).
   - Índice filtrado sobre pedidos completados: la mayoría de reportes solo mira ese estado.
   ============================================================================= */

USE TiendaLatam;
GO

-- Estructura comercial
CREATE NONCLUSTERED INDEX IX_Sucursales_PaisID      ON dbo.Sucursales (PaisID);
CREATE NONCLUSTERED INDEX IX_Empleados_SucursalID   ON dbo.Empleados (SucursalID);
CREATE NONCLUSTERED INDEX IX_Productos_CategoriaID  ON dbo.Productos (CategoriaID);
GO

-- Clientes
CREATE NONCLUSTERED INDEX IX_Clientes_PaisID         ON dbo.Clientes (PaisID);
CREATE NONCLUSTERED INDEX IX_Clientes_TipoClienteID  ON dbo.Clientes (TipoClienteID);
CREATE NONCLUSTERED INDEX IX_Clientes_FechaRegistro  ON dbo.Clientes (FechaRegistro);
GO

-- Pedidos
CREATE NONCLUSTERED INDEX IX_Pedidos_ClienteID
    ON dbo.Pedidos (ClienteID)   INCLUDE (Total, FechaPedido, Estado);

CREATE NONCLUSTERED INDEX IX_Pedidos_EmpleadoID
    ON dbo.Pedidos (EmpleadoID)  INCLUDE (Total, FechaPedido);

CREATE NONCLUSTERED INDEX IX_Pedidos_SucursalID
    ON dbo.Pedidos (SucursalID);

CREATE NONCLUSTERED INDEX IX_Pedidos_FechaPedido
    ON dbo.Pedidos (FechaPedido) INCLUDE (ClienteID, Total, Estado);

CREATE NONCLUSTERED INDEX IX_Pedidos_Estado
    ON dbo.Pedidos (Estado)      INCLUDE (ClienteID, Total, FechaPedido);

-- Índice filtrado: solo pedidos completados, ordenados por fecha
CREATE NONCLUSTERED INDEX IX_Pedidos_Completados_Fecha
    ON dbo.Pedidos (FechaPedido, Total)
    INCLUDE (ClienteID, SucursalID)
    WHERE Estado = N'Completado';
GO

-- Detalle de pedidos
CREATE NONCLUSTERED INDEX IX_DetallePedidos_PedidoID
    ON dbo.DetallePedidos (PedidoID)   INCLUDE (ProductoID, Cantidad, PrecioUnitario);

CREATE NONCLUSTERED INDEX IX_DetallePedidos_ProductoID
    ON dbo.DetallePedidos (ProductoID) INCLUDE (PedidoID, Cantidad, PrecioUnitario);
GO

PRINT N'Índices creados.';
GO
