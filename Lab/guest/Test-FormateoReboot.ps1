<#
    Se ejecuta DENTRO de la VM tras Test-Formateo.ps1. -Reiniciar apunta la hora de arranque y reinicia; sin parametros
    comprueba que ha reiniciado (exit 7 = todavia no) y que los servicios que toca la limpieza estan en marcha. Solo ASCII.
#>
param([switch]$Reiniciar)
$mark = 'C:\LabRun\arranque.txt'
$boot = (Get-CimInstance Win32_OperatingSystem).LastBootUpTime.Ticks
if ($Reiniciar) { Set-Content $mark $boot; & shutdown.exe /r /f /t 3; exit 0 }
if ("$(Get-Content $mark)".Trim() -eq "$boot") { exit 7 }
for ($i = 0; $i -lt 24; $i++) {   # WSearch arranca con retraso
    $bad = @(Get-Service SamSs, VaultSvc, Spooler, WSearch | Where-Object { $_.Status -ne 'Running' -and $_.StartType -ne 'Manual' })
    if (-not $bad.Count) { break }
    Start-Sleep -Seconds 5
}
$idx = [bool](Get-ChildItem "$env:ProgramData\Microsoft\Search\Data\Applications\Windows" -Filter 'Windows*.*db' -ErrorAction SilentlyContinue)
if (-not $bad.Count -and $idx) { 'OK reiniciado, servicios en marcha e indice rehecho'; exit 0 }
"FALLO parados: $($bad.Name -join ',') | indice: $idx"; exit 1
