<#
.SYNOPSIS
    Formatea un portatil usado para otra persona. Tres acciones opcionales, sueltas o juntas:
      1) borrar cuentas y perfiles de los usuarios anteriores (lista; 1 = todo, 2 = elegir);
      2) cambiar el nombre del equipo;
      3) cambiar de dominio (o unirlo, o sacarlo a grupo de trabajo), con el menu de sedes de NodeDeploy.

.DESCRIPTION
    Carpeta aparte de NodeDeploy: basta con esta carpeta (Pincha_pa_formatear.bat + este .ps1, y Dominios.txt
    para el menu de sedes). Lanzarlo como administrador con la sesion del Administrador local, desde el disco o desde
    su escritorio (no desde el de un usuario que se va a borrar).

    1) Cuentas y perfiles. Localiza (lista numerada con tamano y ultimo uso):
         - cuentas locales con o sin perfil: se borran la cuenta y su perfil;
         - perfiles de cuentas de dominio o Entra: se borra el perfil (la cuenta vive en el dominio y no se toca);
         - perfiles de cuentas que ya no existen y carpetas sueltas de C:\Users.
       Nunca: la sesion que lo ejecuta, el Administrador local (SID -500), Invitado y las cuentas internas de Windows.
       Tambien borra las entradas .bak del registro de perfiles y la papelera de lo borrado.
    2) Nombre: Enter = no cambiar. Sin guion conserva el prefijo actual: en AND-PcViejo, "JuanPerez" = AND-JuanPerez.
    3) Dominio: menu de Dominios.txt (al lado de este script o en ..\NodeDeploy_Run\PRO\, como en NodeDeploy; no va a
       git), "Otro" para escribirlo y 0 = sin dominio. Pide un usuario con permiso para unir equipos en el nuevo y, si
       ya estaba en otro, uno para sacarlo del viejo. Solo con la sesion de una cuenta LOCAL (si no, al salir del
       dominio no se podria entrar). Con nombre nuevo y dominio a la vez, se hace en un solo paso (Add-Computer
       -NewName). Lo ultimo de todo, como en NodeDeploy.
    El nombre y el dominio se aplican al reiniciar (Pincha_pa_formatear.bat reinicia al terminar bien).
    No toca grupos, apps ni ajustes del equipo.

    Por que no Sysprep: Microsoft no lo soporta en un Windows ya desplegado, saca el equipo del dominio, falla si se
    quitaron apps de la Store y, si falla, ese Windows ya no admite otro Sysprep.

    Parametros:
      -Simular             solo ensena lo que encuentra (cuentas, nombre, dominio); no cambia nada.
      -Si                  sin preguntas (laboratorio): accion 1 con todo y, con -NuevoNombre, la 2. Nunca la 3.
      -Conservar a,b       nunca proponer estas cuentas o carpetas (nombre, DOMINIO\nombre o carpeta de C:\Users).
      -NuevoNombre <n>     nombre nuevo sin preguntarlo (mismas reglas).
      -Dominio <d>         dominio sin el menu (empresa.local, numero de Dominios.txt o "no"); las credenciales se piden.
      -StatePath <dir>     donde dejar copia del informe (el .bat pasa la carpeta informes\ de al lado).
    Salida: 0 = hecho y verificado (el .bat reinicia), 1 = parcial, 2 = no se puede, 4 = sin administrador,
    3 = pendiente de reinicio (un perfil seguia en uso: se borra solo al arrancar; el .bat reinicia),
    5 = cancelado o nada que hacer, 10 = simulacion. Informe: C:\Program Files\NodeDeploy\Formateo\informes\.

    Solo ASCII: Windows PowerShell 5.1 lee los .ps1 sin BOM como ANSI (los simbolos de la consola van por codigo).
#>
[CmdletBinding()]
param(
    [switch]$Simular,
    [switch]$Si,
    [string[]]$Conservar = @(),
    [string]$NuevoNombre,
    [string]$Dominio,
    [string]$StatePath,
    [string]$Pendientes,   # interno: SIDs que borra la tarea de arranque (la programa el propio script)
    [switch]$SinReinicio   # lo interpreta Pincha_pa_formatear.bat (aqui no hace nada)
)

$ErrorActionPreference = 'Continue'
$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
# Todo lo del formateo (informes y la copia que ejecuta la tarea de SYSTEM) va en Program Files: un usuario normal no puede
# crear ni enlazar carpetas ahi. ProgramData no sirve: cualquiera puede crear la carpeta antes o convertirla en un enlace.
$Script:TaskCopyDir = Join-Path $env:ProgramFiles 'NodeDeploy\Formateo'
$logDir = Join-Path $Script:TaskCopyDir 'informes'
try { New-Item -ItemType Directory -Force -Path $logDir -ErrorAction Stop | Out-Null }
catch { $logDir = $env:TEMP }   # sin admin no se puede crear; el script sale enseguida con exit 4
$Script:LogFile = Join-Path $logDir "Formateo_$($env:COMPUTERNAME)_$stamp.txt"

#region Consola (estilo NodeDeploy: verde sobre negro) e informe
$Script:H = [string][char]0x2550   # doble linea
$Script:Q = [string][char]0x00BB   # >>
$Script:P = [string][char]0x203A   # >
function Write-UiRule([string]$Title) {
    $w = 70; try { $w = [Math]::Min(70, [Console]::WindowWidth - 3) } catch {}
    $pc = "$env:COMPUTERNAME"
    $fill = [Math]::Max(3, $w - 21 - $Title.Length - $pc.Length)
    Write-Host ''
    Write-Host "  $($H * 2) " -ForegroundColor DarkGreen -NoNewline
    Write-Host 'NODEDEPLOY' -ForegroundColor Green -NoNewline
    Write-Host " $($H * 2) " -ForegroundColor DarkGreen -NoNewline
    Write-Host $Title -ForegroundColor Gray -NoNewline
    Write-Host (' ' + ($H * $fill) + ' ') -ForegroundColor DarkGreen -NoNewline
    Write-Host $pc -ForegroundColor Green -NoNewline
    Write-Host " $($H * 2)" -ForegroundColor DarkGreen
}
function Write-UiNote([string]$Text) { Write-Host "  $Text" -ForegroundColor DarkGray }
function Write-UiWarn([string]$Text) { Write-Host "  ! $Text" -ForegroundColor Yellow }
function Write-UiOk([string]$Label, [string]$Value) {
    Write-Host "  $Q " -ForegroundColor Green -NoNewline; Write-Host "$Label " -ForegroundColor Gray -NoNewline; Write-Host $Value -ForegroundColor Green
}
function Write-UiOption([string]$Key, [string]$Text, [string]$Hint = '') {
    Write-Host ('   {0,2}  ' -f $Key) -ForegroundColor DarkGreen -NoNewline
    Write-Host $Text -ForegroundColor Green -NoNewline
    if ($Hint) { Write-Host "  $Hint" -ForegroundColor DarkGray } else { Write-Host '' }
}
function Read-UiText([string]$Label, [switch]$Secret) {
    Write-Host "  $P " -ForegroundColor Green -NoNewline; Write-Host "$Label  " -ForegroundColor Gray -NoNewline
    if ($Secret) { return (Read-Host -AsSecureString) }
    return "$(Read-Host)".Trim()
}
function Write-Log([string]$Msg, [string]$Lvl = 'INFO') {
    $line = '{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Lvl, $Msg
    try { Add-Content -LiteralPath $Script:LogFile -Value $line -Encoding UTF8 } catch {}
}
function Say([string]$Msg, [string]$Lvl = 'INFO') {
    Write-Log $Msg $Lvl
    switch ($Lvl) {
        'OK'    { Write-Host "  + $Msg" -ForegroundColor Green }
        'WARN'  { Write-UiWarn $Msg }
        'ERROR' { Write-Host "  x $Msg" -ForegroundColor Red }
        default { Write-UiNote $Msg }
    }
}
function Format-Size([double]$Bytes) {
    if ($Bytes -lt 0) { return '?' }
    if ($Bytes -ge 1GB) { return ('{0:N1} GB' -f ($Bytes / 1GB)) }
    return ('{0:N0} MB' -f ($Bytes / 1MB))
}
function Save-ReportCopy {
    if (-not $StatePath) { return }
    try { New-Item -ItemType Directory -Force -Path $StatePath | Out-Null; Copy-Item $Script:LogFile $StatePath -Force -ErrorAction Stop; Write-UiNote "copia del informe en $StatePath" }
    catch { Write-UiNote "no se pudo dejar copia del informe en $StatePath (disco de solo lectura?)" }
}
#endregion

#region Utilidades
function Get-FolderBytes([string]$Path) {
    # Tamano con robocopy /L (no copia nada, no sigue uniones y aguanta rutas largas). -1 = no se pudo medir.
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { return 0 }
    $nul = Join-Path $env:TEMP ('nd_medir_' + [guid]::NewGuid().ToString('N'))
    $out = & robocopy.exe $Path $nul /L /E /XJ /BYTES /NFL /NDL /NJH /NP /R:0 /W:0 2>$null
    foreach ($l in $out) { if ($l -match '^\s*Bytes\s*:\s*(\d+)') { return [double]$matches[1] } }
    return -1
}
function Remove-FolderSafe([string]$Path) {
    # rd /s /q no entra en las uniones (las borra como enlace): nunca borra fuera de la carpeta. \\?\ = rutas largas.
    if (-not (Test-Path -LiteralPath $Path)) { return $true }
    & cmd.exe /c "rd /s /q `"\\?\$Path`"" 2>$null | Out-Null
    return -not (Test-Path -LiteralPath $Path)
}
function Get-AccountName([string]$Sid) {
    try { return (New-Object Security.Principal.SecurityIdentifier $Sid).Translate([Security.Principal.NTAccount]).Value }
    catch {
        # "Error en la relacion de confianza...": el equipo perdio el canal seguro con el dominio (se avisa una vez)
        if ("$($_.Exception.InnerException.Message) $($_.Exception.Message)" -match 'confianza|trust') { $Script:TrustBroken = $true }
        if ($Error.Count) { $Error.RemoveAt(0) }   # esperado: no ensuciar la lista de errores del informe
        return $null
    }
}
function Test-Keep([string]$Account, [string]$Folder) {
    foreach ($c in $Script:KeepNames) {
        if ($Account -and ($Account -ieq $c -or ($Account -split '\\')[-1] -ieq $c)) { return $true }
        if ($Folder -and (Split-Path $Folder -Leaf) -ieq $c) { return $true }
    }
    return $false
}
function Get-OtherSessions {
    # Sesiones de otros usuarios (quser). Columnas: usuario, [nombre de sesion], id, estado... (texto segun idioma)
    foreach ($l in @(& quser.exe 2>$null | Select-Object -Skip 1)) {
        if ($l -match '^[\s>]*(\S+)\s+(?:\S+\s+)?(\d+)\s+\S+' -and $matches[1] -ine $env:USERNAME) {
            [pscustomobject]@{ User = $matches[1]; Id = [int]$matches[2] }
        }
    }
}
function ConvertFrom-Selection([string]$Text, [int]$Max) {
    # "1,3 5-7" -> 1,3,5,6,7 (dentro de 1..Max). $null si hay algo que no se entiende.
    $set = New-Object System.Collections.Generic.SortedSet[int]
    foreach ($tok in @($Text -split '[,;\s]+' | Where-Object { $_ })) {
        if ($tok -match '^(\d+)-(\d+)$') { $a = [int]$matches[1]; $b = [int]$matches[2]; if ($a -gt $b) { $a, $b = $b, $a }; for ($i = $a; $i -le $b; $i++) { [void]$set.Add($i) } }
        elseif ($tok -match '^\d+$') { [void]$set.Add([int]$tok) }
        else { return $null }
    }
    if (-not $set.Count -or @($set | Where-Object { $_ -lt 1 -or $_ -gt $Max }).Count) { return $null }
    return @($set)
}
function Resolve-NewComputerName([string]$Text, [string]$Current) {
    # '' = no cambiar; $null = no valido. Sin guion conserva el prefijo actual (AND-xxx).
    $n = "$Text".Trim()
    if (-not $n) { return '' }
    if ($n -notmatch '-' -and $Current -match '^([A-Za-z0-9]+)-') { $n = "$($matches[1])-$n" }
    if ($n.Length -gt 15 -or $n -notmatch '^[A-Za-z0-9-]+$' -or $n -match '^\d+$' -or $n.StartsWith('-') -or $n.EndsWith('-')) { return $null }
    return $n
}
function Get-DomainList {
    # Sedes de Dominios.txt (como NodeDeploy: "Madrid = empresa.local", # = comentario). Al lado de este script o en
    # ..\NodeDeploy_Run\PRO\. No va a git (repo publico): sin el fichero, el dominio se escribe a mano.
    foreach ($f in (Join-Path $PSScriptRoot 'Dominios.txt'), (Join-Path $PSScriptRoot '..\NodeDeploy_Run\PRO\Dominios.txt')) {
        if (-not (Test-Path -LiteralPath $f)) { continue }
        return @(Get-Content -LiteralPath $f -Encoding UTF8 | ForEach-Object { $_.Trim() } | Where-Object { $_ -and $_ -notlike '#*' } | ForEach-Object {
            if ($_ -match '^(.+?)\s*[=|-]\s*([A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+)$') { [pscustomobject]@{ Name = $matches[1].Trim(); Domain = $matches[2].ToLower() } }
        })
    }
    return @()
}
function Resolve-DomainAnswer([string]$Answer, $List) {
    # Numero de la lista -> ese dominio; 0 / no -> 'no'; numero de "Otro" -> '*manual'; dominio con punto -> ese;
    # lo demas -> $null (se vuelve a preguntar). Igual que Finalize.ps1 de NodeDeploy.
    $a = "$Answer".Trim(); $n = @($List).Count
    if (-not $a) { return $null }
    if ($a -ieq 'no' -or $a -eq '0') { return 'no' }
    if ($a -match '^\d+$') {
        $k = [int]$a
        if ($k -ge 1 -and $k -le $n) { return @($List)[$k - 1].Domain }
        if ($k -eq $n + 1) { return '*manual' }
        return $null
    }
    if ($a -match '^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$') { return $a.ToLower() }
    return $null
}
function Read-DomainCredential([string]$Domain, [string]$Purpose) {
    $u = ''
    while (-not $u) { $u = Read-UiText "usuario de $Domain $Purpose" }
    if ($u -notmatch '[\\@]') { $u = "$Domain\$u" }
    $pw = $null
    while (-not $pw -or $pw.Length -eq 0) { $pw = Read-UiText "contrasena de $u" -Secret }
    return (New-Object System.Management.Automation.PSCredential($u, $pw))
}
#endregion

#region Barra de progreso (animada, con tiempo restante) y borrado en segundo plano
$Script:CanAnimate = $true
try { if ([Console]::IsOutputRedirected) { $Script:CanAnimate = $false } } catch { $Script:CanAnimate = $false }
$Script:Spin = '|', '/', '-', '\'
function Format-Eta([double]$Sec) {
    if ($Sec -lt 1) { return 'menos de 1 s' }
    $t = [TimeSpan]::FromSeconds([Math]::Ceiling($Sec))
    if ($t.TotalHours -ge 1) { return ('{0} h {1:00} min' -f [int][Math]::Floor($t.TotalHours), $t.Minutes) }
    if ($t.TotalMinutes -ge 1) { return ('{0} min {1:00} s' -f $t.Minutes, $t.Seconds) }
    return ('{0} s' -f $t.Seconds)
}
function Get-LineWidth { $w = 79; try { $w = [Console]::WindowWidth - 1 } catch {}; return [Math]::Max(40, $w) }
function Write-ProgressLine([double]$Frac, [double]$Eta, [string]$Text, [int]$Tick) {
    if (-not $Script:CanAnimate) { return }
    $Frac = [Math]::Max(0.0, [Math]::Min(1.0, $Frac))   # 1.0 y no 1: en 5.1, Min(1, 0.6) usa enteros y da 1
    $barW = 24; $full = [int][Math]::Floor($Frac * $barW)
    $etaTxt = if ($Frac -ge 1) { 'listo' } elseif ($Eta -lt 0) { 'calculando...' } else { 'quedan ~' + (Format-Eta $Eta) }
    $tail = ' {0,3:N0}%  {1}  {2} {3}' -f ($Frac * 100), $etaTxt, $(if ($Frac -ge 1) { ' ' } else { $Script:Spin[$Tick % 4] }), $Text
    $w = Get-LineWidth
    $room = $w - 3 - $barW
    if ($tail.Length -gt $room) { $tail = $tail.Substring(0, $room) }
    Write-Host "`r  " -NoNewline
    Write-Host ([string][char]0x2588 * $full) -ForegroundColor Green -NoNewline
    Write-Host ([string][char]0x2591 * ($barW - $full)) -ForegroundColor DarkGreen -NoNewline
    Write-Host $tail.PadRight($room) -ForegroundColor Gray -NoNewline
}
function Clear-ProgressLine { if ($Script:CanAnimate) { Write-Host ("`r" + (' ' * (Get-LineWidth)) + "`r") -NoNewline } }
# Borra UN elemento (corre en otro runspace mientras se dibuja la barra): devuelve Status ok / loaded / error y Notes
$Script:DeleteWorker = {
    param([string]$Kind, [string]$Sid, [string]$Path, [string]$LocalSid, [string]$PlKey)
    $r = [pscustomobject]@{ Status = 'ok'; Notes = @() }
    function Remove-FolderSafe([string]$P) {
        if (-not (Test-Path -LiteralPath $P)) { return $true }
        & cmd.exe /c "rd /s /q `"\\?\$P`"" 2>$null | Out-Null
        return -not (Test-Path -LiteralPath $P)
    }
    try {
        if ($Kind -eq 'carpeta suelta') {
            if (-not (Remove-FolderSafe $Path)) { $r.Status = 'error'; $r.Notes += "quedan ficheros en $Path" }
            return $r
        }
        if ($Path) {
            $cands = @(Get-CimInstance Win32_UserProfile -Filter "SID='$Sid'" -ErrorAction SilentlyContinue)
            $cur = @($cands | Where-Object { $_.LocalPath -eq $Path }) + $cands | Select-Object -First 1
            if ($cur -and $cur.Loaded) { $r.Status = 'loaded'; return $r }
            if ($cur) { try { Remove-CimInstance -InputObject $cur -ErrorAction Stop } catch { $r.Notes += "Remove-CimInstance: $($_.Exception.Message)" } }
            # Lo que Windows no pudo borrar (ficheros bloqueados, rutas largas): segunda pasada sobre carpeta y registro
            if ((Test-Path -LiteralPath $Path) -and -not (Remove-FolderSafe $Path)) { $r.Notes += "quedan ficheros en $Path" }
            $k = Join-Path $PlKey $Sid
            if (Test-Path $k) { Remove-Item $k -Recurse -Force -ErrorAction SilentlyContinue }
        }
        if ($LocalSid) { try { Remove-LocalUser -SID $LocalSid -ErrorAction Stop } catch { $r.Notes += "Remove-LocalUser: $($_.Exception.Message)" } }
    } catch { $r.Status = 'error'; $r.Notes += $_.Exception.Message }
    return $r
}
#endregion

# Cualquier error no previsto queda en el informe y en pantalla, y el resultado deja de ser OK
$Script:Unhandled = 0
$Script:TrustBroken = $false
$Script:PendingTaskName = 'NodeDeploy-Formateo-Pendientes'
$Error.Clear()
trap {
    $Script:Unhandled++
    Write-Log ('ERROR NO PREVISTO: {0} | {1}' -f $_.Exception.Message, ($_.InvocationInfo.PositionMessage -replace '\s+', ' ')) 'ERROR'
    Write-Host "  x Error no previsto: $($_.Exception.Message) (detalle en el informe)" -ForegroundColor Red
    continue
}

#region Modo de arranque (-Pendientes): lo lanza la tarea NodeDeploy-Formateo-Pendientes como SYSTEM, antes de que nadie
#        inicie sesion, para los perfiles que seguian en uso. Sin preguntas; informe propio en la carpeta de informes.
if ($Pendientes) {
    $plKey = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList'
    Write-Log "Formateo.ps1 (arranque) | equipo $env:COMPUTERNAME | usuario $env:USERNAME | pendientes: $Pendientes"
    $left = 0
    foreach ($sid in @($Pendientes -split '[,;\s]+' | Where-Object { $_ -match '^S-1-[\d-]+$' })) {
        $prof = Get-CimInstance Win32_UserProfile -Filter "SID='$sid'" -ErrorAction SilentlyContinue | Where-Object { $_.SID -eq $sid } | Select-Object -First 1
        $path = if ($prof) { $prof.LocalPath } else { (Get-ItemProperty (Join-Path $plKey $sid) -ErrorAction SilentlyContinue).ProfileImagePath }
        $acct = Get-AccountName $sid
        $name = if ($acct) { $acct } else { $sid }
        $localSid = if (Get-LocalUser -SID $sid -ErrorAction Ignore) { $sid } else { '' }
        $bak = Join-Path $plKey "$sid.bak"
        if (Test-Path $bak) { Remove-Item $bak -Recurse -Force -ErrorAction SilentlyContinue }
        # Sin perfil el worker solo borra la cuenta local (si la hay); con perfil, las dos cosas
        $res = & $Script:DeleteWorker 'perfil' $sid "$path" $localSid $plKey
        foreach ($note in $res.Notes) { Write-Log "$($name): $note" 'WARN' }
        $still = @()
        if (Get-CimInstance Win32_UserProfile -Filter "SID='$sid'" -ErrorAction SilentlyContinue) { $still += 'sigue el perfil' }
        if ($path -and (Test-Path -LiteralPath $path)) { $still += "queda la carpeta $path" }
        if (Get-LocalUser -SID $sid -ErrorAction Ignore) { $still += 'sigue la cuenta local' }
        if ($res.Status -eq 'ok' -and -not $still.Count) { Write-Log "$($name): borrado$(if ($path) { " ($path)" } else { ' (ya no tenia perfil)' })" 'OK' }
        else { $left++; Write-Log "$($name): no se pudo borrar ($($res.Status) $($still -join ', '))" 'ERROR' }
    }
    if (-not $left) {
        Unregister-ScheduledTask -TaskPath '\' -TaskName $Script:PendingTaskName -Confirm:$false -ErrorAction SilentlyContinue
        Write-Log "RESULTADO: OK. Perfiles pendientes borrados; tarea $($Script:PendingTaskName) quitada." 'OK'
        Remove-Item -LiteralPath $PSCommandPath -Force -ErrorAction SilentlyContinue
        $copyDir = Split-Path $PSCommandPath
        if ($copyDir -eq $Script:TaskCopyDir) {
            foreach ($d in @($copyDir, (Split-Path $copyDir))) {   # la carpeta y NodeDeploy, solo si quedan vacias
                if (-not (Get-ChildItem -LiteralPath $d -Force -ErrorAction SilentlyContinue)) { Remove-Item -LiteralPath $d -Force -ErrorAction SilentlyContinue }
            }
        }
        exit 0
    }
    Write-Log "RESULTADO: PARCIAL ($left sin borrar). La tarea se queda y lo reintenta en el proximo arranque." 'WARN'
    exit 1
}
#endregion

Write-Log "Formateo.ps1 | equipo $env:COMPUTERNAME | usuario $env:USERDOMAIN\$env:USERNAME | Simular=$Simular Si=$Si Conservar=$($Conservar -join ',') NuevoNombre=$NuevoNombre Dominio=$Dominio"
Write-UiRule 'formateo para otro usuario'

# 0) Comprobaciones previas
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { Say 'Hace falta ejecutarlo como administrador (Pincha_pa_formatear.bat lo pide solo).' 'ERROR'; exit 4 }

# ACL de carpeta solo para administradores: SYSTEM y Administradores control total, Usuarios lectura, sin herencia
function New-AdminOnlyAcl {
    $acl = New-Object Security.AccessControl.DirectorySecurity
    $acl.SetOwner([Security.Principal.SecurityIdentifier]'S-1-5-32-544')
    $acl.SetAccessRuleProtection($true, $false)
    $inh = [Security.AccessControl.InheritanceFlags]'ContainerInherit, ObjectInherit'
    foreach ($pair in @(@('S-1-5-18', 'FullControl'), @('S-1-5-32-544', 'FullControl'), @('S-1-5-32-545', 'ReadAndExecute'))) {
        $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new([Security.Principal.SecurityIdentifier]$pair[0],
            [Security.AccessControl.FileSystemRights]$pair[1], $inh, [Security.AccessControl.PropagationFlags]::None,
            [Security.AccessControl.AccessControlType]::Allow))
    }
    return $acl
}

$me       = [Security.Principal.WindowsIdentity]::GetCurrent()
$mySid    = $me.User.Value
$builtin  = Get-LocalUser -ErrorAction SilentlyContinue | Where-Object { $_.SID.Value -match '^S-1-5-21-.+-500$' } | Select-Object -First 1
$adminSid = if ($builtin) { $builtin.SID.Value } else { '' }
$machineSidPrefix = if ($adminSid) { $adminSid -replace '-500$', '-' } else { '' }
$sessionIsLocal = [bool]($machineSidPrefix -and $mySid.StartsWith($machineSidPrefix))
$Script:KeepNames = @($Conservar | ForEach-Object { "$_" -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
# Copia protegida del script para la tarea de SYSTEM. Carpeta en Program Files con ACL propia (SYSTEM y Administradores
# control total, Usuarios solo lectura, sin herencia); el fichero se crea de cero para que herede esa ACL. Antes de
# registrar la tarea se comprueba que nadie mas pueda escribir en la carpeta, en su padre ni en la copia.
function Test-AdminOnlyWrite([string]$P) {
    $okSids = @('S-1-5-18', 'S-1-5-32-544', 'S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464')  # SYSTEM, Administradores, TrustedInstaller
    $item = Get-Item -LiteralPath $P -Force -ErrorAction Stop
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { return "$P es un enlace (reparse point)" }
    $acl = Get-Acl -LiteralPath $P -ErrorAction Stop
    $owner = $acl.GetOwner([Security.Principal.SecurityIdentifier]).Value
    if ($okSids -notcontains $owner) { return "$P tiene como propietario $owner" }
    $write = [Security.AccessControl.FileSystemRights]'WriteData, AppendData, WriteExtendedAttributes, WriteAttributes, DeleteSubdirectoriesAndFiles, Delete, ChangePermissions, TakeOwnership'
    foreach ($rule in $acl.GetAccessRules($true, $true, [Security.Principal.SecurityIdentifier])) {
        if ($rule.AccessControlType -ne 'Allow' -or ($rule.FileSystemRights -band $write) -eq 0) { continue }
        # CREATOR OWNER solo heredable: afecta a lo que cree cada uno, y aqui solo pueden crear los administradores
        if ($rule.IdentityReference.Value -eq 'S-1-3-0' -and ($rule.PropagationFlags -band [Security.AccessControl.PropagationFlags]::InheritOnly)) { continue }
        if ($okSids -notcontains $rule.IdentityReference.Value) { return "$P deja escribir a $($rule.IdentityReference.Value)" }
    }
    return ''
}
function New-ProtectedTaskCopy {
    $dir = $Script:TaskCopyDir
    $parent = Split-Path $dir
    foreach ($d in @($parent, $dir)) {
        if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Path $d -ErrorAction Stop | Out-Null }
        # Nunca cambiar la ACL siguiendo un enlace
        if ((Get-Item -LiteralPath $d -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "$d es un enlace (reparse point)" }
    }
    Set-Acl -LiteralPath $dir -AclObject (New-AdminOnlyAcl) -ErrorAction Stop
    $copy = Join-Path $dir 'Formateo.ps1'
    if ($PSCommandPath -ne $copy) {
        if (Test-Path -LiteralPath $copy) { Remove-Item -LiteralPath $copy -Force -ErrorAction Stop }
        Copy-Item -LiteralPath $PSCommandPath -Destination $copy -ErrorAction Stop
    }
    foreach ($p in @($parent, $dir, $copy)) {
        $why = Test-AdminOnlyWrite $p
        if ($why) { throw "copia no protegida: $why" }
    }
    return $copy
}
function Test-ProfileExists([string]$Sid) {
    [bool](Get-CimInstance Win32_UserProfile -Filter "SID='$Sid'" -ErrorAction SilentlyContinue) -or
        (Test-Path (Join-Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList' $Sid))
}
function Get-PendingLabel([string]$Sid) { $n = Get-AccountName $Sid; if ($n) { $n } else { $Sid } }
# Registra (o rehace) la tarea de arranque con la copia protegida y esos SIDs. Si falla, no deja ninguna tarea:
# mejor sin tarea que con una de SYSTEM cuya copia no se pudo verificar.
function Set-PendingTask([string[]]$Sids) {
    try {
        $copy = New-ProtectedTaskCopy
        $arg = '-NoProfile -ExecutionPolicy Bypass -File "{0}" -Pendientes "{1}"' -f $copy, ($Sids -join ',')
        $reg = @{
            TaskName  = $Script:PendingTaskName
            TaskPath  = '\'
            Action    = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument $arg
            Trigger   = New-ScheduledTaskTrigger -AtStartup
            Principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
            Settings  = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Hours 2)
            Force     = $true
        }
        Register-ScheduledTask @reg -ErrorAction Stop | Out-Null
        Write-Log "Tarea de arranque $($Script:PendingTaskName): powershell.exe $arg"
        return [bool](Get-ScheduledTask -TaskPath '\' -TaskName $Script:PendingTaskName -ErrorAction SilentlyContinue)
    } catch {
        Write-Log "No se pudo programar el borrado al reiniciar: $($_.Exception.Message)" 'ERROR'
        if (Get-ScheduledTask -TaskPath '\' -TaskName $Script:PendingTaskName -ErrorAction SilentlyContinue) {
            try { Unregister-ScheduledTask -TaskPath '\' -TaskName $Script:PendingTaskName -Confirm:$false -ErrorAction Stop; Write-Log "Tarea $($Script:PendingTaskName) quitada" 'WARN' }
            catch { Write-Log "No se pudo quitar la tarea $($Script:PendingTaskName): $($_.Exception.Message)" 'ERROR' }
        }
        return $false
    }
}

# Tarea de una pasada anterior. Solo se fia de la propia: principal SYSTEM como cuenta de servicio (una cuenta normal no
# puede registrarla), una sola accion powershell.exe con exactamente la linea que genera Set-PendingTask y la copia
# protegida intacta. Esa (decision de un administrador) se deja como esta mientras esta pasada no borre cuentas; si las
# borra, manda lo que se decide ahora: se sustituye por lo que siga en uso (o se quita). Cualquier otra (de una version
# anterior con la copia en ProgramData, o creada por otro) se quita al momento sin heredar nada de su texto: sus perfiles,
# si siguen, salen en la lista y decide esta pasada. La copia vieja de ProgramData no se toca: sin tarea que la lance es
# inerte, y borrarla dentro de un arbol que un usuario controla podria seguir un enlace.
$ownTask = $false
$ownPending = @()
$Script:ForeignTaskRemoved = $false
$oldTask = Get-ScheduledTask -TaskPath '\' -TaskName $Script:PendingTaskName -ErrorAction SilentlyContinue
if ($oldTask) {
    $copyPath = Join-Path $Script:TaskCopyDir 'Formateo.ps1'
    $pattern = '^-NoProfile -ExecutionPolicy Bypass -File "' + [regex]::Escape($copyPath) + '" -Pendientes "(S-1-[\d-]+(?:,S-1-[\d-]+)*)"$'
    $oldActs = @($oldTask.Actions)
    $m = if ($oldActs.Count -eq 1) { [regex]::Match("$($oldActs[0].Arguments)", $pattern) } else { $null }
    $copyOk = $false
    try { $copyOk = (Test-Path -LiteralPath $copyPath) -and -not (Test-AdminOnlyWrite $copyPath) } catch { $copyOk = $false }
    $ownTask = [bool]($m -and $m.Success -and "$($oldActs[0].Execute)" -eq 'powershell.exe' -and $copyOk -and
        @('SYSTEM', 'NT AUTHORITY\SYSTEM', 'S-1-5-18') -contains "$($oldTask.Principal.UserId)" -and "$($oldTask.Principal.LogonType)" -eq 'ServiceAccount')
    if ($ownTask) {
        $ownPending = @($m.Groups[1].Value -split ',' | Where-Object { Test-ProfileExists $_ })
        Write-Log "Tarea $($Script:PendingTaskName) de una pasada anterior (propia): $($oldActs[0].Arguments)"
        if ($ownPending.Count) { Say "Ya hay borrado programado al reiniciar, de una pasada anterior: $(@($ownPending | ForEach-Object { Get-PendingLabel $_ }) -join ', '). Si esta pasada borra cuentas, manda lo que elijas ahora." 'WARN' }
    } elseif ($Simular) {
        Say "Hay una tarea $($Script:PendingTaskName) que no es de esta version; la pasada real la quita (sus perfiles, si siguen, salen en la lista)." 'WARN'
    } else {
        try {
            Unregister-ScheduledTask -TaskPath '\' -TaskName $Script:PendingTaskName -Confirm:$false -ErrorAction Stop
            $Script:ForeignTaskRemoved = $true
            Write-Log "Quitada la tarea $($Script:PendingTaskName) que no es de esta version: $($oldTask.Principal.UserId) | $($oldActs | ForEach-Object { "$($_.Execute) $($_.Arguments)" })" 'WARN'
            Say "Quitada una tarea $($Script:PendingTaskName) antigua o ajena; sus perfiles, si siguen, salen en la lista." 'WARN'
        } catch { Write-Log "No se pudo quitar la tarea $($Script:PendingTaskName): $($_.Exception.Message)" 'ERROR'; $Script:Unhandled++ }
    }
}
# Para los mensajes de salida sin cambios: lo que si ha pasado o sigue programado
function Get-StateNote {
    $n = ''
    if ($Script:ForeignTaskRemoved) { $n += ' Solo se quito la tarea antigua de borrado al reiniciar.' }
    if ($ownPending.Count) { $n += " Sigue programado el borrado al reiniciar de: $(@($ownPending | ForEach-Object { Get-PendingLabel $_ }) -join ', ')." }
    return $n
}
$cs = Get-CimInstance Win32_ComputerSystem
$curDomain = if ($cs.PartOfDomain) { $cs.Domain.ToLower() } else { $null }
$freeBefore = [double](Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$env:SystemDrive'").FreeSpace
Write-UiOk 'sesion' "$($me.Name)$(if ($mySid -eq $adminSid) { ' (Administrador local)' })"
Write-UiOk 'equipo' "$env:COMPUTERNAME | $(if ($curDomain) { "dominio $curDomain" } else { 'sin dominio' })"
Write-Log "Equipo: $env:COMPUTERNAME | dominio: $(if ($curDomain) { $curDomain } else { 'no' }) | sesion local: $sessionIsLocal"
if ($mySid -ne $adminSid) { Say "La sesion abierta es $($me.Name), no el Administrador local: esa cuenta se queda. Lo normal es entrar como Administrador." 'WARN' }

#region Accion 1: localizar cuentas y perfiles
function Find-Accounts {
    $profiles = @(Get-CimInstance Win32_UserProfile -ErrorAction SilentlyContinue | Where-Object { -not $_.Special -and $_.LocalPath -and $_.SID -match '^S-1-(5-21|12-1)-' })
    $locals   = @(Get-LocalUser -ErrorAction SilentlyContinue)
    $items = New-Object System.Collections.Generic.List[object]
    $kept  = New-Object System.Collections.Generic.List[string]
    $skipReason = {
        param([string]$Sid, [string]$Account, [string]$Path)
        if ($Sid -eq $mySid) { return 'tu sesion' }
        if ($Sid -eq $adminSid) { return 'Administrador local' }
        if ($Sid -match '-(501|503|504)$' -and $machineSidPrefix -and $Sid.StartsWith($machineSidPrefix)) { return 'cuenta interna de Windows' }
        if (Test-Keep $Account $Path) { return '-Conservar' }
        return ''
    }
    foreach ($prof in $profiles) {
        $acct  = Get-AccountName $prof.SID
        $local = $locals | Where-Object { $_.SID.Value -eq $prof.SID } | Select-Object -First 1
        $isMachine = [bool]($machineSidPrefix -and $prof.SID.StartsWith($machineSidPrefix))
        $label = if ($acct) { $acct } elseif ($Script:TrustBroken -and -not $isMachine -and $prof.SID -like 'S-1-5-21-*') { '(dominio, sin resolver) ' + (Split-Path $prof.LocalPath -Leaf) } else { '(cuenta que ya no existe) ' + (Split-Path $prof.LocalPath -Leaf) }
        $why = & $skipReason $prof.SID $acct $prof.LocalPath
        if ($why) { $kept.Add("$label ($why)"); continue }
        $kind = if ($local) { 'cuenta local + perfil' } elseif ($prof.SID -match '^S-1-12-1-') { 'perfil (cuenta de Entra: no se toca)' } elseif ($acct -or $label -like '(dominio*') { 'perfil (cuenta de dominio: no se toca)' } else { 'perfil huerfano' }
        $items.Add([pscustomobject]@{ Label = $label; Kind = $kind; Sid = $prof.SID; Path = $prof.LocalPath; Local = $local; Loaded = [bool]$prof.Loaded
                                      LastUse = $prof.LastUseTime; Bytes = (Get-FolderBytes $prof.LocalPath) })
    }
    foreach ($u in $locals) {
        if ($profiles.SID -contains $u.SID.Value) { continue }
        $why = & $skipReason $u.SID.Value "$env:COMPUTERNAME\$($u.Name)" $null
        if ($why) { if ($why -ne 'cuenta interna de Windows') { $kept.Add("$env:COMPUTERNAME\$($u.Name) ($why)") }; continue }
        $items.Add([pscustomobject]@{ Label = "$env:COMPUTERNAME\$($u.Name)"; Kind = 'cuenta local sin perfil'; Sid = $u.SID.Value; Path = $null; Local = $u
                                      Loaded = $false; LastUse = $u.LastLogon; Bytes = 0 })
    }
    $usersDir = Join-Path $env:SystemDrive 'Users'
    $allPaths = @(Get-CimInstance Win32_UserProfile -ErrorAction SilentlyContinue | ForEach-Object { "$($_.LocalPath)".TrimEnd('\') })
    foreach ($o in @(Get-ChildItem -LiteralPath $usersDir -Directory -Force -ErrorAction SilentlyContinue | Where-Object {
            $_.Name -notin 'Public', 'Default', 'Default User', 'All Users' -and -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) -and
            ($allPaths -notcontains $_.FullName.TrimEnd('\')) -and -not (Test-Keep $null $_.FullName) })) {
        $items.Add([pscustomobject]@{ Label = $o.FullName; Kind = 'carpeta suelta'; Sid = $null; Path = $o.FullName; Local = $null; Loaded = $false
                                      LastUse = $o.LastWriteTime; Bytes = (Get-FolderBytes $o.FullName) })
    }
    # .ToArray() y no @(): en Windows PowerShell 5.1, @(List[object]) con objetos falla con "Los tipos de argumentos
    # no coinciden" (visto en un portatil el 2026-12-21)
    return [pscustomobject]@{ Items = $items.ToArray(); Kept = $kept.ToArray() }
}
function Show-Accounts($Found) {
    Write-UiRule 'cuentas y perfiles'
    Write-Log '== CUENTAS Y PERFILES =='
    foreach ($k in $Found.Kept) { Write-UiOk 'se queda' $k; Write-Log "Se queda: $k" }
    if (-not $Found.Items.Count) { Write-Host ''; Say 'No hay cuentas ni perfiles de otros usuarios que borrar.' 'OK'; return }
    Write-Host ''
    for ($i = 0; $i -lt $Found.Items.Count; $i++) {
        $it = $Found.Items[$i]
        $last = if ($it.LastUse) { ([datetime]$it.LastUse).ToString('yyyy-MM-dd') } else { 'nunca' }
        Write-Host ('   {0,2}  ' -f ($i + 1)) -ForegroundColor DarkGreen -NoNewline
        Write-Host ('{0,-34} ' -f $it.Label) -ForegroundColor Green -NoNewline
        Write-Host ('{0,-38} {1,9}  {2}{3}' -f $it.Kind, (Format-Size $it.Bytes), $last, $(if ($it.Loaded) { '  [sesion abierta: se cierra]' } else { '' })) -ForegroundColor DarkGray
        Write-Log ("[{0}] {1} | {2} | {3} | {4} | {5} | ultimo uso {6}" -f ($i + 1), $it.Label, $it.Kind, $it.Sid, $it.Path, (Format-Size $it.Bytes), $last)
    }
}
#endregion

# Simulacion: lo que hay, sin preguntar nada
if ($Simular) {
    Write-Host ''
    Write-UiNote 'localizando cuentas y perfiles...'
    Show-Accounts (Find-Accounts)
    $dl = @(Get-DomainList)
    Write-Host ''
    Write-UiOk 'nombre del equipo' $env:COMPUTERNAME
    Write-UiOk 'dominio' $(if ($curDomain) { $curDomain } else { 'sin dominio' })
    Write-UiNote "sedes en Dominios.txt: $(if ($dl.Count) { ($dl | ForEach-Object { "$($_.Name) ($($_.Domain))" }) -join ', ' } else { 'no encontrado (el dominio se escribiria a mano)' })"
    Write-Host ''
    Say "Simulacion: no se ha cambiado nada. Informe: $Script:LogFile" 'OK'
    Save-ReportCopy
    exit 10
}

# 1) Que hacer: acciones opcionales, sueltas o juntas
$acts = @()
if ($Si) {
    if ($Dominio) { Say 'El cambio de dominio pide credenciales: no va con -Si.' 'ERROR'; exit 2 }
    $acts = @(1) + @(if ($NuevoNombre) { 2 })
} else {
    if ([Console]::IsInputRedirected) { Say "Sin consola para preguntar y sin -Si: no se cambia nada.$(Get-StateNote)" 'WARN'; exit 5 }
    Write-UiRule 'que hago'
    Write-UiOption '1' 'borrar cuentas y perfiles de usuarios anteriores'
    Write-UiOption '2' 'cambiar el nombre del equipo' "(ahora $env:COMPUTERNAME)"
    Write-UiOption '3' 'cambiar de dominio' "(ahora $(if ($curDomain) { $curDomain } else { 'sin dominio' }))"
    Write-UiOption '0' 'salir'
    $pre = @(if ($NuevoNombre) { 2 }) + @(if ($Dominio) { 3 })
    $sel = $null
    while ($null -eq $sel) {
        $txt = Read-UiText 'una o varias (p. ej. 1 o 1,2,3)'
        if (-not $txt) { continue }   # Enter suelto (o una tecla que llego antes): se vuelve a preguntar
        if ($txt -eq '0') { Say "Salir: no se ha cambiado nada.$(Get-StateNote)" 'WARN'; exit 5 }
        $sel = ConvertFrom-Selection $txt 3
        if ($null -eq $sel) { Write-UiWarn 'escribe 1, 2, 3 (o varias separadas por coma) o 0' }
    }
    $acts = @(@($sel) + $pre | Sort-Object -Unique)
}
Write-Log "Acciones: $($acts -join ',')"

# 1a) Cuentas y perfiles
$toDelete = @()
$opt = ''
if ($acts -contains 1) {
    Write-Host ''
    Write-UiNote 'localizando cuentas y perfiles...'
    $found = Find-Accounts
    Show-Accounts $found
    if ($Script:TrustBroken) { Say 'El equipo ha perdido la relacion de confianza con el dominio (no resuelve algunas cuentas de dominio). Se puede borrar igual; para arreglarla: opcion 3 (volver a unirlo) o Test-ComputerSecureChannel -Repair -Credential DOMINIO\usuario.' 'WARN' }
    $items = $found.Items
    if ($items.Count) {
        if ($Si) {
            $chosen = @(0..($items.Count - 1))
        } else {
            Write-Host ''
            Write-UiOption '1' 'borrar todo lo de la lista'
            Write-UiOption '2' 'elegir que borrar'
            Write-UiOption '0' 'nada'
            while ($opt -notin '0', '1', '2') { $opt = Read-UiText 'opcion'; if ($opt -and $opt -notin '0', '1', '2') { Write-UiWarn 'escribe 1, 2 o 0' } }
            $chosen = @()
            if ($opt -eq '1') { $chosen = @(0..($items.Count - 1)) }
            elseif ($opt -eq '2') {
                $s2 = $null
                while ($null -eq $s2) {
                    $txt = Read-UiText 'numeros a borrar (p. ej. 1,3 o 2-4; 0 = nada)'
                    if ($txt -eq '0') { $s2 = @(); break }
                    $s2 = ConvertFrom-Selection $txt $items.Count
                    if ($null -eq $s2) { Write-UiWarn "no valido: numeros de la lista entre 1 y $($items.Count)" }
                }
                $chosen = @($s2 | ForEach-Object { $_ - 1 })
            }
        }
        $toDelete = @($chosen | ForEach-Object { $items[$_] })
        Write-Log "Cuentas: opcion $opt | elegidos: $((@($chosen | ForEach-Object { $_ + 1 })) -join ',')"
    }
}

# 1b) Nombre del equipo
$newName = ''
if ($acts -contains 2) {
    if ($NuevoNombre) {
        $newName = Resolve-NewComputerName $NuevoNombre $env:COMPUTERNAME
        if ($null -eq $newName) { Say "Nombre nuevo no valido: '$NuevoNombre' (max. 15 letras, numeros o guion)." 'ERROR'; exit 2 }
    } else {
        Write-UiRule 'nombre del equipo'
        $hint = if ($env:COMPUTERNAME -match '^([A-Za-z0-9]+)-') { "; sin guion se queda el prefijo: JuanPerez = $($matches[1])-JuanPerez" } else { '' }
        Write-UiNote "Enter = dejar $env:COMPUTERNAME$hint (max. 15 caracteres)"
        $newName = $null
        while ($null -eq $newName) {
            $newName = Resolve-NewComputerName (Read-UiText 'nombre nuevo') $env:COMPUTERNAME
            if ($null -eq $newName) { Write-UiWarn 'no valido: max. 15 caracteres, letras, numeros o guion' }
        }
    }
    if ($newName -ieq $env:COMPUTERNAME) { $newName = '' }
}

# 1c) Dominio
$targetDomain = $null      # $null = no cambiar; 'no' = sacarlo a grupo de trabajo; si no, el dominio
$joinCred = $null; $unjoinCred = $null
if ($acts -contains 3) {
    Write-UiRule 'dominio'
    if (-not $sessionIsLocal) {
        Say "Para cambiar de dominio entra con el Administrador local: con la sesion de $($me.Name), al salir del dominio no se podria volver a entrar. Se omite." 'WARN'
    } else {
        $list = @(Get-DomainList)
        $ans = $null
        if ($Dominio) { $ans = Resolve-DomainAnswer $Dominio $list }
        if (-not $ans -or $ans -eq '*manual') {
            if (-not $ans) {
                for ($i = 0; $i -lt $list.Count; $i++) { Write-UiOption "$($i + 1)" $list[$i].Name "$($list[$i].Domain)$(if ($list[$i].Domain -eq $curDomain) { '  (el actual)' })" }
                Write-UiOption "$($list.Count + 1)" 'Otro' 'escribirlo a mano'
                Write-UiOption '0' 'Sin dominio' 'sacarlo a grupo de trabajo'
                while (-not $ans) { $ans = Resolve-DomainAnswer (Read-UiText 'numero (o el dominio)') $list; if (-not $ans) { Write-UiWarn 'no valido: el numero de la lista o un dominio con punto' } }
            }
            while (-not $ans -or $ans -eq '*manual') {
                $ans = Resolve-DomainAnswer (Read-UiText 'dominio (p. ej. empresa.local; no = sin dominio)') @()
                if (-not $ans) { Write-UiWarn 'no valido: el dominio con punto, o no' }
            }
        }
        if ($ans -eq 'no' -and -not $curDomain) { Write-UiNote 'ya esta sin dominio: no se cambia' }
        elseif ($ans -ne 'no' -and $ans -eq $curDomain) { Write-UiNote "ya esta en $curDomain`: no se cambia" }
        else {
            $targetDomain = $ans
            if ($targetDomain -ne 'no') { $joinCred = Read-DomainCredential $targetDomain '(con permiso para unir equipos)' }
            if ($curDomain) {
                if ($targetDomain -eq 'no') { $unjoinCred = Read-DomainCredential $curDomain '(con permiso para sacar el equipo)' }
                else {
                    Write-UiNote "para sacarlo de $curDomain`: Enter = el mismo usuario de $targetDomain"
                    $u = Read-UiText "usuario de $curDomain"
                    if ($u) {
                        if ($u -notmatch '[\\@]') { $u = "$curDomain\$u" }
                        $pw = $null; while (-not $pw -or $pw.Length -eq 0) { $pw = Read-UiText "contrasena de $u" -Secret }
                        $unjoinCred = New-Object System.Management.Automation.PSCredential($u, $pw)
                    } else { $unjoinCred = $joinCred }
                }
            }
        }
    }
}
# En dominio, renombrar sin cambiar de dominio pide credenciales del dominio actual
$renameCred = $null
if ($newName -and $curDomain -and -not $targetDomain) {
    if ($Si) { Say 'En dominio, renombrar pide credenciales: no va con -Si.' 'ERROR'; exit 2 }
    $renameCred = Read-DomainCredential $curDomain '(con permiso para renombrar equipos)'
}

# 2) Plan
Write-UiRule 'plan'
Write-Log '== PLAN =='
$totalBytes = 0
foreach ($d in $toDelete) {
    Write-Host "    - borrar $($d.Label)  ($($d.Kind))" -ForegroundColor Yellow
    Write-Log "Borrar: $($d.Label) | $($d.Kind) | $($d.Path)"
    if ($d.Bytes -gt 0) { $totalBytes += $d.Bytes }
}
if ($acts -contains 1 -and -not $toDelete.Count) { Write-UiNote 'no se borra ninguna cuenta ni perfil' }
if ($toDelete.Count) { Write-UiOk 'se libera aprox.' (Format-Size $totalBytes) }
if ($newName) { Write-UiOk 'nombre del equipo' "$env:COMPUTERNAME -> $newName (al reiniciar)"; Write-Log "Renombrar: $env:COMPUTERNAME -> $newName" }
if ($targetDomain) {
    $dTxt = if ($targetDomain -eq 'no') { "$curDomain -> sin dominio (WORKGROUP)" } elseif ($curDomain) { "$curDomain -> $targetDomain" } else { "sin dominio -> $targetDomain" }
    Write-UiOk 'dominio' "$dTxt (al reiniciar)"; Write-Log "Dominio: $dTxt | usuario $(if ($joinCred) { $joinCred.UserName }) | saca $(if ($unjoinCred) { $unjoinCred.UserName })"
}
if (-not $toDelete.Count -and -not $newName -and -not $targetDomain) {
    Write-Host ''
    if ($Script:Unhandled) { Say "RESULTADO: FALLO. Hubo $($Script:Unhandled) error(es) no previsto(s): mira el informe." 'ERROR'; Say "Informe: $Script:LogFile"; Save-ReportCopy; exit 1 }
    if ($ownTask -and $acts -contains 1 -and -not $Simular) {
        # Se ha decidido sobre las cuentas y no se borra ninguna: tampoco las de la pasada anterior
        Unregister-ScheduledTask -TaskPath '\' -TaskName $Script:PendingTaskName -Confirm:$false -ErrorAction SilentlyContinue
        if ($ownPending.Count) { Say "Cancelado el borrado al reiniciar de la pasada anterior: $(@($ownPending | ForEach-Object { Get-PendingLabel $_ }) -join ', ')." 'WARN' }
        Write-Log "Tarea $($Script:PendingTaskName) de la pasada anterior quitada: en esta no se borra ninguna cuenta"
        $ownPending = @()
    }
    if ($ownPending.Count) {
        Say 'RESULTADO: PENDIENTE DE REINICIO. Lo de la pasada anterior se borra solo al arrancar.' 'OK'; Save-ReportCopy; exit 3
    }
    Say 'RESULTADO: nada que hacer.' 'OK'; Save-ReportCopy; exit 5
}

# Confirmacion: no hace falta con "1 = todo" solo; con eleccion a mano o cambio de dominio, SI escrito
if (-not $Si -and (($opt -eq '2' -and $toDelete.Count) -or $targetDomain)) {
    Write-Host ''
    if ($toDelete.Count) { Write-Host '  Lo borrado no se puede recuperar.' -ForegroundColor Red }
    if ((Read-UiText 'escribe SI para aplicar lo de arriba (otra cosa cancela)') -cne 'SI') { Say "Cancelado: no se ha cambiado nada.$(Get-StateNote)" 'WARN'; exit 5 }
}
Write-Log 'Confirmado'
Write-UiRule 'aplicando'

$errors  = New-Object System.Collections.Generic.List[string]
$skipped = New-Object System.Collections.Generic.List[string]
$warns   = New-Object System.Collections.Generic.List[string]
$plKey = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList'

# 3a) Cerrar las sesiones de los usuarios que se borran
$loaded = @($toDelete | Where-Object Loaded)
if ($loaded.Count) {
    Write-UiNote 'cerrando las sesiones abiertas de esos usuarios...'
    foreach ($s in @(Get-OtherSessions)) {
        if (@($loaded | Where-Object { ($_.Label -split '\\')[-1] -ieq $s.User -or ($_.Path -and (Split-Path $_.Path -Leaf) -ieq $s.User) }).Count) {
            & logoff.exe $s.Id 2>$null; Say "Sesion de $($s.User) cerrada (id $($s.Id))" 'OK'
        }
    }
    $ls = @($loaded | ForEach-Object { $_.Sid })
    # Tras cerrar la sesion, Windows tarda en soltar el perfil (OneDrive, indexador, antivirus): hasta 90 s. Lo que siga
    # en uso se borra al reiniciar (3d-bis).
    $sw0 = [Diagnostics.Stopwatch]::StartNew()
    while ($sw0.Elapsed.TotalSeconds -lt 90) {
        if (-not @(Get-CimInstance Win32_UserProfile -ErrorAction SilentlyContinue | Where-Object { $_.Loaded -and $ls -contains $_.SID }).Count) { break }
        if ($Script:CanAnimate) { Write-Host ("`r  esperando a que Windows suelte el perfil... {0,2} s de 90 " -f [int]$sw0.Elapsed.TotalSeconds) -NoNewline -ForegroundColor DarkGray }
        Start-Sleep -Seconds 2
    }
    Clear-ProgressLine
    Write-Log "Espera a que se suelten los perfiles: $([int]$sw0.Elapsed.TotalSeconds) s"
}

# 3b) Entradas .bak antes que los perfiles: con una .bak, WMI devuelve DOS perfiles para el mismo SID (el de la .bak
#     no se puede borrar y se leia como "en uso"; probado en el laboratorio). En un perfil temporal la .bak es la del
#     perfil de verdad: su carpeta ya no es de ningun perfil y sale en la lista como carpeta suelta.
$delSids = @($toDelete | Where-Object Sid | ForEach-Object { $_.Sid })
foreach ($b in @(Get-ChildItem $plKey -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -match '^(S-1-[\d-]+)\.bak$' -and $delSids -contains $matches[1] })) {
    Remove-Item $b.PSPath -Recurse -Force -ErrorAction SilentlyContinue; Write-Log "Entrada de perfil temporal borrada: $($b.PSChildName)"
}

# 3c) Borrar: perfil (si tiene), carpeta suelta, cuenta local. Cada elemento se borra en segundo plano y aqui se
#     dibuja la barra: avance = espacio que se va liberando en C: frente al tamano medido de lo elegido.
$weights = @($toDelete | ForEach-Object { [Math]::Max([double]$_.Bytes, 0.0) + 64MB })   # +64 MB: lo que no ocupa tambien avanza
$total = 0.0; foreach ($w in $weights) { $total += $w }
$drive = New-Object IO.DriveInfo $env:SystemDrive
$doneW = 0.0; $tick = 0
$sw = [Diagnostics.Stopwatch]::StartNew()
Write-Log "Borrado: $($toDelete.Count) elementos, $(Format-Size $total) estimados"
for ($n = 0; $n -lt $toDelete.Count; $n++) {
    $d = $toDelete[$n]
    $free0 = [double]$drive.TotalFreeSpace
    $localSid = if ($d.Local) { $d.Local.SID.Value } else { '' }
    $ps = [powershell]::Create()
    [void]$ps.AddScript($Script:DeleteWorker).AddArgument($d.Kind).AddArgument("$($d.Sid)").AddArgument("$($d.Path)").AddArgument($localSid).AddArgument($plKey)
    $async = $ps.BeginInvoke()   # no $h: PowerShell no distingue mayusculas y $H es el simbolo de los titulos
    while (-not $async.IsCompleted) {
        $freed = [Math]::Max(0.0, [double]$drive.TotalFreeSpace - $free0)
        $frac = ($doneW + [Math]::Min($freed, [double]$weights[$n] * 0.97)) / $total
        $secs = $sw.Elapsed.TotalSeconds
        $eta = if ($secs -ge 3 -and $frac -gt 0.02) { $secs * (1 - $frac) / $frac } else { -1 }
        Write-ProgressLine $frac $eta "$($d.Label) ($($n + 1) de $($toDelete.Count))" $tick
        $tick++; Start-Sleep -Milliseconds 150
    }
    $res = $null
    try { $out = $ps.EndInvoke($async); if ($out.Count) { $res = $out[0] } } catch { Write-Log "$($d.Label): $($_.Exception.Message)" 'ERROR' }
    foreach ($e in $ps.Streams.Error) { Write-Log "$($d.Label): $e" 'WARN' }
    $ps.Dispose()
    if (-not $res) { $res = [pscustomobject]@{ Status = 'error'; Notes = @('el borrado no devolvio resultado') } }
    foreach ($note in $res.Notes) { Write-Log "$($d.Label): $note" 'WARN' }
    $doneW += $weights[$n]
    Clear-ProgressLine
    switch ($res.Status) {
        'loaded' {
            $skipped.Add($d.Sid)
            # La cuenta local no se borra hasta que se borre el perfil, pero se desactiva ya: nadie entra con ella mientras
            if ($localSid) {
                try { Disable-LocalUser -SID $localSid -ErrorAction Stop; Write-Log "$($d.Label): cuenta local desactivada hasta el borrado" }
                catch { Write-Log "$($d.Label): no se pudo desactivar la cuenta local: $($_.Exception.Message)" 'ERROR'; $errors.Add($d.Label) }
            }
            Say "$($d.Label): el perfil sigue en uso; no se borra todavia$(if ($localSid) { ' (cuenta desactivada)' })." 'WARN'
        }
        'error'  { $errors.Add($d.Label); Say "$($d.Label): no se pudo borrar entero ($($res.Notes -join '; '))" 'ERROR' }
        default  { Say "$($d.Label): borrado ($($d.Kind)$(if ($d.Bytes -gt 0) { ', ' + (Format-Size $d.Bytes) }))" 'OK' }
    }
}
if ($toDelete.Count) {
    Write-ProgressLine 1 0 "hecho en $(Format-Eta $sw.Elapsed.TotalSeconds)" 0
    if ($Script:CanAnimate) { Write-Host '' }
    Write-Log "Borrado terminado en $([int]$sw.Elapsed.TotalSeconds) s"
}

# 3d) Papelera de lo que ya no tiene perfil
if ($delSids.Count) {
    $liveSids = @(Get-CimInstance Win32_UserProfile -ErrorAction SilentlyContinue | ForEach-Object { $_.SID })
    foreach ($drv in @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' -ErrorAction SilentlyContinue)) {
        Get-ChildItem -LiteralPath (Join-Path "$($drv.DeviceID)\" '$Recycle.Bin') -Directory -Force -ErrorAction SilentlyContinue |
            Where-Object { $delSids -contains $_.Name -and $liveSids -notcontains $_.Name } |
            ForEach-Object { if (Remove-FolderSafe $_.FullName) { Write-Log "Papelera borrada: $($_.FullName)" } }
    }
}


# 3d-bis) Perfiles que siguen en uso: se borran solos al reiniciar, antes de que nadie inicie sesion. Tarea de arranque
#         como SYSTEM con una copia protegida de este script; al terminar bien se borran la tarea y la copia.
#         Si esta pasada ha borrado cuentas, manda lo que se ha decidido ahora: la tarea propia de una pasada anterior se
#         sustituye por lo que siga en uso, o se quita. Si no ha borrado cuentas (solo nombre o dominio), sigue la de antes.
$pendAll = @()
$pendingTask = $false
if ($acts -contains 1) {
    $pendAll = @($skipped)
    if ($pendAll.Count) {
        $names = @($toDelete | Where-Object { $skipped -contains $_.Sid } | ForEach-Object { $_.Label }) -join ', '
        $pendingTask = Set-PendingTask $pendAll
        if ($pendingTask) { Say "$($names): seguia en uso; se borra solo al reiniciar, antes de que nadie inicie sesion (informe aparte en $logDir)." 'WARN' }
        else { Say "$($names): no se pudo programar el borrado al reiniciar; reinicia y vuelve a lanzarlo." 'ERROR' }
    } elseif ($ownTask) {
        Unregister-ScheduledTask -TaskPath '\' -TaskName $Script:PendingTaskName -Confirm:$false -ErrorAction SilentlyContinue
        Write-Log "Tarea $($Script:PendingTaskName) de la pasada anterior quitada: en esta no queda nada en uso"
    }
} elseif ($ownPending.Count) {
    $pendAll = $ownPending
    $pendingTask = [bool](Get-ScheduledTask -TaskPath '\' -TaskName $Script:PendingTaskName -ErrorAction SilentlyContinue)
}

# 3e) Dominio y nombre: lo ultimo (como en NodeDeploy). Con los dos a la vez, en un solo paso.
$renameOk = $true; $domainOk = $true
if ($targetDomain -and $targetDomain -ne 'no') {
    # Si la red acaba de cambiar, el dominio tarda unos segundos en resolver (igual que Finalize.ps1)
    for ($i = 0; $i -lt 18 -and -not (Resolve-DnsName -Name $targetDomain -ErrorAction SilentlyContinue); $i++) { Start-Sleep -Seconds 5 }
    $ac = @{ DomainName = $targetDomain; Credential = $joinCred; Force = $true; ErrorAction = 'Stop'; WarningAction = 'SilentlyContinue' }
    if ($curDomain -and $unjoinCred) { $ac.UnjoinDomainCredential = $unjoinCred }
    if ($newName) { $ac.NewName = $newName }
    try {
        Add-Computer @ac
        Say "Equipo unido a $targetDomain$(if ($newName) { " con el nombre $newName" }) (al reiniciar)" 'OK'
    } catch {
        $domainOk = $false; if ($newName) { $renameOk = $false }
        Say "No se pudo unir a $targetDomain`: $($_.Exception.Message)" 'ERROR'
    }
} elseif ($targetDomain -eq 'no') {
    try {
        Remove-Computer -UnjoinDomainCredential $unjoinCred -WorkgroupName 'WORKGROUP' -Force -ErrorAction Stop -WarningAction SilentlyContinue
        Say "Equipo sacado de $curDomain (grupo de trabajo WORKGROUP, al reiniciar)" 'OK'
    } catch { $domainOk = $false; Say "No se pudo sacar de $curDomain`: $($_.Exception.Message)" 'ERROR' }
    if ($newName -and $domainOk) {
        try { Rename-Computer -NewName $newName -Force -ErrorAction Stop -WarningAction SilentlyContinue; Say "Equipo renombrado a $newName (al reiniciar)" 'OK' }
        catch { $renameOk = $false; Say "No se pudo renombrar: $($_.Exception.Message)" 'ERROR' }
    }
} elseif ($newName) {
    try {
        if ($renameCred) { Rename-Computer -NewName $newName -DomainCredential $renameCred -Force -ErrorAction Stop -WarningAction SilentlyContinue }
        else { Rename-Computer -NewName $newName -Force -ErrorAction Stop -WarningAction SilentlyContinue }
        Say "Equipo renombrado a $newName (al reiniciar)" 'OK'
    } catch { $renameOk = $false; Say "No se pudo renombrar: $($_.Exception.Message)" 'ERROR' }
}

# 4) Verificacion: se relee el estado real
Write-UiRule 'verificacion'
$after = @(Get-CimInstance Win32_UserProfile -ErrorAction SilentlyContinue)
$vfail = New-Object System.Collections.Generic.List[string]
foreach ($d in $toDelete) {
    if ($d.Sid -and $skipped -contains $d.Sid) { continue }
    $left = @()
    if ($d.Sid -and ($after | Where-Object SID -eq $d.Sid)) { $left += 'sigue el perfil' }
    if ($d.Sid -and (Test-Path (Join-Path $plKey $d.Sid))) { $left += 'sigue en el registro' }
    if ($d.Path -and (Test-Path -LiteralPath $d.Path)) { $left += "queda la carpeta $($d.Path)" }
    if ($d.Local -and (Get-LocalUser -SID $d.Local.SID -ErrorAction Ignore)) { $left += 'sigue la cuenta local' }
    if ($left) { $vfail.Add("$($d.Label): $($left -join ', ')") }
}
if ($newName -and $renameOk) {
    $pending = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\ComputerName\ComputerName' -ErrorAction SilentlyContinue).ComputerName
    if ($pending -ine $newName) { $vfail.Add("el nombre pendiente es '$pending', no '$newName'") }
}
if ($targetDomain -and $domainOk) {
    # Lo que Windows deja escrito tras unir/sacar (lo definitivo se ve al reiniciar): aviso, no fallo
    $csNow = Get-CimInstance Win32_ComputerSystem
    $nv = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters' -ErrorAction SilentlyContinue).'NV Domain'
    $okDom = if ($targetDomain -eq 'no') { -not $csNow.PartOfDomain } else { ($csNow.Domain -ieq $targetDomain) -or ($nv -ieq $targetDomain) }
    if ($okDom) { Say "Dominio comprobado: $(if ($targetDomain -eq 'no') { 'sin dominio' } else { $targetDomain })" 'OK' }
    else { $warns.Add('dominio'); Say "Windows aun no muestra el cambio de dominio (dice '$($csNow.Domain)'); se confirma al reiniciar." 'WARN' }
}
foreach ($v in $vfail) { Say $v 'ERROR' }
$freeAfter = [double](Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$env:SystemDrive'").FreeSpace
Write-Host ''
if ($acts -contains 1) {
    Write-UiOk 'borrado' "$($toDelete.Count - $skipped.Count - $errors.Count) de $($toDelete.Count)"
    Write-UiOk 'espacio liberado' (Format-Size ([Math]::Max(0.0, $freeAfter - $freeBefore)))
}
if ($newName) { Write-UiOk 'nombre del equipo' $(if ($renameOk) { "$newName al reiniciar" } else { "sigue $env:COMPUTERNAME" }) }
if ($targetDomain) { Write-UiOk 'dominio' $(if (-not $domainOk) { "sigue $(if ($curDomain) { $curDomain } else { 'sin dominio' })" } elseif ($targetDomain -eq 'no') { 'sin dominio al reiniciar' } else { "$targetDomain al reiniciar" }) }
Write-Log "Libre en C: antes $(Format-Size $freeBefore), despues $(Format-Size $freeAfter)"
$restOk = (-not $vfail.Count) -and (-not $errors.Count) -and $renameOk -and $domainOk -and (-not $Script:Unhandled)
$ok = $restOk -and (-not $pendAll.Count)
$pendOnly = $restOk -and $pendAll.Count -and $pendingTask
if ($ok) { Say 'RESULTADO: OK, verificado. El usuario nuevo entra con su cuenta y Windows le crea un perfil limpio.' 'OK' }
elseif ($pendOnly) { Say 'RESULTADO: PENDIENTE DE REINICIO. Lo que seguia en uso se borra solo al arrancar; despues el equipo queda listo.' 'OK' }
else {
    Say 'RESULTADO: PARCIAL. Revisa los avisos; tras reiniciar se puede volver a lanzar.' 'WARN'
    # Para diagnosticar: todos los errores de PowerShell de esta ejecucion (los esperados incluidos), al informe
    Write-Log "== ERRORES DE POWERSHELL ($($Error.Count), los 50 ultimos) =="
    $ne = 0
    foreach ($e in $Error) { if ($ne++ -ge 50) { break }; Write-Log ("{0} | {1}" -f $e, ("$($e.InvocationInfo.PositionMessage)" -replace '\s+', ' ')) 'ERROR' }
}
Say "Informe: $Script:LogFile"
Save-ReportCopy
if ($ok) { exit 0 } elseif ($pendOnly) { exit 3 } else { exit 1 }
