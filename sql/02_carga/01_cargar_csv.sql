/* =============================================================================
   TiendaLatam | 02_carga/01_cargar_csv.sql
   Carga los 9 CSV de la carpeta data/ con BULK INSERT.

   La ruta de la carpeta data/ llega en la variable SQLCMD RutaCSV, que
   define construir.ps1 (o :setvar en SSMS con el modo SQLCMD activado).
   Termina en barra invertida, por ejemplo: C:\repos\tiendalatam-sqlserver\data\

   Opciones de BULK INSERT usadas:
   - FORMAT = 'CSV' + FIELDQUOTE: respeta comas dentro de comillas (direcciones, descripciones).
   - CODEPAGE = '65001': archivos UTF-8 (tildes y ñ).
   - KEEPIDENTITY: conserva los ID del archivo. Sin esta opción SQL Server genera
     IDs nuevos y DetallePedidos puede terminar apuntando al producto equivocado.
   - CHECK_CONSTRAINTS: valida CHECK y FK durante la carga, así las restricciones
     quedan "confiables" (is_not_trusted = 0) y el optimizador puede usarlas.
   ============================================================================= */

USE TiendaLatam;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;   -- requerido por el índice filtrado de Pedidos
SET NOCOUNT ON;
GO

DECLARE @RutaCSV NVARCHAR(260) = N'$(RutaCSV)';
IF RIGHT(@RutaCSV, 1) <> N'\' SET @RutaCSV += N'\';   -- asegura la barra final

-- Evita duplicar datos si el script se ejecuta dos veces
IF EXISTS (SELECT 1 FROM dbo.Paises)
BEGIN
    RAISERROR(N'Las tablas ya tienen datos. Recrea la base (01_esquema) antes de volver a cargar.', 16, 1);
    RETURN;
END;

DECLARE @Tablas TABLE (Orden INT, Tabla SYSNAME, Archivo NVARCHAR(100));
INSERT INTO @Tablas (Orden, Tabla, Archivo) VALUES
    (1, N'Paises',          N'01_Paises.csv'),
    (2, N'Categorias',      N'02_Categorias.csv'),
    (3, N'TiposCliente',    N'03_TiposCliente.csv'),
    (4, N'Sucursales',      N'04_Sucursales.csv'),
    (5, N'Empleados',       N'05_Empleados.csv'),
    (6, N'Clientes',        N'06_Clientes.csv'),
    (7, N'Productos',       N'07_Productos.csv'),
    (8, N'Pedidos',         N'08_Pedidos.csv'),
    (9, N'DetallePedidos',  N'09_DetallePedidos.csv');   -- orden respeta las FK

DECLARE @Orden INT = 1, @Tabla SYSNAME, @Archivo NVARCHAR(100), @Sql NVARCHAR(MAX), @Opciones NVARCHAR(MAX), @ArchivoSql NVARCHAR(400), @Filas INT;

BEGIN TRY
    BEGIN TRANSACTION;

    WHILE @Orden <= 9
    BEGIN
        SELECT @Tabla = Tabla, @Archivo = Archivo FROM @Tablas WHERE Orden = @Orden;

        -- Ruta entre comillas simples (REPLACE en lugar de QUOTENAME: QUOTENAME devuelve NULL con más de 128 caracteres)
        SET @ArchivoSql = N'''' + REPLACE(@RutaCSV + @Archivo, N'''', N'''''') + N'''';

        SET @Opciones = N'
            WITH (
                FORMAT          = ''CSV'',
                FIELDQUOTE      = ''"'',
                FIRSTROW        = 2,
                FIELDTERMINATOR = '','',
                ROWTERMINATOR   = ''0x0d0a'',
                CODEPAGE        = ''65001'',
                KEEPIDENTITY,
                CHECK_CONSTRAINTS,
                TABLOCK
            );';

        IF @Tabla = N'Productos'
            -- Productos tiene una columna calculada (ValorInventario) que no está en el CSV.
            -- Se carga primero en una tabla temporal y luego se inserta con IDENTITY_INSERT,
            -- indicando las columnas: así la columna calculada no interfiere con el archivo.
            SET @Sql = N'
            CREATE TABLE #Productos (
                ProductoID INT, CodigoProducto NVARCHAR(20), NombreProducto NVARCHAR(200),
                CategoriaID INT, Precio DECIMAL(10,2), Stock INT, Descripcion NVARCHAR(500), Activo BIT);

            BULK INSERT #Productos FROM ' + @ArchivoSql + @Opciones + N'

            SET IDENTITY_INSERT dbo.Productos ON;
            INSERT INTO dbo.Productos
                (ProductoID, CodigoProducto, NombreProducto, CategoriaID, Precio, Stock, Descripcion, Activo)
            SELECT ProductoID, CodigoProducto, NombreProducto, CategoriaID, Precio, Stock, Descripcion, Activo
            FROM #Productos;
            SET @Filas = @@ROWCOUNT;
            SET IDENTITY_INSERT dbo.Productos OFF;';
        ELSE
            SET @Sql = N'BULK INSERT dbo.' + QUOTENAME(@Tabla) + N'
            FROM ' + @ArchivoSql + @Opciones + N'
            SET @Filas = @@ROWCOUNT;';

        EXEC sys.sp_executesql @Sql, N'@Filas INT OUTPUT', @Filas = @Filas OUTPUT;
        PRINT N'Cargado: ' + @Tabla + N' (' + CAST(@Filas AS NVARCHAR(10)) + N' filas)';

        SET @Orden += 1;
    END;

    COMMIT TRANSACTION;
    PRINT N'Carga completa.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    PRINT N'Falló la carga de ' + ISNULL(@Tabla, N'?') + N'. Se revirtió todo.';
    THROW;
END CATCH;
GO
