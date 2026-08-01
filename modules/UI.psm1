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
        try { [Console]::SetCursorPosition($X, $row) } catch { }
        Write-Host (' ' * $Width) -NoNewline
    }
    try { [Console]::SetCursorPosition($X, $Y) } catch { }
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

function Show-Header {
    try { Clear-Host } catch { }
    Write-Host ''
    Show-Box -Lines @('MEDIA DOWNLOADER', 'v1.0') -ColorName 'Accent' -Width 58
    Write-Host ''
}

function Show-Footer {
    Write-Host ''
    Write-Themed -Text ('↑↓ Navegar   Enter Seleccionar   0 Salir') -Name 'Muted'
    Write-Host ''
}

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
    try { [Console]::CursorVisible = $false } catch { }
    try {
        while ($true) {
            try { [Console]::SetCursorPosition(0, $originTop) } catch { }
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
        try { [Console]::CursorVisible = $true } catch { }
    }
}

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
        try { [Console]::SetCursorPosition($OriginX, $OriginY) } catch { }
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

$Script:SpinnerFrames = @([char]0x280B, [char]0x2819, [char]0x2839, [char]0x2838, [char]0x283C, [char]0x2834, [char]0x2826, [char]0x2827, [char]0x2807, [char]0x280F)

function Show-Spinner {
    param(
        [Parameter(Mandatory)][string]$Message,
        [Parameter(Mandatory)][int]$FrameIndex,
        [int]$OriginX = -1,
        [int]$OriginY = -1
    )

    if ($OriginX -ge 0 -and $OriginY -ge 0) {
        try { [Console]::SetCursorPosition($OriginX, $OriginY) } catch { }
    }

    $frame = $Script:SpinnerFrames[$FrameIndex % $Script:SpinnerFrames.Count]
    Write-Themed -Text "$frame " -Name 'Accent' -NoNewline
    Write-Themed -Text $Message -Name 'Text' -NoNewline
    Write-Host ('  ' * 4)
}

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

    $headerCols = @()
    for ($c = 0; $c -lt $columnCount; $c++) { $headerCols += $Headers[$c].PadRight($widths[$c]) }
    $headerLine = $headerCols -join '  '
    Write-Themed -Text $headerLine -Name 'Accent'
    Draw-Line -Width ($headerLine.Length) -ColorName 'Border'

    foreach ($row in $Rows) {
        $rowCols = @()
        for ($c = 0; $c -lt $columnCount; $c++) { $rowCols += $row[$c].PadRight($widths[$c]) }
        Write-Themed -Text ($rowCols -join '  ') -Name 'Text'
    }
}

Export-ModuleMember -Function * -Variable AnsiEnabled
