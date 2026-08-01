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
