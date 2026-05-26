# ============================================================
# GigantoPrint_Initializer.ps1
# Asistente inicializador para red local de impresion/archivado
# Ejecutar en Windows PowerShell como Administrador para modo servidor.
# ============================================================

$ErrorActionPreference = "Stop"

function Write-Title {
    param([string]$Text)
    Write-Host ""
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host $Text -ForegroundColor Cyan
    Write-Host "============================================================" -ForegroundColor Cyan
}

function Read-WithDefault {
    param(
        [string]$Prompt,
        [string]$Default
    )
    $value = Read-Host "$Prompt [$Default]"
    if ([string]::IsNullOrWhiteSpace($value)) { return $Default }
    return $value.Trim()
}

function Read-IntWithDefault {
    param(
        [string]$Prompt,
        [int]$Default
    )
    $raw = Read-Host "$Prompt [$Default]"
    if ([string]::IsNullOrWhiteSpace($raw)) { return $Default }
    $num = 0
    if ([int]::TryParse($raw, [ref]$num)) { return $num }
    Write-Host "Valor no valido. Se usara $Default." -ForegroundColor Yellow
    return $Default
}

function Test-IsAdmin {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltinRole]::Administrator)
}

function Require-Admin {
    if (-not (Test-IsAdmin)) {
        throw "Debes ejecutar PowerShell como ADMINISTRADOR para configurar el servidor."
    }
}

function Get-DefaultIPv4 {
    try {
        $ip = Get-NetIPAddress -AddressFamily IPv4 |
            Where-Object {
                $_.IPAddress -notlike "169.254*" -and
                $_.IPAddress -ne "127.0.0.1" -and
                $_.PrefixOrigin -ne "WellKnown"
            } |
            Select-Object -First 1 -ExpandProperty IPAddress
        if ($ip) { return $ip }
    } catch {}
    return "192.168.1.10"
}

function Ensure-LocalGroup {
    param([string]$Name)
    if (-not (Get-LocalGroup -Name $Name -ErrorAction SilentlyContinue)) {
        New-LocalGroup -Name $Name | Out-Null
        Write-Host "Grupo creado: $Name" -ForegroundColor Green
    } else {
        Write-Host "Grupo ya existe: $Name" -ForegroundColor DarkGray
    }
}

function Ensure-LocalUser {
    param(
        [string]$UserName,
        [securestring]$Password,
        [string]$GroupName
    )

    if (-not (Get-LocalUser -Name $UserName -ErrorAction SilentlyContinue)) {
        New-LocalUser -Name $UserName -Password $Password -PasswordNeverExpires -UserMayNotChangePassword | Out-Null
        Write-Host "Usuario creado: $UserName" -ForegroundColor Green
    } else {
        Write-Host "Usuario ya existe: $UserName" -ForegroundColor DarkGray
    }

    try {
        Add-LocalGroupMember -Group $GroupName -Member $UserName -ErrorAction Stop
        Write-Host "Usuario $UserName agregado a $GroupName" -ForegroundColor Green
    } catch {
        Write-Host "Usuario $UserName ya pertenece a $GroupName o no se pudo agregar." -ForegroundColor DarkGray
    }
}

function Invoke-Icacls {
    param([string]$Command)
    cmd.exe /c $Command | Out-Null
}

function Apply-GigantoPermissions {
    param(
        [string]$BasePath,
        [array]$Branches,
        [string]$EmployeeGroup,
        [string]$AdminGroup
    )

    $computer = $env:COMPUTERNAME
    $empAccount = "$computer\$EmployeeGroup"
    $adminAccount = "$computer\$AdminGroup"

    Write-Host "Aplicando permisos NTFS..." -ForegroundColor Yellow

    Invoke-Icacls "icacls `"$BasePath`" /inheritance:r"
    Invoke-Icacls "icacls `"$BasePath`" /grant:r `"*S-1-5-18:(OI)(CI)(F)`" `"*S-1-5-32-544:(OI)(CI)(F)`" `"${adminAccount}:(OI)(CI)(F)`" `"${empAccount}:(RX)`""

    foreach ($b in $Branches) {
        $sucPath = Join-Path $BasePath $b.Code

        Invoke-Icacls "icacls `"$sucPath`" /inheritance:r"
        Invoke-Icacls "icacls `"$sucPath`" /grant:r `"*S-1-5-18:(OI)(CI)(F)`" `"*S-1-5-32-544:(OI)(CI)(F)`" `"${adminAccount}:(OI)(CI)(F)`" `"${empAccount}:(RX)`""

        $entrada = Join-Path $sucPath "Entrada"
        $logs = Join-Path $sucPath "Logs"
        $adminOnly = @("Cola","Impresos","Archivados","Errores")

        Invoke-Icacls "icacls `"$entrada`" /inheritance:r"
        Invoke-Icacls "icacls `"$entrada`" /grant:r `"*S-1-5-18:(OI)(CI)(F)`" `"*S-1-5-32-544:(OI)(CI)(F)`" `"${adminAccount}:(OI)(CI)(F)`" `"${empAccount}:(OI)(CI)(M)`""
        Invoke-Icacls "icacls `"$entrada`" /deny `"${empAccount}:(OI)(CI)(D,DC)`""

        Invoke-Icacls "icacls `"$logs`" /inheritance:r"
        Invoke-Icacls "icacls `"$logs`" /grant:r `"*S-1-5-18:(OI)(CI)(F)`" `"*S-1-5-32-544:(OI)(CI)(F)`" `"${adminAccount}:(OI)(CI)(F)`" `"${empAccount}:(OI)(CI)(RX)`""

        foreach ($folder in $adminOnly) {
            $path = Join-Path $sucPath $folder
            Invoke-Icacls "icacls `"$path`" /inheritance:r"
            Invoke-Icacls "icacls `"$path`" /grant:r `"*S-1-5-18:(OI)(CI)(F)`" `"*S-1-5-32-544:(OI)(CI)(F)`" `"${adminAccount}:(OI)(CI)(F)`""
        }
    }

    Write-Host "Permisos aplicados." -ForegroundColor Green
}

function Create-Folders {
    param(
        [string]$BasePath,
        [array]$Branches
    )

    $subfolders = @("Entrada","Cola","Impresos","Archivados","Errores","Logs")
    New-Item -ItemType Directory -Force -Path $BasePath | Out-Null

    foreach ($b in $Branches) {
        foreach ($sf in $subfolders) {
            New-Item -ItemType Directory -Force -Path (Join-Path $BasePath "$($b.Code)\$sf") | Out-Null
        }
    }

    New-Item -ItemType Directory -Force -Path (Join-Path $BasePath "Instaladores") | Out-Null
    New-Item -ItemType Directory -Force -Path (Join-Path $BasePath "Config") | Out-Null

    Write-Host "Carpetas creadas en $BasePath" -ForegroundColor Green
}

function Create-Share {
    param(
        [string]$BasePath,
        [string]$ShareName,
        [string]$EmployeeGroup,
        [string]$AdminGroup
    )

    $computer = $env:COMPUTERNAME
    $empAccount = "$computer\$EmployeeGroup"
    $adminAccount = "$computer\$AdminGroup"

    if (Get-SmbShare -Name $ShareName -ErrorAction SilentlyContinue) {
        Write-Host "Ya existe el recurso compartido $ShareName. Se recreara." -ForegroundColor Yellow
        Remove-SmbShare -Name $ShareName -Force
    }

    New-SmbShare -Name $ShareName -Path $BasePath -FullAccess $adminAccount -ChangeAccess $empAccount | Out-Null

    try { Enable-NetFirewallRule -DisplayGroup "File and Printer Sharing" -ErrorAction SilentlyContinue } catch {}
    try { Enable-NetFirewallRule -DisplayGroup "Uso compartido de archivos e impresoras" -ErrorAction SilentlyContinue } catch {}
    try { Set-NetConnectionProfile -NetworkCategory Private -ErrorAction SilentlyContinue } catch {}

    Write-Host "Carpeta compartida creada: \\$($env:COMPUTERNAME)\$ShareName" -ForegroundColor Green
}

function Save-Config {
    param(
        [string]$BasePath,
        [object]$Config
    )

    $configDir = Join-Path $BasePath "Config"
    New-Item -ItemType Directory -Force -Path $configDir | Out-Null
    $configPath = Join-Path $configDir "gigantoprint_config.json"
    $Config | ConvertTo-Json -Depth 10 | Set-Content -Path $configPath -Encoding UTF8
    Write-Host "Configuracion guardada: $configPath" -ForegroundColor Green
}

function Write-ConnectorScript {
    param(
        [string]$OutputDir
    )

    $script = @'
# ============================================================
# GigantoPrint_Conectar.ps1
# Conecta unidad de red para empleado o administrador.
# ============================================================

param(
    [string]$ServerIp,
    [string]$ServerName,
    [string]$ShareName = "GigantoPrint",
    [string]$SucursalCode = "SUC01",
    [string]$Usuario = "emp01",
    [string]$LetraUnidad = "Z",
    [switch]$Admin
)

$ErrorActionPreference = "Stop"

$Unidad = "${LetraUnidad}:"

if ($Admin) {
    $Ruta = "\\$ServerIp\$ShareName"
} else {
    $Ruta = "\\$ServerIp\$ShareName\$SucursalCode\Entrada"
}

Write-Host ""
Write-Host "Conectando $Unidad a $Ruta" -ForegroundColor Cyan
Write-Host "Usuario de red: $ServerName\$Usuario" -ForegroundColor Yellow
Write-Host "Cuando pida clave, escribe la clave creada en el servidor." -ForegroundColor Yellow

cmd.exe /c "net use $Unidad /delete /yes" | Out-Null
cmd.exe /c "net use $Unidad $Ruta /user:$ServerName\$Usuario * /persistent:yes"

if ($LASTEXITCODE -eq 0) {
    Write-Host ""
    Write-Host "Listo. Unidad conectada: $Unidad" -ForegroundColor Green
    Start-Process explorer.exe $Unidad
} else {
    Write-Host ""
    Write-Host "No se pudo conectar. Verifica IP, nombre del servidor, usuario, clave y permisos." -ForegroundColor Red
}
'@

    Set-Content -Path (Join-Path $OutputDir "GigantoPrint_Conectar.ps1") -Value $script -Encoding UTF8
}

function Generate-Installers {
    param(
        [string]$BasePath,
        [string]$ServerIp,
        [string]$ServerName,
        [string]$ShareName,
        [array]$Branches,
        [string]$AdminUser,
        [string]$EmployeeDrive,
        [string]$AdminDrive
    )

    $out = Join-Path $BasePath "Instaladores"
    New-Item -ItemType Directory -Force -Path $out | Out-Null

    Write-ConnectorScript -OutputDir $out

    foreach ($b in $Branches) {
        $batName = "INSTALAR_EMPLEADO_$($b.Code).bat"
        $bat = @"
@echo off
title GigantoPrint - Empleado $($b.Code)
echo Conectando empleado $($b.User) a sucursal $($b.Code)...
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0GigantoPrint_Conectar.ps1" -ServerIp "$ServerIp" -ServerName "$ServerName" -ShareName "$ShareName" -SucursalCode "$($b.Code)" -Usuario "$($b.User)" -LetraUnidad "$EmployeeDrive"
pause
"@
        Set-Content -Path (Join-Path $out $batName) -Value $bat -Encoding ASCII
    }

    $adminBat = @"
@echo off
title GigantoPrint - Administrador
echo Conectando administrador...
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0GigantoPrint_Conectar.ps1" -ServerIp "$ServerIp" -ServerName "$ServerName" -ShareName "$ShareName" -Usuario "$AdminUser" -LetraUnidad "$AdminDrive" -Admin
pause
"@
    Set-Content -Path (Join-Path $out "INSTALAR_ADMIN.bat") -Value $adminBat -Encoding ASCII

    Write-Host "Instaladores creados en: $out" -ForegroundColor Green
}

function Configure-Server {
    Require-Admin
    Write-Title "ASISTENTE SERVIDOR GIGANTOPRINT"

    $serverIp = Read-WithDefault "IP del servidor" (Get-DefaultIPv4)
    $serverName = Read-WithDefault "Nombre del servidor para autenticacion" $env:COMPUTERNAME
    $basePath = Read-WithDefault "Ruta base local" "C:\GigantoPrint"
    $shareName = Read-WithDefault "Nombre de carpeta compartida" "GigantoPrint"
    $employeeDrive = Read-WithDefault "Letra de unidad para empleados" "Z"
    $adminDrive = Read-WithDefault "Letra de unidad para admin" "Y"

    $count = Read-IntWithDefault "Cantidad de sucursales" 4

    $branches = @()
    for ($i = 1; $i -le $count; $i++) {
        $codeDefault = "SUC{0:D2}" -f $i
        $userDefault = "emp{0:D2}" -f $i

        Write-Host ""
        Write-Host "Sucursal $i" -ForegroundColor Cyan
        $code = Read-WithDefault "Codigo de sucursal" $codeDefault
        $name = Read-WithDefault "Nombre visible de sucursal" $code
        $user = Read-WithDefault "Usuario empleado para esta sucursal" $userDefault

        $branches += [PSCustomObject]@{
            Code = $code.ToUpper()
            Name = $name
            User = $user
        }
    }

    $adminUser = Read-WithDefault "Usuario administrador" "admin_giganto"

    Write-Host ""
    Write-Host "Ahora se pediran claves. Guardalas bien." -ForegroundColor Yellow
    $employeePassword = Read-Host "Clave para usuarios empleados" -AsSecureString
    $adminPassword = Read-Host "Clave para usuario administrador" -AsSecureString

    $employeeGroup = "Giganto_Empleados"
    $adminGroup = "Giganto_Admins"

    Ensure-LocalGroup $employeeGroup
    Ensure-LocalGroup $adminGroup

    foreach ($b in $branches) {
        Ensure-LocalUser -UserName $b.User -Password $employeePassword -GroupName $employeeGroup
    }
    Ensure-LocalUser -UserName $adminUser -Password $adminPassword -GroupName $adminGroup

    Create-Folders -BasePath $basePath -Branches $branches
    Apply-GigantoPermissions -BasePath $basePath -Branches $branches -EmployeeGroup $employeeGroup -AdminGroup $adminGroup
    Create-Share -BasePath $basePath -ShareName $shareName -EmployeeGroup $employeeGroup -AdminGroup $adminGroup

    $config = [PSCustomObject]@{
        ServerIp = $serverIp
        ServerName = $serverName
        BasePath = $basePath
        ShareName = $shareName
        EmployeeDrive = $employeeDrive
        AdminDrive = $adminDrive
        EmployeeGroup = $employeeGroup
        AdminGroup = $adminGroup
        AdminUser = $adminUser
        Branches = $branches
        CreatedAt = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
    }

    Save-Config -BasePath $basePath -Config $config
    Generate-Installers -BasePath $basePath -ServerIp $serverIp -ServerName $serverName -ShareName $shareName -Branches $branches -AdminUser $adminUser -EmployeeDrive $employeeDrive -AdminDrive $adminDrive

    Write-Title "SERVIDOR CONFIGURADO"
    Write-Host "Ruta local: $basePath"
    Write-Host "Ruta de red: \\$serverIp\$shareName"
    Write-Host "Instaladores para empleados/admin: $basePath\Instaladores"
    Write-Host ""
    Write-Host "Copia la carpeta 'Instaladores' a un USB o compartela para ejecutarla en cada PC empleado." -ForegroundColor Yellow
}

function Connect-ThisPCEmployee {
    Write-Title "CONECTAR ESTA PC COMO EMPLEADO"
    $serverIp = Read-WithDefault "IP del servidor" "192.168.1.10"
    $serverName = Read-WithDefault "Nombre del servidor para autenticacion" "PC-SERVIDOR-GIGANTO"
    $shareName = Read-WithDefault "Nombre de recurso compartido" "GigantoPrint"
    $branch = Read-WithDefault "Codigo de sucursal" "SUC01"
    $user = Read-WithDefault "Usuario empleado" "emp01"
    $drive = Read-WithDefault "Letra de unidad" "Z"

    $scriptPath = Join-Path $PSScriptRoot "GigantoPrint_Conectar.ps1"
    if (-not (Test-Path $scriptPath)) {
        Write-ConnectorScript -OutputDir $PSScriptRoot
    }

    & $scriptPath -ServerIp $serverIp -ServerName $serverName -ShareName $shareName -SucursalCode $branch -Usuario $user -LetraUnidad $drive
}

function Connect-ThisPCAdmin {
    Write-Title "CONECTAR ESTA PC COMO ADMIN"
    $serverIp = Read-WithDefault "IP del servidor" "192.168.1.10"
    $serverName = Read-WithDefault "Nombre del servidor para autenticacion" "PC-SERVIDOR-GIGANTO"
    $shareName = Read-WithDefault "Nombre de recurso compartido" "GigantoPrint"
    $user = Read-WithDefault "Usuario admin" "admin_giganto"
    $drive = Read-WithDefault "Letra de unidad" "Y"

    $scriptPath = Join-Path $PSScriptRoot "GigantoPrint_Conectar.ps1"
    if (-not (Test-Path $scriptPath)) {
        Write-ConnectorScript -OutputDir $PSScriptRoot
    }

    & $scriptPath -ServerIp $serverIp -ServerName $serverName -ShareName $shareName -Usuario $user -LetraUnidad $drive -Admin
}

function Show-Menu {
    while ($true) {
        Write-Title "GIGANTOPRINT INITIALIZER"
        Write-Host "1) Configurar esta PC como SERVIDOR local"
        Write-Host "2) Conectar esta PC como EMPLEADO"
        Write-Host "3) Conectar esta PC como ADMINISTRADOR"
        Write-Host "4) Salir"
        Write-Host ""
        $opt = Read-Host "Elige una opcion"

        switch ($opt) {
            "1" { Configure-Server }
            "2" { Connect-ThisPCEmployee }
            "3" { Connect-ThisPCAdmin }
            "4" { return }
            default { Write-Host "Opcion no valida." -ForegroundColor Yellow }
        }

        Write-Host ""
        Read-Host "Presiona ENTER para continuar"
    }
}

Show-Menu
