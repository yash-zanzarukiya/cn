import { View, div } from "gpui-kit";
import { checking, closeOverlay, props, run, spaces } from "herdr";

const SCRATCH_DIR = "D:\\yashpz\\scratch";
const norm = (p) => (p ?? "").replace(/\//g, "\\").replace(/\\+$/, "").toLowerCase();

export default class AntigravityScratch extends View {
  init() {
    if (checking()) return;
    const overlay = props()?.overlay;
    const localSpaces = spaces().filter((s) => !s.machine);
    const targetDir = norm(SCRATCH_DIR);
    const target =
      localSpaces.find((s) => s.name?.toLowerCase() === "scratch" && norm(s.folder) === targetDir) ??
      localSpaces.find((s) => s.name?.toLowerCase() === "scratch") ??
      localSpaces.find((s) => norm(s.folder) === targetDir);

    if (target) {
      run("space.select", { id: target.id });
      run("tab.new", {
        space: target.id,
        folder: target.folder || SCRATCH_DIR,
        argv: ["agy"],
      });
    } else {
      run("space.new", {
        name: "scratch",
        folder: SCRATCH_DIR,
        argv: ["agy"],
      });
    }

    if (overlay) closeOverlay(overlay);
  }

  render() {
    return div().size(0);
  }
}
