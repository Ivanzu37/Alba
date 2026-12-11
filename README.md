# Alba

Un fondo de escritorio para macOS con un reloj que se mueve solo. Rayas o tu propia
imagen, la hora y la fecha en grande, y sitio libre para tus widgets.

- **Reloj vivo** con el día y la fecha, en letra sólida o en cristal líquido.
- **Borde translúcido** y caja de cristal opcional para separar el texto del fondo.
- **Archivo de fondos**: guarda varios y cámbialos cuando quieras.
- **Un fondo por escritorio**: cada escritorio de Mission Control puede tener el suyo.
- **Gota de cristal** que acompaña al cursor sobre las carpetas del escritorio y los botones de la barra de menús.
- **Actualizaciones** desde la propia app.

Necesita macOS 26 o posterior y un Mac con chip Apple.

## Instalar

1. Descarga `Alba.dmg` de la [última versión](https://github.com/Ivanzu37/Alba/releases/latest).
2. Arrastra Alba a Aplicaciones y ábrela.
3. La primera vez macOS avisa de que no puede comprobar el desarrollador: ve a
   Ajustes del Sistema › Privacidad y seguridad y pulsa «Abrir igualmente».

Alba vive en la barra de menús. Si no ves su icono, ábrela otra vez desde Aplicaciones
y aparecen los Ajustes. Las nuevas versiones se instalan desde
«Buscar actualizaciones…» en el menú de Alba.

## Compilar

```bash
./build.sh --open
```

Instala `~/Applications/Alba.app`. Tests: `swift test`. Para publicar una versión:

```bash
tools/release.sh 1.1 "Qué hay de nuevo"
```
