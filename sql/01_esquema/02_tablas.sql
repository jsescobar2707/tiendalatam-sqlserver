/* =============================================================================
   TiendaLatam | 01_esquema/02_tablas.sql
   Tablas del modelo transaccional y tablas de soporte (cierres y auditoría).

   Modelo: una tienda con sucursales en 12 países de Latinoamérica.
     Paises ─┬─ Sucursales ── Empleados
             └─ Clientes ── TiposCliente
     Pedidos (Cliente, Sucursal, Empleado) ── DetallePedidos ── Productos ── Categorias
   ============================================================================= */

USE TiendaLatam;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* -----------------------------------------------------------------------------
   Catálogos
   ----------------------------------------------------------------------------- */
CREATE TABLE dbo.Paises (
    PaisID       INT            NOT NULL IDENTITY(1,1),
    CodigoPais   NVARCHAR(2)    NOT NULL,          -- ISO 3166-1 alfa-2
    NombrePais   NVARCHAR(100)  NOT NULL,
    Continente   NVARCHAR(50)   NULL,

    CONSTRAINT PK_Paises        PRIMARY KEY (PaisID),
    CONSTRAINT UQ_Paises_Codigo UNIQUE (CodigoPais)
);
GO

CREATE TABLE dbo.Categorias (
    CategoriaID      INT            NOT NULL IDENTITY(1,1),
    NombreCategoria  NVARCHAR(100)  NOT NULL,
    Descripcion      NVARCHAR(500)  NULL,

    CONSTRAINT PK_Categorias PRIMARY KEY (CategoriaID)
);
GO

CREATE TABLE dbo.TiposCliente (
    TipoClienteID  INT            NOT NULL IDENTITY(1,1),
    NombreTipo     NVARCHAR(50)   NOT NULL,
    Descripcion    NVARCHAR(500)  NULL,

    CONSTRAINT PK_TiposCliente PRIMARY KEY (TipoClienteID)
);
GO

/* -----------------------------------------------------------------------------
   Estructura comercial
   ----------------------------------------------------------------------------- */
CREATE TABLE dbo.Sucursales (
    SucursalID         INT            NOT NULL IDENTITY(1,1),
    NombreSucursal     NVARCHAR(150)  NOT NULL,
    Ciudad             NVARCHAR(100)  NULL,
    PaisID             INT            NOT NULL,
    DireccionCompleta  NVARCHAR(300)  NULL,
    Activo             BIT            NOT NULL CONSTRAINT DF_Sucursales_Activo DEFAULT (1),

    CONSTRAINT PK_Sucursales        PRIMARY KEY (SucursalID),
    CONSTRAINT FK_Sucursales_Paises FOREIGN KEY (PaisID) REFERENCES dbo.Paises (PaisID)
);
GO

CREATE TABLE dbo.Empleados (
    EmpleadoID    INT            NOT NULL IDENTITY(1,1),
    Nombre        NVARCHAR(100)  NOT NULL,
    Apellido      NVARCHAR(100)  NOT NULL,
    Email         NVARCHAR(200)  NULL,
    SucursalID    INT            NOT NULL,
    FechaIngreso  DATE           NULL,
    Cargo         NVARCHAR(100)  NULL,
    Activo        BIT            NOT NULL CONSTRAINT DF_Empleados_Activo DEFAULT (1),

    CONSTRAINT PK_Empleados            PRIMARY KEY (EmpleadoID),
    CONSTRAINT FK_Empleados_Sucursales FOREIGN KEY (SucursalID) REFERENCES dbo.Sucursales (SucursalID)
);
GO

CREATE TABLE dbo.Clientes (
    ClienteID      INT            NOT NULL IDENTITY(1,1),
    Nombre         NVARCHAR(100)  NOT NULL,
    Apellido       NVARCHAR(100)  NOT NULL,
    Email          NVARCHAR(200)  NULL,
    Telefono       NVARCHAR(30)   NULL,
    PaisID         INT            NOT NULL,
    Ciudad         NVARCHAR(100)  NULL,
    TipoClienteID  INT            NOT NULL CONSTRAINT DF_Clientes_TipoCliente   DEFAULT (1),
    FechaRegistro  DATE           NOT NULL CONSTRAINT DF_Clientes_FechaRegistro DEFAULT (CAST(GETDATE() AS DATE)),
    Activo         BIT            NOT NULL CONSTRAINT DF_Clientes_Activo        DEFAULT (1),

    CONSTRAINT PK_Clientes              PRIMARY KEY (ClienteID),
    CONSTRAINT FK_Clientes_Paises       FOREIGN KEY (PaisID)        REFERENCES dbo.Paises (PaisID),
    CONSTRAINT FK_Clientes_TiposCliente FOREIGN KEY (TipoClienteID) REFERENCES dbo.TiposCliente (TipoClienteID)
);
GO

CREATE TABLE dbo.Productos (
    ProductoID       INT             NOT NULL IDENTITY(1,1),
    CodigoProducto   NVARCHAR(20)    NOT NULL,
    NombreProducto   NVARCHAR(200)   NOT NULL,
    CategoriaID      INT             NOT NULL,
    Precio           DECIMAL(10,2)   NOT NULL,
    Stock            INT             NOT NULL CONSTRAINT DF_Productos_Stock  DEFAULT (0),
    Descripcion      NVARCHAR(500)   NULL,
    Activo           BIT             NOT NULL CONSTRAINT DF_Productos_Activo DEFAULT (1),

    -- Columna calculada persistida: se guarda en disco y se puede indexar
    ValorInventario  AS (CASE WHEN Stock = 0 THEN NULL
                              ELSE CAST(Precio * Stock AS DECIMAL(12,2)) END) PERSISTED,

    CONSTRAINT PK_Productos            PRIMARY KEY (ProductoID),
    CONSTRAINT UQ_Productos_Codigo     UNIQUE (CodigoProducto),
    CONSTRAINT FK_Productos_Categorias FOREIGN KEY (CategoriaID) REFERENCES dbo.Categorias (CategoriaID),
    CONSTRAINT CK_Productos_Precio     CHECK (Precio >= 0),
    CONSTRAINT CK_Productos_Stock      CHECK (Stock >= 0)
);
GO

/* -----------------------------------------------------------------------------
   Ventas
   ----------------------------------------------------------------------------- */
CREATE TABLE dbo.Pedidos (
    PedidoID     INT             NOT NULL IDENTITY(1,1),
    ClienteID    INT             NOT NULL,
    SucursalID   INT             NOT NULL,
    EmpleadoID   INT             NOT NULL,
    FechaPedido  DATETIME        NOT NULL CONSTRAINT DF_Pedidos_Fecha  DEFAULT (GETDATE()),
    Estado       NVARCHAR(20)    NOT NULL CONSTRAINT DF_Pedidos_Estado DEFAULT (N'Pendiente'),
    Total        DECIMAL(12,2)   NOT NULL CONSTRAINT DF_Pedidos_Total  DEFAULT (0),
    Notas        NVARCHAR(500)   NULL,

    CONSTRAINT PK_Pedidos            PRIMARY KEY (PedidoID),
    CONSTRAINT FK_Pedidos_Clientes   FOREIGN KEY (ClienteID)  REFERENCES dbo.Clientes (ClienteID),
    CONSTRAINT FK_Pedidos_Sucursales FOREIGN KEY (SucursalID) REFERENCES dbo.Sucursales (SucursalID),
    CONSTRAINT FK_Pedidos_Empleados  FOREIGN KEY (EmpleadoID) REFERENCES dbo.Empleados (EmpleadoID),
    -- 'Enviado' existe en los datos de origen, por eso forma parte del dominio
    CONSTRAINT CK_Pedidos_Estado     CHECK (Estado IN (N'Pendiente', N'En proceso', N'Enviado', N'Completado', N'Cancelado')),
    CONSTRAINT CK_Pedidos_Total      CHECK (Total >= 0)
);
GO

CREATE TABLE dbo.DetallePedidos (
    DetalleID       INT            NOT NULL IDENTITY(1,1),
    PedidoID        INT            NOT NULL,
    ProductoID      INT            NOT NULL,
    Cantidad        INT            NOT NULL CONSTRAINT DF_DetallePedidos_Cantidad DEFAULT (1),
    PrecioUnitario  DECIMAL(10,2)  NOT NULL,   -- precio de venta real (puede incluir descuento)

    CONSTRAINT PK_DetallePedidos           PRIMARY KEY (DetalleID),
    CONSTRAINT FK_DetallePedidos_Pedidos   FOREIGN KEY (PedidoID)   REFERENCES dbo.Pedidos (PedidoID),
    CONSTRAINT FK_DetallePedidos_Productos FOREIGN KEY (ProductoID) REFERENCES dbo.Productos (ProductoID),
    CONSTRAINT CK_DetallePedidos_Cantidad  CHECK (Cantidad > 0),
    CONSTRAINT CK_DetallePedidos_Precio    CHECK (PrecioUnitario >= 0)
);
GO

/* -----------------------------------------------------------------------------
   Soporte: cierre mensual (usadas por SP_CierreDeMes)
   ----------------------------------------------------------------------------- */
CREATE TABLE dbo.ResumenMensual (
    ResumenID       INT            NOT NULL IDENTITY(1,1),
    CodigoPais      NVARCHAR(2)    NOT NULL,
    Anio            INT            NOT NULL,
    Mes             INT            NOT NULL,
    TotalPedidos    INT            NOT NULL,
    VentasTotales   DECIMAL(18,2)  NOT NULL,
    TicketPromedio  DECIMAL(10,2)  NOT NULL,
    FechaCierre     DATETIME       NOT NULL CONSTRAINT DF_ResumenMensual_FechaCierre DEFAULT (GETDATE()),

    CONSTRAINT PK_ResumenMensual PRIMARY KEY (ResumenID),
    CONSTRAINT UQ_ResumenMensual UNIQUE (CodigoPais, Anio, Mes),   -- un cierre por país y mes
    CONSTRAINT CK_ResumenMensual_Mes CHECK (Mes BETWEEN 1 AND 12)
);
GO

CREATE TABLE dbo.LogCierres (
    LogID               INT            NOT NULL IDENTITY(1,1),
    CodigoPais          NVARCHAR(3)    NOT NULL,   -- 3 caracteres para admitir 'ALL' (cierre de todos los países)
    Anio                INT            NOT NULL,
    Mes                 INT            NOT NULL,
    Estado              NVARCHAR(20)   NOT NULL,   -- SUCCESS | ALREADY_CLOSED | ERROR
    VentasConsolidadas  DECIMAL(18,2)  NULL,
    Mensaje             NVARCHAR(500)  NULL,
    Usuario             NVARCHAR(100)  NOT NULL CONSTRAINT DF_LogCierres_Usuario   DEFAULT (SUSER_SNAME()),
    FechaHora           DATETIME       NOT NULL CONSTRAINT DF_LogCierres_FechaHora DEFAULT (GETDATE()),

    CONSTRAINT PK_LogCierres PRIMARY KEY (LogID)
);
GO

/* -----------------------------------------------------------------------------
   Soporte: auditoría (alimentadas por los triggers de 06_triggers)
   ----------------------------------------------------------------------------- */
CREATE TABLE dbo.AuditoriaPedidos (
    AuditoriaID    INT            NOT NULL IDENTITY(1,1),
    PedidoID       INT            NOT NULL,
    Accion         NVARCHAR(10)   NOT NULL,   -- INSERT | UPDATE | DELETE
    EstadoAntes    NVARCHAR(20)   NULL,
    EstadoDespues  NVARCHAR(20)   NULL,
    TotalAntes     DECIMAL(12,2)  NULL,
    TotalDespues   DECIMAL(12,2)  NULL,
    Usuario        NVARCHAR(100)  NOT NULL CONSTRAINT DF_AuditoriaPedidos_Usuario   DEFAULT (SUSER_SNAME()),
    FechaHora      DATETIME       NOT NULL CONSTRAINT DF_AuditoriaPedidos_FechaHora DEFAULT (GETDATE()),

    CONSTRAINT PK_AuditoriaPedidos PRIMARY KEY (AuditoriaID)
);
GO

CREATE TABLE dbo.AuditoriaClientes (
    AuditoriaID    INT            NOT NULL IDENTITY(1,1),
    ClienteID      INT            NOT NULL,
    Accion         NVARCHAR(10)   NOT NULL,   -- UPDATE | DELETE
    NombreAntes    NVARCHAR(100)  NULL,
    NombreDespues  NVARCHAR(100)  NULL,
    ActivoAntes    BIT            NULL,
    ActivoDespues  BIT            NULL,
    Usuario        NVARCHAR(100)  NOT NULL CONSTRAINT DF_AuditoriaClientes_Usuario   DEFAULT (SUSER_SNAME()),
    FechaHora      DATETIME       NOT NULL CONSTRAINT DF_AuditoriaClientes_FechaHora DEFAULT (GETDATE()),

    CONSTRAINT PK_AuditoriaClientes PRIMARY KEY (AuditoriaID)
);
GO

PRINT N'Tablas creadas.';
GO
