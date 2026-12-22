// Lists the global names each Lua file reads or writes: a typo'd local shows up here as a global.
const fs = require("fs");
const path = require("path");
const luaparse = require("luaparse");
const luaFiles = require("./toc");

const dir = process.argv[2];
function walk(n, g) {
	if (!n || typeof n !== "object") return;
	if (Array.isArray(n)) { n.forEach((x) => walk(x, g)); return; }
	if (n.type === "Identifier" && n.isLocal === false) g.add(n.name);
	for (const k in n) if (k !== "loc" && k !== "range") walk(n[k], g);
}
for (const f of luaFiles(dir)) {
	if (f.startsWith("libs/")) continue; // others' code, shipped as it is
	const g = new Set();
	const src = fs.readFileSync(path.join(dir, f), "latin1");
	walk(luaparse.parse(src, { luaVersion: "5.1", encodingMode: "pseudo-latin1", scope: true }), g);
	console.log(f + ": " + [...g].sort().join(" ") + "\n");
}
