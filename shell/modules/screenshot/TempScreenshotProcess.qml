import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

Process {
    id: screenshotProc

    running: true

    property string screenshotDir: Paths.runtimeTemp("screenshot")

    required property ShellScreen screen

    property string screenshotPath: `${screenshotDir}/image-${screen.name}.png`

    readonly property string _safeDir: screenshotDir.split("'").join("'\\''")

    readonly property string _safePath: screenshotPath.split("'").join("'\\''")

    readonly property string _safeScreen: screen.name.split("'").join("'\\''")

    property int timeoutSeconds: 15

    // suki-captura, where installed, takes the picture in a tenth of the time Spectacle needs.
    command: ["bash", "-c", `mkdir -p '${_safeDir}' && { command -v suki-captura >/dev/null && timeout 2 suki-captura '${_safeScreen}' '${_safePath}' && exit 0; exec timeout --kill-after=5 ${timeoutSeconds} spectacle -b -n -m -o '${_safePath}'; }`]
}
