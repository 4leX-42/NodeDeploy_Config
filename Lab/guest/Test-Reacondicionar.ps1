<#
    Se ejecuta DENTRO de la VM (nunca en el host): monta un equipo "usado" y prueba Reacondicionar\Reacondicionar.ps1.
    Espera el script en C:\LabRun\Reacondicionar (lo copia el host).
    Montaje: cuentas locales ana.prueba (en Administradores), luis.prueba y carla.prueba con perfil creado
    (CreateProfile, sin iniciar sesion), sinperfil.prueba sin perfil, ficheros en sus escritorios, una union dentro
    del perfil de luis y otra en una carpeta suelta C:\Users\viejo.TEMP que apuntan FUERA (C:\LabRun\fuera*: no deben
    borrarse), tarea programada con el SID de luis en el nombre y entrada .bak del registro de perfiles.
    Pasadas: 1) -Simular (no cambia nada); 2) -Si -Conservar carla.prueba -NuevoNombre LAB-NUEVO (borra cuentas y
    perfiles, renombra); 3) repetir no rompe nada. Resultado en C:\LabRun\reacond\result.json + informes.
    Solo ASCII.
#>
$ErrorActionPreference = 'Continue'
$out = 'C:\LabRun\reacond'
Remove-Item $out -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $out | Out-Null
$ps1 = 'C:\LabRun\Reacondicionar\Reacondicionar.ps1'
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

# 3) Repetir no rompe nada (no queda nada que borrar: exit 5 = sin cambios)
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $ps1 -Si -Conservar carla.prueba *> "$out\pasada3_repetir.txt"
Chk "pasada 3 (repetir): sin cambios, exit 5 (fue $LASTEXITCODE)" ($LASTEXITCODE -eq 5)
Chk 'pasada 3: carla sigue' ([bool](Get-LocalUser 'carla.prueba' -ErrorAction SilentlyContinue))

Copy-Item 'C:\ProgramData\NodeDeploy\reacondicionar\*.txt' $out -ErrorAction SilentlyContinue
$all = -not ($checks.Values -contains $false)
[ordered]@{ ok = $all; checks = $checks } | ConvertTo-Json -Depth 3 | Set-Content "$out\result.json" -Encoding UTF8
Compress-Archive -Path "$out\*" -DestinationPath 'C:\LabRun\reacond.zip' -Force
if ($all) { exit 0 } else { exit 1 }
