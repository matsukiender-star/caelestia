import QtQuick
import Quickshell.Io

// A command run once for its output: `finished` is called with stdout, stderr
// and the exit code when all three are in, and then the process is gone.
// Create it from a Component with `running: true`.
Process {
    id: root

    required property var finished
    property int pending: 3
    property int code

    function part(): void {
        root.pending--;
        if (root.pending > 0)
            return;
        root.finished(out.text, err.text, root.code);
        root.destroy();
    }

    stdout: StdioCollector {
        id: out

        onStreamFinished: root.part()
    }
    stderr: StdioCollector {
        id: err

        onStreamFinished: root.part()
    }
    onExited: code => { // qmllint disable signal-handler-parameters
        root.code = code;
        root.part();
    }
}
