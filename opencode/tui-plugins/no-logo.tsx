/** @jsxImportSource @opentui/solid */
// Replaces the home-screen logo with an empty box. The slot falls back to the
// logo when a plugin renders nothing, so the box has to exist. Tips are a
// separate toggle (/tips).
const plugin = {
  id: "local.no-logo",
  tui: async (api: any) => {
    api.slots.register({
      order: 100,
      slots: {
        home_logo() {
          return <box height={0} />
        },
      },
    })
  },
}

export default plugin
