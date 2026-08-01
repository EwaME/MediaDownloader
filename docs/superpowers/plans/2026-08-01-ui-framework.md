# Framework UI (UI.psm1) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Reconstruir `modules/UI.psm1` como el único punto de contacto con la terminal — color ANSI 24-bit real con fallback a 16 colores, cursor positioning para redraw parcial, y el set completo de funciones públicas definido en el spec.

**Architecture:** Un solo módulo (`modules/UI.psm1`), construido de abajo hacia arriba: primero activación VT100 + paleta de colores + helper de impresión temática, luego utilidades de cursor de bajo nivel, luego `Show-Box` genérico, luego todo lo demás construido sobre esas tres capas. Cada función nueva se agrega al mismo archivo y se exporta con `Export-ModuleMember -Function *` (patrón ya usado en el proyecto).

**Tech Stack:** PowerShell 5.1+, P/Invoke a `kernel32.dll` vía `Add-Type`, secuencias de escape ANSI 24-bit, `[Console]` de .NET para cursor positioning.

## Global Constraints

- No agregar dependencias externas (sin módulos de PowerShell Gallery, sin Pester). Spec: [2026-08-01-ui-framework-design.md](../specs/2026-08-01-ui-framework-design.md).
- Ningún otro módulo debe emitir ANSI o tocar `[Console]` directamente — toda salida a terminal pasa por `UI.psm1`.
- Target de consola: Windows Terminal + conhost moderno (Win10 1909+/Win11). Si `Enable-VirtualTerminal` falla, degradar a `-ForegroundColor` sin excepciones.
- `Read-Menu` / `Read-Confirmation` deben restaurar `[Console]::CursorVisible = $true` incluso si se interrumpen (try/finally).
- Sin framework de test unitario en el proyecto — verificación es ejecutar el snippet PowerShell indicado en cada tarea y comparar contra el resultado esperado (texto capturado, no solo "no truena").
- Todas las tareas se ejecutan con working directory `c:\YT-Downloader` y el módulo se importa con `-Force` en cada verificación para recoger cambios.

---

### Task 1: Activación VT100 + paleta de tema + Write-Themed

**Files:**
- Modify: `modules/UI.psm1` (reemplaza el contenido completo del archivo — el `Show-Header`/`Show-SystemStatus`/`Show-Menu` actuales se reescriben en tareas posteriores)

**Interfaces:**
- Produces: `Enable-VirtualTerminal` (sin params, retorna `[bool]`), `Get-AnsiColor -Name <string>` (retorna `[string]`, vacío si ANSI deshabilitado), `Write-Themed -Text <string> -Name <string> [-NoNewline]` (imprime, sin retorno), `$Script:Theme` (hashtable con claves `Accent/Success/Error/Warning/Muted/Border/Text`, cada una `@{Rgb='R;G;B'; Fallback='ConsoleColor'}`), `$Script:AnsiEnabled` (bool, module-scope).

- [ ] **Step 1: Escribir el módulo base con activación VT100 y helpers de color**

Reemplazar todo `modules/UI.psm1` con:

```powershell
$Script:AnsiEnabled = $false

$Script:Theme = @{
    Accent  = @{ Rgb = '0;175;255';   Fallback = 'Cyan' }
    Success = @{ Rgb = '80;200;120';  Fallback = 'Green' }
    Error   = @{ Rgb = '230;60;60';   Fallback = 'Red' }
    Warning = @{ Rgb = '240;180;40';  Fallback = 'Yellow' }
    Muted   = @{ Rgb = '120;120;130'; Fallback = 'DarkGray' }
    Border  = @{ Rgb = '90;90;110';   Fallback = 'DarkCyan' }
    Text    = @{ Rgb = '220;220;225'; Fallback = 'White' }
}

$Script:AnsiReset = "$([char]27)[0m"

function Enable-VirtualTerminal {

    if (-not ('MediaDownloader.NativeConsole' -as [type])) {
        Add-Type -MemberDefinition @'
[DllImport("kernel32.dll", SetLastError = true)]
public static extern IntPtr GetStdHandle(int nStdHandle);
[DllImport("kernel32.dll", SetLastError = true)]
public static extern bool GetConsoleMode(IntPtr hConsoleHandle, out uint lpMode);
[DllImport("kernel32.dll", SetLastError = true)]
public static extern bool SetConsoleMode(IntPtr hConsoleHandle, uint dwMode);
'@ -Name NativeConsole -Namespace MediaDownloader | Out-Null
    }

    try {
        $stdOutHandle = [MediaDownloader.NativeConsole]::GetStdHandle(-11)
        $mode = 0
        if (-not [MediaDownloader.NativeConsole]::GetConsoleMode($stdOutHandle, [ref]$mode)) {
            $Script:AnsiEnabled = $false
            return $false
        }
        $enableVirtualTerminalProcessing = 0x0004
        $newMode = $mode -bor $enableVirtualTerminalProcessing
        if (-not [MediaDownloader.NativeConsole]::SetConsoleMode($stdOutHandle, $newMode)) {
            $Script:AnsiEnabled = $false
            return $false
        }
        $Script:AnsiEnabled = $true
        return $true
    }
    catch {
        $Script:AnsiEnabled = $false
        return $false
    }
}

function Get-AnsiColor {
    param([Parameter(Mandatory)][string]$Name)

    if (-not $Script:AnsiEnabled) { return '' }
    if (-not $Script:Theme.ContainsKey($Name)) {
        throw "Color de tema desconocido: $Name"
    }
    return "$([char]27)[38;2;$($Script:Theme[$Name].Rgb)m"
}

function Write-Themed {
    param(
        [Parameter(Mandatory)][string]$Text,
        [Parameter(Mandatory)][string]$Name,
        [switch]$NoNewline
    )

    if (-not $Script:Theme.ContainsKey($Name)) {
        throw "Color de tema desconocido: $Name"
    }

    if ($Script:AnsiEnabled) {
        $color = Get-AnsiColor -Name $Name
        Write-Host "$color$Text$Script:AnsiReset" -NoNewline:$NoNewline
    }
    else {
        Write-Host $Text -ForegroundColor $Script:Theme[$Name].Fallback -NoNewline:$NoNewline
    }
}

Export-ModuleMember -Function * -Variable AnsiEnabled
```

- [ ] **Step 2: Verificar activación VT100 y fallback**

Correr:

```powershell
powershell -NoProfile -Command "Import-Module '.\modules\UI.psm1' -Force; $r = Enable-VirtualTerminal; Write-Output \"EnableResult=$r\"; Write-Output \"ColorWhenDisabled=[$(Get-AnsiColor -Name Accent)]\""
```

Expected: `EnableResult=False` y `ColorWhenDisabled=[]` — cuando la salida está redirigida/capturada (como en esta verificación), `GetConsoleMode` falla porque el handle no es una consola real, así que debe degradar sin lanzar excepción. Esto confirma la ruta de fallback funciona.

- [ ] **Step 3: Verificar Write-Themed no truena y produce el texto esperado**

Correr:

```powershell
powershell -NoProfile -Command "Import-Module '.\modules\UI.psm1' -Force; Write-Themed -Text 'Hola' -Name Accent"
```

Expected: imprime `Hola` sin error (en este contexto AnsiEnabled es false, así que usa `-ForegroundColor Cyan`).

- [ ] **Step 4: Commit**

```bash
git add modules/UI.psm1
git commit -m "feat(ui): activacion VT100, paleta de tema y Write-Themed"
```

---

### Task 2: Utilidades de cursor de bajo nivel

**Files:**
- Modify: `modules/UI.psm1` (agregar al final, antes de `Export-ModuleMember`)

**Interfaces:**
- Consumes: `Write-Themed` (Task 1)
- Produces: `Draw-Line -Width <int> [-Char <string>] [-ColorName <string>]`, `Clear-Region -X <int> -Y <int> -Width <int> -Height <int>`, `Center-Text -Text <string> -Width <int>` (retorna `[string]`)

- [ ] **Step 1: Agregar las funciones**

```powershell
function Draw-Line {
    param(
        [Parameter(Mandatory)][int]$Width,
        [string]$Char = [char]0x2500,
        [string]$ColorName = 'Border'
    )
    Write-Themed -Text ($Char * $Width) -Name $ColorName
}

function Clear-Region {
    param(
        [Parameter(Mandatory)][int]$X,
        [Parameter(Mandatory)][int]$Y,
        [Parameter(Mandatory)][int]$Width,
        [Parameter(Mandatory)][int]$Height
    )
    for ($row = $Y; $row -lt ($Y + $Height); $row++) {
        [Console]::SetCursorPosition($X, $row)
        Write-Host (' ' * $Width) -NoNewline
    }
    [Console]::SetCursorPosition($X, $Y)
}

function Center-Text {
    param(
        [Parameter(Mandatory)][string]$Text,
        [Parameter(Mandatory)][int]$Width
    )
    if ($Text.Length -ge $Width) {
        if ($Width -le 1) { return $Text.Substring(0, [Math]::Max($Width, 0)) }
        return $Text.Substring(0, $Width - 1) + [char]0x2026
    }
    $totalPad = $Width - $Text.Length
    $left = [Math]::Floor($totalPad / 2)
    $right = $totalPad - $left
    return (' ' * $left) + $Text + (' ' * $right)
}
```

- [ ] **Step 2: Verificar Center-Text (única función pura, testeable por valor de retorno)**

Correr:

```powershell
powershell -NoProfile -Command "Import-Module '.\modules\UI.psm1' -Force; $r1 = Center-Text -Text 'Hola' -Width 10; Write-Output \"[$r1] Length=$($r1.Length)\"; $r2 = Center-Text -Text 'TextoMuyLargoQueNoCabe' -Width 10; Write-Output \"[$r2] Length=$($r2.Length)\""
```

Expected: primera línea `[  Hola  ] Length=10` (3 espacios/3 espacios o 3/3 según redondeo — con pad total 6, left=3, right=3), segunda línea termina en `…` y `Length=10`.

- [ ] **Step 3: Verificar Clear-Region no truena**

Correr:

```powershell
powershell -NoProfile -Command "Import-Module '.\modules\UI.psm1' -Force; Clear-Region -X 0 -Y 0 -Width 10 -Height 2; Write-Output 'OK'"
```

Expected: `OK` sin excepción.

- [ ] **Step 4: Commit**

```bash
git add modules/UI.psm1
git commit -m "feat(ui): utilidades de cursor Draw-Line, Clear-Region, Center-Text"
```

---

### Task 3: Show-Box genérico

**Files:**
- Modify: `modules/UI.psm1`

**Interfaces:**
- Consumes: `Write-Themed`, `Center-Text` (Tasks 1-2)
- Produces: `Show-Box -Lines <string[]> [-Title <string>] [-Width <int>] [-ColorName <string>]`

- [ ] **Step 1: Agregar la función**

```powershell
function Show-Box {
    param(
        [Parameter(Mandatory)][string[]]$Lines,
        [string]$Title = '',
        [int]$Width = 0,
        [string]$ColorName = 'Border'
    )

    $contentWidth = ($Lines | ForEach-Object { $_.Length } | Measure-Object -Maximum).Maximum
    if ($Title.Length -gt $contentWidth) { $contentWidth = $Title.Length }
    if ($Width -gt 0) { $contentWidth = $Width - 4 }
    $innerWidth = $contentWidth + 2

    $topLeft = [char]0x256D
    $topRight = [char]0x256E
    $bottomLeft = [char]0x2570
    $bottomRight = [char]0x256F
    $horizontal = [char]0x2500
    $vertical = [char]0x2502

    if ($Title) {
        $titleText = " $Title "
        $sideWidth = [Math]::Max(0, ($innerWidth - $titleText.Length))
        $leftSide = [Math]::Floor($sideWidth / 2)
        $rightSide = $sideWidth - $leftSide
        Write-Themed -Text "$topLeft$($horizontal.ToString() * $leftSide)" -Name $ColorName -NoNewline
        Write-Themed -Text $titleText -Name 'Text' -NoNewline
        Write-Themed -Text "$($horizontal.ToString() * $rightSide)$topRight" -Name $ColorName
    }
    else {
        Write-Themed -Text "$topLeft$($horizontal.ToString() * $innerWidth)$topRight" -Name $ColorName
    }

    foreach ($line in $Lines) {
        Write-Themed -Text $vertical -Name $ColorName -NoNewline
        Write-Themed -Text (' ' + (Center-Text -Text $line -Width ($innerWidth - 1))) -Name 'Text' -NoNewline
        Write-Themed -Text $vertical -Name $ColorName
    }

    Write-Themed -Text "$bottomLeft$($horizontal.ToString() * $innerWidth)$bottomRight" -Name $ColorName
}
```

- [ ] **Step 2: Verificar que dibuja sin excepción y con el ancho correcto**

Correr:

```powershell
powershell -NoProfile -Command "Import-Module '.\modules\UI.psm1' -Force; Show-Box -Title 'PRUEBA' -Lines @('linea uno', 'linea dos mas larga')"
```

Expected: caja con bordes redondeados Unicode, título centrado en el borde superior, dos líneas de contenido, sin excepción.

- [ ] **Step 3: Commit**

```bash
git add modules/UI.psm1
git commit -m "feat(ui): Show-Box generico reusable"
```

---

### Task 4: Show-Header y Show-Footer

**Files:**
- Modify: `modules/UI.psm1`
- Modify: `main.ps1:1-13` (import ya existe, se ajusta la llamada a `Show-Header` — sigue siendo compatible, no requiere cambios aquí; se deja para Task 11)

**Interfaces:**
- Consumes: `Show-Box` (Task 3)
- Produces: `Show-Header` (sin params), `Show-Footer` (sin params)

- [ ] **Step 1: Agregar las funciones**

```powershell
function Show-Header {
    Clear-Host
    Write-Host ''
    Show-Box -Lines @('MEDIA DOWNLOADER', 'v1.0') -ColorName 'Accent' -Width 58
    Write-Host ''
}

function Show-Footer {
    Write-Host ''
    Write-Themed -Text ('↑↓ Navegar   Enter Seleccionar   0 Salir') -Name 'Muted'
    Write-Host ''
}
```

- [ ] **Step 2: Verificar**

Correr:

```powershell
powershell -NoProfile -Command "Import-Module '.\modules\UI.psm1' -Force; Show-Header; Show-Footer"
```

Expected: banner con caja y dos líneas de título, luego línea de atajos, sin excepción.

- [ ] **Step 3: Commit**

```bash
git add modules/UI.psm1
git commit -m "feat(ui): Show-Header y Show-Footer sobre Show-Box"
```

---

### Task 5: Mensajes y estado (Show-Message, Show-Success, Show-Warning, Show-Error, Show-Status)

**Files:**
- Modify: `modules/UI.psm1`

**Interfaces:**
- Consumes: `Write-Themed` (Task 1)
- Produces: `Show-Message -Text <string> -Icon <string> -ColorName <string>`, `Show-Success -Text <string>`, `Show-Warning -Text <string>`, `Show-Error -Text <string>`, `Show-Status -Name <string> -Ok <bool>`

- [ ] **Step 1: Agregar las funciones**

```powershell
function Show-Message {
    param(
        [Parameter(Mandatory)][string]$Text,
        [Parameter(Mandatory)][string]$Icon,
        [Parameter(Mandatory)][string]$ColorName
    )
    Write-Themed -Text "$Icon $Text" -Name $ColorName
}

function Show-Success {
    param([Parameter(Mandatory)][string]$Text)
    Show-Message -Text $Text -Icon ([char]0x2713) -ColorName 'Success'
}

function Show-Warning {
    param([Parameter(Mandatory)][string]$Text)
    Show-Message -Text $Text -Icon '!' -ColorName 'Warning'
}

function Show-Error {
    param([Parameter(Mandatory)][string]$Text)
    Show-Message -Text $Text -Icon ([char]0x2717) -ColorName 'Error'
}

function Show-Status {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][bool]$Ok
    )
    if ($Ok) {
        Write-Themed -Text "  [$([char]0x2713)] $Name" -Name 'Success'
    }
    else {
        Write-Themed -Text "  [X] $Name" -Name 'Error'
    }
}
```

- [ ] **Step 2: Verificar cada una imprime el texto esperado**

Correr:

```powershell
powershell -NoProfile -Command "Import-Module '.\modules\UI.psm1' -Force; Show-Success 'Descarga completa'; Show-Warning 'Proximamente'; Show-Error 'Fallo de red'; Show-Status -Name 'yt-dlp' -Ok $true; Show-Status -Name 'FFmpeg' -Ok $false"
```

Expected: 5 líneas, cada una con su ícono/texto correspondiente, sin excepción.

- [ ] **Step 3: Commit**

```bash
git add modules/UI.psm1
git commit -m "feat(ui): Show-Message, Show-Success, Show-Warning, Show-Error, Show-Status"
```

---

### Task 6: Show-Menu y Read-Menu (navegación con flechas)

**Files:**
- Modify: `modules/UI.psm1`

**Interfaces:**
- Consumes: `Write-Themed`, `Clear-Region` (Tasks 1-2)
- Produces: `Show-Menu -Options <string[]> [-SelectedIndex <int>]` (dibuja, retorna nada), `Read-Menu -Options <string[]>` (retorna el string elegido, o `$null` si se cancela con Escape)

- [ ] **Step 1: Agregar las funciones**

```powershell
function Show-Menu {
    param(
        [Parameter(Mandatory)][string[]]$Options,
        [int]$SelectedIndex = -1
    )
    for ($i = 0; $i -lt $Options.Count; $i++) {
        if ($i -eq $SelectedIndex) {
            Write-Themed -Text "  $([char]0x27A4) $($Options[$i])" -Name 'Accent'
        }
        else {
            Write-Themed -Text "    $($Options[$i])" -Name 'Text'
        }
    }
}

function Read-Menu {
    param([Parameter(Mandatory)][string[]]$Options)

    $selected = 0
    $originTop = [Console]::CursorTop
    [Console]::CursorVisible = $false
    try {
        while ($true) {
            [Console]::SetCursorPosition(0, $originTop)
            Clear-Region -X 0 -Y $originTop -Width ([Console]::WindowWidth - 1) -Height $Options.Count
            Show-Menu -Options $Options -SelectedIndex $selected

            $key = [Console]::ReadKey($true)
            switch ($key.Key) {
                'UpArrow'   { $selected = ($selected - 1 + $Options.Count) % $Options.Count }
                'DownArrow' { $selected = ($selected + 1) % $Options.Count }
                'Enter'     { return $Options[$selected] }
                'Escape'    { return $null }
            }
        }
    }
    finally {
        [Console]::CursorVisible = $true
    }
}
```

- [ ] **Step 2: Verificar Show-Menu (Read-Menu requiere input interactivo, se verifica manualmente en Task 11 al correr main.ps1)**

Correr:

```powershell
powershell -NoProfile -Command "Import-Module '.\modules\UI.psm1' -Force; Show-Menu -Options @('Uno','Dos','Tres') -SelectedIndex 1"
```

Expected: 3 líneas, la segunda ("Dos") con el marcador `➤` y color Accent, las otras sin marcador.

- [ ] **Step 3: Commit**

```bash
git add modules/UI.psm1
git commit -m "feat(ui): Show-Menu y Read-Menu con navegacion por flechas"
```

---

### Task 7: Show-Dialog y Read-Confirmation

**Files:**
- Modify: `modules/UI.psm1`

**Interfaces:**
- Consumes: `Show-Box`, `Write-Themed` (Tasks 1, 3)
- Produces: `Show-Dialog -Title <string> -Body <string[]>`, `Read-Confirmation -Text <string> [-Default <bool>]` (retorna `[bool]`)

- [ ] **Step 1: Agregar las funciones**

```powershell
function Show-Dialog {
    param(
        [Parameter(Mandatory)][string]$Title,
        [Parameter(Mandatory)][string[]]$Body
    )
    Write-Host ''
    Show-Box -Title $Title -Lines $Body -ColorName 'Warning'
    Write-Host ''
}

function Read-Confirmation {
    param(
        [Parameter(Mandatory)][string]$Text,
        [bool]$Default = $true
    )
    $suffix = if ($Default) { '[S/n]' } else { '[s/N]' }
    Show-Dialog -Title 'Confirmar' -Body @($Text, $suffix)

    while ($true) {
        $key = [Console]::ReadKey($true)
        switch ($key.Key) {
            'S'     { return $true }
            'Y'     { return $true }
            'N'     { return $false }
            'Enter' { return $Default }
        }
    }
}
```

- [ ] **Step 2: Verificar Show-Dialog (Read-Confirmation requiere input interactivo, se cubre en Task 11)**

Correr:

```powershell
powershell -NoProfile -Command "Import-Module '.\modules\UI.psm1' -Force; Show-Dialog -Title 'Confirmar' -Body @('Deseas continuar?', '[S/n]')"
```

Expected: caja con título "Confirmar" y dos líneas de cuerpo, sin excepción.

- [ ] **Step 3: Commit**

```bash
git add modules/UI.psm1
git commit -m "feat(ui): Show-Dialog y Read-Confirmation"
```

---

### Task 8: Show-ProgressBar

**Files:**
- Modify: `modules/UI.psm1`

**Interfaces:**
- Consumes: `Write-Themed` (Task 1), `[Console]::SetCursorPosition`
- Produces: `Show-ProgressBar -Percent <int> [-Speed <string>] [-Eta <string>] [-Downloaded <string>] [-Total <string>] [-Width <int>] [-OriginX <int>] [-OriginY <int>]`

- [ ] **Step 1: Agregar la función**

```powershell
function Show-ProgressBar {
    param(
        [Parameter(Mandatory)][ValidateRange(0, 100)][int]$Percent,
        [string]$Speed = '',
        [string]$Eta = '',
        [string]$Downloaded = '',
        [string]$Total = '',
        [int]$Width = 30,
        [int]$OriginX = -1,
        [int]$OriginY = -1
    )

    if ($OriginX -ge 0 -and $OriginY -ge 0) {
        [Console]::SetCursorPosition($OriginX, $OriginY)
    }

    $filledCount = [Math]::Floor($Width * ($Percent / 100))
    $emptyCount = $Width - $filledCount
    $bar = ([char]0x2588).ToString() * $filledCount + ([char]0x2591).ToString() * $emptyCount

    Write-Themed -Text '[' -Name 'Muted' -NoNewline
    Write-Themed -Text $bar -Name 'Accent' -NoNewline
    Write-Themed -Text '] ' -Name 'Muted' -NoNewline
    Write-Themed -Text "$Percent%" -Name 'Text' -NoNewline

    $stats = @()
    if ($Downloaded -or $Total) { $stats += "$Downloaded/$Total" }
    if ($Speed) { $stats += $Speed }
    if ($Eta) { $stats += "ETA $Eta" }
    if ($stats.Count -gt 0) {
        Write-Themed -Text ('  ' + ($stats -join '  ')) -Name 'Muted' -NoNewline
    }

    Write-Host ('  ' * 4)
}
```

- [ ] **Step 2: Verificar**

Correr:

```powershell
powershell -NoProfile -Command "Import-Module '.\modules\UI.psm1' -Force; Show-ProgressBar -Percent 45 -Speed '3.2MiB/s' -Eta '00:12' -Downloaded '45MB' -Total '100MB'"
```

Expected: una línea con barra de 30 caracteres (bloques llenos/vacíos proporcionales a 45%), "45%", y stats "45MB/100MB  3.2MiB/s  ETA 00:12".

- [ ] **Step 3: Commit**

```bash
git add modules/UI.psm1
git commit -m "feat(ui): Show-ProgressBar con soporte de redraw in-place"
```

---

### Task 9: Show-Spinner

**Files:**
- Modify: `modules/UI.psm1`

**Interfaces:**
- Consumes: `Write-Themed` (Task 1)
- Produces: `Show-Spinner -Message <string> -FrameIndex <int> [-OriginX <int>] [-OriginY <int>]` (el caller es responsable de incrementar `FrameIndex` y llamar en loop con `Start-Sleep`)

- [ ] **Step 1: Agregar la función**

```powershell
$Script:SpinnerFrames = @([char]0x280B, [char]0x2819, [char]0x2839, [char]0x2838, [char]0x283C, [char]0x2834, [char]0x2826, [char]0x2827, [char]0x2807, [char]0x280F)

function Show-Spinner {
    param(
        [Parameter(Mandatory)][string]$Message,
        [Parameter(Mandatory)][int]$FrameIndex,
        [int]$OriginX = -1,
        [int]$OriginY = -1
    )

    if ($OriginX -ge 0 -and $OriginY -ge 0) {
        [Console]::SetCursorPosition($OriginX, $OriginY)
    }

    $frame = $Script:SpinnerFrames[$FrameIndex % $Script:SpinnerFrames.Count]
    Write-Themed -Text "$frame " -Name 'Accent' -NoNewline
    Write-Themed -Text $Message -Name 'Text' -NoNewline
    Write-Host ('  ' * 4)
}
```

- [ ] **Step 2: Verificar**

Correr:

```powershell
powershell -NoProfile -Command "Import-Module '.\modules\UI.psm1' -Force; 0..3 | ForEach-Object { Show-Spinner -Message 'Analizando URL...' -FrameIndex $_ }"
```

Expected: 4 líneas, cada una con un frame distinto del spinner seguido de "Analizando URL...", sin excepción.

- [ ] **Step 3: Commit**

```bash
git add modules/UI.psm1
git commit -m "feat(ui): Show-Spinner frame-based"
```

---

### Task 10: Show-Table

**Files:**
- Modify: `modules/UI.psm1`

**Interfaces:**
- Consumes: `Write-Themed`, `Draw-Line` (Tasks 1-2)
- Produces: `Show-Table -Headers <string[]> -Rows <string[][]>`

- [ ] **Step 1: Agregar la función**

```powershell
function Show-Table {
    param(
        [Parameter(Mandatory)][string[]]$Headers,
        [Parameter(Mandatory)][array]$Rows
    )

    $columnCount = $Headers.Count
    $widths = @()
    for ($c = 0; $c -lt $columnCount; $c++) {
        $maxLen = $Headers[$c].Length
        foreach ($row in $Rows) {
            if ($row[$c].Length -gt $maxLen) { $maxLen = $row[$c].Length }
        }
        $widths += $maxLen
    }

    $headerLine = ($Headers | ForEach-Object -Begin { $i = 0 } -Process { $col = $_.PadRight($widths[$i]); $i++; $col }) -join '  '
    Write-Themed -Text $headerLine -Name 'Accent'
    Draw-Line -Width ($headerLine.Length) -ColorName 'Border'

    foreach ($row in $Rows) {
        $rowLine = ($row | ForEach-Object -Begin { $i = 0 } -Process { $col = $_.PadRight($widths[$i]); $i++; $col }) -join '  '
        Write-Themed -Text $rowLine -Name 'Text'
    }
}
```

- [ ] **Step 2: Verificar**

Correr:

```powershell
powershell -NoProfile -Command "Import-Module '.\modules\UI.psm1' -Force; Show-Table -Headers @('Formato','Resolucion','Tamano') -Rows @(,@('mp4','1080p','120MB'),@('webm','720p','80MB'))"
```

Expected: fila de encabezado, línea separadora del mismo ancho, dos filas de datos alineadas por columna.

- [ ] **Step 3: Commit**

```bash
git add modules/UI.psm1
git commit -m "feat(ui): Show-Table con columnas alineadas"
```

---

### Task 11: Integrar el framework en main.ps1

**Files:**
- Modify: `main.ps1` (reemplazo completo)

**Interfaces:**
- Consumes: `Enable-VirtualTerminal`, `Show-Header`, `Show-Footer`, `Show-Status`, `Read-Menu`, `Show-Success`, `Show-Error`, `Show-Warning` (Tasks 1, 4, 5, 6)

- [ ] **Step 1: Reescribir main.ps1 usando el nuevo framework**

```powershell
Import-Module "$PSScriptRoot\modules\UI.psm1" -Force
Import-Module "$PSScriptRoot\modules\System.psm1" -Force
Import-Module "$PSScriptRoot\modules\Video.psm1" -Force

Enable-VirtualTerminal | Out-Null

$menuOptions = @(
    'Descargar Video',
    'Descargar Audio',
    'Descargar Playlist',
    'Informacion del Video',
    'Configuracion',
    'Actualizar yt-dlp',
    'Abrir Descargas',
    'Salir'
)

do {
    Show-Header

    Write-Host 'Estado del sistema'
    Write-Host ''
    $estado = Get-SystemStatus
    foreach ($item in $estado) {
        Show-Status -Name $item.Name -Ok $item.Ok
    }
    Write-Host ''

    $opcion = Read-Menu -Options $menuOptions
    Show-Footer

    switch ($opcion) {
        'Descargar Video' {
            Show-Warning 'Descargar Video (Proximamente)'
            Pause
        }
        'Descargar Audio' {
            Show-Warning 'Descargar Audio (Proximamente)'
            Pause
        }
        'Descargar Playlist' {
            Show-Warning 'Playlist (Proximamente)'
            Pause
        }
        'Informacion del Video' {
            Show-Header
            Write-Host 'Informacion del Video'
            Write-Host ''
            $url = Read-Host 'Pega la URL'
            Write-Host ''
            Write-Host 'Obteniendo informacion...'
            Write-Host ''
            $json = Get-VideoInfo $url
            $video = $json | ConvertFrom-Json
            Write-Host ''
            Show-Success "Titulo    : $($video.title)"
            Write-Host "Canal     : $($video.uploader)"
            Write-Host "Duracion  : $($video.duration_string)"
            Write-Host "Fecha     : $($video.upload_date)"
            Write-Host "Resolucion: $($video.resolution)"
            Write-Host ''
            Pause
        }
        'Configuracion' {
            Show-Warning 'Configuracion (Proximamente)'
            Pause
        }
        'Actualizar yt-dlp' {
            Show-Warning 'Actualizar yt-dlp (Proximamente)'
            Pause
        }
        'Abrir Descargas' {
            Start-Process "$PSScriptRoot\downloads"
        }
        'Salir' {
            break
        }
        $null {
            break
        }
    }

} while ($true)
```

- [ ] **Step 2: Verificar sintaxis (parse check, sin ejecutar interactivamente)**

Correr:

```powershell
powershell -NoProfile -Command "$errors = $null; [System.Management.Automation.PSParser]::Tokenize((Get-Content -Raw '.\main.ps1'), [ref]$errors) | Out-Null; Write-Output \"ParseErrors=$($errors.Count)\""
```

Expected: `ParseErrors=0`.

- [ ] **Step 3: Verificación manual interactiva (requiere terminal real, no capturable por script)**

Ejecutar `main.ps1` (doble clic en `YT Downloader.bat` o `powershell -File main.ps1` en Windows Terminal) y confirmar:
- El menú se navega con flechas ↑↓, resalta la opción activa, Enter selecciona
- El estado del sistema se muestra con `[✓]`/`[X]` coloreados
- La opción "Informacion del Video" funciona igual que antes (pide URL, muestra metadata)
- Salir con la opción "Salir" termina el loop sin error
- No quedan colores "pegados" en la consola después de salir

- [ ] **Step 4: Commit**

```bash
git add main.ps1
git commit -m "feat: integrar framework UI completo en main.ps1"
```

---

## Self-Review Notes

- **Spec coverage:** las 14 funciones públicas listadas en el spec (Show-Header, Show-Footer, Show-Menu, Read-Menu, Show-Dialog, Read-Confirmation, Show-Message, Show-Success/Warning/Error, Show-Status, Show-ProgressBar, Show-Spinner, Show-Table, Show-Box, Draw-Line, Clear-Region, Center-Text) están cubiertas en Tasks 1-10. Activación VT100 y paleta cubiertas en Task 1. Integración end-to-end cubierta en Task 11.
- **Fuera de alcance respetado:** ningún task toca Download.psm1, Video.psm1 (excepto import ya existente) ni agrega features de negocio nuevas — solo reemplaza `Write-Host` planos por llamadas al framework donde ya existían.
- **Consistencia de tipos:** `$Script:Theme` se define una vez en Task 1 y todas las funciones posteriores (`Draw-Line`, `Show-Box`, `Show-Status`, etc.) referencian las mismas claves (`Accent/Success/Error/Warning/Muted/Border/Text`) — verificado que ningún task introduce una clave nueva sin agregarla al hashtable.
