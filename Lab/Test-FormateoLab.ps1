<#
.SYNOPSIS
    Prueba Formateo\Formateo.ps1 en la VM del laboratorio y devuelve UNA linea: "OK n/n (m s)" o "FALLO n/m" + lo que fallo.
.DESCRIPTION
    Revierte la VM al snapshot limpio, copia Formateo.ps1, lanza Lab\guest\Test-Formateo.ps1 dentro, trae los
    resultados y apaga la VM. Lo demas (informes, salida de cada pasada) queda en -OutDir para leerlo solo si falla.
    Cuando pasarla: si cambia lo que borra, el orden de borrado o la tarea de arranque. Para textos, menus o el .bat
    basta el parse de 5.1 (no hace falta la VM).
.EXAMPLE
    pwsh -File Lab\Test-FormateoLab.ps1
#>
param(
    [string]$Snapshot = '02-clean-pwd-noexpira',
    [string]$OutDir = (Join-Path $env:TEMP ('formateo-lab_' + (Get-Date -Format 'yyyyMMdd_HHmmss')))
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot 'LabCommon.ps1')
$cfg = Get-LabConfig
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$sw = [Diagnostics.Stopwatch]::StartNew()
try {
    & {
        Invoke-Vmrun -Arguments @('revertToSnapshot', $cfg.VmxPath, $Snapshot) | Out-Null
        Start-LabVm -Config $cfg
        Wait-LabTools -Config $cfg -TimeoutMin 15 | Out-Null
        foreach ($d in 'C:\LabRun', 'C:\LabRun\Formateo') { Invoke-Vmrun -Guest -Config $cfg -AllowFail -Arguments @('createDirectoryInGuest', $cfg.VmxPath, $d) | Out-Null }
        Copy-ToLabGuest -Config $cfg -HostPath (Join-Path $repo 'Formateo\Formateo.ps1') -GuestPath 'C:\LabRun\Formateo\Formateo.ps1'
        Invoke-LabGuestScript -Config $cfg -ScriptPath (Join-Path $PSScriptRoot 'guest\Test-Formateo.ps1') | Out-Null
        Copy-FromLabGuest -Config $cfg -GuestPath 'C:\LabRun\reacond.zip' -HostPath "$OutDir\resultado.zip" | Out-Null
        # Tras limpiar credenciales e indice, Windows tiene que arrancar y validar la contrasena (vmrun entra con ella)
        $probe = Join-Path $PSScriptRoot 'guest\Test-FormateoReboot.ps1'
        Invoke-LabGuestScript -Config $cfg -ScriptPath $probe -ScriptArgs '-Reiniciar' | Out-Null
        for ($i = 0; $i -lt 40; $i++) {
            Start-Sleep -Seconds 5
            # Mientras arranca, vmrun falla (sin VMware Tools): se reintenta
            try { $reboot = Invoke-LabGuestScript -Config $cfg -ScriptPath $probe } catch { continue }
            if ($reboot.ExitCode -in 0, 1) { break }
        }
        Copy-FromLabGuest -Config $cfg -GuestPath 'C:\LabRun\Test-FormateoReboot.out.log' -HostPath "$OutDir\reinicio.txt" | Out-Null
    } *> (Join-Path $OutDir 'lab.log')
} catch {
    "FALLO del laboratorio: $($_.Exception.Message) (detalle: $OutDir\lab.log)"; exit 2
} finally {
    Invoke-Vmrun -Arguments @('stop', $cfg.VmxPath, 'hard') -AllowFail *> $null
}
if (-not (Test-Path "$OutDir\resultado.zip")) { "FALLO: la VM no devolvio resultados (detalle: $OutDir\lab.log)"; exit 2 }
Expand-Archive "$OutDir\resultado.zip" -DestinationPath $OutDir -Force
$checks = (Get-Content "$OutDir\result.json" -Raw | ConvertFrom-Json).checks.PSObject.Properties
$bad = @($checks | Where-Object { -not $_.Value })
$rbOk = [bool](Select-String -Path "$OutDir\reinicio.txt" -Pattern '^OK' -Quiet -ErrorAction SilentlyContinue)
$checks = @($checks) + [pscustomobject]@{ Name = 'reinicio: Windows arranca, valida la contrasena y levanta sus servicios (reinicio.txt)'; Value = $rbOk }
$bad = @($checks | Where-Object { -not $_.Value })
$n = @($checks).Count
if (-not $bad.Count) { "OK $n/$n ($([int]$sw.Elapsed.TotalSeconds) s)"; exit 0 }
"FALLO $($n - $bad.Count)/$n ($([int]$sw.Elapsed.TotalSeconds) s). Detalle en $OutDir"
$bad | ForEach-Object { "  - $($_.Name)" }
exit 1
