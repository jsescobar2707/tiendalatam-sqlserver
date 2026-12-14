<#
.SYNOPSIS
    Construye la base TiendaLatam desde cero: esquema, carga, validación y objetos.

.EXAMPLE
    .\construir.ps1                                  # crea la base (se detiene si ya existe)
    .\construir.ps1 -Reconstruir                     # borra la base existente y la vuelve a crear
    .\construir.ps1 -Servidor "localhost\SQLEXPRESS" # otra instancia

    Si PowerShell bloquea el script:
    powershell -ExecutionPolicy Bypass -File .\construir.ps1 -Reconstruir
#>
param(
    [string]$Servidor = "localhost\SQLEXPRESS",
    [switch]$Reconstruir
)

$ErrorActionPreference = "Stop"

$repo    = $PSScriptRoot
$rutaCsv = Join-Path $repo "data\"
$script  = Join-Path $repo "sql\00_ejecutar_todo.sql"

if (-not (Get-Command sqlcmd -ErrorAction SilentlyContinue)) {
    Write-Error "No se encontró sqlcmd. Instálalo con: winget install sqlcmd"
}

# Opciones comunes de sqlcmd:
#  -E autenticación de Windows   -C confiar en el certificado del servidor local
#  -b salir con error si falla   -I QUOTED_IDENTIFIER ON (índice filtrado y vista indexada)
#  -f 65001 leer los .sql como UTF-8 (tildes y ñ)
#  -d master conectarse siempre a master: si la base predeterminada del login
#            fuera TiendaLatam y no existiera, el inicio de sesión fallaría
$comunes = @("-S", $Servidor, "-E", "-C", "-b", "-I", "-f", "65001", "-d", "master")

if ($Reconstruir) {
    Write-Host "Eliminando la base TiendaLatam existente..." -ForegroundColor Yellow
    & sqlcmd @comunes -Q "IF DB_ID(N'TiendaLatam') IS NOT NULL BEGIN ALTER DATABASE TiendaLatam SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE TiendaLatam; END"
    if ($LASTEXITCODE -ne 0) { throw "No se pudo eliminar la base existente." }
}

# Script temporal de lanzamiento:
# - RutaCSV se define con :setvar (la usa 01_cargar_csv.sql dentro del T-SQL).
# - Las líneas :r de 00_ejecutar_todo.sql se copian con la ruta completa ya
#   escrita, porque algunas versiones de sqlcmd no reemplazan variables en :r.
$rutaCsvSinBarra = $rutaCsv.TrimEnd("\")
$lanzador = Join-Path $env:TEMP "tiendalatam_construir.sql"

$lineas = @(
    ":setvar RutaCSV ""$rutaCsvSinBarra"""
    ":on error exit"
)
foreach ($linea in Get-Content -Path $script -Encoding UTF8) {
    if ($linea -match '^:r\s+"?\$\(RutaRepo\)(.+?)"?\s*$') {
        $lineas += ":r ""$repo$($Matches[1])"""
    }
}
if ($lineas.Count -le 2) { throw "No se encontraron líneas :r en $script." }
$lineas | Set-Content -Path $lanzador -Encoding ASCII

Write-Host "Construyendo TiendaLatam en $Servidor..." -ForegroundColor Cyan
& sqlcmd @comunes -i $lanzador
$codigo = $LASTEXITCODE
Remove-Item $lanzador -ErrorAction SilentlyContinue

if ($codigo -ne 0) {
    throw "La construcción falló. Revisa el mensaje de error de arriba."
}
Write-Host "TiendaLatam construida correctamente." -ForegroundColor Green
