//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env QSG_RENDER_LOOP=threaded
//@ pragma ShellId update-quickshell

import Quickshell
import qs.modules.app

ShellRoot {
    settings.watchFiles: true
    App {}
}
