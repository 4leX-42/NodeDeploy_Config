<#
    Se ejecuta DENTRO de la VM (nunca en el host): monta un equipo "usado" y prueba Formateo\Formateo.ps1.
    Espera el script en C:\LabRun\Formateo (lo copia el host).
    Montaje: cuentas locales ana.prueba (en Administradores), luis.prueba y carla.prueba con perfil creado
    (CreateProfile, sin iniciar sesion), sinperfil.prueba sin perfil, ficheros en sus escritorios, una union dentro
    del perfil de luis y otra en una carpeta suelta C:\Users\viejo.TEMP que apuntan FUERA (C:\LabRun\fuera*: no deben
    borrarse), tarea programada con el SID de luis en el nombre y entrada .bak del registro de perfiles.
    Pasadas: 1) -Simular (no cambia nada); 2) -Si -Conservar carla.prueba -NuevoNombre LAB-NUEVO (borra cuentas y
    perfiles, renombra); 3) repetir no rompe nada; 4) perfil en uso: exit 3, tarea de arranque que lo borra y se quita sola; 5) sin conservar a nadie: el rastro compartido (certificados de persona, credenciales en cache, Hello,
    indice, copias de volumen, carpetas publicas...) se borra y lo del equipo se queda. Resultado en C:\LabRun\reacond\result.json + informes.
    Solo ASCII.
#>
$ErrorActionPreference = 'Continue'
$out = 'C:\LabRun\reacond'
Remove-Item $out -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $out | Out-Null
$ps1 = 'C:\LabRun\Formateo\Formateo.ps1'
# Pasadas 1-5 con el borrado de credenciales encendido; la 6, tal como viene el script (interruptor)
$raw = [IO.File]::ReadAllText($ps1); $asShipped = 'C:\LabRun\Formateo\Formateo_entregado.ps1'
[IO.File]::WriteAllText($asShipped, $raw)
[IO.File]::WriteAllText($ps1, $raw.Replace('$Script:BorrarCredenciales = $false', '$Script:BorrarCredenciales = $true'))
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
# Rastro fuera de los perfiles. Lo que solo puede escribir SYSTEM se planta con una tarea
function Invoke-AsSystem([string]$Code) {
    Set-Content 'C:\LabRun\sys.ps1' $Code -Encoding ASCII
    Remove-Item 'C:\LabRun\sys.txt' -Force -ErrorAction SilentlyContinue
    Register-ScheduledTask -TaskName LabSys -Action (New-ScheduledTaskAction -Execute 'powershell.exe' -Argument '-NoProfile -ExecutionPolicy Bypass -File C:\LabRun\sys.ps1') -User SYSTEM -RunLevel Highest -Force | Out-Null
    Start-ScheduledTask -TaskName LabSys
    # Hasta que haya contenido: el fichero existe un instante antes de tener el resultado (daba vacio de vez en cuando)
    $txt = ''
    for ($i = 0; $i -lt 180 -and -not $txt; $i++) { Start-Sleep -Milliseconds 500; $txt = "$(Get-Content 'C:\LabRun\sys.txt' -Raw -ErrorAction SilentlyContinue)".Trim() }
    Unregister-ScheduledTask -TaskName LabSys -Confirm:$false
    return $txt
}
function New-TestCert([string]$Subject) { (New-SelfSignedCertificate -Subject $Subject -CertStoreLocation Cert:\LocalMachine\My -KeyUsage DigitalSignature -Type Custom).Thumbprint }
$ghost = 'S-1-5-21-1111111111-2222222222-3333333333-1105'   # usuario de dominio que ya no tiene perfil
$cPers = New-TestCert 'CN=PRUEBA LUIS - 12345678Z, G=LUIS, SN=PRUEBA'
$cDev = New-TestCert "CN=$env:COMPUTERNAME"
$cApp = New-TestCert 'CN=Servicio de una app'
$gp = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Group Policy\State'
New-Item "$gp\$ghost" -Force | Out-Null; New-Item "$gp\$($carla.Sid)" -Force | Out-Null
$seed = Invoke-AsSystem @"
`$e = @()
try { `$k = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SECURITY\Cache', `$true); `$b = [byte[]]`$k.GetValue('NL`$1'); `$b[0] = 7; `$b[100] = 9; `$k.SetValue('NL`$1', `$b, 'Binary'); `$k.Close() } catch { `$e += "cache: `$_" }
try {
    foreach (`$x in @(@('{lab-ghost}', '$ghost'), @('{lab-carla}', '$($carla.Sid)'))) {
        `$d = "C:\Windows\ServiceProfiles\LocalService\AppData\Local\Microsoft\Ngc\`$(`$x[0])"; New-Item -ItemType Directory -Force `$d | Out-Null
        [IO.File]::WriteAllBytes("`$d\1.dat", [Text.Encoding]::Unicode.GetBytes(`$x[1] + [char]0))
    }
} catch { `$e += "ngc: `$_" }
try { `$d = 'C:\Windows\System32\config\systemprofile\AppData\Local\Microsoft\Windows\CloudAPCache\AzureAD\labhash'; New-Item -ItemType Directory -Force `$d | Out-Null; Set-Content "`$d\x" 1 } catch { `$e += "cloudap: `$_" }
try { New-Item -ItemType Directory -Force 'C:\Windows\System32\WinBioDatabase' | Out-Null; Set-Content 'C:\Windows\System32\WinBioDatabase\lab.DAT' 1 } catch { `$e += "bio: `$_" }
Set-Content C:\LabRun\sys.txt "listo `$(`$e -join ' / ')"
"@
Chk "montaje: rastro de SYSTEM plantado ($seed)" ($seed -eq 'listo')
Set-Content 'C:\Windows\Temp\lab_resto.txt' 'resto'; Set-Content 'C:\Users\Public\Documents\lab_publico.txt' 'resto'; Set-Content 'C:\Windows\System32\spool\PRINTERS\lab.spl' 'documento'
New-Item -ItemType Directory -Force 'C:\Windows.old\Users\viejo' | Out-Null; Set-Content 'C:\Windows.old\Users\viejo\a.txt' 'resto'
New-Item -ItemType Directory -Force "C:\OneDriveTemp\$ghost" | Out-Null
$shadow = (Invoke-CimMethod -ClassName Win32_ShadowCopy -MethodName Create -Arguments @{ Volume = 'C:\'; Context = 'ClientAccessible' }).ShadowID
Chk 'montaje: copia de volumen creada' ([bool]$shadow)
# WbioSrvc arranca bajo demanda y se para solo sin lector: de ese se mira el tipo de inicio y que arranque
$svcBefore = @(Get-Service WSearch, Spooler -ErrorAction SilentlyContinue | ForEach-Object { "$($_.Name)=$($_.Status)/$($_.StartType)" }) -join ' '
$evBefore = (Get-WinEvent -ListLog Security).RecordCount
$appsBefore = @(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*').Count
$before = @(Get-CimInstance Win32_UserProfile | Where-Object { -not $_.Special }).Count
Chk 'montaje: 3 perfiles y 1 cuenta sin perfil creados' ([bool]($ana.Path -and $luis.Path -and $carla.Path -and $sinp.Sid))

# Wi-Fi: la VM no tiene adaptador; se prueban la lectura del nombre (con emoji, UTF-8 sin BOM) y la regla de cuales se quedan
$ast = [Management.Automation.Language.Parser]::ParseFile($ps1, [ref]$null, [ref]$null)
foreach ($fn in 'Get-WifiProfiles', 'Get-WifiKeepReason') { . ([scriptblock]::Create($ast.Find({ param($a) $a -is [Management.Automation.Language.FunctionDefinitionAst] -and $a.Name -eq $fn }, $true).Extent.Text)) }
$wd = "$env:ProgramData\Microsoft\Wlansvc\Profiles\Interfaces\{lab}"; New-Item -ItemType Directory -Force $wd | Out-Null
$emoji = 'Movil ' + [char]::ConvertFromUtf32(0x1F4F1); $n = 0
foreach ($w in 'Andersen', 'Andersen-Invitados', 'Casa', 'Conectada', 'Salvada', $emoji) { $n++; [IO.File]::WriteAllText("$wd\$n.xml", "<?xml version=`"1.0`"?><WLANProfile xmlns=`"http://www.microsoft.com/networking/WLAN/profile/v1`"><name>$w</name></WLANProfile>", (New-Object Text.UTF8Encoding $false)) }
$gone = @(Get-WifiProfiles | Where-Object { -not (Get-WifiKeepReason $_.Name @('Conectada') @('Salvada')) } | ForEach-Object { $_.Name } | Sort-Object)
Chk 'wifi: se borran Casa y la del emoji; se quedan Andersen, la conectada y la de -ConservarWifi' (($gone -join '|') -ceq ((@('Casa', $emoji) | Sort-Object) -join '|'))
Remove-Item $wd -Recurse -Force

# 1) Simulacion
$t = Measure-Command { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $ps1 -Simular -StatePath "$out\state" *> "$out\pasada1_simular.txt" }
$rc1 = $LASTEXITCODE
Chk "simular: exit 10 (fue $rc1)" ($rc1 -eq 10)
Chk 'simular: no cambia perfiles ni cuentas' (((@(Get-CimInstance Win32_UserProfile | Where-Object { -not $_.Special }).Count) -eq $before) -and [bool](Get-LocalUser 'sinperfil.prueba' -ErrorAction SilentlyContinue))
Chk 'simular: lista la cuenta sin perfil y la carpeta suelta' ((Select-String -Path "$out\pasada1_simular.txt" -Pattern 'sinperfil.prueba' -Quiet) -and (Select-String -Path "$out\pasada1_simular.txt" -Pattern 'viejo.TEMP' -Quiet))
Chk 'simular: no toca el rastro y avisa del certificado de persona' ((Test-Path "Cert:\LocalMachine\My\$cPers") -and (Test-Path 'C:\Windows\Temp\lab_resto.txt') -and (Select-String -Path "$out\pasada1_simular.txt" -Pattern 'certificado de persona' -Quiet))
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
Chk 'pasada 2: tarea con el SID de luis borrada' (-not (Get-ScheduledTask -TaskName "OneDrive Standalone Update Task-$($luis.Sid)" -ErrorAction SilentlyContinue))
# Con carla conservada: lo que lleva SID se borra solo si es de alguien que ya no esta; lo compartido se omite
$acta2 = Get-ChildItem "$out\state" -Filter 'Acta_*.txt' | Sort-Object LastWriteTime | Select-Object -Last 1
$a2 = "$(Get-Content $acta2.FullName -Raw)"
Chk 'pasada 2: acta PARCIAL (se conserva a carla), con ana y luis' ($a2 -match 'Resultado\s+PARCIAL' -and $a2 -match 'ana\.prueba' -and $a2 -match 'luis\.prueba')
Chk 'pasada 2: certificado y carpeta publica compartidos se omiten' ((Test-Path "Cert:\LocalMachine\My\$cPers") -and (Test-Path 'C:\Users\Public\Documents\lab_publico.txt'))
Chk 'pasada 2: directiva del SID sin perfil borrada, la de carla sigue' ((-not (Test-Path "$gp\$ghost")) -and (Test-Path "$gp\$($carla.Sid)"))
Chk 'pasada 2: OneDriveTemp del SID sin perfil, temporales, cola y Windows.old borrados' (-not ((Test-Path "C:\OneDriveTemp\$ghost") -or (Test-Path 'C:\Windows\Temp\lab_resto.txt') -or (Test-Path 'C:\Windows\System32\spool\PRINTERS\lab.spl') -or (Test-Path 'C:\Windows.old\Users')))
Chk 'pasada 2: copia de volumen borrada' (-not (Get-CimInstance Win32_ShadowCopy | Where-Object ID -eq $shadow))
$ng = Invoke-AsSystem "`$n='C:\Windows\ServiceProfiles\LocalService\AppData\Local\Microsoft\Ngc'; Set-Content C:\LabRun\sys.txt ('{0} {1}' -f (Test-Path `"`$n\{lab-ghost}`"), (Test-Path `"`$n\{lab-carla}`"))"
Chk "pasada 2: Hello del SID sin perfil borrado, el de carla sigue ($ng)" ($ng -eq 'False True')
Chk 'pasada 2: sin tarea ni ficheros de trabajo del rastro' (-not (Get-ScheduledTask -TaskName 'NodeDeploy-Formateo-Rastro' -ErrorAction SilentlyContinue) -and -not (Get-ChildItem (Join-Path $env:ProgramFiles 'NodeDeploy\Formateo\informes') -Filter 'rastro_*'))
$pending = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\ComputerName\ComputerName').ComputerName
Chk "pasada 2: nombre pendiente LAB-NUEVO (es $pending)" ($pending -eq 'LAB-NUEVO')

# 3) Repetir no rompe nada: sin perfiles que borrar, la accion 1 limpia igual el rastro (exit 0). Antes, una tarea de una version anterior que
#    apunta a ProgramData con un SID sin perfil: la pasada la quita y no la rehace (la copia vieja se deja: es inerte)
$legacy = 'C:\ProgramData\NodeDeploy\formateo\Formateo.ps1'
New-Item -ItemType Directory -Force (Split-Path $legacy) | Out-Null
Set-Content $legacy '# copia vieja' -Encoding ASCII
Set-Content 'C:\Windows\Temp\lab_resto3.txt' 'resto'
Register-ScheduledTask -TaskName 'NodeDeploy-Formateo-Pendientes' -Action (New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-File `"$legacy`" -Pendientes S-1-5-21-1-2-3-1001") -Trigger (New-ScheduledTaskTrigger -AtStartup) -Principal (New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount) -Force | Out-Null
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $ps1 -Si -Conservar carla.prueba *> "$out\pasada3_repetir.txt"
Chk "pasada 3 (repetir): exit 0 (fue $LASTEXITCODE)" ($LASTEXITCODE -eq 0)
Chk 'pasada 3: sin perfiles que borrar limpia el rastro (temporal nuevo)' (-not (Test-Path 'C:\Windows\Temp\lab_resto3.txt'))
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
$deskLogs = { @(Get-ChildItem ([Environment]::GetFolderPath('DesktopDirectory')) -Filter 'Formateo_*.txt' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime | ForEach-Object { [IO.File]::ReadAllText($_.FullName) }) }
Chk 'pasada 4: el log del escritorio pasa a completado al reiniciar' (@(& $deskLogs | Where-Object { $_ -match 'Resultado   OK, completado al reiniciar' -and $_ -match '\[OK\]  \S*pend\.prueba' }).Count -eq 1)
Chk 'pasada 4: carla sigue' ([bool](Get-LocalUser 'carla.prueba' -ErrorAction SilentlyContinue))

# 5) Sin conservar a nadie: cae lo compartido; lo del equipo se queda
Set-Content 'C:\Windows\Temp\lab_resto.txt' 'resto'
$t = Measure-Command { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $ps1 -Si -StatePath "$out\state5" *> "$out\pasada5_todo.txt" }
$rc5 = $LASTEXITCODE
Add-Content "$out\test.txt" ("       pasada 5 tardo {0:N1} s" -f $t.TotalSeconds)
Chk "pasada 5: exit 0 (fue $rc5)" ($rc5 -eq 0)
Chk 'pasada 5: certificado de persona borrado; el del equipo y el de la app siguen' ((-not (Test-Path "Cert:\LocalMachine\My\$cPers")) -and (Test-Path "Cert:\LocalMachine\My\$cDev") -and (Test-Path "Cert:\LocalMachine\My\$cApp"))
$sy = Invoke-AsSystem @'
$k = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SECURITY\Cache'); $nz = 0
foreach ($v in $k.GetValueNames()) { if ($v -match '^NL\$\d+$' -and [BitConverter]::ToString([byte[]]$k.GetValue($v)) -ne [BitConverter]::ToString([byte[]]$k.GetValue('NL$10'))) { $nz++ } }
$r = @("cache=$nz", "control=$($k.GetValueNames() -contains 'NL$Control')", "ngc=$(Test-Path 'C:\Windows\ServiceProfiles\LocalService\AppData\Local\Microsoft\Ngc\{lab-carla}')", "entra=$(Test-Path 'C:\Windows\System32\config\systemprofile\AppData\Local\Microsoft\Windows\CloudAPCache\AzureAD\labhash')", "bio=$(Test-Path 'C:\Windows\System32\WinBioDatabase\lab.DAT')")
Set-Content C:\LabRun\sys.txt ($r -join ' ')
'@
Chk "pasada 5: credenciales, Hello, Entra y biometria borrados ($sy)" ($sy -eq 'cache=0 control=True ngc=False entra=False bio=False')
Chk 'pasada 5: carpeta publica y temporales borrados' (-not ((Test-Path 'C:\Users\Public\Documents\lab_publico.txt') -or (Test-Path 'C:\Windows\Temp\lab_resto.txt')))
Start-Sleep -Seconds 5
$bio0 = (Get-Service WbioSrvc).StartType; $bioOk = $false; try { Start-Service WbioSrvc -ErrorAction Stop; $bioOk = $bio0 -eq 'Manual' } catch {}
Chk 'pasada 5: el servicio de biometria sigue pudiendo arrancar' $bioOk
$svcAfter = @(Get-Service WSearch, Spooler -ErrorAction SilentlyContinue | ForEach-Object { "$($_.Name)=$($_.Status)/$($_.StartType)" }) -join ' '
Chk "pasada 5: servicios como estaban ($svcBefore | $svcAfter)" ($svcBefore -eq $svcAfter)
Chk 'pasada 5: apps y registro de seguridad intactos' (@(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*').Count -eq $appsBefore -and (Get-WinEvent -ListLog Security).RecordCount -ge $evBefore)
$a5 = "$(Get-Content (Get-ChildItem "$out\state5" -Filter 'Acta_*.txt' | Select-Object -Last 1).FullName -Raw)"
Chk 'pasada 5: credenciales en cache: solo contaba 1 ocupada (la plantada)' ($a5 -match 'dominio en cache \| entradas: 1\r?\n')
$dl = "$(& $deskLogs | Select-Object -Last 1)"
Chk 'pasada 5: log del escritorio OK, con duracion, usuarios, certificado y rutas' ($dl -match 'Resultado   OK' -and $dl -match 'Duracion    \d' -and $dl -match 'USUARIOS    (\d+) de \1' -and $dl.Contains($cPers) -and $dl.Contains('C:\Users\Public\Documents\lab_publico.txt') -and $dl -notmatch '\[X\]')
Chk 'pasada 5: acta COMPLETO' ($a5 -match 'Resultado\s+COMPLETO')
$rd = @((Get-Acl $logDir).GetAccessRules($true, $true, [Security.Principal.SecurityIdentifier]) | Where-Object { $_.IdentityReference.Value -in 'S-1-5-32-545', 'S-1-5-11', 'S-1-1-0' })
Chk 'pasada 5: los usuarios no pueden leer informes ni actas' (-not $rd.Count)

# 6) Con el interruptor apagado no se toca ninguna credencial, el resto se borra, sale 0 (el .bat reinicia) y queda dicho
if ($raw.Contains('$Script:BorrarCredenciales = $false')) {
    $plant = Invoke-AsSystem "`$d = 'C:\Windows\ServiceProfiles\LocalService\AppData\Local\Microsoft\Ngc\{lab-apagado}'; New-Item -ItemType Directory -Force `$d | Out-Null; [IO.File]::WriteAllBytes(`"`$d\1.dat`", [Text.Encoding]::Unicode.GetBytes('$ghost')); Set-Content C:\LabRun\sys.txt (Test-Path `"`$d\1.dat`")"
    $wlk = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
    $wl0 = Get-ItemProperty $wlk
    Set-ItemProperty $wlk -Name DefaultPassword -Value 'lab'; Set-ItemProperty $wlk -Name DefaultUserName -Value 'nadie.prueba'
    $six = New-TestUser 'seis.prueba'
    Set-Content 'C:\Windows\Temp\lab_resto.txt' 'resto'
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $asShipped -Si -StatePath "$out\state6" *> "$out\pasada6_sin_credenciales.txt"
    $rc6 = $LASTEXITCODE
    Chk "pasada 6 (apagado): exit 0 (fue $rc6)" ($rc6 -eq 0)
    $left6 = Invoke-AsSystem "Set-Content C:\LabRun\sys.txt (Test-Path 'C:\Windows\ServiceProfiles\LocalService\AppData\Local\Microsoft\Ngc\{lab-apagado}\1.dat')"
    Chk "pasada 6 (apagado): Hello e inicio automatico sin tocar ($plant $left6)" ($plant -eq 'True' -and $left6 -eq 'True' -and (Get-ItemProperty $wlk).DefaultPassword -eq 'lab')
    Chk 'pasada 6 (apagado): usuario y temporales borrados' (-not ((Test-Path $six.Path) -or (Get-LocalUser -Name 'seis.prueba' -ErrorAction SilentlyContinue) -or (Test-Path 'C:\Windows\Temp\lab_resto.txt')))
    $a6 = "$(Get-Content (Get-ChildItem "$out\state6" -Filter 'Acta_*.txt' | Select-Object -Last 1).FullName -Raw)"
    $dl6 = "$(& $deskLogs | Select-Object -Last 1)"
    Chk 'pasada 6 (apagado): acta y log del escritorio dicen que no se borraron' ($a6 -match 'Credenciales guardadas \| NO se borran' -and $a6 -notmatch 'Credenciales de dominio|Credenciales de Entra|Windows Hello \(PIN' -and $dl6 -match '\[!\]\s+Credenciales guardadas')
    foreach ($n in 'DefaultPassword', 'DefaultUserName') { if ($null -ne $wl0.$n) { Set-ItemProperty $wlk -Name $n -Value $wl0.$n } else { Remove-ItemProperty $wlk -Name $n -ErrorAction SilentlyContinue } }
}

Copy-Item (Join-Path $env:ProgramFiles 'NodeDeploy\Formateo\informes\*.txt') $out -ErrorAction SilentlyContinue
$all = -not ($checks.Values -contains $false)
[ordered]@{ ok = $all; checks = $checks } | ConvertTo-Json -Depth 3 | Set-Content "$out\result.json" -Encoding UTF8
Compress-Archive -Path "$out\*" -DestinationPath 'C:\LabRun\reacond.zip' -Force
if ($all) { exit 0 } else { exit 1 }
