<#
    Se ejecuta DENTRO de la VM (nunca en el host): monta un equipo "usado" y prueba Formateo\Formateo.ps1.
    Espera el script en C:\LabRun\Formateo (lo copia el host).
    Montaje: cuentas locales ana.prueba (en Administradores), luis.prueba y carla.prueba con perfil creado
    (CreateProfile, sin iniciar sesion), sinperfil.prueba sin perfil, ficheros en sus escritorios, una union dentro
    del perfil de luis y otra en una carpeta suelta C:\Users\viejo.TEMP que apuntan FUERA (C:\LabRun\fuera*: no deben
    borrarse), tarea programada con el SID de luis en el nombre y entrada .bak del registro de perfiles.
    Pasadas: 1) -Simular (no cambia nada); 2) -Si -Conservar carla.prueba -NuevoNombre LAB-NUEVO (borra cuentas y
    perfiles, renombra); 3) repetir no rompe nada; 4) perfil en uso: exit 3, tarea de arranque que lo borra y se quita sola. Resultado en C:\LabRun\reacond\result.json + informes.
    Solo ASCII.
#>
$ErrorActionPreference = 'Continue'
$out = 'C:\LabRun\reacond'
Remove-Item $out -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $out | Out-Null
$ps1 = 'C:\LabRun\Formateo\Formateo.ps1'
$checks = [ordered]@{}
function Chk([string]$Name, [bool]$Ok) { $checks[$Name] = $Ok; Add-Content "$out\test.txt" ("{0} {1}" -f $(if ($Ok) { '[OK]  ' } else { '[FAIL]' }), $Name) }

Add-Type -Namespace Lab -Name Prof -MemberDefinition @'
[DllImport("userenv.dll", CharSet = CharSet.Unicode)]
public static extern int CreateProfile(string pszUserSid, string pszUserName, System.Text.StringBuilder pszProfilePath, uint cchProfilePath);
'@
function New-TestUser([string]$Name, [switch]$NoProfile) {
    $pw = ConvertTo-SecureString ('Lb' + [guid]::NewGuid().ToString('N').Substring(0, 12) + '!7a') -AsPlainText -Force
    if (-not (Get-LocalUser -Name $Name -ErrorAction SilentlyContinue)) { New-LocalUser -Name $Name -Password $pw | Out-Null }
    $sid = (Get-LocalUser -Name $Name).SID.Value
    if ($NoProfile) { return [pscustomobject]@{ Name = $Name; Sid = $sid; Path = $null } }
    $sb = New-Object System.Text.StringBuilder 260
    [void][Lab.Prof]::CreateProfile($sid, $Name, $sb, 260)
    $path = (Get-CimInstance Win32_UserProfile -Filter "SID='$sid'").LocalPath
    New-Item -ItemType Directory -Force -Path "$path\Desktop" | Out-Null
    Set-Content "$path\Desktop\nota_$Name.txt" "datos de $Name"
    [pscustomobject]@{ Name = $Name; Sid = $sid; Path = $path }
}

# Montaje
$ana = New-TestUser 'ana.prueba'; $luis = New-TestUser 'luis.prueba'; $carla = New-TestUser 'carla.prueba'; $sinp = New-TestUser 'sinperfil.prueba' -NoProfile
Add-LocalGroupMember -SID 'S-1-5-32-544' -Member 'ana.prueba' -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path 'C:\LabRun\fuera1', 'C:\LabRun\fuera2' | Out-Null
Set-Content 'C:\LabRun\fuera1\importante.txt' 'no borrar'; Set-Content 'C:\LabRun\fuera2\importante.txt' 'no borrar'
cmd /c mklink /J "$($luis.Path)\Desktop\enlace" 'C:\LabRun\fuera1' | Out-Null
New-Item -ItemType Directory -Force -Path 'C:\Users\viejo.TEMP\Documents' | Out-Null
Set-Content 'C:\Users\viejo.TEMP\Documents\resto.txt' 'resto'
cmd /c mklink /J 'C:\Users\viejo.TEMP\enlace' 'C:\LabRun\fuera2' | Out-Null
Register-ScheduledTask -TaskName "OneDrive Standalone Update Task-$($luis.Sid)" -Action (New-ScheduledTaskAction -Execute 'cmd.exe' -Argument '/c exit') -User SYSTEM -Force | Out-Null
$pl = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList'
New-Item -Path "$pl\$($ana.Sid).bak" -Force | Out-Null
$before = @(Get-CimInstance Win32_UserProfile | Where-Object { -not $_.Special }).Count
Chk 'montaje: 3 perfiles y 1 cuenta sin perfil creados' ([bool]($ana.Path -and $luis.Path -and $carla.Path -and $sinp.Sid))

# 1) Simulacion
$t = Measure-Command { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $ps1 -Simular -StatePath "$out\state" *> "$out\pasada1_simular.txt" }
$rc1 = $LASTEXITCODE
Chk "simular: exit 10 (fue $rc1)" ($rc1 -eq 10)
Chk 'simular: no cambia perfiles ni cuentas' (((@(Get-CimInstance Win32_UserProfile | Where-Object { -not $_.Special }).Count) -eq $before) -and [bool](Get-LocalUser 'sinperfil.prueba' -ErrorAction SilentlyContinue))
Chk 'simular: lista la cuenta sin perfil y la carpeta suelta' ((Select-String -Path "$out\pasada1_simular.txt" -Pattern 'sinperfil.prueba' -Quiet) -and (Select-String -Path "$out\pasada1_simular.txt" -Pattern 'viejo.TEMP' -Quiet))
Chk 'simular: deja copia del informe en StatePath' ([bool](Get-ChildItem "$out\state" -Filter *.txt -ErrorAction SilentlyContinue))
Add-Content "$out\test.txt" ("       simular tardo {0:N1} s" -f $t.TotalSeconds)

# 2) Borrar todo (-Si = opcion 1) conservando a carla y con nombre nuevo
$t = Measure-Command { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $ps1 -Si -Conservar carla.prueba -NuevoNombre LAB-NUEVO -StatePath "$out\state" *> "$out\pasada2.txt" }
$rc2 = $LASTEXITCODE
Add-Content "$out\test.txt" ("       pasada 2 tardo {0:N1} s" -f $t.TotalSeconds)
Chk "pasada 2: exit 0 (fue $rc2)" ($rc2 -eq 0)
foreach ($u in $ana, $luis) {
    Chk "pasada 2: perfil de $($u.Name) borrado" (-not (Get-CimInstance Win32_UserProfile -Filter "SID='$($u.Sid)'"))
    Chk "pasada 2: carpeta $($u.Path) borrada" (-not (Test-Path $u.Path))
    Chk "pasada 2: cuenta local $($u.Name) borrada" (-not (Get-LocalUser -Name $u.Name -ErrorAction SilentlyContinue))
}
Chk 'pasada 2: cuenta sin perfil borrada' (-not (Get-LocalUser -Name 'sinperfil.prueba' -ErrorAction SilentlyContinue))
Chk 'pasada 2: carla conservada (cuenta, perfil y carpeta)' ([bool](Get-LocalUser 'carla.prueba' -ErrorAction SilentlyContinue) -and [bool](Get-CimInstance Win32_UserProfile -Filter "SID='$($carla.Sid)'") -and (Test-Path "$($carla.Path)\Desktop\nota_carla.prueba.txt"))
Chk 'pasada 2: labadmin (la sesion) conservado' ([bool](Get-LocalUser 'labadmin' -ErrorAction SilentlyContinue) -and [bool](Get-CimInstance Win32_UserProfile | Where-Object { $_.LocalPath -like '*\labadmin' }))
Chk 'pasada 2: cuentas internas intactas (Invitado, DefaultAccount, WDAG, -500)' (@(Get-LocalUser | Where-Object { $_.SID.Value -match '-(500|501|503|504)$' }).Count -eq 4)
Chk 'pasada 2: carpeta suelta viejo.TEMP borrada' (-not (Test-Path 'C:\Users\viejo.TEMP'))
Chk 'pasada 2: union del perfil NO siguio fuera (fuera1 intacto)' (Test-Path 'C:\LabRun\fuera1\importante.txt')
Chk 'pasada 2: union de carpeta suelta NO siguio fuera (fuera2 intacto)' (Test-Path 'C:\LabRun\fuera2\importante.txt')
Chk 'pasada 2: entrada .bak borrada' (-not (Test-Path "$pl\$($ana.Sid).bak"))
Chk 'pasada 2: no toca tareas del equipo (la de luis sigue)' ([bool](Get-ScheduledTask -TaskName "OneDrive Standalone Update Task-$($luis.Sid)" -ErrorAction SilentlyContinue))
$pending = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\ComputerName\ComputerName').ComputerName
Chk "pasada 2: nombre pendiente LAB-NUEVO (es $pending)" ($pending -eq 'LAB-NUEVO')

# 3) Repetir no rompe nada (no queda nada que borrar: exit 5 = sin cambios). Antes, una tarea de una version anterior que
#    apunta a ProgramData con un SID sin perfil: la pasada la quita y no la rehace (la copia vieja se deja: es inerte)
$legacy = 'C:\ProgramData\NodeDeploy\formateo\Formateo.ps1'
New-Item -ItemType Directory -Force (Split-Path $legacy) | Out-Null
Set-Content $legacy '# copia vieja' -Encoding ASCII
Register-ScheduledTask -TaskName 'NodeDeploy-Formateo-Pendientes' -Action (New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-File `"$legacy`" -Pendientes S-1-5-21-1-2-3-1001") -Trigger (New-ScheduledTaskTrigger -AtStartup) -Principal (New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount) -Force | Out-Null
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $ps1 -Si -Conservar carla.prueba *> "$out\pasada3_repetir.txt"
Chk "pasada 3 (repetir): sin cambios, exit 5 (fue $LASTEXITCODE)" ($LASTEXITCODE -eq 5)
Chk 'pasada 3: tarea de version anterior quitada' (-not (Get-ScheduledTask -TaskName 'NodeDeploy-Formateo-Pendientes' -ErrorAction SilentlyContinue))
$logDir = Join-Path $env:ProgramFiles 'NodeDeploy\Formateo\informes'
$logAcl = Get-Acl $logDir
$logW = @($logAcl.GetAccessRules($true, $true, [Security.Principal.SecurityIdentifier]) | Where-Object { $_.IdentityReference.Value -in 'S-1-5-32-545', 'S-1-5-11', 'S-1-1-0' -and -not ($_.PropagationFlags -band [Security.AccessControl.PropagationFlags]::InheritOnly) -and ($_.FileSystemRights -band [Security.AccessControl.FileSystemRights]'WriteData, AppendData, Delete, ChangePermissions, TakeOwnership') })
Chk 'pasada 3: informes en Program Files, sin escritura para usuarios' ((Test-Path "$logDir\Formateo_*.txt") -and -not $logW.Count)
Chk 'pasada 3: carla sigue' ([bool](Get-LocalUser 'carla.prueba' -ErrorAction SilentlyContinue))

# 3b) Tarea que no es la propia (copia en ProgramData) con el SID de un perfil que existe, y una pasada que se corta antes
#     de borrar nada (sin consola y sin -Si): se quita sin heredar nada de su texto; el perfil sigue y sale en la lista
$her = New-TestUser 'herencia.prueba'
Register-ScheduledTask -TaskName 'NodeDeploy-Formateo-Pendientes' -Action (New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -File `"$legacy`" -Pendientes `"$($her.Sid)`"") -Trigger (New-ScheduledTaskTrigger -AtStartup) -Principal (New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount) -Force | Out-Null
'' | & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $ps1 *> "$out\pasada3b_ajena.txt"
Chk "pasada 3b: cortada sin consola, exit 5 (fue $LASTEXITCODE)" ($LASTEXITCODE -eq 5)
Chk 'pasada 3b: tarea ajena quitada y no rehecha' (-not (Get-ScheduledTask -TaskName 'NodeDeploy-Formateo-Pendientes' -ErrorAction SilentlyContinue))
Chk 'pasada 3b: el perfil sigue (no se ha borrado nada)' (Test-Path $her.Path)
Chk 'pasada 3b: lo avisa al salir' ([bool](Select-String "$out\pasada3b_ajena.txt" -Pattern 'tarea antigua' -Quiet))

# 4) Perfil en uso (su NTUSER.DAT cargado, como cuando Windows no lo suelta tras cerrar sesion): exit 3 y tarea de
#    arranque; al lanzar la tarea (como al arrancar) borra el perfil y se quita sola
$task = 'NodeDeploy-Formateo-Pendientes'
$pend = New-TestUser 'pend.prueba'
& reg.exe load "HKU\$($pend.Sid)" "$($pend.Path)\NTUSER.DAT" 2>&1 | Out-Null
$isLoaded = [bool](Get-CimInstance Win32_UserProfile -Filter "SID='$($pend.Sid)'").Loaded
Chk "pasada 4: montaje perfil en uso (Loaded=$isLoaded)" $isLoaded
$t = Measure-Command { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $ps1 -Si -Conservar carla.prueba *> "$out\pasada4_en_uso.txt" }
$rc4 = $LASTEXITCODE
Add-Content "$out\test.txt" ("       pasada 4 tardo {0:N1} s" -f $t.TotalSeconds)
Chk "pasada 4: exit 3 pendiente de reinicio (fue $rc4)" ($rc4 -eq 3)
$st = Get-ScheduledTask -TaskName $task -ErrorAction SilentlyContinue
Chk 'pasada 4: tarea de arranque como SYSTEM con el SID' ([bool]$st -and ("$($st.Actions[0].Arguments)" -match [regex]::Escape($pend.Sid)) -and ("$($st.Principal.UserId)" -match 'SYSTEM') -and (@($st.Triggers | Where-Object { $_.CimClass.CimClassName -eq 'MSFT_TaskBootTrigger' }).Count -eq 1))
$copyDir = Join-Path $env:ProgramFiles 'NodeDeploy\Formateo'
$copyPs1 = Join-Path $copyDir 'Formateo.ps1'
Chk 'pasada 4: copia del script en Program Files' (Test-Path $copyPs1)
Chk 'pasada 4: la tarea ejecuta la copia de Program Files' ("$($st.Actions[0].Arguments)" -match [regex]::Escape($copyPs1))
$acl = Get-Acl -LiteralPath $copyDir
$wr = [Security.AccessControl.FileSystemRights]'WriteData, AppendData, Delete, ChangePermissions, TakeOwnership'
$usersWrite = @($acl.GetAccessRules($true, $true, [Security.Principal.SecurityIdentifier]) | Where-Object { $_.IdentityReference.Value -in 'S-1-5-32-545', 'S-1-5-11', 'S-1-1-0' -and ($_.FileSystemRights -band $wr) })
Chk 'pasada 4: carpeta de la copia sin herencia, de Administradores y sin escritura para usuarios' ($acl.AreAccessRulesProtected -and $acl.GetOwner([Security.Principal.SecurityIdentifier]).Value -eq 'S-1-5-32-544' -and -not $usersWrite.Count)
Chk 'pasada 4: el heredado (sin cargar) se borra en la pasada y sale de la tarea' ((-not (Test-Path $her.Path)) -and (-not (Get-LocalUser -Name 'herencia.prueba' -ErrorAction SilentlyContinue)) -and ("$($st.Actions[0].Arguments)" -notmatch [regex]::Escape($her.Sid)))
Chk 'pasada 4: cuenta del perfil en uso desactivada' (-not (Get-LocalUser -Name 'pend.prueba').Enabled)
Chk 'pasada 4: el perfil en uso sigue (no se fuerza)' (Test-Path $pend.Path)
# 4b) Con la tarea propia ya puesta, una pasada que se corta no la toca (decision de admin de la pasada anterior)
$argsBefore = "$((Get-ScheduledTask -TaskName $task).Actions[0].Arguments)"
'' | & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $ps1 *> "$out\pasada4b_propia.txt"
Chk "pasada 4b: cortada sin consola, exit 5 (fue $LASTEXITCODE)" ($LASTEXITCODE -eq 5)
$st4b = Get-ScheduledTask -TaskName $task -ErrorAction SilentlyContinue
Chk 'pasada 4b: la tarea propia sigue igual y lo avisa' ([bool]$st4b -and "$($st4b.Actions[0].Arguments)" -eq $argsBefore -and [bool](Select-String "$out\pasada4b_propia.txt" -Pattern 'Sigue programado' -Quiet))
[gc]::Collect(); & reg.exe unload "HKU\$($pend.Sid)" 2>&1 | Out-Null
Start-ScheduledTask -TaskName $task
for ($i = 0; $i -lt 60 -and (Get-ScheduledTask -TaskName $task -ErrorAction SilentlyContinue); $i++) { Start-Sleep -Seconds 2 }
Chk 'pasada 4: la tarea se quita sola al terminar' (-not (Get-ScheduledTask -TaskName $task -ErrorAction SilentlyContinue))
Chk 'pasada 4: perfil, carpeta y cuenta de pend.prueba borrados' ((-not (Get-CimInstance Win32_UserProfile -Filter "SID='$($pend.Sid)'")) -and (-not (Test-Path $pend.Path)) -and (-not (Get-LocalUser -Name 'pend.prueba' -ErrorAction SilentlyContinue)))
Chk 'pasada 4: la copia del script se borra' (-not (Test-Path $copyPs1))
Chk 'pasada 4: carla sigue' ([bool](Get-LocalUser 'carla.prueba' -ErrorAction SilentlyContinue))

Copy-Item (Join-Path $env:ProgramFiles 'NodeDeploy\Formateo\informes\*.txt') $out -ErrorAction SilentlyContinue
$all = -not ($checks.Values -contains $false)
[ordered]@{ ok = $all; checks = $checks } | ConvertTo-Json -Depth 3 | Set-Content "$out\result.json" -Encoding UTF8
Compress-Archive -Path "$out\*" -DestinationPath 'C:\LabRun\reacond.zip' -Force
if ($all) { exit 0 } else { exit 1 }
