// Syntax check of every Lua file the TOC loads (Lua 5.1 grammar, the game's), then unit_test.lua if it exists.
const fs = require("fs");
const path = require("path");
const luaparse = require("luaparse");
const { lua, lauxlib, lualib, to_luastring } = require("fengari");
const luaFiles = require("./toc");

const dir = process.argv[2];
let failed = false;
for (const f of luaFiles(dir)) {
	const src = fs.readFileSync(path.join(dir, f), "latin1"); // raw bytes, as the game's Lua 5.1 reads them
	try {
		luaparse.parse(src, { luaVersion: "5.1", encodingMode: "pseudo-latin1" });
		if (src.includes("WHITE8X8")) {
			failed = true;
			console.log("FAIL " + f + ": uses WHITE8X8 (forbidden — use Blizzard textures/atlases only)");
		} else if (src.includes("SetColorTexture") && f !== "Snap.lua" && !f.startsWith("libs/")) {
			failed = true;
			console.log("FAIL " + f + ": uses SetColorTexture (flat colours are forbidden; only Snap.lua's guide lines, as the game draws them)");
		} else {
			console.log("OK   " + f);
		}
	} catch (e) {
		failed = true;
		console.log("FAIL " + f + ": " + e.message);
	}
}

const unit = path.join(__dirname, "unit_test.lua");
if (fs.existsSync(unit)) {
	const L = lauxlib.luaL_newstate();
	lualib.luaL_openlibs(L);
	const src = fs.readFileSync(unit, "utf8").split("%DIR%").join(dir.replace(/\\/g, "/"));
	if (lauxlib.luaL_dostring(L, to_luastring(src)) !== 0) {
		failed = true;
		console.log("LUA ERROR: " + lua.lua_tojsstring(L, -1));
	}
}
process.exit(failed ? 1 : 0);
