# Skyrim A-Pose Fix (APoseFix)

Plugin de SKSE64 para **The Elder Scrolls V: Skyrim Special Edition / Anniversary Edition** que detecta y corrige en tiempo de ejecución archivos Havok (`.hkx`) incompatibles con la versión de 64 bits del juego.

El síntoma típico que resuelve es el temido **A-Pose**: personajes que se quedan con los brazos en cruz porque su grafo de comportamiento o sus animaciones no se pueden cargar. También evita el **cargado infinito** provocado por grafos de comportamiento defectuosos, redirigiendo a un comportamiento de respaldo.

> ⚠️ **Aviso importante:** el plugin convierte y **sobrescribe archivos `.hkx` dentro de `Data`**. Haz una copia de seguridad de tus animaciones y comportamientos antes de usarlo por primera vez. Con gestores como MO2 los cambios se aplican a través del sistema de archivos virtual.

---

## Tabla de contenido

- [Cómo funciona](#cómo-funciona)
- [Compatibilidad con Skyrim 1.7.99+](#compatibilidad-con-skyrim-1799)
- [Características](#características)
- [Requisitos](#requisitos)
- [Instalación (usuarios)](#instalación-usuarios)
- [Compilación (desarrolladores)](#compilación-desarrolladores)
- [Estructura del proyecto](#estructura-del-proyecto)
- [Configuración](#configuración)
- [Registros y solución de problemas](#registros-y-solución-de-problemas)
- [Limitaciones](#limitaciones)
- [Créditos](#créditos)
- [Licencia](#licencia)

---

## Cómo funciona

APoseFix instala tres hooks sobre funciones del motor de animación de Skyrim y utiliza la biblioteca [serde-hkx](https://github.com/SARDONYX-sard/serde-hkx) (mediante su API FFI en Rust) para reconvertir los archivos Havok al formato **AMD64** que espera Skyrim SE/AE.

| Componente                | Archivo             | Función                                                                                                                                                                                                                                                             |
| ------------------------- | ------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `LoadBehaviorGraphHook`   | `src/hook.cpp`      | Intercepta la carga de grafos de comportamiento. Si el archivo original falla, intenta convertirlo a AMD64, reemplaza el archivo y reintenta la carga. Si aun así falla, redirige a `Actors\Character\Behaviors\dummybehavior.hkx` para evitar el cargado infinito. |
| `LoadBehaviorProjectHook` | `src/hook.cpp`      | Registra la relación entre el nombre de un proyecto de animación y su carpeta real, ya que el motor no expone esas rutas directamente.                                                                                                                              |
| `ValidClipHook`           | `src/hook.cpp`      | Intercepta la validación de clips de animación. Resuelve la ruta absoluta del archivo, omite las animaciones gestionadas por **OpenAnimationReplacer** y **DynamicAnimationReplacer**, y convierte cada animación una sola vez.                                     |
| `PathResolver`            | `src/paths.cpp`     | Resuelve rutas relativas a `Data`, `Data\Meshes` o a la carpeta registrada de cada proyecto. Protege el mapa de rutas con un `std::shared_mutex`.                                                                                                                   |
| `Converter`               | `src/converter.cpp` | Ejecuta la conversión mediante `serde_hkx_ffi_convert` en un hilo independiente con un tiempo límite de **2 segundos** por archivo, y acumula los archivos que fallaron para informarlos al jugador.                                                                |

Flujo resumido:

1. Al cargar una partida o iniciar una nueva, los hooks entran en acción de forma transparente.
2. Si un grafo de comportamiento no carga, se convierte el `.hkx` original a AMD64 y se reintenta.
3. Si una animación se va a reproducir, se resuelve su ruta y se convierte si aún no se ha hecho.
4. Los archivos que no se pueden convertir se muestran en un cuadro de diálogo y se registran en el log para corregirlos manualmente.

El código también incluye definiciones propias de estructuras del motor (`RE::AnimationClipDataSingleton`, `RE::hkbBehaviorReferenceGenerator`) y varios IDs de relocalización con variantes para **SE** y **AE**.

## Compatibilidad con Skyrim 1.7.99+

A partir de **Skyrim AE 1.7.99** (incluida la **1.7.104**), la *Address Library* usa el **formato 5**: un array denso de desplazamientos indexado directamente por ID. El archivo sigue llamándose `versionlib-x-x-x-x.bin` (por ejemplo, `versionlib-1-7-104-0.bin`), igual que en AE 1.6.x.

La revisión de **CommonLibSSE-NG** que trae este repositorio es anterior a ese cambio. Tiene dos problemas con 1.7.104:

1. Solo reconoce como AE la versión menor `6`. Al ver `1.7.104`, cree que es SE y busca `version-1-7-104-0.bin` en lugar de `versionlib-1-7-104-0.bin`, por lo que falla con:
   ```
   REL/ID.h(223): failed to open address library file
   ```
2. Aunque encuentre el archivo, no sabe leer el formato 5 y falla con:
   ```
   Unsupported address library format: 5
   ```

Este repositorio incluye el parche [`patches/commonlibsse-ng-1.7.104.patch`](patches/commonlibsse-ng-1.7.104.patch), que enseña a CommonLibSSE-NG a:

1. Detectar **AE 1.7.x** como AE (versión menor `>= 6`), de modo que use `versionlib-*.bin`.
2. Abrir `versionlib-*.bin` y leer el **formato 5**.

El flujo de GitHub Actions aplica el parche automáticamente. Si compilas a mano, debes aplicarlo tú antes de ejecutar XMake.

> ⚠️ El DLL publicado en Nexus puede estar compilado con una versión antigua de CommonLibSSE-NG y no sirve para 1.7.99+. Es necesario recompilar con este parche.

## Características

- Corrección automática de comportamientos y animaciones HKX incompatibles con x64.
- Conversión **en el momento de la carga**, sin herramientas externas para el usuario final.
- Reintento de carga tras la conversión y respaldo seguro ante fallos.
- Prevención del cargado infinito mediante un comportamiento «dummy».
- Exclusión de animaciones de OpenAnimationReplacer y DynamicAnimationReplacer.
- Caché implícita: cada índice de animación se convierte una sola vez por sesión y los archivos convertidos quedan en disco.
- Informe de errores al jugador mediante cuadro de diálogo y log de SKSE.

## Requisitos

### Para jugar

- **Skyrim Special Edition** o **Anniversary Edition** (64 bits).
- **SKSE64** acorde a la versión del juego.
- **Address Library for SKSE Plugins** v13 o superior si juegas en AE 1.7.99+ (incluida 1.7.104).
- No requiere ESP/ESL ni dependencias adicionales.

### Para compilar

- **Windows x64** (el proyecto usa `Windows.h` y bibliotecas del sistema de Windows).
- [XMake](https://xmake.io) **2.8.2 o superior** (recomendado 3.x).
- Compilador con soporte de **C++23** (MSVC o Clang-CL).
- **Git** con soporte de submódulos.
- **Rust 1.95 o superior** (toolchain estable) para generar `serde_hkx_ffi.lib`.
- La biblioteca estática **`serde_hkx_ffi.lib`** generada desde [serde-hkx](https://github.com/SARDONYX-sard/serde-hkx).
- Submódulo **CommonLibSSE-NG** ([alandtse/CommonLibVR](https://github.com/alandtse/CommonLibVR), rama `ng`) con el parche de 1.7.99+.

> En el repositorio solo se incluye el encabezado `lib/serdehkx/serde_hkx_ffi.h`. La biblioteca `.lib` está ignorada por Git y debes generarla tú (o dejar que el workflow la genere).

## Instalación (usuarios)

1. Instala **SKSE64** si aún no lo tienes.
2. Copia `APoseFix.dll` en:
   ```
   Data\SKSE\Plugins\APoseFix.dll
   ```
3. Copia opcionalmente el archivo de configuración en:
   ```
   Data\SKSE\Plugins\APoseFix\Settings.ini
   ```
4. Inicia el juego con SKSE. No hay que activar ningún plugin en el gestor de mods.

Los archivos se reconvertirán automáticamente la primera vez que el juego intente cargarlos. Si un archivo no se puede convertir, aparecerá un aviso al cargar la partida indicando qué archivos necesitan reparación manual.

## Compilación (desarrolladores)

### Opción A: GitHub Actions (recomendado)

No necesitas Windows ni Visual Studio: GitHub compila en un runner Windows real y te entrega el DLL listo.

1. Haz un **fork** de este repositorio a tu cuenta de GitHub.
2. En tu fork, abre la pestaña **Actions** y habilita los workflows si GitHub te lo pide.
3. Selecciona **Build Windows plugin** y pulsa **Run workflow** sobre la rama `main`.
4. Cuando termine, descarga el artefacto **`APoseFix-1.7.104`**.
5. Descomprime el artefacto y copia `SKSE/Plugins/APoseFix.dll` a la carpeta del mod en MO2, por ejemplo:
   ```
   mods\A-Pose Bug Fix\SKSE\Plugins\APoseFix.dll
   ```
   También puedes comprimir el contenido de `SKSE/` en un ZIP e instalarlo con MO2.
6. Comprueba que la **Address Library para SKSE Plugins v13 o superior** esté habilitada para 1.7.104.

El workflow [`build-windows.yml`](.github/workflows/build-windows.yml):

- aplica automáticamente `patches/commonlibsse-ng-1.7.104.patch` al submódulo;
- clona `serde-hkx` en el commit `3f53c0596dd916c964d7efe71fb514cc74430a51` y compila `serde_hkx_ffi.lib` con el CRT dinámico (`-crt-static` desactivado, equivalente a `/MD`);
- compila `APoseFix.dll` con XMake en modo `releasedbg`;
- publica `APoseFix.dll`, `APoseFix.pdb` y `Settings.ini`.

### Opción B: compilación manual en Windows

#### 1. Clonar con submódulos

Clona **tu fork** (el que contiene la carpeta `patches/` y el workflow):

```bat
git clone --recurse-submodules https://github.com/TU_USUARIO/Skyrim-A-Pose-Fix.git
cd Skyrim-A-Pose-Fix
```

Si ya clonaste el repositorio sin submódulos:

```bat
git submodule update --init --recursive
```

#### 2. Aplicar el parche de compatibilidad

```bat
git -C lib/commonlibsse-ng apply ..\..\patches\commonlibsse-ng-1.7.104.patch
git -C lib/commonlibsse-ng diff --stat
```

Deberías ver cambios en `include/REL/ID.h`, `include/REL/Module.h`, `src/REL/ID.cpp` y `xmake.lua`. Si el parche ya estaba aplicado, `git apply` fallará con «patch does not apply»; en ese caso puedes continuar.

> Cada vez que ejecutes `git submodule update` o clones de nuevo, tendrás que volver a aplicar el parche.

#### 3. Generar `serde_hkx_ffi.lib`

Clona y compila la biblioteca Rust en el mismo commit que usa el workflow:

```bat
git clone https://github.com/SARDONYX-sard/serde-hkx.git
cd serde-hkx
git checkout 3f53c0596dd916c964d7efe71fb514cc74430a51
set RUSTFLAGS=-C target-feature=-crt-static
cargo build --release --locked -p serde_hkx_ffi
```

Copia la biblioteca generada a la carpeta del proyecto:

```bat
copy target\release\serde_hkx_ffi.lib ..\Skyrim-A-Pose-Fix\lib\serdehkx\serde_hkx_ffi.lib
```

El resultado esperado es:

```
lib/
└── serdehkx/
    ├── serde_hkx_ffi.h
    └── serde_hkx_ffi.lib
```

> La biblioteca debe compilarse para **Windows x64/MSVC**. XMake usa la biblioteca de tiempo de ejecución dinámica (`MD`); Rust también la usa por defecto en MSVC. El comando `set RUSTFLAGS=...` lo fuerza de forma explícita para que ambos lados usen el mismo CRT. No añadas `+crt-static` salvo que también cambies el runtime de XMake a `MT`.

#### 4. Compilar el plugin

```bat
xmake f -p windows -a x64 -m releasedbg -y
xmake build -y
```

El resultado se genera dentro de `build/windows/` (por ejemplo, `build/windows/x64/releasedbg/APoseFix.dll`). La regla de instalación también deja una copia en `build/windows/x64/releasedbg/SKSE/Plugins/APoseFix.dll`.

#### 5. Instalación automática (opcional)

Puedes indicar a XMake dónde está el juego o tu gestor de mods mediante variables de entorno antes de compilar/instalar:

- `XSE_TES5_GAME_PATH`: ruta de instalación de Skyrim.
- `XSE_TES5_MODS_PATH`: ruta de la carpeta de mods de tu gestor.

El archivo `ini/Settings.ini` se copia automáticamente a `SKSE/Plugins/APoseFix/` mediante la regla personalizada `template.copy_resources` definida en `xmake-rules.lua`.

#### 6. Generar proyecto de Visual Studio (opcional)

```bat
xmake project -k vsxmake
```

Esto crea una carpeta `vsxmakeXXXX/` con el proyecto generado para la versión de Visual Studio instalada.

#### 7. Actualizar dependencias (opcional)

```bat
xmake repo --update
xmake require --upgrade
```

## Estructura del proyecto

```
Skyrim-A-Pose-Fix/
├── .github/
│   └── workflows/
│       └── build-windows.yml     # Compilación automática en GitHub Actions
├── ini/
│   └── Settings.ini              # Configuración copiada al paquete (vacía por ahora)
├── lib/
│   ├── commonlibsse-ng/          # Submódulo CommonLibSSE-NG
│   └── serdehkx/
│       └── serde_hkx_ffi.h       # Cabecera de la API FFI de serde-hkx
├── patches/
│   └── commonlibsse-ng-1.7.104.patch  # Soporte AE 1.7.99+ y Address Library formato 5
├── src/
│   ├── main.cpp                  # Punto de entrada del plugin SKSE
│   ├── hook.h / hook.cpp         # Hooks de comportamiento, proyecto y clips
│   ├── converter.h / converter.cpp # Conversión HKX vía serde-hkx
│   ├── paths.h / paths.cpp       # Resolución de rutas de animaciones
│   ├── pch.h                     # Cabecera precompilada
│   └── RE/                       # Definiciones de estructuras del motor
├── xmake.lua                     # Configuración principal de XMake
├── xmake-rules.lua               # Regla para copiar recursos
├── xmake-requires.lock           # Versiones bloqueadas de dependencias
├── EXCEPTIONS                    # Excepción de licencia para modding
├── LICENSE                       # GPL-3.0
└── README.md
```

## Configuración

El plugin no lee ninguna opción de `Settings.ini` actualmente; el archivo se incluye como marcador para futuras configuraciones. La conversión es automática y no requiere ajustes.

## Registros y solución de problemas

El log del plugin se encuentra en:

```
Documentos\My Games\Skyrim Special Edition\SKSE\APoseFix.log
```

Casos comunes:

- **`REL/ID.h(223): failed to open address library file`:** el plugin se compiló con una versión de CommonLibSSE-NG que no reconoce 1.7.x como AE y busca `version-1-7-104-0.bin` en lugar de `versionlib-1-7-104-0.bin`. Recompila con este repositorio y su parche. Comprueba también que `versionlib-1-7-104-0.bin` esté habilitado en MO2 (mod *Address Library for SKSE Plugins* v13+).
- **`Unsupported address library format: 5`:** el DLL usa una versión antigua de CommonLibSSE-NG que no sabe leer el formato 5 de 1.7.99+. Usa el DLL generado por el workflow de este repositorio.
- **Aparece un cuadro de diálogo con archivos corruptos:** esos `.hkx` no pudieron convertirse. Repáralos manualmente con `hkxc` de serde-hkx o sustitúyelos por versiones compatibles con SE/AE.
- **`La conversión falla siempre:** comprueba que `serde_hkx_ffi.lib` se compiló para Windows x64 y que se enlazó correctamente. Si el enlazador da errores de símbolos duplicados del CRT (`LNK2005`), la biblioteca Rust y el plugin están usando runtimes distintos: recompila Rust con `RUSTFLAGS=-C target-feature=-crt-static` (o cambia ambos a `MT`).
- **`LNK2019: __imp_WaitOnAddress`, `__imp_WakeByAddressSingle` o `__imp_WakeByAddressAll`:** falta `Synchronization.lib`. El `xmake.lua` de este repositorio ya la añade; si compilas con otra configuración, añade `synchronization` a `add_syslinks` (no basta con `kernel32`).
- **No se puede escribir el archivo:** verifica permisos y que el archivo no sea de solo lectura. Con MO2, asegúrate de que la escritura se realiza a través del VFS.
- **El juego sigue en A-Pose:** revisa el log para ver si la ruta de la animación se resolvió correctamente y si el archivo existe.
- **Cargado infinito:** el plugin redirige al comportamiento dummy cuando la conversión no es posible; si persiste, revisa el log para identificar el grafo afectado.
- **Error de compilación por falta de CommonLibSSE-NG:** ejecuta `git submodule update --init --recursive` y vuelve a aplicar `patches/commonlibsse-ng-1.7.104.patch`.

## Limitaciones

- Solo compatible con **Windows x64** y con las versiones **SE/AE** para las que existen desplazamientos en el código.
- La compilación con este repositorio está pensada para **Skyrim AE 1.7.99+**, incluida la **1.7.104**, usando Address Library formato 5. Para versiones anteriores de SE/AE, el parche sigue siendo compatible, pero conviene probar.
- La conversión sobrescribe archivos en `Data`; no está pensada para instalaciones de solo lectura.
- Tiempo límite fijo de **2 segundos** por archivo; discos lentos o equipos muy cargados podrían agotarlo.
- Las animaciones bajo `OpenAnimationReplacer` y `DynamicAnimationReplacer` se omiten intencionadamente.
- No repara archivos HKX estructuralmente corruptos: solo reconvierte formatos incompatibles.

## Créditos

- **Autor:** [Monitor221hz](https://github.com/Monitor221hz)
- **CommonLibSSE-NG:** [alandtse/CommonLibVR](https://github.com/alandtse/CommonLibVR)
- **Conversión Havok:** [SARDONYX-sard/serde-hkx](https://github.com/SARDONYX-sard/serde-hkx)
- **SKSE:** [skse.silverlock.org](https://skse.silverlock.org/)

## Licencia

Este proyecto se distribuye bajo la **GNU General Public License v3.0** (ver [`LICENSE`](LICENSE)).

Además, se aplica la **excepción de modding** descrita en [`EXCEPTIONS`](EXCEPTIONS), que permite enlazar y distribuir el plugin junto con código y bibliotecas de la comunidad de modding sin que dichas partes queden cubiertas por la GPL.
