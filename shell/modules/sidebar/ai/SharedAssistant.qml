pragma Singleton

import Quickshell

// The one assistant every screen's sidebar shows. With one each, they would
// write over each other's chats.
Singleton {
    readonly property Assistant assistant: Assistant {}
}
