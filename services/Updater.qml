pragma Singleton
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property bool running: false
    property bool complete: false
    property bool success: false
    property string currentPhase: ""
    property string outputLog: ""

    signal phaseChanged(string phase)
    signal outputReceived(string text)
    signal updateComplete(bool success)
    signal sudoCheckResult(bool available)

    property var phaseQueue: []
    property int currentPhaseIndex: -1
    property string password: ""

    Process {
        id: sudoChecker
        command: ["sudo", "-n", "true"]
        running: false

        onExited: (code, status) => {
            root.sudoCheckResult(code === 0)
        }
    }

    function checkSudo(): void {
        sudoChecker.running = true
    }

    Process {
        id: proc
        running: false

        stdout: SplitParser {
            onRead: data => {
                root.outputLog += data + "\n"
                root.outputReceived(data)
            }
        }

        stderr: SplitParser {
            onRead: data => {
                root.outputLog += data + "\n"
                root.outputReceived(data)
            }
        }

        onExited: (code, status) => {
            root.onPhaseDone(code === 0)
        }
    }

    function startUpdate(target: var, pw: string): void {
        running = true
        complete = false
        success = false
        outputLog = ""
        password = pw || ""

        phaseQueue = [
            {
                label: "PACMAN: sync file database",
                cmd: buildSudoCmd(["pacman", "-Fy"])
            },
        ]

        if (target === "all") {
            phaseQueue = [...phaseQueue,
                {
                    label: "PACMAN: official packages",
                    cmd: buildSudoCmd(["pacman", "-Syu", "--noconfirm"])
                },
                {
                    label: "YAY: AUR packages",
                    cmd: ["yay", "-Syu", "--noconfirm"]
                },
            ]
        } else {
            if (target.source === "pacman") {
                phaseQueue = [...phaseQueue,
                    {
                        label: "PACMAN: " + target.name,
                        cmd: buildSudoCmd(["pacman", "-S", target.name, "--noconfirm"])
                    }
                ]
            } else {
                phaseQueue = [...phaseQueue,
                    {
                        label: "YAY: " + target.name,
                        cmd: ["yay", "-S", target.name, "--noconfirm"]
                    }
                ]
            }
        }

        currentPhaseIndex = -1
        runNextPhase()
    }

    function buildSudoCmd(args: var): var {
        const escaped = password.replace(/'/g, "'\\''")
        const argsStr = args.map(a => "'" + a.replace(/'/g, "'\\''") + "'").join(" ")
        if (password.length === 0) {
            return ["sh", "-c", "sudo -n " + argsStr + " 2>&1"]
        }
        return ["sh", "-c", "echo '" + escaped + "' | sudo -S " + argsStr + " 2>&1"]
    }

    function runNextPhase(): void {
        currentPhaseIndex++

        if (currentPhaseIndex >= phaseQueue.length) {
            success = true
            complete = true
            running = false
            root.updateComplete(true)
            return
        }

        const phase = phaseQueue[currentPhaseIndex]
        currentPhase = phase.label
        phaseChanged(phase.label)
        proc.command = phase.cmd
        proc.running = true
    }

    function onPhaseDone(ok: bool): void {
        if (!ok) {
            success = false
            complete = true
            running = false
            root.updateComplete(false)
            return
        }

        outputLog += "\n"
        runNextPhase()
    }
}
