// Run: node test_markdown.js. Checks that a .md shown in the panel cannot carry HTML or scripts.
// Uses the panel's own markdown() from patch.py and the marked bundled with Proxmox.
const fs = require('fs'), assert = require('assert');
const lib = fs.readFileSync('/usr/share/javascript/proxmox-widget-toolkit/proxmoxlib.js', 'utf8');
const start = lib.indexOf('(function (global, factory)', lib.indexOf(' * marked - a markdown parser'));
const marked = new Function('module', 'exports', lib.slice(start, lib.indexOf('\n}));', start) + 5) + ';return exports;')({}, {});
const patch = fs.readFileSync(`${__dirname}/patch.py`, 'utf8');
const code = patch.match(/let markdown = function[\s\S]*?\n {12}\};/)[0];
const Ext = { htmlEncode: (s) => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;') };
// identity: proves the panel's own layer is enough without Proxmox's filter
const Proxmox = { Markdown: { sanitizeHTML: (html) => html } };
const markdown = new Function('marked', 'Ext', 'Proxmox', `${code}\nreturn markdown;`)(marked, Ext, Proxmox);

const out = markdown('# T\n\n- a\n\n| x |\n|---|\n| 1 |\n\n```\n<b>\n```\n\n<script>alert(1)</script>\n\nA <img src=x onerror=alert(1)>\n\n![alt](http://evil/x.png)\n\n[js](javascript:alert(1)) [ok](https://a.b/"x)');
assert(out.includes('<h1>T</h1>') && out.includes('<li>a</li>') && out.includes('<table>'));
assert(out.includes('&lt;b&gt;'));
assert(!/<(script|img|b>)/i.test(out), out);
assert(!out.includes('evil') && !out.includes('javascript:'), out);
assert(out.includes('<a href="https://a.b/&quot;x" target="_blank">ok</a>'), out);
console.log('ok');
