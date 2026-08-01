function Show-Header {

    Clear-Host

    Write-Host ""
    Write-Host "╔══════════════════════════════════════════════════════╗" -ForegroundColor Cyan
    Write-Host "║                  YT DOWNLOADER                      ║" -ForegroundColor Yellow
    Write-Host "║                     Version 1.0                     ║" -ForegroundColor DarkGray
    Write-Host "╚══════════════════════════════════════════════════════╝" -ForegroundColor Cyan
    Write-Host ""

}

function Show-SystemStatus($items){

    Write-Host "Estado del sistema" -ForegroundColor White
    Write-Host ""

    foreach($i in $items){

        if($i.Ok){
            Write-Host "  [✓] $($i.Name)" -ForegroundColor Green
        }
        else{
            Write-Host "  [X] $($i.Name)" -ForegroundColor Red
        }

    }

    Write-Host ""
}

function Show-Menu{

    Write-Host "1. Descargar Video"
    Write-Host "2. Descargar Audio"
    Write-Host "3. Descargar Playlist"
    Write-Host "4. Información del Video"
    Write-Host "5. Configuración"
    Write-Host "6. Actualizar yt-dlp"
    Write-Host "7. Abrir Descargas"
    Write-Host ""
    Write-Host "0. Salir" -ForegroundColor Red
    Write-Host ""

}

Export-ModuleMember -Function *