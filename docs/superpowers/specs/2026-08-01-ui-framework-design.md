# Diseño: Framework UI (modules/UI.psm1)

Fecha: 2026-08-01
Estado: propuesto, pendiente aprobación

## Contexto

Media Downloader es un front-end PowerShell portable para yt-dlp que debe sentirse
como aplicación de escritorio (IDM/JDownloader/Rufus), no como script. El proyecto
ya tiene un `UI.psm1` mínimo (Show-Header, Show-Menu, Show-SystemStatus) usando
`Write-Host` plano sin ANSI real. Este spec cubre la reconstrucción completa de ese
módulo como la única capa autorizada para tocar la terminal — el resto de la app
(business logic, integración yt-dlp) nunca debe imprimir ANSI directamente.

## Objetivo

Framework UI completo y reusable, con:
- Color 24-bit ANSI real (no solo los 16 colores de `-ForegroundColor`)
- Bordes Unicode redondeados
- Cursor positioning real para redraw parcial (sin `Clear-Host` entre actualizaciones de progreso)
- Spinners animados, progress bars con gradiente
- Menús navegables con flechas
- Diálogos modales (confirmación, mensaje)

Target de consola: Windows Terminal + conhost moderno (Win10 1909+ / Win11).
Se activa VT100 vía P/Invoke al arranque; si falla, degrada a colores ANSI de
16 colores sin cursor positioning (la app sigue funcional, solo menos pulida).

## Fuera de alcance

- Lógica de negocio de ningún módulo (Download, Analyze, Queue, etc.) — este spec
  es solo el framework UI, no las pantallas que lo consumirán.
- Soporte para consolas sin ANSI en absoluto (Windows 7 conhost legacy) — no se
  intenta más que el fallback de 16 colores.

## Arquitectura

### Activación VT100

Nueva función `Enable-VirtualTerminal` (vive en `UI.psm1`, se llama una vez desde
`main.ps1` al arranque, antes de `Show-Header`). Usa P/Invoke a `kernel32.dll`
(`GetStdHandle`, `GetConsoleMode`, `SetConsoleMode`) para activar
`ENABLE_VIRTUAL_TERMINAL_PROCESSING` en el handle de salida estándar. Devuelve
`$true`/`$false`. El resultado se guarda en una variable module-scope
`$Script:AnsiEnabled` que las demás funciones consultan para decidir si emiten
secuencias de escape 24-bit o caen a `-ForegroundColor`.

### Paleta de colores

Hashtable module-scope `$Script:Theme` con claves semánticas (`Accent`,
`Success`, `Error`, `Warning`, `Muted`, `Border`, `Text`) mapeadas a códigos ANSI
24-bit (`` `e[38;2;R;G;Bm` ``). Ninguna función de UI ni módulo externo debe
hardcodear un código de color; todas leen de `$Script:Theme` a través de un
helper interno `Get-AnsiColor -Name <clave>`.

### Cursor positioning y redraw parcial

Helpers de bajo nivel:
- `Draw-Line` — dibuja línea horizontal de ancho dado con carácter de borde
- `Clear-Region -X -Y -Width -Height` — limpia rectángulo sin tocar el resto de pantalla
- `Center-Text -Text -Width` — centra texto en un ancho dado

Funciones que se actualizan en vivo (`Show-ProgressBar`, `Show-Spinner`) reciben
un parámetro opcional `-Origin` (objeto con X/Y). Si se pasa, reposicionan el
cursor ahí y sobreescriben solo su región en cada tick, en vez de reimprimir
pantalla completa. Si no se pasa, imprimen en la posición actual del cursor
(comportamiento simple, usado por callers que no necesitan animación in-place).

### Funciones públicas (todas exportadas desde UI.psm1)

| Función | Propósito |
|---|---|
| `Show-Header` | Banner superior con box Unicode redondeado, color de acento |
| `Show-Footer` | Línea inferior de estado (versión, atajos) |
| `Show-Menu` | Dibuja lista de opciones (sin input) |
| `Read-Menu` | Navegación con flechas ↑↓ + Enter vía `[Console]::ReadKey`, resalta opción activa, devuelve índice/valor elegido |
| `Show-Dialog` | Caja modal centrada con título + cuerpo |
| `Read-Confirmation` | Diálogo Sí/No, devuelve `$true`/`$false` |
| `Show-Message` | Mensaje genérico con ícono + color parametrizable |
| `Show-Success` / `Show-Warning` / `Show-Error` | Wrappers de `Show-Message` con ícono/color fijos |
| `Show-Status` | Línea tipo "chip" (usada en system check: `[✓] yt-dlp`) |
| `Show-ProgressBar` | Barra con %, velocidad, ETA, tamaño — parametrizada para reusar en descargas y updates |
| `Show-Spinner` | Animación frame-based para operaciones sin progreso medible |
| `Show-Table` | Columnas alineadas (para listar formatos, playlist items) |
| `Show-Box` | Caja genérica reusable; `Show-Header` y `Show-Dialog` la usan internamente |
| `Draw-Line`, `Clear-Region`, `Center-Text` | Utilidades de bajo nivel |

### Regla de separación

Ningún otro módulo (`Download.psm1`, `Video.psm1`, `System.psm1`, etc.) importa
`[Console]` directamente ni emite secuencias de escape. Toda salida a terminal
pasa por una función de `UI.psm1`. Esto ya está implícito en CLAUDE.md pero se
deja explícito aquí porque es la regla que este módulo existe para hacer cumplir.

## Manejo de errores

- Si `Enable-VirtualTerminal` falla (P/Invoke error, consola no soportada):
  se loguea advertencia una vez y `$Script:AnsiEnabled = $false`; el resto de
  funciones usan `-ForegroundColor` de PowerShell en vez de escapes ANSI.
- `Read-Menu` / `Read-Confirmation` deben manejar `Ctrl+C` / ESC sin dejar el
  cursor invisible o el color sin resetear (usar `try/finally` para restaurar
  estado de consola).

## Testing

No hay framework de test unitario en el proyecto (es PowerShell puro, sin Pester
instalado ni requerido por CLAUDE.md). Verificación manual: ejecutar `main.ps1`
en Windows Terminal y en conhost legacy (forzando `$Script:AnsiEnabled = $false`)
y confirmar que ambos casos renderizan sin excepciones y sin artefactos visuales
(colores sin resetear, cursor mal posicionado).

## Siguiente paso

Tras aprobar este spec, `writing-plans` genera el plan de implementación paso a
paso (orden de funciones, puntos de verificación manual).
