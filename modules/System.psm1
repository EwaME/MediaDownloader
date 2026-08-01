function Test-YTDLP {
    return Test-Path "$PSScriptRoot\..\yt-dlp.exe"
}

function Test-FFmpeg {
    return Test-Path "$PSScriptRoot\..\ffmpeg.exe"
}

function Test-Firefox {
    return Test-Path "$env:APPDATA\Mozilla\Firefox"
}

function Get-SystemStatus {

    $status = @()

    if(Test-YTDLP){
        $status += @{Name="yt-dlp";Ok=$true}
    }else{
        $status += @{Name="yt-dlp";Ok=$false}
    }

    if(Test-FFmpeg){
        $status += @{Name="FFmpeg";Ok=$true}
    }else{
        $status += @{Name="FFmpeg";Ok=$false}
    }

    if(Test-Firefox){
        $status += @{Name="Firefox";Ok=$true}
    }else{
        $status += @{Name="Firefox";Ok=$false}
    }

    return $status

}

Export-ModuleMember -Function *