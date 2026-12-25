<#
.SYNOPSIS
    Formatea un portatil usado para otra persona. Acciones opcionales, sueltas o juntas:
      1) borrar cuentas y perfiles de los usuarios anteriores (lista; 1 = todo, 2 = elegir) y su rastro en el equipo;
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
       Rastro (siempre con la 1, aunque ya no queden perfiles que borrar), como SYSTEM: certificados de persona del almacen del equipo,
       credenciales en cache de dominio y Entra, Windows Hello y biometria, indice de busqueda, temporales y volcados,
       cola de impresion, archivos sin conexion, Wi-Fi guardadas, carpetas publicas, restos por SID, Windows.old, puntos
       de restauracion y TRIM del espacio libre. Lo compartido se omite si se conserva el perfil de otra persona.
       Deja un acta (Acta_*.txt) como evidencia para ISO/IEC 27001:2022, anexo A 7.14 y 8.10.
    2) Nombre: Enter = no cambiar. Sin guion conserva el prefijo actual: en AND-PcViejo, "JuanPerez" = AND-JuanPerez.
    3) Dominio: menu de Dominios.txt (al lado de este script o en ..\NodeDeploy_Run\PRO\, como en NodeDeploy; no va a
       git), "Otro" para escribirlo y 0 = sin dominio. Pide un usuario con permiso para unir equipos en el nuevo y, si
       ya estaba en otro, uno para sacarlo del viejo. Solo con la sesion de una cuenta LOCAL (si no, al salir del
       dominio no se podria entrar). Con nombre nuevo y dominio a la vez, se hace en un solo paso (Add-Computer
       -NewName). Lo ultimo de todo, como en NodeDeploy.
    El nombre y el dominio se aplican al reiniciar (Pincha_pa_formatear.bat reinicia al terminar bien).
    No toca grupos, apps, la union al dominio, los certificados del equipo ni los registros de eventos.

    Por que no Sysprep: Microsoft no lo soporta en un Windows ya desplegado, saca el equipo del dominio, falla si se
    quitaron apps de la Store y, si falla, ese Windows ya no admite otro Sysprep.

    Parametros:
      -Simular             solo ensena lo que encuentra (cuentas, nombre, dominio); no cambia nada.
      -Si                  sin preguntas (laboratorio): accion 1 con todo y, con -NuevoNombre, la 2. Nunca la 3.
      -Conservar a,b       nunca proponer estas cuentas o carpetas (nombre, DOMINIO\nombre o carpeta de C:\Users).
      -NuevoNombre <n>     nombre nuevo sin preguntarlo (mismas reglas).
      -Dominio <d>         dominio sin el menu (empresa.local, numero de Dominios.txt o "no"); las credenciales se piden.
      -ConservarWifi a,b   otras Wi-Fi guardadas que se quedan (las de Andersen y la conectada se quedan siempre).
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
    [string[]]$ConservarWifi = @(),
    [string]$Rastro,       # interno: encargo de la limpieza del rastro (lo lanza el propio script como SYSTEM)
    [string]$Pendientes,   # interno: SIDs que borra la tarea de arranque (la programa el propio script)
    [switch]$SinReinicio   # lo interpreta Pincha_pa_formatear.bat (aqui no hace nada)
)

# INTERRUPTOR: borrado de credenciales guardadas (dominio, Entra, Windows Hello e inicio automatico). Apagado mientras el
# antivirus lo bloquee y corte la pasada; con el visto bueno de seguridad, cambiar $false por $true. Nada mas que tocar.
$Script:BorrarCredenciales = $false

$ErrorActionPreference = 'Continue'
$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
# Todo lo del formateo (informes y la copia que ejecuta la tarea de SYSTEM) va en Program Files: un usuario normal no puede
# crear ni enlazar carpetas ahi. ProgramData no sirve: cualquiera puede crear la carpeta antes o convertirla en un enlace.
$Script:TaskCopyDir = Join-Path $env:ProgramFiles 'NodeDeploy\Formateo'
$logDir = Join-Path $Script:TaskCopyDir 'informes'
try { New-Item -ItemType Directory -Force -Path $logDir -ErrorAction Stop | Out-Null }
catch { $logDir = $env:TEMP }   # sin admin no se puede crear; el script sale enseguida con exit 4
$Script:LogFile = Join-Path $logDir "Formateo_$($env:COMPUTERNAME)_$stamp.txt"

#region Consola (riel: los pasos hechos se pliegan, el actual se abre) e informe
# Una linea es una lista de pares color, texto. En vivo se compone la pantalla entera en memoria y se escriben solo las
# lineas que cambian, en una sola llamada. Sin consola (redirigido, -Simular) sale el mismo texto seguido, sin dibujar.
$Script:UiPrompt = [string][char]0x203A      # >
$Script:UiClasica = -not $env:WT_SESSION -and [Environment]::OSVersion.Version.Build -lt 22621   # consola de Windows 10: sin logo y con simbolos que tiene su letra
$Script:Sq = [string][char]$(if ($Script:UiClasica) { 0x25A0 } else { 0x25CF })     # paso hecho o en curso
$Script:Sqo = [string][char]0x25CB    # paso que falta
$Script:Rail = [string][char]0x2502   # linea vertical
$Script:Coin = $(if ($Script:UiClasica) { 'B' } else { [string][char]0x20BF })   # moneda que avanza por la barra
$Script:Bar1 = [string][char]$(if ($Script:UiClasica) { 0x2500 } else { 0x2501 }); $Script:Bar0 = [string][char]0x2500
$Script:UiEsc = [string][char]27
$Script:UiRgb = @{ a = '214;32;52'; h = '255;120;126'; f = '237;237;237'; m = '158;158;158'; d = '92;92;92'; y = '242;193;78'; b = '255;255;255;1'; n = '92;92;92;22'; c = '250;180;30' }   # a = rojo de marca (donde estas), h = rojo claro (fallo), f = blanco (hecho), b = negrita, n = la quita, c = barra de progreso
$Script:Ui16 = @{ a = 'Red'; h = 'Red'; f = 'White'; m = 'Gray'; d = 'DarkGray'; y = 'Yellow'; b = 'White'; n = 'DarkGray'; c = 'Yellow' }   # consola sin color de 24 bits
$Script:Ui = @{ Live = $false; Size = ''; Hold = $false; OnPrompt = $null; Vt = $false; Steps = @('acciones', 'usuarios', 'borrar', 'rastro', 'comprobar'); At = -1; Sum = @{}; Prompt = $false
    Head = ''; Body = (New-Object System.Collections.Generic.List[object]); Alerts = (New-Object System.Collections.Generic.List[string]); Dyn = @(); Prev = @(); Shown = -1; Top = 0; NoLogo = $false }

#region Logo animado (solo dibujo). Lo pinta otro hilo en las lineas 2 a 5; la interfaz va debajo (Ui.Top)
# Solo en Windows 11 o Windows Terminal: la fuente de la consola clasica no trae estos puntos. Si un paso no cabe, se oculta.
$Script:Logo = $null
$Script:LogoWorker = {
param($S, $UiHost)
$CICLO = 12000.0
$esc = [char]27; $W = 40
$bit = @(@(1, 2, 4, 64), @(8, 16, 32, 128))   # bit braille por columna y fila
$ROJO = 191, 20, 41; $OSCURO = 160, 11, 32; $LUZ = 255, 120, 126; $GRIS = 118, 132, 143; $BLANCO = 237, 237, 237
function Get-Azar([double]$n) { $v = [math]::Sin($n * 127.1 + 3.7) * 43758.5453; $v - [math]::Floor($v) }
function Get-Mezcla($a, $b, [double]$k) { $k = [math]::Max(0.0, [math]::Min(1.0, $k)); '{0};{1};{2}' -f [int]($a[0] + ($b[0] - $a[0]) * $k), [int]($a[1] + ($b[1] - $a[1]) * $k), [int]($a[2] + ($b[2] - $a[2]) * $k) }
function Get-Tono($a, [double]$k) { '{0};{1};{2}' -f [int]($a[0] * $k), [int]($a[1] * $k), [int]($a[2] * $k) }
function Get-Linea([hashtable]$celdas, [int]$fila) {
    $sb = [Text.StringBuilder]::new(1024)
    for ($c = 0; $c -lt $W; $c++) { $x = $celdas[$fila * 100 + $c]; if ($x) { [void]$sb.Append("$esc[38;2;$($x[1])m$($x[0])") } else { [void]$sb.Append(' ') } }
    [void]$sb.Append("$esc[0m$esc[K`n"); $sb.ToString()
}
function Add-Nombre([hashtable]$g, [int]$fila) { $i = 0; foreach ($l in 'ANDERSEN'.ToCharArray()) { $g[$fila * 100 + $i * 4] = @("$esc[1m$l$esc[22m", '255;255;255'); $i++ } }
$puntos = [Collections.Generic.List[object]]::new()
foreach ($x in 0..55) {
    $u = $x / 55; $arr = 11 - 11 * [math]::Pow([math]::Min(1.0, $u / 0.76), 1.9); $aba = 11 - 11 * [math]::Pow([math]::Max(0.0, ($u - 0.12) / 0.88), 1.9)
    foreach ($y in [int]$arr..[int]$aba) { $puntos.Add(@(([int][math]::Floor($y / 4) * 100 + 4 + ($x -shr 1)), $bit[$x -band 1][$y % 4], ((Get-Azar ($x * 7.3 + $y * 31.1)) * 6.283), ($CICLO / 6.283185307 / (3 + [int][math]::Floor(3 * (Get-Azar ($x * 3.1 + $y * 17.9))))), $u)) }
}
$tono = @{}; foreach ($p in $puntos) { $tono[$p[0]] = $p[4] }
function Get-Efecto2([double]$t, [bool]$fijo) {
    $g = @{}; $m = @{}; $ola = ($t % 6000) / 1500 - 0.25; $entra = $t / 700
    foreach ($p in $puntos) {
        if ($fijo) { $m[$p[0]] = [int]$m[$p[0]] -bor $p[1]; continue }
        if ($p[4] -gt $entra) { continue }
        $d = $p[4] - $ola
        if ([math]::Sin($t / $p[3] + $p[2]) -gt -0.55 -or ($d -gt -0.18 -and $d -lt 0.1)) { $m[$p[0]] = [int]$m[$p[0]] -bor $p[1] }
    }
    foreach ($k in $m.Keys) {
        $u = $tono[$k]; $d = $u - $ola; $l = if ($fijo) { 0.0 } else { [math]::Exp(-[math]::Pow($d / $(if ($d -lt 0) { 0.2 } else { 0.09 }), 2)) }
        $base = (Get-Mezcla $ROJO $OSCURO ([math]::Floor($k / 100) * 0.35)).Split(';').ForEach({ [int]$_ })
        $q = if ($fijo) { 1.0 } else { 0.62 + 0.38 * [math]::Sin($t * 18.849555922 / $CICLO + $k * 1.7) }
        $g[$k] = @([string][char](0x2800 + $m[$k]), (Get-Mezcla (Get-Tono $base (0.6 + 0.4 * $q)).Split(';').ForEach({ [int]$_ }) $LUZ $l))
    }
    foreach ($i in 0..8) {
        $v = $CICLO / (8 + [int][math]::Floor(3 * (Get-Azar ($i * 5.3)))); $f = (($t + 900 * (Get-Azar ($i * 9.1)) * 3) % $v) / $v; if ($fijo -or $t -lt 800) { break }
        $x = [int](54 + 16 * $f * (0.5 + (Get-Azar ($i * 2.7)))); $y = [int](3 - 3.4 * $f + 3 * (Get-Azar ($i * 6.1))); if ($y -lt 0 -or $y -gt 11 -or $x -gt 70) { continue }
        $k = [int][math]::Floor($y / 4) * 100 + 4 + ($x -shr 1); if (-not $g.ContainsKey($k)) { $g[$k] = @([string][char](0x2800 + $bit[$x -band 1][$y % 4]), (Get-Tono $LUZ (1 - $f))) }
    }
    Add-Nombre $g 3; $g
}


function Get-LogoFrame([double]$t, [bool]$fijo) {
    $g = Get-Efecto2 $t $fijo; $o = ''
    foreach ($r in 0..3) { $o += "$esc[$($r + 2);2H" + (Get-Linea $g $r).TrimEnd("`n") }
    return "$esc[?2026h${esc}7$o${esc}8$esc[?2026l"
}
[Threading.Thread]::CurrentThread.Priority = 'BelowNormal'
$cache = New-Object 'string[]' 300; $clock = [Diagnostics.Stopwatch]::StartNew()
$last = ''; $same = 0
while (-not $S.Stop) {
    if ($S.Page) {
        # La ventana ha cambiado de tamano: con el nuevo quieto 200 ms, se repinta entera
        $z = "$([Console]::WindowWidth)x$([Console]::WindowHeight)"
        if ($z -ne $S.Size) { if ($z -eq $last) { $same++ } else { $last = $z; $same = 0 } } else { $last = ''; $same = 0 }
        if ($same -ge 5) { $UiHost.Write("$esc[?7l$esc[2J$($S.Page)$esc[?7h"); $S.Size = $z; $same = 0 }
    }
    $n = [int][math]::Floor($clock.Elapsed.TotalMilliseconds / 40); $i = $n % 300
    if ($S.Show) {
        $c = if ($n -ge 300 -and $cache[$i]) { $cache[$i] } else { Get-LogoFrame ($n * 40) $false }
        if ($n -ge 300) { $cache[$i] = $c }
        [Threading.Monitor]::Enter($S.SyncRoot)
        try { if ($S.Show) { $UiHost.Write($c); $S.Frames++ } } finally { [Threading.Monitor]::Exit($S.SyncRoot) }
    }
    $wait = ($n + 1) * 40 - $clock.Elapsed.TotalMilliseconds; if ($wait -gt 1) { [Threading.Thread]::Sleep([int]$wait) }
}
if ($S.Show) { $UiHost.Write((Get-LogoFrame 0 $true)) }
}
function Start-Logo {
    # Si algo falla, la interfaz sigue igual sin logo
    try {
        if (-not $Script:Ui.Vt -or [Console]::WindowWidth -lt 42) { return }
        if ($Script:UiClasica) { return }
        $s = [hashtable]::Synchronized(@{ Stop = $false; Show = $false; Frames = 0; Page = ''; Size = '' })
        $ps = [powershell]::Create(); [void]$ps.AddScript($Script:LogoWorker.ToString()).AddArgument($s).AddArgument($Host.UI)
        $Script:Logo = @{ State = $s; Ps = $ps; Run = $ps.BeginInvoke() }
    } catch { $Script:Logo = $null }
}
function Stop-Logo {
    # Deja la flecha completa y quieta
    if (-not $Script:Logo) { return }
    $Script:Logo.State.Stop = $true
    try { [void]$Script:Logo.Run.AsyncWaitHandle.WaitOne(1000) } catch {}
    $Script:Logo = $null
}
function Set-UiTop([int]$Top) {
    # Cambia el hueco del logo con el hilo parado, para que no pinte encima de la interfaz
    $u = $Script:Ui; if ($u.Top -eq $Top) { return }
    $s = $Script:Logo.State
    [Threading.Monitor]::Enter($s.SyncRoot)
    try { $u.Top = $Top; Clear-Host; $u.Prev = @(); $s.Show = ($Top -gt 0) } finally { [Threading.Monitor]::Exit($s.SyncRoot) }
}
function Clear-Ui { try { if ($Script:Ui.Top) { Write-Host "$($Script:UiEsc)[$($Script:Ui.Top + 1);1H$($Script:UiEsc)[J" -NoNewline } else { Clear-Host } } catch {} }
#endregion

function Start-Ui {
    try {
        if ([Console]::IsOutputRedirected -or [Console]::IsInputRedirected -or [Console]::WindowHeight -lt 10) { return }
        $Script:Ui.Vt = [bool]$Host.UI.SupportsVirtualTerminal
        $Script:Ui.Live = $true
        Clear-Host
        Start-Logo
    } catch { $Script:Ui.Live = $false }
}
function Get-UiWidth { $w = 79; try { $w = [Console]::WindowWidth - 1 } catch {}; return [Math]::Max(40, [Math]::Min(96, $w)) }
function Get-SegLength($Seg) { $n = 0; for ($i = 1; $i -lt $Seg.Count; $i += 2) { $n += "$($Seg[$i])".Length }; return $n }
function Limit-Seg($Seg, [int]$Max) {
    # Recorta una linea al ancho: una linea partida por la consola descolocaria el resto
    $r = @(); $n = 0
    for ($i = 1; $i -lt $Seg.Count; $i += 2) {
        $t = "$($Seg[$i])"; if ($n + $t.Length -gt $Max) { $t = $t.Substring(0, [Math]::Max(0, $Max - $n)) }
        $n += $t.Length; $r += $Seg[$i - 1], $t
    }
    return , $r
}
function Split-UiText([string]$Text, [int]$Width) {
    $out = @(); $line = ''
    foreach ($w in $Text -split ' ') {
        while ($w.Length -gt $Width) { if ($line) { $out += $line; $line = '' }; $out += $w.Substring(0, $Width); $w = $w.Substring($Width) }
        if ($line -and ($line.Length + 1 + $w.Length) -gt $Width) { $out += $line; $line = $w } elseif ($line) { $line += " $w" } else { $line = $w }
    }
    return @($out + $line)
}
function Join-LeftRight($Left, $Right, [int]$Width) {
    $gap = [Math]::Max(1, $Width - (Get-SegLength $Left) - (Get-SegLength $Right))
    return , (@($Left) + @('f', (' ' * $gap)) + @($Right))
}
function ConvertTo-AnsiLine($Seg) { $s = ''; for ($i = 1; $i -lt $Seg.Count; $i += 2) { if ("$($Seg[$i])") { $s += "$($Script:UiEsc)[38;2;$($Script:UiRgb[$Seg[$i - 1]])m$($Seg[$i])" } }; return "$s$($Script:UiEsc)[0m" }
function Write-SegPlain($Seg) {
    if ($Script:Ui.Vt) { Write-Host (ConvertTo-AnsiLine $Seg); return }
    for ($i = 1; $i -lt $Seg.Count; $i += 2) { if ("$($Seg[$i])") { Write-Host $Seg[$i] -ForegroundColor $Script:Ui16[$Seg[$i - 1]] -NoNewline } }
    Write-Host ''
}
function Disable-Ui {
    # Ha fallado el dibujo: se apaga y el script sigue con texto. Lo que habia en el paso se repite para no perder nada
    $u = $Script:Ui; $u.Live = $false; $u.Hold = $false
    try { Stop-Logo } catch {}
    try { Write-Host "$(if ($u.Vt) { "$($Script:UiEsc)[?25h$($Script:UiEsc)[?7h$($Script:UiEsc)[0m" })"; foreach ($b in @($u.Body) + @($u.Dyn)) { Write-Host ('  ' + (-join @(for ($i = 1; $i -lt $b.Count; $i += 2) { $b[$i] }))) } } catch {}
}
function Update-Ui { try { Show-UiFrame } catch { Disable-Ui } }
function Show-UiFrame {
    if (-not $Script:Ui.Live -or $Script:Ui.Hold) { return }   # Hold: se juntan lineas y se pintan de una vez
    $u = $Script:Ui; $w = Get-UiWidth
    $z = "$([Console]::WindowWidth)x$([Console]::WindowHeight)"
    if ($u.Size -ne $z) { if ($u.Size) { Clear-Host; $u.Prev = @(); $u.Shown = -1 }; $u.Size = $z }
    if ($Script:Logo) { $Script:Logo.State.Page = '' }
    $rows = New-Object System.Collections.Generic.List[object]
    if ($Script:UiClasica) { $rows.Add(@('f', '')); $rows.Add(@('b', '  A   N   D   E   R   S   E   N')) }   # sin logo, el nombre
    $rows.Add(@('f', '')); $rows.Add(@('a', '  > ', 'b', 'F o r m a t e o', 'n', "   $env:COMPUTERNAME")); $rows.Add(@('f', ''))
    for ($i = 0; $i -lt $u.At; $i++) { $rows.Add(@('f', "  $($Script:Sq)", 'm', ('  {0,-12}{1}' -f $u.Steps[$i], $u.Sum[$u.Steps[$i]]))) }
    $promptRow = -1
    if ($u.At -ge 0) {
        if ($u.At) { $rows.Add(@('d', "  $($Script:Rail)")) }
        $rows.Add(@('a', "  $($Script:Sq)  ", 'b', "$($u.Steps[$u.At])")); $rows.Add(@('a', "  $($Script:Rail)"))
        foreach ($b in $u.Body) { $rows.Add(@('a', "  $($Script:Rail)  ") + $b) }
        foreach ($b in $u.Dyn) { $rows.Add(@('a', "  $($Script:Rail)  ") + $b) }
        $promptRow = $rows.Count - 1
        $rows.Add(@('a', "  $($Script:Rail)"))
    }
    foreach ($x in $u.Alerts) { foreach ($t in (Split-UiText $x ($w - 6))) { $rows.Add(@('h', "  x  $t")) } }
    $h = [Console]::WindowHeight - 2
    if ($Script:Logo) {
        if ($rows.Count -gt $h - 5) { $u.NoLogo = $true }   # no cabe: sin logo hasta el paso siguiente
        Set-UiTop $(if ($u.NoLogo) { 0 } else { 5 })
        $h -= $u.Top
    }
    # Los pasos que faltan solo se ensenan si caben
    $left = $u.Steps.Count - $u.At - 1
    if ($rows.Count + $left -le $h) { for ($i = $u.At + 1; $i -lt $u.Steps.Count; $i++) { $rows.Add(@('d', "  $($Script:Sqo)", 'm', "  $($u.Steps[$i])")) } }
    if ($rows.Count -gt $h) {
        # No cabe (lista larga, ventana pequena): el contenido va seguido, con desplazamiento, para que no se pierda ninguna linea
        if ($u.Shown -lt 0) { Clear-Ui; $u.Shown = 0; Write-SegPlain @('a', "  $($Script:Sq)  ", 'b', "$($u.Steps[$u.At])") }
        for (; $u.Shown -lt $u.Body.Count; $u.Shown++) { Write-SegPlain (@('f', '     ') + $u.Body[$u.Shown]) }
        if ($u.Dyn.Count) {
            $s = Limit-Seg (@('f', '     ') + $u.Dyn[-1]) $w
            if ($u.Prompt) { foreach ($b in @($u.Dyn | Select-Object -SkipLast 1)) { Write-SegPlain (@('f', '     ') + $b) }; Write-Host (-join @(for ($i = 1; $i -lt $s.Count; $i += 2) { $s[$i] })) -ForegroundColor White -NoNewline }
            else { $t = ''; for ($i = 1; $i -lt $s.Count; $i += 2) { $t += $s[$i] }; Write-Host ("`r" + $t.PadRight($w) + "`r") -NoNewline }
        }
        $u.Prev = @(); return
    }
    if ($u.Shown -ge 0) { Clear-Ui; $u.Shown = -1; $u.Prev = @() }
    $new = @($rows | ForEach-Object { ConvertTo-AnsiLine (Limit-Seg $_ $w) })
    $max = [Math]::Max($new.Count, $u.Prev.Count)
    if ($u.Vt) {
        $sb = New-Object Text.StringBuilder; [void]$sb.Append("$($Script:UiEsc)[?25l")
        for ($i = 0; $i -lt $max; $i++) {
            $n = if ($i -lt $new.Count) { $new[$i] } else { '' }
            if ($i -ge $u.Prev.Count -or $u.Prev[$i] -cne $n) { [void]$sb.Append("$($Script:UiEsc)[$($i + 1 + $u.Top);1H$n$($Script:UiEsc)[K") }
        }
        if ($u.Prompt) { [void]$sb.Append("$($Script:UiEsc)[$($promptRow + 1 + $u.Top);$([Math]::Min($w, (Get-SegLength $rows[$promptRow])) + 1)H") } else { [void]$sb.Append("$($Script:UiEsc)[$($new.Count + 1 + $u.Top);1H") }
        [void]$sb.Append("$($Script:UiEsc)[?25h")
        Write-Host $sb.ToString() -NoNewline
        if ($Script:Logo) {
            $pg = New-Object Text.StringBuilder; for ($i = 0; $i -lt $new.Count; $i++) { [void]$pg.Append("$($Script:UiEsc)[$($i + 1 + $u.Top);1H$($new[$i])") }
            $end = if ($u.Prompt) { "$($promptRow + 1 + $u.Top);$([Math]::Min($w, (Get-SegLength $rows[$promptRow])) + 1)" } else { "$($new.Count + 1 + $u.Top);1" }
            $Script:Logo.State.Size = $z; $Script:Logo.State.Page = "$pg$($Script:UiEsc)[${end}H"
        }
    } else {
        $top = [Console]::WindowTop
        for ($i = 0; $i -lt $max; $i++) {
            $n = if ($i -lt $new.Count) { $new[$i] } else { '' }
            if ($i -lt $u.Prev.Count -and $u.Prev[$i] -ceq $n) { continue }
            [Console]::SetCursorPosition(0, $top + $i); Write-Host (' ' * $w) -NoNewline; [Console]::SetCursorPosition(0, $top + $i)
            if ($i -lt $rows.Count) { $s = Limit-Seg $rows[$i] $w; for ($j = 1; $j -lt $s.Count; $j += 2) { if ("$($s[$j])") { Write-Host $s[$j] -ForegroundColor $Script:Ui16[$s[$j - 1]] -NoNewline } } }
        }
        if ($u.Prompt) { [Console]::SetCursorPosition([Math]::Min($w, (Get-SegLength $rows[$promptRow])), $top + $promptRow) } else { [Console]::SetCursorPosition(0, $top + $new.Count) }
    }
    $u.Prev = $new
}
function Set-UiStep([string]$Name) {
    # Abre un paso; el anterior se pliega con su resumen (Set-UiSummary)
    $u = $Script:Ui
    if ($u.Steps -notcontains $Name) { $u.Steps = @($u.Steps[0..([Math]::Max(0, $u.At))]) + $Name + @($u.Steps | Select-Object -Skip ([Math]::Max(0, $u.At) + 1)) }
    $u.At = [Array]::IndexOf($u.Steps, $Name); $u.Body.Clear(); $u.Dyn = @(); $u.NoLogo = $false
    if ($u.Shown -ge 0) { Write-Host ''; $u.Shown = -1; Clear-Ui; $u.Prev = @() }
    if ($u.Live) { Update-Ui } else { Write-Host ''; Write-SegPlain @('a', "  $($Script:Sq)  ", 'b', $Name) }
}
function Set-UiSummary([string]$Name, [string]$Text) { $Script:Ui.Sum[$Name] = $Text }
function Set-UiDyn([object[]]$Lines = @()) { if ($Script:Ui.Live) { $Script:Ui.Dyn = @($Lines); Update-Ui } }
function Add-UiLine($Seg) { if ($Script:Ui.Live) { $Script:Ui.Body.Add($Seg); Update-Ui } else { Write-SegPlain (@('f', '     ') + $Seg) } }
function Add-UiText([string]$Color, [string]$Text, [string]$Mark = '') {
    # Texto largo en varias lineas; la marca (!, x) solo en la primera. Redirigido va entero en una linea
    if (-not $Script:Ui.Live) { Add-UiLine @($Color, "$Mark$Text"); return }
    $first = $true
    foreach ($t in (Split-UiText $Text ((Get-UiWidth) - 6 - $Mark.Length))) { $Script:Ui.Body.Add(@($Color, $(if ($first) { $Mark } else { ' ' * $Mark.Length }), $(if ($Mark) { 'f' } else { $Color }), $t)); $first = $false }
    Update-Ui
}
function Write-UiNote([string]$Text) { Add-UiText 'm' $Text }
function Write-UiWarn([string]$Text) { Add-UiText 'y' $Text '! ' }
function Write-UiOk([string]$Label, [string]$Value) {
    $w = (Get-UiWidth) - 6
    if ($Label.Length + $Value.Length + 1 -gt $w) { Add-UiText 'm' $Label; Add-UiText 'f' $Value } else { Add-UiLine (Join-LeftRight @('m', $Label) @('f', $Value) $w) }
}
function Write-UiOption([string]$Key, [string]$Text, [string]$Hint = '') {
    $c = if ($Key -eq '0') { 'm' } else { 'f' }
    Add-UiLine (Join-LeftRight @($c, "$Key  $Text") @('m', $Hint) ((Get-UiWidth) - 6))
}
function Read-UiText([string]$Label, [switch]$Secret) {
    $u = $Script:Ui
    if ($u.Live) { $u.Dyn = @(@('f', ''), @('m', $Label), @('a', "$($Script:UiPrompt) ")); $u.Prompt = $true; $u.Hold = $false; Update-Ui; if ($u.OnPrompt) { $job = $u.OnPrompt; $u.OnPrompt = $null; & $job } }
    else { Write-Host "  $($Script:UiPrompt) $Label  " -NoNewline }
    try { if ($Secret) { return (Read-Host -AsSecureString) } else { return "$(Read-Host)".Trim() } }
    finally { if ($u.Live) { $u.Prompt = $false; $u.Dyn = @(); $u.Prev = @(); if ($u.Shown -lt 0) { Clear-Ui } } }
}
function Write-Log([string]$Msg, [string]$Lvl = 'INFO') {
    $line = '{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Lvl, $Msg
    try { Add-Content -LiteralPath $Script:LogFile -Value $line -Encoding UTF8 } catch {}
}
function Say([string]$Msg, [string]$Lvl = 'INFO') {
    Write-Log $Msg $Lvl
    switch ($Lvl) {
        'OK'    { Add-UiText 'f' $Msg }
        'WARN'  { Write-UiWarn $Msg }
        'ERROR' { if ($Script:Ui.Live) { $Script:Ui.Alerts.Add($Msg); Update-Ui } else { Write-SegPlain @('h', "  x $Msg") } }   # en vivo se queda a la vista hasta el final
        default { Write-UiNote $Msg }
    }
}
function Get-UiBar([double]$Frac, [int]$Width) {
    $n = [int][Math]::Floor([Math]::Max(0.0, [Math]::Min(1.0, $Frac)) * ($Width - 1))
    return , @('c', ($Script:Bar1 * $n), 'c', $Script:Coin, 'd', ($Script:Bar0 * ($Width - 1 - $n)))
}
function Format-Size([double]$Bytes) {
    if ($Bytes -lt 0) { return '?' }
    if ($Bytes -ge 1GB) { return ('{0:N1} GB' -f ($Bytes / 1GB)) }
    return ('{0:N0} MB' -f ($Bytes / 1MB))
}
function Save-ReportCopy {
    if (-not $StatePath) { return }
    try { New-Item -ItemType Directory -Force -Path $StatePath | Out-Null; Copy-Item $Script:LogFile $StatePath -Force -ErrorAction Stop; if ($Script:ActaFile) { Copy-Item $Script:ActaFile $StatePath -Force -ErrorAction Stop }; if (-not $Script:Ui.Live) { Write-UiNote "copia del informe en $StatePath" } }
    catch { Write-UiNote "no se pudo dejar copia del informe en $StatePath (disco de solo lectura?)" }
}
#endregion

#region Utilidades
function Get-FolderBytes([string]$Path) {
    # Tamano con robocopy /L (no copia nada, no sigue uniones y aguanta rutas largas). -1 = no se pudo medir.
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { return 0 }
    $nul = Join-Path $env:TEMP ('nd_medir_' + [guid]::NewGuid().ToString('N'))
    $pre = $Script:SizeJobs[$Path]
    if ($pre) {
        $Script:SizeJobs.Remove($Path)
        $txt = $pre.StandardOutput.ReadToEnd(); $pre.WaitForExit(); $pre.Dispose()
        if ($txt -match '(?m)^\s*Bytes\s*:\s*(\d+)') { return [double]$matches[1] }
    }
    $out = & robocopy.exe $Path $nul /L /E /XJ /BYTES /NFL /NDL /NJH /NP /R:0 /W:0 2>$null
    foreach ($l in $out) { if ($l -match '^\s*Bytes\s*:\s*(\d+)') { return [double]$matches[1] } }
    return -1
}
# Mientras se lee el menu se van midiendo los perfiles (solo lectura, 4 como mucho a la vez); el resto, al pedir la lista
$Script:SizeJobs = @{}
function Start-SizePrefetch {
    try {
        $own = @($mySid, $adminSid)
        foreach ($p in @(Get-CimInstance Win32_UserProfile -ErrorAction Stop | Where-Object { -not $_.Special -and $_.LocalPath -and $_.SID -match '^S-1-(5-21|12-1)-' -and $own -notcontains $_.SID } | Select-Object -First 4)) {
            if (-not (Test-Path -LiteralPath $p.LocalPath)) { continue }
            $si = New-Object Diagnostics.ProcessStartInfo 'robocopy.exe', ('"{0}" "{1}" /L /E /XJ /BYTES /NFL /NDL /NJH /NP /R:0 /W:0' -f $p.LocalPath.TrimEnd('\'), (Join-Path $env:TEMP ('nd_medir_' + [guid]::NewGuid().ToString('N'))))
            $si.UseShellExecute = $false; $si.CreateNoWindow = $true; $si.RedirectStandardOutput = $true
            $Script:SizeJobs[$p.LocalPath] = [Diagnostics.Process]::Start($si)
        }
    } catch { Write-Log "Medicion adelantada: $($_.Exception.Message)" }
}
function Stop-SizePrefetch {
    foreach ($p in @($Script:SizeJobs.Values)) { try { if (-not $p.HasExited) { $p.Kill(); $p.WaitForExit(3000) | Out-Null }; $p.Dispose() } catch {} }
    $Script:SizeJobs = @{}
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

#region Borrado en segundo plano
$Script:Spin = '|', '/', '-', '\'
function Format-Eta([double]$Sec) {
    if ($Sec -lt 1) { return 'menos de 1 s' }
    $t = [TimeSpan]::FromSeconds([Math]::Ceiling($Sec))
    if ($t.TotalHours -ge 1) { return ('{0} h {1:00} min' -f [int][Math]::Floor($t.TotalHours), $t.Minutes) }
    if ($t.TotalMinutes -ge 1) { return ('{0} min {1:00} s' -f $t.Minutes, $t.Seconds) }
    return ('{0} s' -f $t.Seconds)
}
# Borra UN elemento (corre en otro runspace mientras se dibuja la barra): devuelve Status ok / loaded / error y Notes
$Script:DeleteWorker = {
    param([string]$Kind, [string]$Sid, [string]$Path, [string]$LocalSid, [string]$PlKey)
    $r = [pscustomobject]@{ Status = 'ok'; Notes = @() }
    function Remove-FolderSafe([string]$P) {
        if (-not (Test-Path -LiteralPath $P)) { return $true }
        $si = New-Object Diagnostics.ProcessStartInfo "$env:windir\System32\cmd.exe", "/c rd /s /q `"\\?\$P`""
        $si.UseShellExecute = $false; $si.CreateNoWindow = $true
        $pr = [Diagnostics.Process]::Start($si); $pr.WaitForExit(); $pr.Dispose()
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
$Script:UnhandledText = @()
$Script:TrustBroken = $false
$Script:PendingTaskName = 'NodeDeploy-Formateo-Pendientes'
$Error.Clear()
trap {
    $Script:Unhandled++; $Script:UnhandledText += "$($_.Exception.Message)"
    Write-Log ('ERROR NO PREVISTO: {0} | {1}' -f $_.Exception.Message, ($_.InvocationInfo.PositionMessage -replace '\s+', ' ')) 'ERROR'
    if ($Script:Ui.Live) { $Script:Ui.Alerts.Add("error no previsto: $($_.Exception.Message) (detalle en el informe)"); Update-Ui } else { Write-Host "  x Error no previsto: $($_.Exception.Message) (detalle en el informe)" -ForegroundColor Red }
    continue
}

#region Rastro en el equipo (ISO/IEC 27001:2022, anexo A 7.14 y 8.10): lo que queda FUERA de los perfiles
# Corre como SYSTEM (tarea NodeDeploy-Formateo-Rastro o la de arranque): solo SYSTEM lee las credenciales en cache y Hello.
# Regla: lo que lleva SID se borra si ese SID ya no tiene perfil ni cuenta en el equipo; lo compartido (sin dueno
# identificable) solo si no se conserva el perfil de nadie mas. Nunca: apps, union al dominio o a Entra, certificados del
# equipo ni registros de eventos (son evidencia: control 8.15).
$Script:SidRx = 'S-1-(?:5-21|12-1)-[\d-]*\d'
function Get-InternalDrives {
    # Letras de discos internos. El disco externo del tecnico sale como fijo (DriveType 3): se mira el bus.
    $r = @()
    try {
        foreach ($p in @(Get-Partition -ErrorAction Stop | Where-Object { "$($_.DriveLetter)" -match '^[A-Z]$' })) {
            $bus = "$((Get-Disk -Number $p.DiskNumber -ErrorAction Stop).BusType)"
            if ($bus -notin 'USB', '1394', 'SD', 'MMC', 'iSCSI', 'File Backed Virtual') { $r += "$($p.DriveLetter):" }
        }
    } catch {}
    if ($r -notcontains $env:SystemDrive) { $r += $env:SystemDrive }
    return @($r | Sort-Object -Unique)
}
function Get-MachineCertificates {
    # Certificados del almacen del EQUIPO y si son de una persona (los del almacen del usuario se van con su perfil)
    foreach ($c in @(Get-ChildItem Cert:\LocalMachine\My -ErrorAction SilentlyContinue)) {
        $eku = @(); $san = ''
        foreach ($x in $c.Extensions) {
            if ($x.Oid.Value -eq '2.5.29.37') { $eku = @(([Security.Cryptography.X509Certificates.X509EnhancedKeyUsageExtension]$x).EnhancedKeyUsages | ForEach-Object { $_.Value }) }
            elseif ($x.Oid.Value -eq '2.5.29.17') { $san = $x.Format($false) }
        }
        $why = ''
        $isDevice = $c.Issuer -match 'MS-Organization|Microsoft Intune|SC_Online_Issuing' -or $c.Subject -match ('CN="?' + [regex]::Escape($env:COMPUTERNAME) + '(\.|\$|"|,|$)')
        if (-not $isDevice) {
            if ($c.Subject -match '(?i)(^|,\s*)(SN|SURNAME|G|GN|GIVENNAME|OID\.2\.5\.4\.4|OID\.2\.5\.4\.42)=') { $why = 'nombre y apellidos' }
            elseif ($c.Subject -match '(?i)(IDC|PAS|PNO)[A-Z]{2}-|\b(\d{8}[A-Z]|[XYZ]\d{7}[A-Z])\b') { $why = 'documento de identidad' }
            elseif ($c.Subject -match '(?i)(^|,\s*)E(MAIL)?=' -or $san -match '[^\s=:,]+@[^\s,]+') { $why = 'correo de una persona' }
            elseif (@($eku | Where-Object { $_ -in '1.3.6.1.5.5.7.3.4', '1.3.6.1.4.1.311.20.2.2', '1.3.6.1.4.1.311.10.3.12' }).Count) { $why = 'uso personal (firma o correo)' }
        }
        [pscustomobject]@{ Thumbprint = $c.Thumbprint; Subject = $c.Subject; Issuer = $c.Issuer; NotAfter = $c.NotAfter; HasKey = $c.HasPrivateKey; Personal = [bool]$why; Why = $why }
    }
}
function Get-WifiProfiles {
    $dir = Join-Path $env:ProgramData 'Microsoft\Wlansvc\Profiles\Interfaces'
    foreach ($f in @(Get-ChildItem -LiteralPath $dir -Filter *.xml -Recurse -Force -ErrorAction SilentlyContinue)) {
        try { $x = New-Object Xml.XmlDocument; $x.Load($f.FullName); $n = $x.WLANProfile.name; if ($n) { [pscustomobject]@{ Name = "$n"; File = $f.FullName } } } catch {}
    }
}
function Get-WifiKeepReason([string]$Name, [string[]]$Connected = @(), [string[]]$Keep = @()) {
    # '' = se borra. Las corporativas empiezan por Andersen (Andersen, Andersen-Invitados...)
    if ($Name -match '^Andersen') { return 'red de Andersen' }
    if ($Connected -contains $Name) { return 'conectada ahora' }
    if ($Keep -contains $Name) { return '-ConservarWifi' }
    return ''
}
function Get-BitLockerState([string]$Drive) {
    try {
        $v = Get-CimInstance -Namespace root\cimv2\Security\MicrosoftVolumeEncryption -ClassName Win32_EncryptableVolume -Filter "DriveLetter='$Drive'" -ErrorAction Stop
        if (-not $v) { return 'sin datos' }
        if ($v.ProtectionStatus -eq 1) { return 'cifrado y protegido' }
        $conv = (Invoke-CimMethod -InputObject $v -MethodName GetConversionStatus -ErrorAction Stop).ConversionStatus
        if ($conv -eq 0) { return 'sin cifrar' } else { return 'cifrado sin proteccion activa o a medias' }
    } catch { return 'sin datos' }
}
function Get-ExtraFolders {
    # Datos fuera de los perfiles: no se borran (pueden ser de una app), se listan para que decida una persona
    $std = 'Windows', 'Windows.old', 'Program Files', 'Program Files (x86)', 'Program Files (Arm)', 'ProgramData', 'Users', 'PerfLogs', 'Recovery', 'System Volume Information', 'Documents and Settings', 'MSOCache', 'Intel', 'AMD', 'NVIDIA', 'Drivers', 'inetpub', 'OneDriveTemp', 'Config.Msi'
    foreach ($d in Get-InternalDrives) {
        Get-ChildItem -LiteralPath "$d\" -Force -ErrorAction SilentlyContinue | Where-Object {
            $_.Name -notlike '$*' -and -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) -and
            $(if ($_.PSIsContainer) { $_.Name -notin $std } else { $_.Name -notmatch '^(pagefile|hiberfil|swapfile|DumpStack.*|bootmgr|BOOTNXT|bootTel.*)(\.\w+)*$' })
        } | ForEach-Object { $_.FullName }
    }
}
function Clear-FolderContent([string]$Path, [scriptblock]$Keep = { $false }) {
    # Vacia una carpeta sin seguir enlaces. Devuelve cuantos elementos ha borrado y cuantos quedan (en uso)
    $r = [pscustomobject]@{ Done = 0; Left = 0; Gone = @() }
    if (-not (Test-Path -LiteralPath $Path) -or ((Get-Item -LiteralPath $Path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) { return $r }
    foreach ($i in @(Get-ChildItem -LiteralPath $Path -Force -ErrorAction SilentlyContinue)) {
        if (& $Keep $i) { continue }
        if ($i.PSIsContainer) { $gone = Remove-FolderSafe $i.FullName }
        else { Remove-Item -LiteralPath $i.FullName -Force -ErrorAction SilentlyContinue; $gone = -not (Test-Path -LiteralPath $i.FullName) }
        if ($gone) { $r.Done++; $r.Gone += $i.FullName } else { $r.Left++ }
    }
    return $r
}
function Invoke-TraceCleanup([string]$SessionSid, [string[]]$DeletedSids = @(), [string[]]$PendingSids = @(), [string[]]$KeepWifi = @(), [string]$ScriptDir = '', [string]$StepFile = '') {
    # Estados: BORRADO, LIMPIO (no habia nada), AL REINICIAR, SE QUEDA, OMITIDO (se conserva a alguien), REVISAR, FALLO
    $rows = New-Object System.Collections.Generic.List[object]
    function Add-Row([string]$Area, [string]$Status, [string]$Detail, [string[]]$Items = @()) {
        # Items: rutas, claves o tareas concretas; Secs lo rellena Invoke-Step
        $rows.Add([pscustomobject]@{ Area = $Area; Status = $Status; Detail = $Detail; Items = @($Items | Where-Object { $_ }); Secs = 0.0 })
        Write-Log "Rastro | $Area | $Status | $Detail" $(if ($Status -eq 'FALLO') { 'ERROR' } elseif ($Status -eq 'REVISAR') { 'WARN' } else { 'INFO' })
    }
    function Invoke-Step([string]$Area, [scriptblock]$Do, [switch]$Shared) {
        if ($StepFile) { try { Set-Content -LiteralPath $StepFile -Value (@($rows | ForEach-Object { "$($_.Status)|$($_.Area)|$($_.Secs)" }) + $Area) -Encoding ASCII -ErrorAction Stop } catch {} }
        if ($Shared -and $kept.Count) { Add-Row $Area 'OMITIDO' "compartido con un perfil que se conserva: $($kept -join ', ')"; return }
        $row0 = $rows.Count; $stepSw = [Diagnostics.Stopwatch]::StartNew()
        try { & $Do } catch { Add-Row $Area 'FALLO' $_.Exception.Message }
        if ($rows.Count -gt $row0) { $rows[$row0].Secs = [Math]::Round($stepSw.Elapsed.TotalSeconds, 1) }
    }
    function Add-Count([string]$Area, [int]$Done, [int]$Left, [string]$What, [string[]]$Items = @()) {
        if ($Left) { Add-Row $Area 'FALLO' "$What`: $Done borrados, $Left sin borrar" $Items }
        elseif ($Done) { Add-Row $Area 'BORRADO' "$What`: $Done" $Items }
        else { Add-Row $Area 'LIMPIO' "$What`: no habia nada" }
    }
    $locals = @(Get-LocalUser -ErrorAction Stop)
    $adminSid = "$(($locals | Where-Object { $_.SID.Value -match '-500$' } | Select-Object -First 1).SID.Value)"
    $profiles = @(Get-CimInstance Win32_UserProfile -ErrorAction Stop)
    $live = @($profiles.SID) + @($locals | ForEach-Object { $_.SID.Value }) + @($SessionSid) | Where-Object { $_ }
    $kept = @($profiles | Where-Object { -not $_.Special -and $_.SID -match "^$($Script:SidRx)$" -and $_.SID -notin (@($adminSid, $SessionSid) + $PendingSids) } | ForEach-Object { $n = Get-AccountName $_.SID; if ($n) { $n } else { $_.SID } })
    function Test-GoneSid([string]$Text) { $m = [regex]::Match($Text, $Script:SidRx); return ($m.Success -and $live -notcontains $m.Value) }
    $internal = @(Get-InternalDrives)

    Invoke-Step 'Certificados de persona en el equipo' -Shared {
        $all = @(Get-MachineCertificates)
        foreach ($c in @($all | Where-Object Personal)) {
            $p = "Cert:\LocalMachine\My\$($c.Thumbprint)"
            if ($c.HasKey) { Remove-Item -LiteralPath $p -DeleteKey -Force -ErrorAction Stop } else { Remove-Item -LiteralPath $p -Force -ErrorAction Stop }
            Add-Row 'Certificados de persona en el equipo' $(if (Test-Path -LiteralPath $p) { 'FALLO' } else { 'BORRADO' }) "$($c.Subject) | $($c.Thumbprint) | $($c.Why)"
        }
        if (-not @($all | Where-Object Personal).Count) { Add-Row 'Certificados de persona en el equipo' 'LIMPIO' 'no habia ninguno' }
        foreach ($c in @($all | Where-Object { -not $_.Personal })) { Add-Row 'Certificados del equipo' 'SE QUEDA' "$($c.Subject) | emisor $($c.Issuer)" }
    }
    if (-not $Script:BorrarCredenciales) { Add-Row 'Credenciales guardadas' 'REVISAR' 'NO se borran, desactivado en el script: dominio, Entra, Windows Hello e inicio automatico' }
    if ($Script:BorrarCredenciales) {
    Invoke-Step 'Credenciales de dominio en cache' -Shared {
        # NL$n se deja como la crea Windows vacia: mismo tamano, todo a cero menos el numero de version (bytes 40-43)
        $k = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SECURITY\Cache', $true)
        if (-not $k) { throw 'no se puede abrir HKLM\SECURITY\Cache' }
        $n = 0; $left = 0
        try {
            foreach ($v in @($k.GetValueNames() | Where-Object { $_ -match '^NL\$\d+$' })) {
                $b = [byte[]]$k.GetValue($v)
                $empty = New-Object byte[] $b.Length
                if ($b.Length -ge 44) { [Array]::Copy($b, 40, $empty, 40, 4) }
                $want = [BitConverter]::ToString($empty)
                if ([BitConverter]::ToString($b) -eq $want) { continue }
                $k.SetValue($v, $empty, [Microsoft.Win32.RegistryValueKind]::Binary); $n++
                if ([BitConverter]::ToString([byte[]]$k.GetValue($v)) -ne $want) { $left++ }
            }
        } finally { $k.Close() }
        Add-Count 'Credenciales de dominio en cache' ($n - $left) $left 'entradas' 'HKLM\SECURITY\Cache'
    }
    Invoke-Step 'Credenciales de Entra en cache' -Shared {
        $done = 0; $left = 0; $gonePaths = @()
        foreach ($s in 'AzureAD', 'MicrosoftAccount') { $r = Clear-FolderContent "$env:windir\System32\config\systemprofile\AppData\Local\Microsoft\Windows\CloudAPCache\$s"; $done += $r.Done; $left += $r.Left; $gonePaths += $r.Gone }
        Add-Count 'Credenciales de Entra en cache' $done $left 'cuentas' $gonePaths
    }
    Invoke-Step 'Windows Hello (PIN y claves)' {
        $ngc = "$env:windir\ServiceProfiles\LocalService\AppData\Local\Microsoft\Ngc"
        $done = 0; $left = 0; $gonePaths = @()
        if (Test-Path -LiteralPath $ngc) {
            foreach ($d in @(Get-ChildItem -LiteralPath $ngc -Directory -Force -ErrorAction Stop)) {
                $f = Join-Path $d.FullName '1.dat'
                if (-not (Test-Path -LiteralPath $f)) { continue }
                if (Test-GoneSid ([Text.Encoding]::Unicode.GetString([IO.File]::ReadAllBytes($f)))) {
                    Stop-Service NgcCtnrSvc -Force -ErrorAction SilentlyContinue
                    if (Remove-FolderSafe $d.FullName) { $done++; $gonePaths += $d.FullName } else { $left++ }
                }
            }
        }
        Add-Count 'Windows Hello (PIN y claves)' $done $left 'contenedores' $gonePaths
    }
    }
    Invoke-Step 'Huella y cara (biometria)' -Shared {
        $svc = Get-Service WbioSrvc -ErrorAction SilentlyContinue
        $was = $svc -and $svc.Status -eq 'Running'
        $r = [pscustomobject]@{ Done = 0; Left = 0; Gone = @() }
        try {
            if ($was) { Stop-Service WbioSrvc -Force -ErrorAction Stop }
            $r = Clear-FolderContent "$env:windir\System32\WinBioDatabase"
        } finally { if ($was) { Start-Service WbioSrvc -ErrorAction SilentlyContinue } }
        Add-Count 'Huella y cara (biometria)' $r.Done $r.Left 'bases de plantillas' $r.Gone
    }
    Invoke-Step 'Ultimo usuario e inicio automatico' {
        $did = @()
        $lu = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Authentication\LogonUI'
        if (Test-GoneSid "$((Get-ItemProperty $lu -ErrorAction SilentlyContinue).LastLoggedOnUserSID)") {
            foreach ($v in 'LastLoggedOnUser', 'LastLoggedOnSAMUser', 'LastLoggedOnDisplayName', 'LastLoggedOnUserSID', 'SelectedUserSID') { Remove-ItemProperty $lu -Name $v -Force -ErrorAction SilentlyContinue }
            $did += 'ultimo usuario'
        }
        $wl = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
        $w = if ($Script:BorrarCredenciales) { Get-ItemProperty $wl }
        if ($w.DefaultPassword) {
            # Contrasena en claro: solo se respeta la de una cuenta local que sigue existiendo
            $leaf = ("$($w.DefaultUserName)" -split '[\\@]' | Where-Object { $_ })
            if (-not @($locals | Where-Object { $leaf -contains $_.Name }).Count) {
                Remove-ItemProperty $wl -Name DefaultPassword -Force -ErrorAction Stop; Set-ItemProperty $wl -Name AutoAdminLogon -Value '0' -ErrorAction Stop
                Remove-ItemProperty $wl -Name DefaultUserName -Force -ErrorAction SilentlyContinue
                $did += 'inicio automatico con contrasena en claro'
            }
        }
        if ($did.Count) { Add-Row 'Ultimo usuario e inicio automatico' 'BORRADO' ($did -join ', ') @($(if ($did -contains 'ultimo usuario') { $lu -replace '^HKLM:', 'HKLM' }), $(if ($did.Count -gt 1 -or $did -notcontains 'ultimo usuario') { $wl -replace '^HKLM:', 'HKLM' })) } else { Add-Row 'Ultimo usuario e inicio automatico' 'LIMPIO' 'no habia nada' }
    }
    Invoke-Step 'Registro del equipo por usuario' {
        $done = 0; $left = 0; $gonePaths = @()
        $cv = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion'
        $roots = @('HKLM:\SYSTEM\CurrentControlSet\Services\bam\State\UserSettings', 'HKLM:\SYSTEM\CurrentControlSet\Services\dam\State\UserSettings', "$cv\Group Policy", "$cv\Group Policy\State", "$cv\Group Policy\DataStore",
            "$cv\AccountPicture\Users", 'HKLM:\SOFTWARE\Microsoft\IdentityStore\Cache', 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileGuid')
        $roots += @(Get-ChildItem 'HKLM:\SOFTWARE\Microsoft\IdentityStore\LogonCache' -ErrorAction SilentlyContinue | ForEach-Object { "$($_.PSPath)\Sid2Name"; "$($_.PSPath)\Name2Sid" })
        foreach ($k in @($roots | Where-Object { Test-Path $_ } | ForEach-Object { Get-ChildItem $_ -ErrorAction SilentlyContinue })) {
            $hit = Test-GoneSid $k.PSChildName
            if (-not $hit) { foreach ($v in $k.GetValueNames()) { $x = $k.GetValue($v); if ($x -is [string] -and $x -match "^$($Script:SidRx)$" -and (Test-GoneSid $x)) { $hit = $true; break } } }
            if (-not $hit) { continue }
            Remove-Item $k.PSPath -Recurse -Force -ErrorAction SilentlyContinue
            if (Test-Path $k.PSPath) { $left++ } else { $done++; $gonePaths += ($k.Name -replace '^HKEY_LOCAL_MACHINE', 'HKLM') }
        }
        Add-Count 'Registro del equipo por usuario' $done $left 'claves' $gonePaths
    }
    Invoke-Step 'Carpetas del equipo por usuario' {
        $done = 0; $left = 0; $gonePaths = @()
        $roots = @("$env:ProgramData\Microsoft\GroupPolicy\Users", "$env:windir\System32\GroupPolicyUsers", "$env:SystemDrive\Users\Public\AccountPictures")
        $roots += @(Get-ChildItem -LiteralPath "$env:ProgramData\Packages" -Directory -Force -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
        foreach ($d in $internal) { $roots += "$d\`$Recycle.Bin", "$d\OneDriveTemp" }
        foreach ($r in $roots) {
            foreach ($d in @(Get-ChildItem -LiteralPath $r -Directory -Force -ErrorAction SilentlyContinue | Where-Object { Test-GoneSid $_.Name })) { if (Remove-FolderSafe $d.FullName) { $done++; $gonePaths += $d.FullName } else { $left++ } }
        }
        Add-Count 'Carpetas del equipo por usuario' $done $left 'papelera, fotos, directivas y datos de apps' $gonePaths
    }
    Invoke-Step 'Tareas programadas del usuario' {
        $done = 0; $left = 0; $gonePaths = @()
        foreach ($t in @(Get-ScheduledTask -ErrorAction Stop)) {
            if ($t.TaskName -like 'NodeDeploy-Formateo-*') { continue }
            $uid = "$($t.Principal.UserId)"; $hit = Test-GoneSid $t.TaskName
            if (-not $hit -and $uid -and $DeletedSids.Count -and $uid -notin 'SYSTEM', 'LOCAL SERVICE', 'NETWORK SERVICE') {
                if ($uid -notmatch '^S-1-') { try { $uid = (New-Object Security.Principal.NTAccount $uid).Translate([Security.Principal.SecurityIdentifier]).Value } catch {} }
                $hit = $DeletedSids -contains $uid
            }
            if (-not $hit) { continue }
            try { Unregister-ScheduledTask -InputObject $t -Confirm:$false -ErrorAction Stop; $done++; $gonePaths += "$($t.TaskPath)$($t.TaskName)" } catch { $left++ }
        }
        Add-Count 'Tareas programadas del usuario' $done $left 'tareas' $gonePaths
    }
    Invoke-Step 'Indice de busqueda' {
        # Guarda texto de los documentos y correos de todos. Windows lo rehace solo con lo que quede
        $key = 'HKLM:\SOFTWARE\Microsoft\Windows Search'
        $data = "$((Get-ItemProperty $key -ErrorAction SilentlyContinue).DataDirectory)"
        if (-not $data) { $data = "$env:ProgramData\Microsoft\Search\Data\" }
        $dir = Join-Path ([Environment]::ExpandEnvironmentVariables($data)) 'Applications\Windows'
        $svc = Get-Service WSearch -ErrorAction SilentlyContinue
        if (-not $svc -and -not (Test-Path -LiteralPath $dir)) { Add-Row 'Indice de busqueda' 'LIMPIO' 'sin servicio de busqueda'; return }
        $cfg = Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\WSearch' -ErrorAction SilentlyContinue
        $mode = if ($cfg.Start -eq 4) { 'disabled' } elseif ($cfg.Start -eq 3) { 'demand' } elseif ($cfg.DelayedAutostart -eq 1) { 'delayed-auto' } else { 'auto' }
        $r = $null
        try {
            if ($svc) { & sc.exe config WSearch start= disabled | Out-Null; Stop-Service WSearch -Force -ErrorAction Stop }
            for ($i = 0; $i -lt 5; $i++) { $r = Clear-FolderContent $dir; if (-not $r.Left) { break }; Start-Sleep -Seconds 2 }
            if (Test-Path $key) { Set-ItemProperty $key -Name SetupCompletedSuccessfully -Value 0 -Type DWord -ErrorAction Stop }
        } finally { if ($svc) { & sc.exe config WSearch start= $mode | Out-Null; if ($mode -ne 'disabled') { Start-Service WSearch -ErrorAction SilentlyContinue } } }
        if ($r.Left) { Add-Row 'Indice de busqueda' 'FALLO' "$($r.Left) elementos sin borrar en $dir" } else { Add-Row 'Indice de busqueda' 'BORRADO' 'Windows lo rehace solo' $dir }
    }
    Invoke-Step 'Temporales, volcados y cache del sistema' {
        $done = 0; $busy = 0; $gonePaths = @()
        $sp = "$env:windir\System32\config\systemprofile"; $svcs = "$env:windir\ServiceProfiles"
        $dirs = @("$env:windir\Temp", "$env:windir\Prefetch", "$env:windir\Minidump", "$env:windir\LiveKernelReports")
        $dirs += 'ReportArchive', 'ReportQueue', 'Temp' | ForEach-Object { "$env:ProgramData\Microsoft\Windows\WER\$_" }
        foreach ($p in $sp, "$svcs\LocalService", "$svcs\NetworkService") { $dirs += 'Temp', 'CrashDumps', 'Microsoft\Windows\INetCache' | ForEach-Object { "$p\AppData\Local\$_" } }
        foreach ($d in $dirs) { $r = Clear-FolderContent $d; $done += $r.Done; $busy += $r.Left; if ($r.Done) { $gonePaths += "$d ($($r.Done))" } }
        $dmp = "$env:windir\MEMORY.DMP"
        if (Test-Path -LiteralPath $dmp) { Remove-Item -LiteralPath $dmp -Force -ErrorAction Stop; $done++; $gonePaths += $dmp }
        # Lo que queda lo tiene abierto un servicio (antivirus, Windows): las sesiones de los usuarios ya estan cerradas
        Add-Row 'Temporales, volcados y cache del sistema' $(if ($done) { 'BORRADO' } else { 'LIMPIO' }) "$done elementos$(if ($busy) { "; $busy en uso por servicios de Windows, se quedan" })" $gonePaths
    }
    Invoke-Step 'Documentos en la cola de impresion' {
        $dir = "$((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Print\Printers' -ErrorAction SilentlyContinue).DefaultSpoolDirectory)"
        if (-not $dir) { $dir = "$env:windir\System32\spool\PRINTERS" }
        $svc = Get-Service Spooler -ErrorAction SilentlyContinue; $was = $svc -and $svc.Status -eq 'Running'
        $r = [pscustomobject]@{ Done = 0; Left = 0; Gone = @() }
        try { if ($was) { Stop-Service Spooler -Force -ErrorAction Stop }; $r = Clear-FolderContent $dir { param($i) $i.Extension -notin '.spl', '.shd', '.tmp' } }
        finally { if ($was) { Start-Service Spooler -ErrorAction SilentlyContinue } }
        Add-Count 'Documentos en la cola de impresion' $r.Done $r.Left 'ficheros' $r.Gone
    }
    Invoke-Step 'Archivos sin conexion' -Shared {
        $ns = "$env:windir\CSC\v2.0.6\namespace"
        if (@(Get-ChildItem -LiteralPath $ns -Force -ErrorAction SilentlyContinue).Count) {
            # Metodo de Microsoft: FormatDatabase = 1 y Windows vacia la cache al arrancar
            $k = 'HKLM:\SYSTEM\CurrentControlSet\Services\CSC\Parameters'
            if (-not (Test-Path $k)) { New-Item $k -Force -ErrorAction Stop | Out-Null }
            Set-ItemProperty $k -Name FormatDatabase -Value 1 -Type DWord -ErrorAction Stop
            Add-Row 'Archivos sin conexion' 'AL REINICIAR' 'copias locales de carpetas de red: Windows las vacia al arrancar' $ns
        } else { Add-Row 'Archivos sin conexion' 'LIMPIO' 'no habia nada' }
    }
    Invoke-Step 'Redes Wi-Fi guardadas' -Shared {
        # Se quedan las de Andersen y la conectada (hace falta para el dominio). Las que pone una directiva van aparte y no se tocan
        $wifi = @(Get-WifiProfiles)
        if (-not $wifi.Count) { Add-Row 'Redes Wi-Fi guardadas' 'LIMPIO' 'no habia ninguna'; return }
        $now = @(& netsh.exe wlan show interfaces 2>$null | ForEach-Object { if ($_ -match '^\s*(SSID|Profile|Perfil)\s*:\s*(.+?)\s*$') { $matches[2] } })
        foreach ($w in $wifi) {
            $why = Get-WifiKeepReason $w.Name $now $KeepWifi
            if ($why) { Add-Row 'Redes Wi-Fi guardadas' 'SE QUEDA' "$($w.Name) ($why)"; continue }
            & netsh.exe wlan delete profile "name=$($w.Name)" 2>&1 | Out-Null
            Add-Row 'Redes Wi-Fi guardadas' $(if (Test-Path -LiteralPath $w.File) { 'FALLO' } else { 'BORRADO' }) $w.Name
        }
    }
    Invoke-Step 'Carpetas publicas' -Shared {
        # Documentos publicos: se respeta la carpeta de una app instalada (p. ej. Wondershare)
        $apps = @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*' | ForEach-Object { Get-ItemProperty $_ -ErrorAction SilentlyContinue } | ForEach-Object { "$($_.DisplayName) $($_.Publisher)" })
        $done = 0; $left = 0; $gonePaths = @(); $stay = New-Object System.Collections.Generic.List[string]
        $pubKeep = {
            param($i)
            if ($i.Name -eq 'desktop.ini' -or ($i.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return $true }
            if ($ScriptDir -and "$ScriptDir\".StartsWith("$($i.FullName)\", [StringComparison]::OrdinalIgnoreCase)) { return $true }
            if ($i.PSIsContainer -and $i.Name.Length -ge 4 -and @($apps | Where-Object { $_.IndexOf($i.Name, [StringComparison]::OrdinalIgnoreCase) -ge 0 }).Count) { $stay.Add($i.FullName); return $true }
            return $false
        }
        foreach ($n in 'Documents', 'Downloads', 'Music', 'Pictures', 'Videos') { $r = Clear-FolderContent "$env:SystemDrive\Users\Public\$n" $pubKeep; $done += $r.Done; $left += $r.Left; $gonePaths += $r.Gone }
        $r = Clear-FolderContent "$env:SystemDrive\Users\Public\Desktop" { param($i) (& $pubKeep $i) -or $i.Extension -in '.lnk', '.url' }; $done += $r.Done; $left += $r.Left; $gonePaths += $r.Gone
        Add-Count 'Carpetas publicas' $done $left 'elementos' $gonePaths
        foreach ($s in $stay) { Add-Row 'Carpetas publicas' 'SE QUEDA' "$s (de una app instalada)" }
    }
    Invoke-Step 'Windows anterior' {
        $o = "$env:SystemDrive\Windows.old\Users"
        if (-not (Test-Path -LiteralPath $o)) { Add-Row 'Windows anterior' 'LIMPIO' 'no hay Windows.old' }
        elseif (Remove-FolderSafe $o) { Add-Row 'Windows anterior' 'BORRADO' $o } else { Add-Row 'Windows anterior' 'FALLO' "quedan ficheros en $o" }
    }
    Invoke-Step 'Puntos de restauracion y copias de volumen' {
        $sh = @(Get-CimInstance Win32_ShadowCopy -ErrorAction Stop); $why = ''
        foreach ($s in $sh) { try { Remove-CimInstance -InputObject $s -ErrorAction Stop } catch { $why = $_.Exception.Message } }
        $left = @(Get-CimInstance Win32_ShadowCopy -ErrorAction Stop | Where-Object { $sh.ID -contains $_.ID }).Count
        if ($left) { Add-Row 'Puntos de restauracion y copias de volumen' 'FALLO' "quedan $left con ficheros de los usuarios (puede bloquearlo el antivirus): $why" }
        else { Add-Count 'Puntos de restauracion y copias de volumen' $sh.Count 0 'copias' }
    }
    Invoke-Step 'Datos fuera de los perfiles' {
        $x = @(Get-ExtraFolders)
        if ($x.Count) { Add-Row 'Datos fuera de los perfiles' 'REVISAR' "no se borran solos, mira si son del usuario: $($x -join '; ')" } else { Add-Row 'Datos fuera de los perfiles' 'LIMPIO' 'nada fuera de lo normal' }
    }
    # Lo ultimo: que lo borrado no se pueda recuperar del disco
    foreach ($d in $internal) {
        Invoke-Step "Espacio libre de $d" {
            $media = ''
            try { $num = (Get-Partition -DriveLetter $d[0] -ErrorAction Stop).DiskNumber; $media = "$((Get-PhysicalDisk -ErrorAction Stop | Where-Object { "$($_.DeviceId)" -eq "$num" } | Select-Object -First 1).MediaType)" } catch {}
            $off = @(& fsutil.exe behavior query DisableDeleteNotify 2>$null | Where-Object { $_ -match 'NTFS.*=\s*1' }).Count
            if ($media -eq 'HDD') { Add-Row "Espacio libre de $d" 'REVISAR' "disco mecanico: lo borrado se puede recuperar. Sobrescribir (horas): cipher /w:$d\"; return }
            if ($off) { Add-Row "Espacio libre de $d" 'REVISAR' 'TRIM desactivado en Windows: fsutil behavior set DisableDeleteNotify 0 y repetir'; return }
            # Sin TRIM no queda nada a la vista, pero lo borrado podria recuperarse con herramientas: decide una persona
            try { Optimize-Volume -DriveLetter $d[0] -ReTrim -ErrorAction Stop }
            catch { Write-Log "TRIM en $($d): $($_.Exception.Message)" 'WARN'; Add-Row "Espacio libre de $d" 'REVISAR' "el disco no admite TRIM. Sobrescribir (horas): cipher /w:$d\"; return }
            Add-Row "Espacio libre de $d" $(if ($media -eq 'SSD') { 'BORRADO' } else { 'REVISAR' }) "TRIM enviado a todo el espacio libre (disco $(if ($media) { $media } else { 'de tipo desconocido' }))"
        }
        Invoke-Step "BitLocker en $d" {
            $b = Get-BitLockerState $d
            Add-Row "BitLocker en $d" $(if ($b -eq 'cifrado y protegido') { 'SE QUEDA' } else { 'REVISAR' }) $b
        }
    }
    return $rows.ToArray()
}
function Write-Acta($Rows, [string[]]$Deleted, [string]$Moment, [string[]]$Waiting = @(), [string[]]$Failed = @()) {
    # Evidencia para la auditoria: que equipo, cuando, que se borro, como se comprobo y que queda pendiente
    $Rows = @($Rows)
    $file = Join-Path $logDir "Acta_$($env:COMPUTERNAME)_$stamp.txt"
    $bios = Get-CimInstance Win32_BIOS -ErrorAction SilentlyContinue; $sys = Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue
    $disks = @(try { Get-PhysicalDisk -ErrorAction Stop | Where-Object { "$($_.BusType)" -ne 'USB' } | ForEach-Object { "$($_.FriendlyName) | $($_.MediaType) | serie $("$($_.SerialNumber)".Trim())" } } catch {})
    $bad = @($Rows | Where-Object Status -eq 'FALLO'); $rev = @($Rows | Where-Object Status -eq 'REVISAR'); $omi = @($Rows | Where-Object Status -eq 'OMITIDO')
    $verdict = if ($bad.Count + $Failed.Count) { "INCOMPLETO: $($bad.Count + $Failed.Count) fallo(s)" } elseif ($Waiting.Count) { 'PENDIENTE DE REINICIO: falta borrar lo que estaba en uso (acta aparte al arrancar)' } elseif ($omi.Count) { 'PARCIAL: se conserva el perfil de otra persona' } elseif ($rev.Count) { "COMPLETO, con $($rev.Count) punto(s) que revisar a mano" } else { 'COMPLETO' }
    $l = New-Object System.Collections.Generic.List[string]
    $l.Add('ACTA DE BORRADO PARA REUTILIZAR UN EQUIPO')
    $l.Add('Evidencia para ISO/IEC 27001:2022, anexo A 7.14 (reutilizacion segura de equipos) y 8.10 (eliminacion de informacion)')
    $l.Add(''); $l.Add("Resultado   $verdict"); $l.Add("Fecha       $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz') ($Moment)")
    $l.Add("Equipo      $env:COMPUTERNAME | $($sys.Manufacturer) $($sys.Model) | serie $("$($bios.SerialNumber)".Trim())")
    foreach ($d in $disks) { $l.Add("Disco       $d") }
    $l.Add(''); $l.Add('CUENTAS Y PERFILES BORRADOS')
    if ($Deleted.Count) { foreach ($d in $Deleted) { $l.Add("  - $d") } } else { $l.Add('  (ninguno en esta pasada)') }
    foreach ($w in $Waiting) { $l.Add("  ! $w (en uso: se borra al reiniciar)") }
    foreach ($w in $Failed) { $l.Add("  x $w (NO se pudo borrar entero)") }
    $l.Add(''); $l.Add('RASTRO EN EL EQUIPO')
    foreach ($r in $Rows) { $l.Add(('  {0,-13} {1} | {2}' -f "[$($r.Status)]", $r.Area, $r.Detail)) }
    $l.Add(''); $l.Add('SE CONSERVA A PROPOSITO')
    $l.Add('  Windows, apps, union al dominio o a Entra, certificados del equipo y registros de eventos (evidencia, control 8.15).')
    $l.Add(''); $l.Add('PENDIENTE FUERA DEL EQUIPO (a mano)')
    $l.Add('  - Cambiar el usuario principal del dispositivo en Intune.')
    $l.Add('  - Rotar la clave de recuperacion de BitLocker: el usuario anterior pudo verla.')
    $l.Add('  - Revocar los certificados de la persona, si los emitio la empresa.')
    $l.Add('  - Archivar esta acta fuera del equipo.')
    Set-Content -LiteralPath $file -Value $l -Encoding UTF8 -ErrorAction Stop
    Write-Log "Acta: $file | $verdict | SHA-256 $((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash)"
    return [pscustomobject]@{ File = $file; Verdict = $verdict; Fails = $bad.Count }
}
#region Log del escritorio: lo borrado, con rutas y tiempos, para ver de un vistazo si ha ido bien
function Get-ProfileCertificates([string]$Path) {
    # Certificados personales que se van con el perfil (se leen del fichero: la sesion de ese usuario no esta abierta)
    if (-not $Path) { return }
    foreach ($f in @(Get-ChildItem -LiteralPath (Join-Path $Path 'AppData\Roaming\Microsoft\SystemCertificates\My\Certificates') -File -Force -ErrorAction SilentlyContinue)) {
        try { $c = New-Object Security.Cryptography.X509Certificates.X509Certificate2 (,[IO.File]::ReadAllBytes($f.FullName)); "$($c.Subject) | caduca $($c.NotAfter.ToString('yyyy-MM-dd')) | $($c.Thumbprint)" }
        catch { "$($f.Name) (no se pudo leer)" }
    }
}
function Format-LogItems([string[]]$Items, [int]$Max = 15) {
    $Items = @($Items | Where-Object { $_ })
    foreach ($i in @($Items | Select-Object -First $Max)) { "      $i" }
    if ($Items.Count -gt $Max) { "      ... y $($Items.Count - $Max) mas" }
}
function Format-TraceLines($Rows) {
    $mark = @{ 'BORRADO' = '[OK]'; 'FALLO' = '[X]'; 'REVISAR' = '[!]'; 'OMITIDO' = '[-]'; 'AL REINICIAR' = '[..]' }
    foreach ($r in @($Rows | Where-Object { $mark.ContainsKey("$($_.Status)") })) {
        ('{0,-6}{1,-44}{2,8}' -f $mark["$($r.Status)"], $r.Area, $(if ($r.Secs) { "$($r.Secs) s".Replace('.', ',') } else { '' })).TrimEnd()
        "      $($r.Detail)"
        Format-LogItems $r.Items
    }
    $none = @($Rows | Where-Object Status -eq 'LIMPIO' | ForEach-Object { $_.Area })
    if ($none.Count) { ''; 'NO HABIA NADA'; $none | ForEach-Object { "      $_" } }
    $stay = @($Rows | Where-Object Status -eq 'SE QUEDA')
    if ($stay.Count) { ''; 'SE QUEDA'; $stay | ForEach-Object { "      $($_.Area): $($_.Detail)" } }
}
function Write-DesktopLog([string]$Result, [string[]]$Body = @()) {
    # En el escritorio de quien lo lanza, no en el publico: lleva nombres de los usuarios anteriores
    if (-not $Script:DesktopLog) { return }
    $l = @("FORMATEO    $env:COMPUTERNAME", "Resultado   $Result", "Inicio      $($Script:StartTime.ToString('yyyy-MM-dd HH:mm:ss'))") + $Body
    try { Set-Content -LiteralPath $Script:DesktopLog -Value $l -Encoding UTF8 -ErrorAction Stop }
    catch { Write-Log "No se pudo escribir el log del escritorio: $($_.Exception.Message)" 'WARN'; $Script:DesktopLog = '' }
}
#endregion

# Modo -Rastro: lo lanza Invoke-TraceAsSystem en una tarea de SYSTEM; el encargo y el resultado van en la carpeta de informes
if ($Rastro) {
    $job = Get-Content -LiteralPath $Rastro -Raw -Encoding UTF8 | ConvertFrom-Json
    $Script:LogFile = $job.LogFile
    try {
        $rows = @(Invoke-TraceCleanup -SessionSid $job.SessionSid -DeletedSids @($job.DeletedSids) -PendingSids @($job.PendingSids) -KeepWifi @($job.KeepWifi) -ScriptDir $job.ScriptDir -StepFile "$Rastro.paso")
    } catch { $rows = @([pscustomobject]@{ Area = 'Limpieza del rastro'; Status = 'FALLO'; Detail = $_.Exception.Message }) }
    [pscustomobject]@{ Rows = $rows } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath "$Rastro.tmp" -Encoding UTF8
    Move-Item -LiteralPath "$Rastro.tmp" -Destination "$Rastro.hecho" -Force
    exit 0
}
#endregion

#region Modo de arranque (-Pendientes): lo lanza la tarea NodeDeploy-Formateo-Pendientes como SYSTEM, antes de que nadie
#        inicie sesion, para los perfiles que seguian en uso. Sin preguntas; informe propio en la carpeta de informes.
if ($Pendientes) {
    $plKey = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList'
    Write-Log "Formateo.ps1 (arranque) | equipo $env:COMPUTERNAME | usuario $env:USERNAME | pendientes: $Pendientes"
    $left = 0; $bootDone = @(); $bootFail = @()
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
        if ($res.Status -eq 'ok' -and -not $still.Count) { Write-Log "$($name): borrado$(if ($path) { " ($path)" } else { ' (ya no tenia perfil)' })" 'OK'; $bootDone += "$name | $sid | $path" }
        else { $left++; $bootFail += "$name | $sid | $path"; Write-Log "$($name): no se pudo borrar ($($res.Status) $($still -join ', '))" 'ERROR' }
    }
    # El rastro de estos usuarios: en la pasada anterior su perfil aun existia. Si algo falla queda en el acta, sin reintentos
    try {
        $bootRows = @(Invoke-TraceCleanup -SessionSid '' -DeletedSids @($Pendientes -split '[,;\s]+'))
        $acta = Write-Acta $bootRows $bootDone 'al arrancar, continuacion del acta anterior' @() $bootFail
        Write-Log "Rastro: $($acta.Verdict)" $(if ($acta.Fails) { 'WARN' } else { 'OK' })
    } catch { Write-Log "Rastro: $($_.Exception.Message)" 'ERROR' }
    # El log del escritorio decia PENDIENTE DE REINICIO: se completa con lo borrado ahora
    $ptr = Join-Path $logDir 'escritorio.ruta'
    try {
        $desk = "$(Get-Content -LiteralPath $ptr -TotalCount 1 -Encoding UTF8 -ErrorAction Stop)"
        if ($desk -and (Test-Path -LiteralPath $desk)) {
            $bad = $left + @($bootRows | Where-Object Status -eq 'FALLO').Count
            $final = if ($bad) { "CON FALLOS ($bad), completado al reiniciar" } else { 'OK, completado al reiniciar' }
            $txt = @(Get-Content -LiteralPath $desk -Encoding UTF8 | ForEach-Object { if ($_ -match '^Resultado   ') { "Resultado   $final" } else { $_ } })
            $txt += @('', "AL REINICIAR   $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')") + @($bootDone | ForEach-Object { "[OK]  $_" }) + @($bootFail | ForEach-Object { "[X]   $_" }) + @(Format-TraceLines @($bootRows | Where-Object Status -in 'BORRADO', 'FALLO', 'AL REINICIAR'))   # lo demas ya esta arriba
            Set-Content -LiteralPath $desk -Value $txt -Encoding UTF8 -ErrorAction Stop
        }
        if (-not $left) { Remove-Item -LiteralPath $ptr -Force -ErrorAction SilentlyContinue }
    } catch { Write-Log "Log del escritorio sin completar: $($_.Exception.Message)" }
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
if (-not $Simular) { Start-Ui }
$Script:Ui.Head = $env:COMPUTERNAME
if ($Si) { $Script:Ui.Steps = @('usuarios', 'borrar', 'rastro', 'comprobar') }
Set-UiStep $Script:Ui.Steps[0]

# 0) Comprobaciones previas
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { Say 'Hace falta ejecutarlo como administrador (Pincha_pa_formatear.bat lo pide solo).' 'ERROR'; exit 4 }

# ACL de carpeta solo para administradores: SYSTEM y Administradores control total, Usuarios lectura, sin herencia
function New-AdminOnlyAcl([switch]$NoUsers) {
    $acl = New-Object Security.AccessControl.DirectorySecurity
    $acl.SetOwner([Security.Principal.SecurityIdentifier]'S-1-5-32-544')
    $acl.SetAccessRuleProtection($true, $false)
    $inh = [Security.AccessControl.InheritanceFlags]'ContainerInherit, ObjectInherit'
    foreach ($pair in @(@('S-1-5-18', 'FullControl'), @('S-1-5-32-544', 'FullControl'), @('S-1-5-32-545', 'ReadAndExecute'))) {
        if ($NoUsers -and $pair[0] -eq 'S-1-5-32-545') { continue }
        $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new([Security.Principal.SecurityIdentifier]$pair[0],
            [Security.AccessControl.FileSystemRights]$pair[1], $inh, [Security.AccessControl.PropagationFlags]::None,
            [Security.AccessControl.AccessControlType]::Allow))
    }
    return $acl
}

# Los informes y actas llevan nombres de los usuarios anteriores: el usuario nuevo no puede leerlos
if ($logDir -ne $env:TEMP -and -not ((Get-Item -LiteralPath $logDir -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
    try { Set-Acl -LiteralPath $logDir -AclObject (New-AdminOnlyAcl -NoUsers) -ErrorAction Stop } catch { Write-Log "No se pudo proteger $($logDir): $($_.Exception.Message)" 'WARN' }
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
# Lanza Invoke-TraceCleanup como SYSTEM (tarea de un solo uso con la copia protegida) y devuelve sus filas
function Invoke-TraceAsSystem([string[]]$DeletedSids, [string[]]$PendingSids) {
    $task = 'NodeDeploy-Formateo-Rastro'
    $job = Join-Path $logDir "rastro_$stamp.json"
    $sw = [Diagnostics.Stopwatch]::StartNew(); $tick = 0
    try {
        $copy = New-ProtectedTaskCopy
        [pscustomobject]@{ SessionSid = $mySid; DeletedSids = @($DeletedSids); PendingSids = @($PendingSids); LogFile = $Script:LogFile; ScriptDir = $PSScriptRoot
            KeepWifi = @($ConservarWifi | ForEach-Object { "$_" -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ }) } | ConvertTo-Json | Set-Content -LiteralPath $job -Encoding UTF8 -ErrorAction Stop
        $act = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ('-NoProfile -ExecutionPolicy Bypass -File "{0}" -Rastro "{1}"' -f $copy, $job)
        $pri = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
        $set = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Hours 1)
        Register-ScheduledTask -TaskName $task -TaskPath '\' -Action $act -Principal $pri -Settings $set -Force -ErrorAction Stop | Out-Null
        Start-ScheduledTask -TaskPath '\' -TaskName $task -ErrorAction Stop
        while (-not (Test-Path -LiteralPath "$job.hecho")) {
            if ($sw.Elapsed.TotalMinutes -gt 60) { throw 'no termino en 60 minutos' }
            if ($sw.Elapsed.TotalSeconds -gt 20 -and $tick % 20 -eq 0 -and "$((Get-ScheduledTask -TaskPath '\' -TaskName $task).State)" -ne 'Running') {
                Start-Sleep -Seconds 2
                if (-not (Test-Path -LiteralPath "$job.hecho")) { throw "la tarea termino sin resultado (codigo $((Get-ScheduledTaskInfo -TaskPath '\' -TaskName $task).LastTaskResult))" }
            }
            if ($Script:Ui.Live) {
                # Lo ultimo hecho y lo que se esta haciendo; lo que no tenia nada que borrar no se ensena
                $st = @(Get-Content -LiteralPath "$job.paso" -ErrorAction SilentlyContinue | Where-Object { $_ })
                if ($st.Count) {
                    $w = (Get-UiWidth) - 6
                    $done = @($st | Select-Object -SkipLast 1 | ForEach-Object { , ($_ -split '\|') } | Where-Object { $_[0] -notin 'LIMPIO', 'SE QUEDA' } | Select-Object -Last 10)
                    $dyn = @($done | ForEach-Object { , (Join-LeftRight @($(if ($_[0] -eq 'BORRADO') { 'f' } elseif ($_[0] -eq 'FALLO') { 'h' } else { 'y' }), "$($Script:Sq) ", 'f', $_[1]) @('m', $(if ($_[2] -and $_[2] -ne '0') { "$($_[2]) s".Replace('.', ',') } else { '' })) $w) })
                    $dyn += , @('a', "$($Script:Spin[$tick % 4]) $($st[-1])")
                    Set-UiDyn $dyn
                }
            }
            $tick++; Start-Sleep -Milliseconds 250
        }
        return @((Get-Content -LiteralPath "$job.hecho" -Raw -Encoding UTF8 | ConvertFrom-Json).Rows)
    } catch {
        return @([pscustomobject]@{ Area = 'Limpieza del rastro'; Status = 'FALLO'; Detail = $_.Exception.Message })
    } finally {
        Set-UiDyn
        Write-Log "Limpieza del rastro: $([int]$sw.Elapsed.TotalSeconds) s"
        Unregister-ScheduledTask -TaskPath '\' -TaskName $task -Confirm:$false -ErrorAction SilentlyContinue
        foreach ($f in $job, "$job.paso", "$job.tmp", "$job.hecho") { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue }
    }
}
function Show-TracePreview {
    if (-not $Script:Ui.Live) { Set-UiStep 'rastro' }
    Write-Log '== RASTRO (antes) =='
    $certs = @(Get-MachineCertificates)
    foreach ($c in @($certs | Where-Object Personal)) { Say "certificado de persona, se borra: $($c.Subject) ($($c.Why))" 'WARN' }
    Say "certificados del equipo que se quedan: $(@($certs | Where-Object { -not $_.Personal }).Count)"
    $w = @(Get-WifiProfiles | ForEach-Object { $_.Name } | Where-Object { -not (Get-WifiKeepReason $_) } | Sort-Object -Unique)
    if ($w.Count) { Say "Wi-Fi guardadas (sin contar las de Andersen), se borran menos la conectada: $($w -join ', ')" }
    $x = @(Get-ExtraFolders)
    if ($x.Count) { Say "fuera de los perfiles, NO se borra (mira si es del usuario): $($x -join '; ')" 'WARN' }
    foreach ($d in Get-InternalDrives) { $b = Get-BitLockerState $d; Say "BitLocker en $d $b" $(if ($b -eq 'cifrado y protegido') { 'INFO' } else { 'WARN' }) }
    if (-not $Script:BorrarCredenciales) { Say 'credenciales guardadas: NO se borran (desactivado en el script)' 'WARN' }
    Say "ademas: $(if ($Script:BorrarCredenciales) { 'credenciales en cache, Windows Hello, ' })biometria, indice, temporales, cola de impresion, puntos de restauracion y TRIM"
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
# Se mira antes por COM: cargar el modulo ScheduledTasks cuesta de 2 a 4 s y casi nunca hay tarea
function Test-TaskAbsent([string]$Name) {
    try { $svc = New-Object -ComObject Schedule.Service; $svc.Connect(); $names = @($svc.GetFolder('\').GetTasks(1) | ForEach-Object { $_.Name }); return $names -notcontains $Name }
    catch { if ($Error.Count) { $Error.RemoveAt(0) }; return $false }   # si no se puede saber, que lo mire Get-ScheduledTask
}
$oldTask = if (Test-TaskAbsent $Script:PendingTaskName) { $null } else { Get-ScheduledTask -TaskPath '\' -TaskName $Script:PendingTaskName -ErrorAction SilentlyContinue }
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
$Script:Ui.Head = "$env:COMPUTERNAME  $(if ($curDomain) { $curDomain } else { 'sin dominio' })"
if (-not $Script:Ui.Live) { Write-UiOk 'sesion' "$($me.Name)$(if ($mySid -eq $adminSid) { ' (Administrador local)' })"; Write-UiOk 'equipo' $Script:Ui.Head }
Write-Log "Equipo: $env:COMPUTERNAME | dominio: $(if ($curDomain) { $curDomain } else { 'no' }) | sesion local: $sessionIsLocal"
if ($mySid -ne $adminSid) { Say "La sesion es $($me.Name), no el Administrador local: esa cuenta se queda" 'WARN'; if ($Script:Ui.Live) { Add-UiLine @('f', '') } }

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
        Set-UiDyn @(, @('m', "midiendo $($prof.LocalPath)"))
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
    $Script:Ui.Hold = $true; Set-UiDyn
    Write-Log '== CUENTAS Y PERFILES =='
    if (-not $Found.Items.Count) { foreach ($k in $Found.Kept) { Write-UiOk 'se queda' $k; Write-Log "Se queda: $k" }; Say 'No hay cuentas ni perfiles de otros usuarios que borrar.' 'OK'; return }
    $w = (Get-UiWidth) - 6
    for ($i = 0; $i -lt $Found.Items.Count; $i++) {
        $it = $Found.Items[$i]
        $last = if ($it.LastUse) { ([datetime]$it.LastUse).ToString('yyyy-MM-dd') } else { 'nunca' }
        $short = switch -Wildcard ($it.Kind) { 'cuenta local + perfil' { 'local' } 'cuenta local sin*' { 'sin perfil' } '*Entra*' { 'Entra' } '*dominio*' { 'dominio' } 'perfil huerfano' { 'huerfano' } default { 'carpeta' } }
        $name = "$($it.Label)" -replace '^\([^)]*\) ', ''
        $right = '{0}  {1}  {2,9}' -f $short.PadRight(10), $last.PadRight(10), (Format-Size $it.Bytes)
        $room = $w - $right.Length - 6
        if ($name.Length -gt $room) { $name = $name.Substring(0, $room - 3) + '...' }
        Add-UiLine (Join-LeftRight @('m', ('{0,2}  ' -f ($i + 1)), 'f', $name) @('m', $right) $w)
        if ($it.Loaded) { Add-UiLine @('y', '    ! sesion abierta, se cierra') }
        Write-Log ("[{0}] {1} | {2} | {3} | {4} | {5} | ultimo uso {6}" -f ($i + 1), $it.Label, $it.Kind, $it.Sid, $it.Path, (Format-Size $it.Bytes), $last)
    }
    Add-UiLine @('f', '')
    foreach ($k in $Found.Kept) { Write-UiOk 'se queda' $k; Write-Log "Se queda: $k" }
}
#endregion

# Simulacion: lo que hay, sin preguntar nada
if ($Simular) {
    Set-UiStep 'usuarios'
    Show-Accounts (Find-Accounts)
    Show-TracePreview
    $dl = @(Get-DomainList)
    Set-UiStep 'nombre y dominio'
    Write-UiOk 'nombre del equipo' $env:COMPUTERNAME
    Write-UiOk 'dominio' $(if ($curDomain) { $curDomain } else { 'sin dominio' })
    Write-UiNote "sedes en Dominios.txt: $(if ($dl.Count) { ($dl | ForEach-Object { "$($_.Name) ($($_.Domain))" }) -join ', ' } else { 'no encontrado (el dominio se escribiria a mano)' })"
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
    $Script:Ui.Hold = $true
    Write-UiOption '1' 'borrar usuarios y su rastro'
    Write-UiOption '2' 'cambiar el nombre' $env:COMPUTERNAME
    Write-UiOption '3' 'cambiar de dominio' $(if ($curDomain) { $curDomain } else { 'sin dominio' })
    Write-UiOption '0' 'salir'
    $pre = @(if ($NuevoNombre) { 2 }) + @(if ($Dominio) { 3 })
    $sel = $null
    $Script:Ui.OnPrompt = { Start-SizePrefetch }
    while ($null -eq $sel) {
        $txt = Read-UiText 'una o varias, por ejemplo 1 o 1,2'
        if (-not $txt) { continue }   # Enter suelto (o una tecla que llego antes): se vuelve a preguntar
        if ($txt -eq '0') { Stop-SizePrefetch; Say "Salir: no se ha cambiado nada.$(Get-StateNote)" 'WARN'; exit 5 }
        $sel = ConvertFrom-Selection $txt 3
        if ($null -eq $sel) { Write-UiWarn 'escribe 1, 2, 3 (o varias separadas por coma) o 0' }
    }
    $acts = @(@($sel) + $pre | Sort-Object -Unique)
    if ($acts -notcontains 1) { Stop-SizePrefetch }
}
Write-Log "Acciones: $($acts -join ',')"
$Script:Ui.Steps = @(if (-not $Si) { 'acciones' }) + @(if ($acts -contains 1) { 'usuarios' }) + @(if ($acts -contains 2) { 'nombre' }) + @(if ($acts -contains 3) { 'dominio' }) +
    @(if ($acts -contains 1) { 'borrar', 'rastro' }) + @(if ($acts -contains 2 -or $acts -contains 3) { 'aplicar' }) + 'comprobar'
Set-UiSummary 'acciones' (@(@('borrar usuarios', 'nombre', 'dominio') | Where-Object { $acts -contains ([Array]::IndexOf(@('borrar usuarios', 'nombre', 'dominio'), $_) + 1) }) -join ', ')

# 1a) Cuentas y perfiles
$toDelete = @()
$items = @()
$opt = ''
if ($acts -contains 1) {
    Set-UiStep 'usuarios'
    $found = Find-Accounts
    Stop-SizePrefetch
    try { Show-Accounts $found } finally { $Script:Ui.Hold = $false }
    Update-Ui
    if ($Script:TrustBroken) { Say 'El equipo ha perdido la relacion de confianza con el dominio (no resuelve algunas cuentas de dominio). Se puede borrar igual; para arreglarla: opcion 3 (volver a unirlo) o Test-ComputerSecureChannel -Repair -Credential DOMINIO\usuario.' 'WARN' }
    $items = @($found.Items)
    Set-UiSummary 'usuarios' 'no habia ninguno'
    if ($items.Count) {
        if ($Si) {
            $chosen = @(0..($items.Count - 1))
        } else {
            Add-UiLine @('f', '')
            Write-UiOption '1' 'borrar todos'
            Write-UiOption '2' 'elegir'
            Write-UiOption '0' 'ninguno'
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
        $tb = 0.0; foreach ($d in $toDelete) { if ($d.Bytes -gt 0) { $tb += $d.Bytes } }
        Set-UiSummary 'usuarios' "$($toDelete.Count) de $($items.Count), $(Format-Size $tb)"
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
        Set-UiStep 'nombre'
        $hint = if ($env:COMPUTERNAME -match '^([A-Za-z0-9]+)-') { "; sin guion se queda el prefijo: JuanPerez = $($matches[1])-JuanPerez" } else { '' }
        Write-UiNote "Enter = dejar $env:COMPUTERNAME$hint (max. 15 caracteres)"
        $newName = $null
        while ($null -eq $newName) {
            $newName = Resolve-NewComputerName (Read-UiText 'nombre nuevo') $env:COMPUTERNAME
            if ($null -eq $newName) { Write-UiWarn 'no valido: max. 15 caracteres, letras, numeros o guion' }
        }
    }
    if ($newName -ieq $env:COMPUTERNAME) { $newName = '' }
    Set-UiSummary 'nombre' $(if ($newName) { $newName } else { 'sin cambio' })
}

# 1c) Dominio
$targetDomain = $null      # $null = no cambiar; 'no' = sacarlo a grupo de trabajo; si no, el dominio
$joinCred = $null; $unjoinCred = $null
if ($acts -contains 3) {
    Set-UiStep 'dominio'
    Set-UiSummary 'dominio' 'sin cambio'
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
            Set-UiSummary 'dominio' $(if ($ans -eq 'no') { 'sin dominio' } else { $ans })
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
Write-Log '== PLAN =='
$doTrace = [bool]$toDelete.Count -or ($acts -contains 1 -and -not @($items).Count)   # sin nadie que borrar tambien limpia el rastro; si se ha elegido "ninguno", no
$needYes = -not $Si -and (($opt -eq '2' -and $toDelete.Count) -or ($doTrace -and -not $toDelete.Count) -or $targetDomain)
if ($needYes) { Set-UiStep 'revisar'; Set-UiSummary 'revisar' 'confirmado' }
$totalBytes = 0
foreach ($d in $toDelete) {
    if ($needYes) { Add-UiLine (Join-LeftRight @('h', "$($d.Label)") @('m', (Format-Size $d.Bytes)) ((Get-UiWidth) - 6)) }
    Write-Log "Borrar: $($d.Label) | $($d.Kind) | $($d.Path)"
    if ($d.Bytes -gt 0) { $totalBytes += $d.Bytes }
}
if (-not $doTrace) { $Script:Ui.Steps = @($Script:Ui.Steps | Where-Object { $_ -notin 'borrar', 'rastro' }) }
elseif (-not $toDelete.Count) { $Script:Ui.Steps = @($Script:Ui.Steps | Where-Object { $_ -ne 'borrar' }) }
if ($doTrace -and ($needYes -or -not $Script:Ui.Live)) { if ($needYes) { Add-UiLine @('f', '') }; Show-TracePreview }
if ($newName) { if ($needYes) { Write-UiOk 'nombre' "$env:COMPUTERNAME -> $newName" }; Write-Log "Renombrar: $env:COMPUTERNAME -> $newName" }
if ($targetDomain) {
    $dTxt = if ($targetDomain -eq 'no') { "$curDomain -> sin dominio (WORKGROUP)" } elseif ($curDomain) { "$curDomain -> $targetDomain" } else { "sin dominio -> $targetDomain" }
    Write-UiOk 'dominio' $dTxt; Write-Log "Dominio: $dTxt | usuario $(if ($joinCred) { $joinCred.UserName }) | saca $(if ($unjoinCred) { $unjoinCred.UserName })"
}
if (-not $toDelete.Count -and -not $doTrace -and -not $newName -and -not $targetDomain) {
    Set-UiStep 'comprobar'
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
if ($needYes) {
    if ($doTrace) { Add-UiLine @('f', ''); Add-UiLine @('h', 'lo borrado no se puede recuperar') }
    if ((Read-UiText 'escribe SI para seguir, otra cosa cancela') -ine 'SI') { Say "Cancelado: no se ha cambiado nada.$(Get-StateNote)" 'WARN'; exit 5 }
}
Write-Log 'Confirmado'
if ($toDelete.Count) { Set-UiStep 'borrar' }

$errors  = New-Object System.Collections.Generic.List[string]
$skipped = New-Object System.Collections.Generic.List[string]
$warns   = New-Object System.Collections.Generic.List[string]
$plKey = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList'

# Se escribe ya: si la pasada se corta a medias, en el escritorio queda EN CURSO y no parece que haya ido bien
$Script:StartTime = Get-Date
$swAll = [Diagnostics.Stopwatch]::StartNew()
$desktop = [Environment]::GetFolderPath('DesktopDirectory')
$Script:DesktopLog = if ($desktop -and (Test-Path -LiteralPath $desktop)) { Join-Path $desktop "Formateo_$($env:COMPUTERNAME)_$stamp.txt" } else { '' }
$itemInfo = @{}   # etiqueta -> segundos y certificados
Write-DesktopLog 'EN CURSO (si sigue asi, se corto a medias)' @(@('', 'POR BORRAR') + @($toDelete | ForEach-Object { "      $($_.Label)  $($_.Path)" }))

# 3a) Cerrar las sesiones de los usuarios que se borran
$loaded = @($toDelete | Where-Object Loaded)
if ($loaded.Count) {
    Set-UiDyn @(, @('m', 'cerrando sus sesiones'))
    foreach ($s in @(Get-OtherSessions)) {
        if (@($loaded | Where-Object { ($_.Label -split '\\')[-1] -ieq $s.User -or ($_.Path -and (Split-Path $_.Path -Leaf) -ieq $s.User) }).Count) {
            & logoff.exe $s.Id 2>$null; Write-Log "Sesion de $($s.User) cerrada (id $($s.Id))" 'OK'
        }
    }
    $ls = @($loaded | ForEach-Object { $_.Sid })
    # Tras cerrar la sesion, Windows tarda en soltar el perfil (OneDrive, indexador, antivirus): hasta 90 s. Lo que siga
    # en uso se borra al reiniciar (3d-bis).
    $sw0 = [Diagnostics.Stopwatch]::StartNew()
    while ($sw0.Elapsed.TotalSeconds -lt 90) {
        if (-not @(Get-CimInstance Win32_UserProfile -ErrorAction SilentlyContinue | Where-Object { $_.Loaded -and $ls -contains $_.SID }).Count) { break }
        Set-UiDyn @(, @('m', "esperando a que Windows suelte el perfil, $([int]$sw0.Elapsed.TotalSeconds) s de 90"))
        Start-Sleep -Seconds 2
    }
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
$marks = @{}   # indice -> estado y segundos de lo ya hecho
function Show-DeleteStep([int]$Now, [double]$Freed, [double]$Frac, [double]$Eta, [int]$Tick) {
    # Lista con lo hecho, lo actual y lo que falta (como mucho 12 lineas) y la barra. No toca nada: solo dibuja
    if (-not $Script:Ui.Live) { return }
    $w = (Get-UiWidth) - 6; $dyn = @()
    $from = [Math]::Max(0, [Math]::Min($Now - 5, $toDelete.Count - 12))
    for ($i = $from; $i -lt [Math]::Min($toDelete.Count, $from + 12); $i++) {
        $d = $toDelete[$i]; $size = Format-Size $d.Bytes
        if ($marks.ContainsKey($i)) {
            $k = $marks[$i]
            $c = if ($k.Status -eq 'ok') { 'f' } elseif ($k.Status -eq 'loaded') { 'y' } else { 'h' }
            $note = if ($k.Status -eq 'ok') { '' } elseif ($k.Status -eq 'loaded') { '  en uso, se borra al reiniciar' } else { '  no se pudo borrar entero' }
            $dyn += , (Join-LeftRight @($c, "$($Script:Sq) ", 'm', "$($d.Label)", $c, $note) @('m', ('{0}  {1,6}' -f $size, "$([int]$k.Secs) s")) $w)
        } elseif ($i -eq $Now) {
            $part = if ($d.Bytes -gt 0) { "$(Format-Size ([Math]::Min($Freed, [double]$d.Bytes))) de $size" } else { $size }
            $dyn += , (Join-LeftRight @('a', "$($Script:Spin[$Tick % 4]) ", 'f', "$($d.Label)") @('f', $part) $w)
        } else { $dyn += , (Join-LeftRight @('d', "$($Script:Sqo) ", 'f', "$($d.Label)") @('m', $size) $w) }
    }
    $tail = if ($Frac -ge 1) { '' } elseif ($Eta -lt 0) { '   calculando' } else { "   quedan $(Format-Eta $Eta)" }
    $dyn += , @('f', '')
    $dyn += , ((Get-UiBar $Frac 46) + @('f', (' {0,3:N0} %' -f ($Frac * 100)), 'm', $tail))
    Set-UiDyn $dyn
}
$doneW = 0.0; $tick = 0
$sw = [Diagnostics.Stopwatch]::StartNew()
Write-Log "Borrado: $($toDelete.Count) elementos, $(Format-Size $total) estimados"
for ($n = 0; $n -lt $toDelete.Count; $n++) {
    $d = $toDelete[$n]
    $free0 = [double]$drive.TotalFreeSpace
    $localSid = if ($d.Local) { $d.Local.SID.Value } else { '' }
    $info = [pscustomobject]@{ Secs = 0; Certs = @(Get-ProfileCertificates $d.Path); Notes = @() }; $itemInfo[$n] = $info
    $secs0 = $sw.Elapsed.TotalSeconds
    $ps = [powershell]::Create()
    [void]$ps.AddScript($Script:DeleteWorker).AddArgument($d.Kind).AddArgument("$($d.Sid)").AddArgument("$($d.Path)").AddArgument($localSid).AddArgument($plKey)
    $async = $ps.BeginInvoke()
    while (-not $async.IsCompleted) {
        $freed = [Math]::Max(0.0, [double]$drive.TotalFreeSpace - $free0)
        $frac = ($doneW + [Math]::Min($freed, [double]$weights[$n] * 0.97)) / $total
        $secs = $sw.Elapsed.TotalSeconds
        $eta = if ($secs -ge 3 -and $frac -gt 0.02) { $secs * (1 - $frac) / $frac } else { -1 }
        Show-DeleteStep $n $freed $frac $eta $tick
        $tick++; Start-Sleep -Milliseconds 250
    }
    $res = $null
    try { $out = $ps.EndInvoke($async); if ($out.Count) { $res = $out[0] } } catch { Write-Log "$($d.Label): $($_.Exception.Message)" 'ERROR' }
    foreach ($e in $ps.Streams.Error) { Write-Log "$($d.Label): $e" 'WARN' }
    $ps.Dispose()
    if (-not $res) { $res = [pscustomobject]@{ Status = 'error'; Notes = @('el borrado no devolvio resultado') } }
    foreach ($note in $res.Notes) { Write-Log "$($d.Label): $note" 'WARN' }
    $info.Secs = $sw.Elapsed.TotalSeconds - $secs0; $info.Notes = @($res.Notes)
    $doneW += $weights[$n]
    $marks[$n] = @{ Status = $res.Status; Secs = $info.Secs }
    Show-DeleteStep ($n + 1) 0 ($doneW / $total) -1 0
    switch ($res.Status) {
        'loaded' {
            $skipped.Add($d.Sid)
            # La cuenta local no se borra hasta que se borre el perfil, pero se desactiva ya: nadie entra con ella mientras
            if ($localSid) {
                try { Disable-LocalUser -SID $localSid -ErrorAction Stop; Write-Log "$($d.Label): cuenta local desactivada hasta el borrado" }
                catch { Write-Log "$($d.Label): no se pudo desactivar la cuenta local: $($_.Exception.Message)" 'ERROR'; $errors.Add($d.Label) }
            }
            $t = "$($d.Label): el perfil sigue en uso; no se borra todavia$(if ($localSid) { ' (cuenta desactivada)' })."
            if ($Script:Ui.Live) { Write-Log $t 'WARN' } else { Say $t 'WARN' }
        }
        'error'  { $errors.Add($d.Label); Say "$($d.Label): no se pudo borrar entero ($($res.Notes -join '; '))" 'ERROR' }
        default  { $t = "$($d.Label): borrado ($($d.Kind)$(if ($d.Bytes -gt 0) { ', ' + (Format-Size $d.Bytes) }))"; if ($Script:Ui.Live) { Write-Log $t 'OK' } else { Say $t 'OK' } }
    }
}
if ($toDelete.Count) {
    Set-UiSummary 'borrar' "$($toDelete.Count - $skipped.Count - $errors.Count) de $($toDelete.Count) en $(Format-Eta $sw.Elapsed.TotalSeconds)$(if ($skipped.Count) { ", $($skipped.Count) al reiniciar" })"
    Write-Log "Borrado terminado en $([int]$sw.Elapsed.TotalSeconds) s"
}

# 3d) Papelera de lo que ya no tiene perfil
$binGone = @()
if ($delSids.Count) {
    $liveSids = @(Get-CimInstance Win32_UserProfile -ErrorAction SilentlyContinue | ForEach-Object { $_.SID })
    foreach ($drv in @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' -ErrorAction SilentlyContinue)) {
        Get-ChildItem -LiteralPath (Join-Path "$($drv.DeviceID)\" '$Recycle.Bin') -Directory -Force -ErrorAction SilentlyContinue |
            Where-Object { $delSids -contains $_.Name -and $liveSids -notcontains $_.Name } |
            ForEach-Object { if (Remove-FolderSafe $_.FullName) { $binGone += $_.FullName; Write-Log "Papelera borrada: $($_.FullName)" } }
    }
}

# 3d-ter) Rastro fuera de los perfiles y acta. Antes del dominio y de programar lo pendiente (que reutiliza la copia)
$traceRows = @(); $acta = $null
if ($doTrace) {
    Set-UiStep 'rastro'
    Set-UiDyn @(, @('a', "$($Script:Spin[0]) preparando"))
    $swT = [Diagnostics.Stopwatch]::StartNew()
    $goneSids = @($delSids | Where-Object { $skipped -notcontains $_ })
    $traceRows = @(Invoke-TraceAsSystem $goneSids (@($skipped) + @($ownPending)))
    Set-UiSummary 'rastro' "$(@($traceRows | Where-Object Status -eq 'BORRADO').Count) areas limpiadas en $(Format-Eta $swT.Elapsed.TotalSeconds)"
    foreach ($r in @($traceRows | Where-Object { -not $Script:Ui.Live })) {
        $t = "$("$($r.Area)".TrimEnd(':')): $($r.Detail)"
        switch ($r.Status) {
            'FALLO'   { Write-SegPlain @('h', "  x $t") }
            'REVISAR' { Write-UiWarn $t }
            'OMITIDO' { Write-UiWarn $t }
            'BORRADO' { Add-UiText 'f' $t '+ ' }
            default   { Write-UiNote "$t$(if ($r.Status -eq 'AL REINICIAR') { ' (al reiniciar)' })" }
        }
    }
    $lineOf = { "$($_.Label) | $($_.Kind) | $($_.Sid) | $($_.Path)" }
    $okDel = @($toDelete | Where-Object { -not ($_.Sid -and $skipped -contains $_.Sid) -and $errors -notcontains $_.Label } | ForEach-Object $lineOf)
    try {
        $acta = Write-Acta $traceRows $okDel 'durante el formateo' @($toDelete | Where-Object { $_.Sid -and $skipped -contains $_.Sid } | ForEach-Object $lineOf) @($errors)
        $Script:ActaFile = $acta.File
    } catch { $Script:Unhandled++; Say "No se pudo escribir el acta: $($_.Exception.Message)" 'ERROR' }
    # La copia protegida solo se queda si la usa la tarea de arranque
    if (-not $skipped.Count -and -not $ownPending.Count) {
        $cp = Join-Path $Script:TaskCopyDir 'Formateo.ps1'
        if ($PSCommandPath -ne $cp) { Remove-Item -LiteralPath $cp -Force -ErrorAction SilentlyContinue }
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
        if ($pendingTask) { Say "$($names): seguia en uso; se borra solo al reiniciar, antes de que nadie inicie sesion" 'WARN' }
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
if ($newName -or $targetDomain) { Set-UiStep 'aplicar'; Set-UiSummary 'aplicar' 'al reiniciar' }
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
Set-UiStep 'comprobar'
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
$live = $Script:Ui.Live
Write-Log "Libre en C: antes $(Format-Size $freeBefore), despues $(Format-Size $freeAfter)"
$restOk = (-not $vfail.Count) -and (-not $errors.Count) -and $renameOk -and $domainOk -and (-not $Script:Unhandled) -and (-not @($traceRows | Where-Object Status -eq 'FALLO').Count)
$ok = $restOk -and (-not $pendAll.Count)
$pendOnly = $restOk -and $pendAll.Count -and $pendingTask
$verdictLine = if ($ok) { 'RESULTADO: OK, verificado. El usuario nuevo entra con su cuenta y Windows le crea un perfil limpio.' }
    elseif ($pendOnly) { 'RESULTADO: PENDIENTE DE REINICIO. Lo que seguia en uso se borra solo al arrancar; despues el equipo queda listo.' }
    else { 'RESULTADO: PARCIAL. Revisa los avisos; tras reiniciar se puede volver a lanzar.' }
if ($live) {
    Write-Log $verdictLine $(if ($ok -or $pendOnly) { 'OK' } else { 'WARN' })
    if ($ok) { Add-UiLine @('f', $(if ($doTrace -and -not $Script:BorrarCredenciales) { 'borrado y comprobado, menos las credenciales guardadas' } elseif ($doTrace -and $toDelete.Count -eq @($items).Count) { 'equipo limpio, comprobado' } elseif ($doTrace) { 'borrado lo elegido, comprobado' } else { 'hecho, comprobado' })) }
    elseif ($pendOnly) { Add-UiLine @('y', 'falta reiniciar: lo que estaba en uso se borra al arrancar') }
    else { Add-UiLine @('h', 'con fallos, mira el log') }
    Add-UiLine @('f', '')
} else { Say $verdictLine $(if ($ok -or $pendOnly) { 'OK' } else { 'WARN' }) }
if ($acts -contains 1) {
    Write-UiOk 'usuarios borrados' "$($toDelete.Count - $skipped.Count - $errors.Count) de $($toDelete.Count)"
    Write-UiOk 'espacio liberado' (Format-Size ([Math]::Max(0.0, $freeAfter - $freeBefore)))
}
Write-UiOk 'duracion' (Format-Eta $swAll.Elapsed.TotalSeconds)
if ($newName) { Write-UiOk 'nombre' $(if ($renameOk) { "$newName al reiniciar" } else { "sigue $env:COMPUTERNAME" }) }
if ($targetDomain) { Write-UiOk 'dominio' $(if (-not $domainOk) { "sigue $(if ($curDomain) { $curDomain } else { 'sin dominio' })" } elseif ($targetDomain -eq 'no') { 'sin dominio al reiniciar' } else { "$targetDomain al reiniciar" }) }
if (-not $live -and $acta) { Write-UiOk 'rastro' $acta.Verdict; Write-UiOk 'acta' $acta.File }
if ($live) {
    foreach ($r in @($traceRows | Where-Object Status -eq 'FALLO')) { $Script:Ui.Alerts.Add("$($r.Area): $($r.Detail)") }
    $see = @($traceRows | Where-Object Status -in 'REVISAR', 'OMITIDO')
    if ($see.Count) { Add-UiLine @('f', ''); foreach ($r in $see) { $t = "$("$($r.Area)".TrimEnd(':')): $($r.Detail)"; if ($t.Length -gt 150) { $t = $t.Substring(0, 147) + '...' }; Write-UiWarn $t } }
}
if (-not ($ok -or $pendOnly)) {
    # Para diagnosticar: todos los errores de PowerShell de esta ejecucion (los esperados incluidos), al informe
    Write-Log "== ERRORES DE POWERSHELL ($($Error.Count), los 50 ultimos) =="
    $ne = 0
    foreach ($e in $Error) { if ($ne++ -ge 50) { break }; Write-Log ("{0} | {1}" -f $e, ("$($e.InvocationInfo.PositionMessage)" -replace '\s+', ' ')) 'ERROR' }
}
# Log del escritorio, con el estado ya releido
$fails = @($vfail) + @($errors | Where-Object { $e1 = $_; -not @($vfail | Where-Object { $_.StartsWith("${e1}:") }).Count } | ForEach-Object { "$($_): no se pudo borrar entero" })
$fails += @($traceRows | Where-Object Status -eq 'FALLO' | ForEach-Object { "$($_.Area): $($_.Detail)" }) + @($Script:UnhandledText)
if (-not $renameOk) { $fails += "nombre: sigue $env:COMPUTERNAME" }
if (-not $domainOk) { $fails += 'dominio: no se pudo cambiar' }
if ($pendAll.Count -and -not $pendingTask) { $fails += 'no se pudo programar el borrado al reiniciar: reinicia y vuelve a lanzarlo' }
$rev = @($traceRows | Where-Object Status -eq 'REVISAR').Count
$verdict = if ($ok) { "OK$(if ($rev) { ", $rev punto(s) que revisar a mano" })" } elseif ($pendOnly) { 'PENDIENTE DE REINICIO: lo que estaba en uso se borra al arrancar' } else { "CON FALLOS ($([Math]::Max(1, $fails.Count)))" }
$b = New-Object System.Collections.Generic.List[string]
$b.Add("Duracion    $(Format-Eta $swAll.Elapsed.TotalSeconds)")
$b.Add("Liberado    $(Format-Size ([Math]::Max(0.0, $freeAfter - $freeBefore)))")
$b.Add("Serie       $("$((Get-CimInstance Win32_BIOS -ErrorAction SilentlyContinue).SerialNumber)".Trim())")
if ($newName -and $renameOk) { $b.Add("Nombre      $env:COMPUTERNAME -> $newName al reiniciar") }
if ($targetDomain -and $domainOk) { $b.Add("Dominio     $dTxt al reiniciar") }
if ($fails.Count) { $b.Add(''); $b.Add('FALLOS'); foreach ($x in $fails) { $b.Add("[X]   $x") } }
if ($toDelete.Count) {
    $b.Add(''); $b.Add("USUARIOS    $($toDelete.Count - $skipped.Count - $errors.Count) de $($toDelete.Count)")
    for ($n = 0; $n -lt $toDelete.Count; $n++) {
        $d = $toDelete[$n]; $info = $itemInfo[$n]
        $m = if ($d.Sid -and $skipped -contains $d.Sid) { '[..]' } elseif ($errors -contains $d.Label -or @($vfail | Where-Object { $_.StartsWith("$($d.Label):") }).Count) { '[X]' } else { '[OK]' }
        $b.Add(('{0,-6}{1,-34}{2,10}{3,8}' -f $m, $d.Label, $(if ($d.Bytes -gt 0) { Format-Size $d.Bytes } else { '' }), "$([Math]::Round($info.Secs, 1)) s".Replace('.', ',')))
        $b.Add("      $($d.Kind)$(if ($d.Path) { " | $($d.Path)" })")
        if ($d.Sid) { $b.Add("      $($d.Sid)") }
        foreach ($c in $info.Certs) { $b.Add("      certificado: $c") }
        if ($m -ne '[OK]') { foreach ($x in $info.Notes) { $b.Add("      $x") } }
    }
    foreach ($x in $binGone) { $b.Add("      papelera: $x") }
}
if ($traceRows.Count) { $b.Add(''); $b.Add('RASTRO EN EL EQUIPO'); foreach ($x in @(Format-TraceLines $traceRows)) { $b.Add($x) } }
$b.Add(''); $b.Add("Acta e informe completo: $logDir")
Write-DesktopLog $verdict $b.ToArray()
if ($Script:DesktopLog) {
    if ($live) { Add-UiLine @('f', '') }
    Write-UiOk 'log en el escritorio' $(if ($live) { Split-Path $Script:DesktopLog -Leaf } else { $Script:DesktopLog })
    if ($pendOnly) { try { Set-Content -LiteralPath (Join-Path $logDir 'escritorio.ruta') -Value $Script:DesktopLog -Encoding UTF8 -ErrorAction Stop } catch {} }
}
if ($live -and $Script:DesktopLog) { Write-Log "Informe: $Script:LogFile" } else { Say "Informe: $Script:LogFile" }
Save-ReportCopy
Stop-Logo
if ($ok) { exit 0 } elseif ($pendOnly) { exit 3 } else { exit 1 }
