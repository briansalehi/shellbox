// Exit on a double ctrl+d / ctrl+c, like claude. tui.json drops the single-press
// defaults from app_exit; this layer adds the two-press version. The layer is
// limited to base mode and to an empty prompt, mirroring the host's own guard, so
// ctrl+d still deletes a character while typing and still deletes in dialogs.
const WINDOW_MS = 2000

const plugin = {
  id: "local.double-exit",
  tui: async (api: any) => {
    let last = 0

    function promptEmpty() {
      const editor = api.renderer.currentFocusedEditor
      if (!editor) return true
      return (editor.plainText ?? editor.value ?? "") === ""
    }

    api.keymap.registerLayer({
      mode: "base",
      enabled: promptEmpty,
      commands: [
        {
          name: "local.exit.double",
          title: "Exit (press twice)",
          category: "System",
          run() {
            const now = Date.now()
            if (now - last < WINDOW_MS) {
              api.keymap.runCommand("app.exit")
              return
            }
            last = now
            api.ui.toast({ variant: "info", message: "Press again to exit", duration: WINDOW_MS })
          },
        },
      ],
      bindings: [
        { key: "ctrl+d", cmd: "local.exit.double", desc: "Exit (press twice)" },
        { key: "ctrl+c", cmd: "local.exit.double", desc: "Exit (press twice)" },
      ],
    })
  },
}

export default plugin
