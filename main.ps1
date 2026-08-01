Import-Module "$PSScriptRoot\modules\UI.psm1"
Import-Module "$PSScriptRoot\modules\System.psm1"
Import-Module "$PSScriptRoot\modules\Video.psm1"

do{

    Show-Header

    $estado = Get-SystemStatus

    Show-SystemStatus $estado

    Show-Menu

    $opcion = Read-Host "Seleccione una opcion"

    switch($opcion){

        "1"{
            Write-Host ""
            Write-Host "Descargar Video (Próximamente)" -ForegroundColor Yellow
            Pause
        }

        "2"{
            Write-Host ""
            Write-Host "Descargar Audio (Próximamente)" -ForegroundColor Yellow
            Pause
        }

        "3"{
            Write-Host ""
            Write-Host "Playlist (Próximamente)" -ForegroundColor Yellow
            Pause
        }

        "4"{
            Clear-Host
            Write-Host ""
            Write-Host "Información del Video"
            Write-Host ""
            $url = Read-Host "Pega la URL"
            Write-Host ""
            Write-Host "Obteniendo información..."
            Write-Host ""
            $json = Get-VideoInfo $url
            $video = $json | ConvertFrom-Json
            Write-Host ""
            Write-Host "Título    : $($video.title)" -ForegroundColor Green
            Write-Host "Canal     : $($video.uploader)"
            Write-Host "Duración  : $($video.duration_string)"
            Write-Host "Fecha     : $($video.upload_date)"
            Write-Host "Resolución: $($video.resolution)"
            Write-Host ""
            Pause
        }

        "5"{
            Write-Host ""
            Write-Host "Configuración (Próximamente)" -ForegroundColor Yellow
            Pause
        }

        "6"{
            Write-Host ""
            Write-Host "Actualizar yt-dlp (Próximamente)" -ForegroundColor Yellow
            Pause
        }

        "7"{
            Start-Process "$PSScriptRoot\downloads"
        }

        "0"{
            break
        }

        default{

            Write-Host ""
            Write-Host "Opción inválida." -ForegroundColor Red
            Pause

        }

    }

}while($true)