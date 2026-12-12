/* test_webview_auto.js - non-interactive check of rampart-webview: opens a
   window, exercises bind (including tagged types), eval with a callback,
   init, the load and console events and getContents, then closes itself.
   Needs a desktop session (on Windows, not a service/session-0 shell).
   Exit status 0 when every check passes. */
rampart.globalize(rampart.utils);
var webview = require("rampart-webview");
var results = [], loads = 0, consoleSeen = false;

function ok(name, cond, extra) {
    results.push(sprintf("%-45s %s%s", name, cond ? "ok" : "FAILED", extra ? "  (" + extra + ")" : ""));
}

var w = new webview.WebView({title: "rampart-webview auto test", width: 640, height: 480});

w.init("window.__initRan = 42;");
w.bind("add", function(a, b) { return a + b; });
w.bind("echo", function(v) { return v; });
w.bind("report", function(name, pass, info) { ok(name, pass, info); });
w.on("console", function(level, args) { consoleSeen = true; });
w.on("load", function() {
    if (loads++) return;
    w.eval("window.__initRan", function(v, err) { ok("init script ran before page", v === 42, err && err.message); });
    w.eval("2+3*4", function(v, err) { ok("eval with callback", v === 14, err && err.message); });
    w.eval("throw new Error('boom')", function(v, err) { ok("eval error reported", !!err && /boom/.test(err.message)); });
    w.getContents(function(html, err) {
        ok("getContents", !err && /id="marker"/.test(html), err ? err.message : html.length + " bytes");
    });
});
w.bind("done", function() {
    ok("console event", consoleSeen);
    w.terminate();
});

w.setHtml(
    '<html><body><p id="marker">hello</p><p id="astral">\ud83d\ude00</p><script>' +
    'console.log("from page");' +
    '(async function(){' +
    '  var r = await window.add(2, 40); window.report("bind returns value", r === 42, String(r));' +
    '  var d = new Date(1700000000000);' +
    '  var e = await window.echo({d: d, n: NaN, i: -Infinity, u: undefined, s: "\\u00e9\\u4e2d"});' +
    '  window.report("bind round-trips Date", e.d instanceof Date && e.d.getTime() === d.getTime());' +
    '  window.report("bind round-trips NaN/-Inf", e.n !== e.n && e.i === -Infinity);' +
    '  window.report("bind round-trips unicode", e.s === "\\u00e9\\u4e2d");' +
    /* the "\ud83d\ude00" in the html above is CESU-8 inside duktape; the page must get U+1F600 */
    '  window.report("html keeps a JS-made astral char", document.getElementById("astral").textContent.codePointAt(0) === 0x1f600);' +
    '  setTimeout(function(){ window.done(); }, 500);' +
    '})();' +
    '</script></body></html>');

w.run();
w.destroy();
results.forEach(function(r) { printf("%s\n", r); });
var failed = results.filter(function(r) { return / FAILED/.test(r); }).length;
printf("%d checks, %d failed\n", results.length, failed);
process.exit(failed || results.length < 9 ? 1 : 0);
