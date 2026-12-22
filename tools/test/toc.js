// The addon's Lua files in load order, from <dir>/<folder>.toc: lines that are not "##" metadata and end in .lua, and
// the Lua files an .xml line loads (<Script file="..."/>, <Include file="..."/>, in order, paths from that XML's
// folder), the way the game reads them.
const fs = require("fs");
const path = require("path");

function fromXml(dir, file, out) {
	const xml = fs.readFileSync(path.join(dir, file), "utf8");
	const base = path.posix.dirname(file);
	const re = /<(Script|Include)\s+file\s*=\s*["']([^"']+)["']/gi;
	let m;
	while ((m = re.exec(xml))) {
		const f = path.posix.join(base, m[2].replace(/\\/g, "/"));
		if (/\.lua$/i.test(f)) out.push(f);
		else if (/\.xml$/i.test(f)) fromXml(dir, f, out);
	}
}

module.exports = function luaFiles(dir) {
	const name = path.basename(path.resolve(dir));
	const toc = fs.readFileSync(path.join(dir, name + ".toc"), "utf8").replace(/^\uFEFF/, "");
	const out = [];
	for (const raw of toc.split(/\r?\n/)) {
		const l = raw.trim().replace(/\\/g, "/");
		if (!l || l.startsWith("#")) continue;
		if (/\.lua$/i.test(l)) out.push(l);
		else if (/\.xml$/i.test(l)) fromXml(dir, l, out);
	}
	return out;
};
