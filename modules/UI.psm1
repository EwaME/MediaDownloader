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

Export-ModuleMember -Function * -Variable AnsiEnabled
