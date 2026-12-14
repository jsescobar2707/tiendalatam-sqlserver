/* =============================================================================
   TiendaLatam | sql/00_ejecutar_todo.sql
   Construye la base completa en orden: esquema, carga, validación, vistas,
   funciones, procedimientos y triggers.

   Forma recomendada: desde la raíz del repo, en una terminal de PowerShell
       .\construir.ps1              (o .\construir.ps1 -Reconstruir para borrar y recrear)
   El script calcula las rutas y llama a sqlcmd con las variables RutaRepo y RutaCSV.

   En SSMS: menú Consulta > Modo SQLCMD, descomenta las dos líneas :setvar
   de abajo con tus rutas y ejecuta (F5).

   No incluye 07_seguridad ni 08_administracion: son guías que se ejecutan
   a mano (crean un login con contraseña y hacen backups/restauraciones).
   ============================================================================= */

-- :setvar RutaRepo "C:\ruta\a\tiendalatam-sqlserver"
-- :setvar RutaCSV  "C:\ruta\a\tiendalatam-sqlserver\data\"
:on error exit

PRINT N'== 1. Esquema ==';
:r "$(RutaRepo)\sql\01_esquema\01_crear_base_datos.sql"
:r "$(RutaRepo)\sql\01_esquema\02_tablas.sql"
:r "$(RutaRepo)\sql\01_esquema\03_indices.sql"

PRINT N'== 2. Carga y validación ==';
:r "$(RutaRepo)\sql\02_carga\01_cargar_csv.sql"
:r "$(RutaRepo)\sql\02_carga\02_validar_carga.sql"

PRINT N'== 3. Objetos programables ==';
:r "$(RutaRepo)\sql\03_vistas\01_vistas.sql"
:r "$(RutaRepo)\sql\04_funciones\01_funciones.sql"
:r "$(RutaRepo)\sql\05_procedimientos\01_sp_consultar_ventas_por_pais.sql"
:r "$(RutaRepo)\sql\05_procedimientos\02_sp_cierre_de_mes.sql"
:r "$(RutaRepo)\sql\06_triggers\01_triggers.sql"

PRINT N'== TiendaLatam lista ==';
GO
