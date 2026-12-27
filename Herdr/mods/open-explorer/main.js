import { View, div } from "gpui-kit";
import { checking, closeOverlay, exec, focused, notify, panes, props, spaces } from "herdr";

export default class OpenExplorer extends View {
  init(_props, cx) {
    if (checking()) return;
    const overlay = props()?.overlay;
    const f = focused();
    const pane = f?.pane ? panes().find((p) => p.pane === f.pane) : null;
    const space = f?.space
      ? spaces().find((s) => s.id === f.space)
      : spaces().find((s) => s.active);
    const cwd = f?.cwd || pane?.cwd || space?.folder;

    if (space?.machine) {
      notify({
        title: "Cannot open remote folder",
        body: `Focused pane is on ${space.machine}.`,
        level: "warning",
      });
      if (overlay) closeOverlay(overlay);
      return;
    }

    if (!cwd) {
      notify({
        title: "No folder to open",
        body: "The focused pane did not report a working directory.",
        level: "warning",
      });
      if (overlay) closeOverlay(overlay);
      return;
    }

    const target = cwd.replace(/\//g, "\\");
    cx.spawn(async () => {
      try {
        // explorer.exe often exits with code 1 even after opening the window.
        await exec("explorer.exe", [target]);
      } catch (err) {
        notify({
          title: "Failed to open Explorer",
          body: String(err),
          level: "error",
        });
      } finally {
        if (overlay) closeOverlay(overlay);
      }
    });
  }

  render() {
    return div().size(0);
  }
}
