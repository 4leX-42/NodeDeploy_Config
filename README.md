<div align="center">

# NodeDeploy PRO v5

Despliegue desatendido de un portátil nuevo: 20 apps corporativas, controladores, firmware y BIOS, optimización, dominio y reinicio.

![Windows](https://img.shields.io/badge/Windows-10%20%7C%2011-1f1f1f?style=flat-square) ![PowerShell](https://img.shields.io/badge/PowerShell-5.1-1f1f1f?style=flat-square&logo=powershell&logoColor=white) ![x64 | ARM64](https://img.shields.io/badge/x64_%7C_ARM64-1f1f1f?style=flat-square) ![Lenovo · LG · Samsung · Surface](https://img.shields.io/badge/Lenovo_%C2%B7_LG_%C2%B7_Samsung_%C2%B7_Surface-c8a25a?style=flat-square)

</div>

<details>
<summary><img src="https://api.iconify.design/lucide/rocket.svg?color=%238b949e" width="18" align="top"> <b>NodeDeploy PRO v5</b>: preparar un portátil nuevo</summary>

## <img src="https://api.iconify.design/lucide/play.svg?color=%238b949e" width="18" align="top"> Uso

1. Carpeta `nodedeploy\` del M.2 al **Escritorio** del portátil.
2. Red por cable y **cargador conectado**.
3. Doble clic en `Pincha_pa_instalar.bat`: dominio y contraseña del Administrador local.
4. ~15-20 min. Reinicia solo a los 15 s si hace falta (`shutdown /a` lo cancela).

Informe: `NodeDeploy_Run\POSTVALIDATE_REPORT.md`. Si todo quedó bien, la carpeta del escritorio se borra sola.

## <img src="https://api.iconify.design/lucide/laptop.svg?color=%238b949e" width="18" align="top"> Equipos

| Marca | Probado | Pasos propios |
|---|---|---|
| **Lenovo** | ThinkPad L14 Gen 6 / Gen 7 | `Lenovo.ps1`: controladores, firmware y BIOS del catálogo oficial |
| **LG** | gram 14ZB90S | `Quitar-McAfee-LG.ps1` antes de ESET y Cortex |
| **Samsung** | Galaxy Book6 | Windows Update + diagnóstico en logs (`Samsung.ps1`) |
| **Microsoft** | Surface Pro 11 (ARM64) | Instaladores ARM64 donde existen |
| Otras | — | Solo Windows Update |

<details>
<summary><img src="https://api.iconify.design/lucide/list.svg?color=%238b949e" width="18" align="top"> <b>Detalle de los pasos</b></summary>

1. Copia la **carpeta completa `nodedeploy\`** del M.2 al **Escritorio** del portátil (más rápido que ejecutarlo desde el M.2; al terminar bien, se borra sola).
2. Portátil con Windows 10/11 (x64 o ARM64) y su Microsoft 365 de fábrica (sin él: `-InstallFullOffice`), con red por cable y **cargador conectado** (sin él no se instala firmware/BIOS ni Cortex XDR con la batería baja).
3. **Doble clic `nodedeploy\Pincha_pa_instalar.bat`** (o `NodeDeploy_Run\PRO\Deploy.bat`). Acepta UAC y responde las preguntas del arranque:
   - **dominio**: menú con flechas (o el número) con las sedes de `NodeDeploy_Run\PRO\Dominios.txt` (no va a GitHub), `Otro` para escribirlo a mano o `0` = sin dominio; si hay dominio, usuario con permiso para unir equipos + contraseña;
   - **contraseña del Administrador local** (dos veces).
   
   Si relanzas el script en un equipo ya terminado, no vuelve a preguntar lo ya hecho (Administrador activado, equipo en dominio).
4. Espera (~15-20 min; más si hay muchas actualizaciones del fabricante o de Windows). Mientras instala, en segundo plano, **optimiza Windows** (quita apps de Store que sobran, publicidad, Bing, widgets), hace los **pasos de su marca** (tabla de arriba) e **instala controladores y firmware de Windows Update**. Al final deja sin arrancar con Windows PDFelement, PDF24, Everything, b4notify y Edge (AnyDesk siempre activo), ancla Outlook y Teams a la barra de tareas (sin Microsoft Store) y, si todas las apps quedan OK: Administrador local activado, la cuenta `usuario` (o `user`) fuera de Administradores y, lo último, unión al dominio.
5. **Reinicio**: **reinicia solo a los 15 s** (`shutdown /a` lo cancela), siempre después del dominio, si la pasada hizo algo que lo necesita: apps instaladas, ficheros a sustituir al reiniciar, dominio unido, actualizaciones del fabricante o de Windows Update, McAfee quitado, o Windows lo pide. Si todo estaba ya instalado y no queda nada pendiente, no reinicia. Si un firmware de Lenovo pide apagar, apaga. Si las actualizaciones siguen instalándose, un **vigilante** reinicia en cuanto terminen. Una app con fallo no lo frena (sale en el informe); un dominio pedido y sin unir, sí. Programar el reinicio queda apuntado en `C:\ProgramData\NodeDeploy\reinicio.log`.
</details>

<details>
<summary><img src="https://api.iconify.design/lucide/laptop.svg?color=%238b949e" width="18" align="top"> <b>Detalle por marca</b></summary>

Modelos que ya han pasado por NodeDeploy (sacados de los logs de la carpeta de red, nov-2026):

| Marca | Modelos | Pasos propios de la marca | Notas |
|---|---|---|---|
| **Lenovo** | ThinkPad L14 Gen 6 (21S6), ThinkPad L14 Gen 7 (21X2) | `Lenovo.ps1`: controladores, firmware y BIOS del catálogo oficial de Lenovo (como Commercial Vantage, sin abrirlo) | si un firmware lo pide, **apaga** en vez de reiniciar |
| **LG** | gram 14ZB90S | `Quitar-McAfee-LG.ps1`: quita el McAfee de fábrica (WPS, WebAdvisor, app de la Store) antes de instalar ESET y Cortex | Windows Update le ofrecía un controlador de disco de servidor (Areca): se descarta y se oculta |
| **Samsung** | Galaxy Book6 (NP744BJG) | `Samsung.ps1`: diagnóstico del equipo en los logs (`Recoger-Equipo.ps1 -Rapido`) | Samsung no tiene herramienta desatendida: controladores y BIOS van por Windows Update |
| **Microsoft** | Surface Pro 11 (ARM64) | — | apps por arquitectura: Cortex XDR y lo que tenga versión ARM64 usan su instalador ARM64 |
| Cualquier otra | — | — | solo Windows Update |

En **todas** las marcas: Windows Update de controladores y firmware (`WindowsUpdate.ps1`), optimización de Windows, cierre y reinicio. El log del despliegue dice al arrancar qué ha detectado y qué va a hacer (`Fabricante: Samsung (Samsung Galaxy Book6 ...) -> ...`).
</details>

<details>
<summary><img src="https://api.iconify.design/lucide/triangle-alert.svg?color=%238b949e" width="18" align="top"> <b>Reinicio, fallos, informe y logs</b></summary>

**Si una app falla**: se corta rápido (tiempo límite realista por app; si se cuelga no se reintenta) y se sigue con las demás. El informe dice en qué se quedó (procesos y ventanas) y las últimas líneas de su log.

**Informe**: `NodeDeploy_Run\POSTVALIDATE_REPORT.md`, corto: resultado en una línea, "Atención" solo si hay algo que hacer, tabla App / Estado / **Tiempo** (minutos en negrita; ⚠ si pasa de 1 minuto, o de 5 en Outlook) y el equipo en pocas líneas.

**Logs**: al terminar, un zip con todo (informe, logs, equipo) se sube a la carpeta de red de `NodeDeploy_Run\PRO\Ajustes.local.txt` (fuera de git), en `NodeDeploy_Success` o `NodeDeploy_Errors`, con las credenciales del dominio. Sin red, queda en `LOGS_preparation\` al lado de la carpeta. Nunca frena nada.

**Carpeta del escritorio**: si TODO quedó listo (apps, cierre, sin errores), se borra sola al terminar (~6 GB de instaladores; si las actualizaciones siguen, cuando terminen). Nunca el M.2 ni una carpeta fuera de un Escritorio. `-KeepFolder` la conserva.

Solo se abren `lusrmgr.msc` / `sysdm.cpl` si hay algo de cuentas o dominio que revisar a mano.

> El M.2 debe ser escribible: el script guarda estado y logs en `nodedeploy\NodeDeploy_Run\state\`.
</details>

<details>
<summary><img src="https://api.iconify.design/lucide/terminal.svg?color=%238b949e" width="18" align="top"> <b>Atajos</b></summary>

| Quiero... | Comando |
|---|---|
| **Deploy completo** | `NodeDeploy_Run\PRO\Deploy.bat` |
| Solo validar instalación | `Deploy.bat validate` |
| Reanudar tras reboot / reintentar fallos | `Deploy.bat resume` |
| Probe (no instala) | `Deploy.bat probe` |
| Equipo SIN Office de fábrica | `Deploy.bat full -InstallFullOffice` |
| Sin antivirus (pruebas) | `Deploy.bat full -SkipAV` |
| No unir a dominio sin que pregunte | `Deploy.bat full -Domain no` |
| Sin preguntas ni cierre (Administrador / usuario / dominio) | `Deploy.bat full -NoFinalize` |
| Sin optimización de Windows | `Deploy.bat full -NoOptimize` |
| Sin actualizaciones de Lenovo / solo sin BIOS ni firmware | `Deploy.bat full -NoLenovoUpdates` / `-NoBIOS` |
| LG: no quitar el McAfee de fábrica | `Deploy.bat full -NoMcAfee` |
| Samsung: sin el diagnóstico en los logs | `Deploy.bat full -NoSamsung` |
| **Diagnóstico de un portátil** (no actualiza, no reinicia…), solo lee | `powershell -ExecutionPolicy Bypass -File NodeDeploy_Run\PRO\Recoger-Equipo.ps1` (administrador; zip en el escritorio público) |
| Sin Windows Update | `Deploy.bat full -NoWindowsUpdate` |
| Conservar la carpeta del escritorio al terminar | `Deploy.bat full -KeepFolder` |
| Sin reinicio automático (pruebas) | `Deploy.bat full -NoAutoReboot` |
| Portátil de Canarias / no tocar la hora | `Deploy.bat full -TimeZone "GMT Standard Time"` / `-TimeZone no` |
| Repetir apps que fallaron | desinstalarlas y relanzar: el script salta lo ya instalado |
| Sin paralelismo (diagnóstico) | `Deploy.bat full -Serial` |
| Sin exclusiones temporales de Defender | `Deploy.bat full -NoDefenderBoost` |
| Cleanup procesos iManage | `Deploy.bat cleanup` |
| Reset / desinstalar (no toca el Office de fábrica) | `NodeDeploy_Run\PRO\Uninstall.ps1 -ConfirmReset` |
| **Portátil usado para otro usuario** (borrar cuentas, nombre, dominio; cada una opcional) | `Formateo\Pincha_pa_formatear.bat` (`simular` = solo mirar) |
| **Probar sin tocar este PC** | `Lab\README.md` (VM VMware desechable) |
</details>

<details>
<summary><img src="https://api.iconify.design/lucide/workflow.svg?color=%238b949e" width="18" align="top"> <b>Cómo instala v5</b></summary>

```
t=0  ┌─ Outlook clásico (background) ── instalador oficial de Microsoft; plan B: ODT ──────┐
     │                                                                                     │
     ├─ Carril MSI (serializado, espera mutex _MSIExecute) ────────────────────────────────┤
     │   AnyDesk → AqNet → Nebula → ESET agent → Chrome MSI → Mitel → iManage AS →          │
     │   iManage Drive → Drive Native → [espera Outlook] iManage Work Desktop →             │
     │   dnGrep → Everything → PDF24 → Adobe Reader (mientras WD espera) → Cortex (último)   │
     │                                                                                     │
     ├─ Carril EXE (NSIS/Inno/MSIX, en paralelo) ──────────────────────────────────────────┤
     │   Bit4id → PDFelement → Autofirma (después de Chrome) → NanaZip                     │
     │                                                                                     │
     ├─ Según fabricante ───────────────────────────────────────────────────────────────────┤
     │   Lenovo  → Lenovo.ps1 (background) ── controladores ya; red + firmware/BIOS al final│
     │   LG      → Quitar-McAfee-LG.ps1 ── antes de instalar nada (máx. 20 min)            │
     │   Samsung → Samsung.ps1 ── diagnóstico en los logs, después de Windows Update       │
     │                                                                                     │
     └─ Windows Update (background, WindowsUpdate.ps1) ── sincroniza ya; drivers al final ─┘
```

**LG** (`Quitar-McAfee-LG.ps1`): los gram traen McAfee (WPS, WebAdvisor y su app de la Store), que choca con ESET y Cortex XDR. Se desinstala tras los PRE-CHECKS, sin reiniciar; el reinicio del final termina de quitar servicios y drivers.

**Samsung** (`Samsung.ps1`): Samsung no tiene herramienta para actualizar en silencio (la app Samsung Update no tiene modo desatendido; el BIOS Command Tool solo cambia ajustes de BIOS). Sus controladores y su BIOS llegan por Windows Update, que ya los instala. `Samsung.ps1` deja en los logs el diagnóstico del equipo y sus claves en el log. Con el primer Galaxy Book6 sirvió para ver que el fallo era el reinicio, no Samsung (corregido en v5.7.8).

**Windows Update** (`WindowsUpdate.ps1`, el agente de Windows Update de Windows, sin módulos externos): **solo controladores y firmware (BIOS)**. Desde t=0 solo sincroniza; al terminar las apps y Lenovo los busca, descarga e instala uno a uno (así no se pisan con los de Lenovo), diciendo en la consola cuál instala; firmware solo con cargador. La acumulativa, .NET, Defender y la versión nueva de Windows las instala Windows por su cuenta después (eran ~30 min de espera). El reinicio que pidan entra en el reinicio automático del final.

**Actualizaciones Lenovo** (`Lenovo.ps1`, módulo oficial `Lenovo.Client.Update`, el mismo catálogo por modelo que Commercial Vantage): solo lo aplicable al equipo, desatendido y crítico/recomendado. Los controladores se instalan mientras van las apps; los de red (LAN/WiFi/WWAN), cuando terminan las apps (no cortan descargas); firmware y BIOS, lo último, **solo con el cargador conectado** y con BitLocker en pausa: se graban en el reinicio final. Nunca instala lo que reinicia al momento (p. ej. firmware de docks) ni reinicia por su cuenta. Resultado en el informe, sección "Actualizaciones Lenovo".

- **Reintentos reales** (`-MaxRetries 2`): 1618 = Windows Installer ocupado (Windows Update, Lenovo Vantage, Store…) → espera y reintenta sin gastar intentos.
- **Dependencias**: Autofirma tras Chrome (configura Chrome al instalarse), Work Desktop tras Agent Services + Outlook + Word, Cortex XDR siempre el último.
- **Office**: los portátiles vienen con Microsoft 365 (Word/Excel/PPT). Solo se añade **Outlook clásico**, lo primero en t=0 con ODT (`OutlookRetail`, `Version=MatchInstalled`): solo baja Outlook para la versión de Office que ya hay (**~3 min**). Plan B automático (si falla o pasa de 10 min): el instalador oficial de Microsoft (`OutlookClassic.exe`), que además actualiza todo el Office a la última versión (13-16 min). `-OutlookMethod bootstrap` invierte el orden. Office completo solo con `-InstallFullOffice`.
- **Consola**: se desactiva QuickEdit al arrancar (un clic en la ventana ya no congela el despliegue).
- **Defender**: exclusiones temporales solo para los procesos instaladores pesados y sus carpetas destino; se retiran al terminar (y al arrancar si un run anterior murió).

| App | Instalador | Carril |
|---|---|---|
| AnyDesk, AqNet, Nebula CertAgent, ESET Mgmt Agent | MSI | MSI |
| Google Chrome | **Enterprise MSI offline** (fallback: `ChromeSetup.exe` online) | MSI |
| MitelConnect, iManage Agent Services | InstallShield + MSI | MSI |
| iManage Drive 10.13.0.416 | InstallScript (`/s setup.iss`) — la 10.10 era WiX Burn | MSI |
| iManage Drive Native 10.6.1.15 | WiX Burn | MSI |
| iManage Work Desktop 10.10.2.62 | InstallScript (`/s setup.iss`) | MSI (tras Outlook) |
| dnGrep 5.0 | MSI (`LAUNCHAPPONEXIT=0`) | MSI |
| Everything 1.4.1 | MSI (valores por defecto: servicio + arranque con Windows + accesos directos) | MSI |
| PDF24 Creator 11.30.1 | MSI (`AUTOUPDATE=No REGISTERREADER=No FAXPRINTER=No`) + **solo local** por registro: sin conversor online, herramientas web, fax ni correo de PDF24. En el escritorio solo **PDF24 Toolbox** (se quita PDF24 Launcher, el de la publicidad de redes sociales). Evaluación para auditoría: `docs\PDF24_Evaluacion_Seguridad.txt` | MSI |
| Adobe Acrobat Reader 26.002 | punto de instalación administrativa (`AdobeReader_x64_*_AIP\AcroPro.msi`, parche ya aplicado: más rápido); si falta, paquete empresarial `setup.exe`. `EULA_ACCEPT=YES ENABLE_CHROMEEXT=0 LEAVE_PDFOWNERSHIP=YES` (sin licencia al abrir, sin extensión de Chrome, no quita los PDF a PDFelement; actualizador de Adobe activo por seguridad) | MSI |
| MDR Cortex XDR | MSI | MSI (último) |
| Bit4id Middleware, Autofirma 1.9 | NSIS | EXE |
| PDFelement Business 10.1.5 | Inno Setup (`/NOPAGE`, log propio) | EXE |
| NanaZip 7.0 | MSIX con DISM, para todos los usuarios (licencia `.xml` junto al paquete) | EXE |
| Outlook clásico | ODT `OfficeSetup.exe` con `MatchInstalled` (~3 min; plan B: `OutlookClassic.exe`) | background, t=0 |
</details>

<details>
<summary><img src="https://api.iconify.design/lucide/gauge.svg?color=%238b949e" width="18" align="top"> <b>Optimización de Windows (<code>Optimize.ps1</code>)</b></summary>

| Qué | Cómo | Cuándo |
|---|---|---|
| Apps de Store que sobran (Xbox, Solitario, Noticias, Tiempo, Clipchamp, TikTok, Disney+, Candy Crush…) | se quitan del usuario actual y de los futuros. **Nunca** Store, Calculadora, Fotos, Terminal, códecs, winget, apps de Lenovo (Vantage), NanaZip, ni Spotify / Outlook nuevo / Teams personal (se quedan) | segundo plano desde t=0 |
| Publicidad, apps que se instalan solas, sugerencias de Bing, widgets, chat | directivas del equipo + perfil del usuario actual + perfil por defecto (usuarios nuevos del dominio) | segundo plano desde t=0 |
| Arranque | **deshabilitados** en "Aplicaciones de arranque": PDFelement (Wondershare), PDF24, Everything, b4notify; Edge sin arranque ni segundo plano (directiva). Los servicios de PDF24 (impresora) y Everything (índice) siguen | al final |
| Hora del equipo | zona horaria de España (Madrid; Canarias se respeta; `-TimeZone` para otra) y reloj en hora con la hora de un servidor web (Windows no corrige solo desfases grandes y muchas redes cortan NTP). Con la hora mal fallan las descargas seguras, AnyDesk no recibe ID y la unión al dominio falla | al arrancar |
| AnyDesk | servicio automático y en marcha, reinicio si se cae, entrada de inicio habilitada y **sin botón Desinstalar** (un usuario sin admin no puede quitarlo ni desactivarlo) | al final |
| AnyDesk entero y con ID | comprueba servicio, ejecutable y conexión a la red de AnyDesk (`--get-id`); si quedó a medias repara el MSI, si no hay ID reinicia el servicio, y reabre la ventana que abrió el instalador. **El ID sale en el informe** | al terminar las apps (también con `-NoOptimize`) |
| Barra de tareas | Explorador, Edge, **Outlook clásico y Teams**; **sin Microsoft Store**. Outlook clásico por su acceso directo del menú Inicio (no el Outlook nuevo). XML + directiva "Diseño de inicio" (método de Microsoft): todos los usuarios, también los del dominio, al iniciar sesión | al final |
| Comprobaciones | TRIM del SSD (se activa si estuviera apagado), software del fabricante a revisar (antivirus de prueba = choca con ESET/Cortex), lo que sigue arrancando con Windows | al final, en el informe |

No se hace, a propósito: `winget upgrade --all` (cambiaría versiones validadas de las apps corporativas y alarga mucho), actualizaciones de características de Windows (cambio de versión: horas y riesgo), cambiar el plan de energía (son portátiles), desinstalar solo el software del fabricante (se informa para revisarlo). La lista de apps a quitar está al principio de `Optimize.ps1`.
</details>

<details>
<summary><img src="https://api.iconify.design/lucide/folder-tree.svg?color=%238b949e" width="18" align="top"> <b>Estructura</b></summary>

```
nodedeploy\
├── Pincha_pa_instalar.bat     ← doble clic: lanza NodeDeploy_Run\PRO\Deploy.bat
├── README.md                  ← esta guía
├── 1.Node_Preparation\        ← SOLO los instaladores que usa v5
│   ├── *.msi / *.exe / *.msixbundle   20 apps (+ ChromeSetup.exe de reserva; Adobe Reader en su carpeta). Nombres con versión:
│   │                            para actualizar PDF24, Everything, dnGrep o NanaZip basta con sustituir el fichero
│   ├── install_config.ini       certificado del agente ESET (nunca va a git)
│   ├── OutlookClassic.exe       Outlook clásico (instalador de Microsoft)
│   ├── OfficeSetup.exe          ODT: plan B de Outlook y Office completo (-InstallFullOffice)
│   ├── configuration.xml        Office completo (solo -InstallFullOffice)
│   ├── Office\Data\             payload local de Office completo (solo -InstallFullOffice)
│   └── Imanage 3.0\             Drive 10.13 · Work Desktop 10.10.2.62 + Agent Services · Native 10.6.1.15
│                                (cada InstallScript lleva su setup.iss: respuesta silenciosa del propio paquete)
├── NodeDeploy_Run\
│   ├── PRO\                     Deploy.bat · Deploy.ps1 · Finalize.ps1 (cierre) · Optimize.ps1 (optimización) · Validate.ps1 · Uninstall.ps1 · Diag-iManageWD.ps1
│   │                            WindowsUpdate.ps1 (controladores y firmware) · RebootMonitor.ps1 (vigilante) · Cleanup.ps1 (borrado de la carpeta)
│   │                            Lenovo.ps1 · Quitar-McAfee-LG.ps1 · Samsung.ps1 (pasos por marca) · Recoger-Equipo.ps1 (diagnóstico, solo lee)
│   │                            README.md (técnico) · QUICK_START.md · CHECKLIST.md
│   └── state\                   se crea al ejecutar: logs y estado (los informes quedan en NodeDeploy_Run\)
├── Lab\                       ← laboratorio VMware: pruebas sin tocar el PC
└── docs\                      ← HANDOFF (decisiones, pruebas, pendientes) · evaluación de seguridad de PDF24
```
</details>

<details>
<summary><img src="https://api.iconify.design/lucide/book-open.svg?color=%238b949e" width="18" align="top"> <b>Documentación</b></summary>

- `NodeDeploy_Run\PRO\README.md` — detalle técnico (Office, iManage, logs, Intune).
- `NodeDeploy_Run\PRO\QUICK_START.md` — guía rápida del técnico.
- `NodeDeploy_Run\PRO\CHECKLIST.md` — checklist antes/durante/después.
- `docs\HANDOFF_2026-09-24.md` — diagnóstico, cambios de v5, resultados de las pruebas y pendientes.
- `docs\PDF24_Evaluacion_Seguridad.txt` — evaluación de seguridad de PDF24 (firma, hash, antivirus, CVE, configuración) para ISO 27001.
- `Lab\README.md` — laboratorio (VM de pruebas).
</details>

<details>
<summary><img src="https://api.iconify.design/lucide/info.svg?color=%238b949e" width="18" align="top"> <b>Exit codes</b></summary>

| Código | Significado |
|---|---|
| 0 | OK total |
| 1 | Fallos parciales (tras reintentos) — revisar `POSTVALIDATE_REPORT.md` |
| 2 | Source / config inválidos |
| 3 | Reinicio requerido (instaladores o unión al dominio). Si quedó algo pendiente, tras reiniciar: `Deploy.bat resume` |
| 4 | Sin permisos admin |
| 5 | Prereq missing (PowerShell < 5.1) |

---

_Última actualización: 2026-11-16 — NodeDeploy PRO v5.7.8 (pasos por marca, Samsung, reinicio corregido)_
</details>

<sub>Última actualización: 2026-11-16 — NodeDeploy PRO v5.7.8 (pasos por marca, Samsung, reinicio corregido)</sub>

</details>

<details>
<summary><img src="https://api.iconify.design/lucide/refresh-ccw.svg?color=%238b949e" width="18" align="top"> <b>Formateo</b>: pasar un portátil usado a otra persona</summary>

Borra los usuarios anteriores y lo que dejaron en el equipo, sin reinstalar Windows ni las apps ni sacarlo del dominio

Cada pasada deja un acta de borrado para la ISO/IEC 27001:2022 (controles A 7.14 y A 8.10)

1. Entra con el Administrador local
2. Lanza `Formateo\Pincha_pa_formatear.bat` (con `simular` solo mira)
3. Elige acciones (`1`, `2,3`, `1-3`) y revisa el plan
4. Al terminar comprueba el resultado y reinicia a los 15 s (`shutdown /a` lo cancela)

La carpeta `Formateo\` funciona sola, sin el resto de NodeDeploy

| | Acción | Detalle |
|---|---|---|
| 1 | Borrar usuarios y rastro | `1` todo, `2` elegir (`1,3` o `2-4`), `0` nada; si ya no hay perfiles, limpia solo el rastro |
| 2 | Nombre del equipo | Máx. 15 caracteres; sin guion conserva el prefijo (`JuanPerez` queda `AND-JuanPerez`) |
| 3 | Dominio | Sedes de `Dominios.txt`, otro a mano o `0` = grupo de trabajo |

### Qué elimina

| Área | Elemento |
|---|---|
| Cuentas | Cuentas locales, tengan perfil o no |
| Perfiles | Los locales, de dominio, de Entra y huérfanos, con su entrada en el registro (`ProfileList\<SID>` y `.bak`), más las carpetas sueltas de `C:\Users` |
| Certificados | Los del usuario se van con su perfil; los personales guardados en el equipo (`LocalMachine\My`) se borran con su clave privada ◆ |
| Credenciales | Inicios de sesión en caché de dominio (`SECURITY\Cache\NL$n`) ◆ y de Entra o cuenta Microsoft (`CloudAPCache`) ◆ |
| Windows Hello | PIN y claves del usuario (`Ngc`); plantillas de huella y cara (`WinBioDatabase`) ◆ |
| Inicio de sesión | Nombre del último usuario (`LogonUI`) y autologon con la contraseña en claro (`DefaultPassword`) |
| Wi-Fi | Redes guardadas con su clave ◆ |
| Índice de búsqueda | Base de Windows Search, que guarda texto de documentos y correos; Windows la rehace sola |
| Caché y temporales | `Windows\Temp`, `Prefetch` y los `INetCache` y `Temp` de las cuentas de servicio |
| Volcados de memoria | `MEMORY.DMP`, `Minidump`, `LiveKernelReports`, `CrashDumps` e informes de error (WER) |
| Impresión | Documentos que se quedaron en la cola (`.spl`, `.shd`) |
| Archivos sin conexión | Copias locales de carpetas de red (`CSC`); Windows las vacía al reiniciar ◆ |
| Registro | Claves con el SID del usuario en `bam`, `dam`, `Group Policy`, `IdentityStore`, `AccountPicture` y `ProfileGuid` |
| Carpetas del sistema | Las que llevan su SID en `$Recycle.Bin`, `OneDriveTemp`, `ProgramData\Packages`, `GroupPolicy\Users`, `GroupPolicyUsers` y `AccountPictures` |
| Tareas programadas | Las que se ejecutan como el usuario o llevan su SID |
| Carpetas públicas | Contenido de Documentos, Descargas, Imágenes, Música, Vídeos y Escritorio ◆ |
| Windows anterior | Perfiles que quedaron en `Windows.old\Users` |
| Copias de volumen | Puntos de restauración e instantáneas VSS, que conservan versiones antiguas de sus ficheros |
| Espacio libre | TRIM en los SSD internos (ver *Borrado en disco*) |

◆ No se toca si se conserva el perfil de otra persona; el acta sale entonces como `PARCIAL`

### Qué conserva

| Área | Elemento |
|---|---|
| Sistema | Windows, apps, grupos locales e impresoras |
| Identidad | La unión al dominio, a Entra y a Intune |
| Cuentas | La sesión que lo lanza, el Administrador local (`-500`), Invitado y las internas de Windows |
| Certificados | Los del propio equipo: Intune, Entra, dominio y apps |
| Wi-Fi | Las de Andersen (`Andersen*`), la conectada y las que pone una directiva |
| Registros de eventos | Todos, porque sirven de evidencia (control A 8.15) |
| Carpetas públicas | Accesos directos y carpetas de apps instaladas |

### Borrado en disco

Se hace al final y solo en discos internos

| Disco | Qué hace | Acta |
|---|---|---|
| SSD | Envía TRIM a todo el espacio libre (`Optimize-Volume -ReTrim`) | `BORRADO` |
| Tipo desconocido | Envía TRIM igual | `REVISAR` |
| TRIM desactivado en Windows | No envía TRIM; ejecuta `fsutil behavior set DisableDeleteNotify 0` y repite | `REVISAR` |
| SSD sin soporte de TRIM | No sobrescribe; `cipher /w:C:\` a mano, tarda horas | `REVISAR` |
| HDD | No sobrescribe y lo borrado se puede recuperar; `cipher /w:C:\` a mano, tarda horas | `REVISAR` |

- El firmware del SSD decide cuándo borra los bloques, así que TRIM no garantiza que los datos sean irrecuperables
- Con BitLocker activo los restos no se leen sin la clave; el script anota su estado en el acta, pero no lo activa ni rota la clave
- Si el equipo se vende, se da de baja o tuvo datos muy sensibles, usa el borrado seguro del fabricante (NVMe Sanitize o BIOS) o destruye el disco

### Qué queda para revisar a mano

| Caso | Qué hacer |
|---|---|
| Datos fuera de los perfiles (`C:\Datos`...) | Borrarlos si son del usuario |
| BitLocker inactivo | Activarlo |
| Disco mecánico o sin TRIM | Ver *Borrado en disco* |
| Usuario principal en Intune | Cambiarlo |
| Clave de recuperación de BitLocker | Rotarla |
| Certificados emitidos por la empresa | Revocarlos |

<details>
<summary><img src="https://api.iconify.design/lucide/list.svg?color=%238b949e" width="18" align="top"> <b>Parámetros, acta y resultados</b></summary>

| Parámetro | Efecto |
|---|---|
| `simular` | Lista lo que encuentra, sin cambios |
| `-Conservar a,b` | No propone esas cuentas o carpetas |
| `-ConservarWifi a,b` | Conserva otras Wi-Fi |
| `-Tecnico x` `-Ticket n` | Datos del acta |
| `-NuevoNombre AND-X` | Nombre sin preguntar |
| `-Dominio 2` / `empresa.local` / `no` | Dominio sin menú |
| `-SinReinicio` | No reinicia |

| Salida | Significado |
|---|---|
| `0` | Hecho y verificado |
| `1` | Parcial, el informe dice qué falló |
| `2` | Parámetro no válido o no se puede |
| `3` | Perfil en uso; desactiva la cuenta local y lo borra al arrancar |
| `4` | Sin administrador |
| `5` | Sin cambios |
| `10` | Simulación |

- El acta (`Acta_<equipo>_<fecha>.txt`) recoge número de serie, técnico, ticket, lo borrado, los fallos y lo pendiente; guárdala fuera del equipo
- Acta e informe quedan en `C:\Program Files\NodeDeploy\Formateo\informes\`, que solo leen los administradores, con copia en `Formateo\informes\`
- Pide escribir `SI` al elegir a mano, limpiar solo el rastro o cambiar de dominio
- El usuario nuevo necesita red la primera vez, porque no quedan credenciales en caché
- Si todo va bien y la carpeta está en un escritorio de `C:`, se borra sola
- El dominio solo se cambia desde una cuenta local; si el equipo perdió la relación de confianza, usa la opción 3 o `Test-ComputerSecureChannel -Repair`
- `pwsh -File Lab\Test-FormateoLab.ps1` lo prueba en VMware; faltan por probar dominio, Entra, Wi-Fi, biometría real, TRIM y bloqueos del antivirus
</details>

</details>
