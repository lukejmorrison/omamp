import { readFileSync } from "node:fs";
import { resolve } from "node:path";

/**
 * Loads a Qt/QML `.pragma library` JS file directly into a sandboxed function
 * scope and returns its top-level functions & constants without modifying the
 * source file.
 */
export function loadQmlJs<T extends Record<string, unknown>>(
  relFromRepoRoot: string,
  exportsList: string[],
): T {
  const fullPath = resolve(import.meta.dir, "../..", relFromRepoRoot);
  const raw = readFileSync(fullPath, "utf8").replace(/^\s*\.pragma\s+library\s*\r?\n/, "");
  const body = `${raw}\nreturn { ${exportsList.join(", ")} };`;
  const factory = new Function(body);
  return factory() as T;
}
