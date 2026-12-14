# TiendaLatam: base de datos de ventas en SQL Server

Base de datos relacional de una tienda minorista con **20 sucursales en 12 países de Latinoamérica**. Incluye el modelo transaccional completo, una carga de datos reproducible desde CSV, lógica de negocio en T-SQL (procedimientos, funciones, triggers y vistas), seguridad por roles y guías de administración (backup/restore, aislamiento y diagnóstico de rendimiento).

![SQL Server](https://img.shields.io/badge/SQL%20Server-2022%2B-CC2927?logo=microsoftsqlserver&logoColor=white)
![T-SQL](https://img.shields.io/badge/T--SQL-procedimientos%20%7C%20triggers%20%7C%20window%20functions-blue)

> Proyecto práctico desarrollado durante un curso de gestión de bases de datos. Sobre los ejercicios del curso, consolidé cada objeto en su versión final, hice la carga reproducible, corregí errores de lógica y de integridad que encontré en el camino y documenté todo el proyecto.

---

## Qué demuestra este proyecto

| Área | Implementación |
|---|---|
| **Modelado** | 13 tablas normalizadas con PK, FK, `UNIQUE`, `CHECK` y `DEFAULT` con nombre. Columna calculada `PERSISTED` (`ValorInventario`). |
| **Carga de datos** | `BULK INSERT` dinámico de 9 CSV UTF-8 en una sola transacción, con `KEEPIDENTITY` y `CHECK_CONSTRAINTS` para que las restricciones queden confiables. |
| **Calidad de datos** | Script de validación: conteos, cuadre del total de cada pedido contra su detalle, restricciones no confiables y hallazgos de calidad. |
| **Procedimientos** | `SP_CierreDeMes`: cierre mensual atómico con `TRY/CATCH`, `XACT_ABORT`, errores de negocio con `THROW`, idempotencia y log que sobrevive al `ROLLBACK`. `SP_ConsultarVentasPorPais`: reporte con parámetros opcionales y `OUTPUT`. |
| **Funciones** | Escalar, *inline* TVF y multi-sentencia, y uso con `CROSS APPLY`. |
| **Vistas** | Vistas de reporte y una **vista indexada** (`SCHEMABINDING` + índice clustered único). |
| **Triggers** | Auditoría `AFTER INSERT/UPDATE/DELETE` basada en conjuntos (`inserted`/`deleted`) y un `INSTEAD OF` que protege una vista. |
| **Rendimiento** | Índices de cobertura (`INCLUDE`), índice filtrado, consultas *sargables*, paginación *keyset*, `STATISTICS IO/TIME` y DMVs. |
| **Seguridad** | Rol con mínimo privilegio, `GRANT`/`DENY`, `EXECUTE AS` y *ownership chaining*. |
| **Administración** | Backup FULL + DIFERENCIAL + LOG, restauración en secuencia, niveles de aislamiento y RCSI. |
| **Análisis** | JOINs (incluidos anti-join, `FULL OUTER` y `CROSS`), subconsultas, CTE (también recursiva) y funciones de ventana (`RANK`, `LAG`, acumulados, promedio móvil). |

---

## Modelo de datos

```mermaid
erDiagram
    Paises ||--o{ Sucursales : tiene
    Paises ||--o{ Clientes : tiene
    TiposCliente ||--o{ Clientes : clasifica
    Sucursales ||--o{ Empleados : emplea
    Categorias ||--o{ Productos : agrupa
    Clientes ||--o{ Pedidos : realiza
    Sucursales ||--o{ Pedidos : registra
    Empleados ||--o{ Pedidos : atiende
    Pedidos ||--|{ DetallePedidos : contiene
    Productos ||--o{ DetallePedidos : aparece_en

    Paises {
        int PaisID PK
        nvarchar CodigoPais UK
        nvarchar NombrePais
    }
    Clientes {
        int ClienteID PK
        int PaisID FK
        int TipoClienteID FK
        date FechaRegistro
    }
    Pedidos {
        int PedidoID PK
        int ClienteID FK
        int SucursalID FK
        int EmpleadoID FK
        datetime FechaPedido
        nvarchar Estado
        decimal Total
    }
    DetallePedidos {
        int DetalleID PK
        int PedidoID FK
        int ProductoID FK
        int Cantidad
        decimal PrecioUnitario
    }
    Productos {
        int ProductoID PK
        nvarchar CodigoProducto UK
        int CategoriaID FK
        decimal Precio
        int Stock
    }
```

**Tablas de soporte:** `ResumenMensual` y `LogCierres` (las usa `SP_CierreDeMes`), y `AuditoriaPedidos` y `AuditoriaClientes` (las alimentan los triggers).

**Volumen:** 12 países · 20 sucursales · 40 empleados · 100 clientes · 39 productos en 8 categorías · 200 pedidos (ene-2023 a dic-2024) · 597 líneas de detalle.

---

## Estructura del repositorio

```
tiendalatam-sqlserver/
├── construir.ps1                  # construye la base con un solo comando
├── data/                          # 9 CSV (UTF-8) para recrear la base
├── sql/
│   ├── 00_ejecutar_todo.sql       # orden de ejecución (lo usa construir.ps1)
│   ├── 01_esquema/                # base de datos, tablas, índices
│   ├── 02_carga/                  # BULK INSERT + validación y calidad de datos
│   ├── 03_vistas/
│   ├── 04_funciones/
│   ├── 05_procedimientos/         # SP_ConsultarVentasPorPais, SP_CierreDeMes
│   ├── 06_triggers/
│   ├── 07_seguridad/              # guía: login, rol y permisos
│   └── 08_administracion/         # guía: backup/restore, transacciones, rendimiento
└── analisis/                      # consultas de negocio
    ├── 01_joins.sql
    ├── 02_subconsultas.sql
    ├── 03_ctes.sql
    ├── 04_window_functions.sql
    └── 05_paginacion.sql
```

---

## Cómo ejecutarlo

**Requisitos:** SQL Server 2017 o superior (sirve la edición Express) y [sqlcmd](https://learn.microsoft.com/es-es/sql/tools/sqlcmd/sqlcmd-utility) (`winget install sqlcmd`).

Desde la raíz del repositorio, en PowerShell:

```powershell
.\construir.ps1                 # crea la base (se detiene si ya existe)
.\construir.ps1 -Reconstruir    # borra la base existente y la recrea
```

El script toma las rutas del propio repositorio y ejecuta `sql/00_ejecutar_todo.sql`, que a su vez crea el esquema, carga los CSV, valida la carga y crea vistas, funciones, procedimientos y triggers. En los resultados de la validación, todos los conteos deben decir `OK` y no debe haber pedidos descuadrados.

<details>
<summary>Alternativa: SSMS</summary>

Abre `sql/00_ejecutar_todo.sql`, activa **Consulta > Modo SQLCMD**, descomenta las líneas `:setvar` con las rutas de tu equipo y ejecuta (F5).
</details>

Para probar los procedimientos:

```sql
EXEC dbo.SP_ConsultarVentasPorPais @FechaInicio = '2024-01-01', @FechaFin = '2024-12-31';

DECLARE @Res NVARCHAR(20);
EXEC dbo.SP_CierreDeMes @Anio = 2024, @Mes = 12, @Resultado = @Res OUTPUT;  -- SUCCESS
EXEC dbo.SP_CierreDeMes @Anio = 2024, @Mes = 12, @Resultado = @Res OUTPUT;  -- ALREADY_CLOSED
SELECT * FROM dbo.LogCierres ORDER BY FechaHora DESC;
```

---

## Resultados del análisis

Calculados sobre los 124 pedidos con estado `Completado` (las ventas canceladas, enviadas o en proceso no cuentan como ingreso).

| Indicador | Valor |
|---|---|
| Ventas totales (2023-2024) | **227 868.02** |
| Pedidos completados | 124 |
| Ticket promedio | 1 837.65 |
| Ventas 2023 → 2024 | 110 297.30 → 117 570.72 (**+6.6 %**) |

**Ventas por país del cliente:** cuatro países (Paraguay, Venezuela, Argentina y Chile) concentran el **55 %** de las ventas. Argentina tiene pocos pedidos (9), pero el ticket promedio más alto (3 493.51).

| País | Pedidos | Ventas | % del total |
|---|---:|---:|---:|
| Paraguay | 19 | 34 483.80 | 15.13 % |
| Venezuela | 14 | 32 227.43 | 14.14 % |
| Argentina | 9 | 31 441.60 | 13.80 % |
| Chile | 10 | 27 380.91 | 12.02 % |
| México | 10 | 17 769.28 | 7.80 % |

**Por categoría:** Electrónica genera el **60 %** de los ingresos. La Laptop HP ProBook 450 sola suma 60 975.47 (27 % del total).

Consultas: `analisis/04_window_functions.sql` (P4) y `analisis/02_subconsultas.sql` (P6).

---

## Hallazgos y correcciones

**Errores corregidos respecto de los ejercicios originales**

- **IDs de productos desplazados.** Después de borrar y recargar `Productos`, los IDs dejaron de coincidir con los de `DetallePedidos`: sin `KEEPIDENTITY`, `BULK INSERT` ignora los ID del archivo y genera otros. Las ventas quedaban asignadas al producto equivocado: el reporte mostraba un *Teclado Logitech* de 149.99 como el producto más vendido, cuando en realidad era la *Laptop HP* de 2 299.99. La carga ahora usa `KEEPIDENTITY` y la validación comprueba que el producto 1 sea `ELEC-001`.
- **Estado `Enviado` fuera del dominio.** Los datos tienen 30 pedidos `Enviado`, pero el `CHECK` no lo admitía. La carga original pasaba porque `BULK INSERT` omite las restricciones por defecto y las deja marcadas como no confiables. Se agregó `Enviado` al dominio y la carga valida las restricciones.
- **Fechas fuera de rango.** El filtro `<= DATEADD(DAY, 1, @FechaFin)` incluía los pedidos de las 00:00 del día siguiente. Se reemplazó por `< DATEADD(DAY, 1, @FechaFin)`.
- **Log de cierres que fallaba.** `LogCierres.CodigoPais` era `NVARCHAR(2)` y el cierre de todos los países registra `'ALL'`, así que el `INSERT` del log fallaba por truncamiento. Se amplió a `NVARCHAR(3)`.
- **`@@ROWCOUNT` leído en el lugar equivocado.** Ahora se guarda en una variable justo después del `INSERT` del cierre. También se completa `VentasConsolidadas` y se agrega el resultado `NO_DATA`.
- **`VW_ProductosTop`** sumaba pedidos cancelados y dependía de un `ORDER BY` dentro de la vista, cuyo orden SQL Server no garantiza. Ahora filtra los pedidos completados y expone una columna `Ranking`.
- **Consulta de combinaciones país-categoría sin ventas.** El `LEFT JOIN` contaba líneas de detalle de cualquier categoría. Se reescribió con `CROSS JOIN` + `NOT EXISTS`.
- **Contraseña en texto plano** en el script de seguridad: se reemplazó por un parámetro que el script exige cambiar antes de ejecutarse.

**Calidad de los datos de origen** (sintéticos, documentados y sin modificar)

- 190 de 200 pedidos están registrados en una sucursal distinta a la del empleado que los atendió.
- 85 correos (59 de clientes y 26 de empleados) contienen tildes, lo que no es válido en un email estándar.
- 12 clientes se registraron y nunca compraron (`VW_ClientesSinPedido`).

---

## Autor

**Jordan Escobar**, analista de datos / BI
[GitHub](https://github.com/jsescobar2707) · [Portafolio](https://jsescobar2707.github.io)
