import { View, div } from "gpui-kit";
import { agents, checking, closeOverlay, notify, props, run } from "herdr";

const byRecent = (a, b) => (b.seq ?? 0) - (a.seq ?? 0) || (b.since ?? 0) - (a.since ?? 0);

export default class LastAgentAlert extends View {
  init() {
    if (checking()) return;
    const overlay = props()?.overlay;
    const all = agents();
    const other = all.filter((a) => !a.focused);
    const urgent = other.filter((a) => a.status === "blocked" || a.status === "done");
    const target = [...urgent].sort(byRecent)[0]
      ?? [...other].sort(byRecent)[0]
      ?? [...all].sort(byRecent)[0];

    if (target) {
      run("agent.focus", { terminal: target.address });
    } else {
      notify({
        title: "No agent notifications",
        body: "No active agents found.",
        level: "info",
      });
    }

    if (overlay) closeOverlay(overlay);
  }

  render() {
    return div().size(0);
  }
}
