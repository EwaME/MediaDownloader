function Get-VideoInfo {

    param(
        [string]$URL
    )

    $root = Split-Path $PSScriptRoot -Parent

    & "$root\yt-dlp.exe" `
        --cookies-from-browser firefox `
        --dump-json `
        "$URL"

}

Export-ModuleMember -Function *