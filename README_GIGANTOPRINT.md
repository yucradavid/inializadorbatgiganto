# GigantoPrint Initializer v1

Este paquete crea un asistente inicial para configurar una red local de impresión/archivado para una empresa de gigantografía.

## Qué hace

En la PC servidor:

- Crea la carpeta principal, por defecto: `C:\GigantoPrint`
- Crea carpetas por sucursal:
  - `Entrada`
  - `Cola`
  - `Impresos`
  - `Archivados`
  - `Errores`
  - `Logs`
- Crea usuarios locales para empleados.
- Crea usuario administrador.
- Crea grupos:
  - `Giganto_Empleados`
  - `Giganto_Admins`
- Comparte la carpeta en red.
- Aplica permisos para que empleados puedan enviar archivos a `Entrada`, pero no borrar archivos.
- Genera instaladores `.bat` para conectar cada PC empleado y la PC administrador.

## Cómo usar

### 1. En la PC servidor

1. Copia estos archivos a una carpeta.
2. Clic derecho en `INICIAR_GIGANTOPRINT.bat`.
3. Ejecutar como administrador.
4. Elige la opción 1: `Configurar esta PC como SERVIDOR local`.
5. Llena los datos que pide.

Al terminar, revisa:

```text
C:\GigantoPrint\Instaladores
```

Ahí estarán los instaladores para cada sucursal y para el administrador.

### 2. En cada PC empleado

Copia la carpeta `Instaladores` o los `.bat` necesarios.

Ejecuta, por ejemplo:

```text
INSTALAR_EMPLEADO_SUC01.bat
```

Cuando pida clave, escribe la clave de empleados que creaste en el servidor.

El empleado verá una unidad de red, por defecto:

```text
Z:\
```

### 3. En la PC administrador

Ejecuta:

```text
INSTALAR_ADMIN.bat
```

El administrador verá la unidad de red, por defecto:

```text
Y:\
```

## Recomendación importante

Antes de usarlo con archivos reales, prueba con un PDF cualquiera:

1. Copia un PDF a `Z:\` desde la PC empleado.
2. Intenta borrarlo.
3. Debe permitir copiar, pero no debería permitir borrar si los permisos se aplicaron bien.

## Qué falta para una versión más avanzada

Esta v1 prepara la infraestructura local. Después puedes integrar tu sistema web para:

- Registrar `saleId`.
- Registrar `empleadoId`.
- Registrar `sucursalId`.
- Guardar nombre original y nombre interno.
- Calcular hash SHA256.
- Mover archivos de `Entrada` a `Cola`, `Impresos` y `Archivados`.
- Mandar a imprimir desde el backend local.
