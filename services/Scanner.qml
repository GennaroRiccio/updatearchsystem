pragma Singleton
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property var packages: []
    property bool scanning: false
    readonly property bool hasUpdates: packages.length > 0

    signal scanComplete()

    property var parsedPacman: []
    property var parsedYay: []

    Process {
        id: scanProc
        command: ["sh", "-c", "pacman -Qu 2>/dev/null; echo '__AUR_BOUNDARY__'; yay -Qu 2>/dev/null"]
        running: false

        stdout: SplitParser {
            onRead: data => root.parseLine(data)
        }

        onExited: (code, status) => {
            root.finalizeScan()
        }
    }

    property bool inAurSection: false

    function parseLine(data: string): void {
        const trimmed = data.trim()
        if (!trimmed) return

        if (trimmed === "__AUR_BOUNDARY__") {
            inAurSection = true
            return
        }

        const pkg = parsePackageLine(trimmed)
        if (pkg) {
            pkg.source = inAurSection ? "yay" : "pacman"
            packages = [...packages, pkg]
        }
    }

    function parsePackageLine(line: string): var {
        const arrowMatch = line.match(/^(\S+)\s+(.+?)\s*->\s*(.+)$/)
        if (arrowMatch) {
            return {
                name: arrowMatch[1],
                oldVersion: arrowMatch[2].trim(),
                newVersion: arrowMatch[3].trim(),
            }
        }

        const parts = line.split(/\s+/)
        if (parts.length >= 3) {
            return {
                name: parts[0],
                oldVersion: parts[1],
                newVersion: parts.slice(2).join(" "),
            }
        }

        return null
    }

    function finalizeScan(): void {
        scanning = false
        scanComplete()
    }

    function scan(): void {
        packages = []
        inAurSection = false
        scanning = true
        scanProc.running = true
    }

    // --- Installed package listing ---

    property var installedNative: []
    property var installedForeign: []
    property bool listingInstalled: false

    signal installedListComplete()

    Process {
        id: listProc
        command: ["sh", "-c", "echo '__NATIVE_BOUNDARY__'; pacman -Qn 2>/dev/null; echo '__FOREIGN_BOUNDARY__'; pacman -Qm 2>/dev/null"]
        running: false

        stdout: SplitParser {
            onRead: data => root.parseInstalledLine(data)
        }

        onExited: (code, status) => {
            root.finalizeInstalledList()
        }
    }

    property bool inForeignSection: false

    function parseInstalledLine(data: string): void {
        const trimmed = data.trim()
        if (!trimmed) return

        if (trimmed === "__NATIVE_BOUNDARY__") {
            inForeignSection = false
            return
        }

        if (trimmed === "__FOREIGN_BOUNDARY__") {
            inForeignSection = true
            return
        }

        const parts = trimmed.split(/\s+/)
        if (parts.length >= 2) {
            const pkg = { name: parts[0], version: parts.slice(1).join(" ") }
            if (inForeignSection) {
                installedForeign = [...installedForeign, pkg]
            } else {
                installedNative = [...installedNative, pkg]
            }
        }
    }

    function finalizeInstalledList(): void {
        listingInstalled = false
        installedListComplete()
    }

    function listInstalled(): void {
        installedNative = []
        installedForeign = []
        inForeignSection = false
        listingInstalled = true
        listProc.running = true
    }
}
