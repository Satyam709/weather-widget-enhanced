// Loads a QML JavaScript resource (".pragma library" / ".import" headers) into
// a Node vm context so its functions can be unit tested without Qt.
"use strict"
const fs = require("node:fs")
const path = require("node:path")
const vm = require("node:vm")

const CODE_DIR = path.resolve(__dirname, "../../weather.widget.plus/contents/code")

function stripQmlHeaders(src) {
    return src.split(/\r?\n/).map(function (line) {
        return /^\s*\.(pragma|import)\b/.test(line) ? "" : line
    }).join("\n")
}

// i18n stub mimicking KI18n's %1..%n substitution.
function i18n(fmt) {
    const args = Array.prototype.slice.call(arguments, 1)
    return String(fmt).replace(/%(\d+)/g, function (m, n) {
        const v = args[Number(n) - 1]
        return v === undefined ? m : String(v)
    })
}

/**
 * @param {string} file       file name inside contents/code
 * @param {object} [globals]  extra globals (e.g. imported modules under their alias)
 */
function loadQmlJs(file, globals) {
    const full = path.isAbsolute(file) ? file : path.join(CODE_DIR, file)
    let src = stripQmlHeaders(fs.readFileSync(full, "utf8"))
    // Top-level const/let are not exposed on the context object; make them vars.
    src = src.replace(/^(const|let)\s+/gm, "var ")
    const ctx = Object.assign({
        console: console,
        i18n: i18n,
        i18nc: function (ctxt, fmt) { return i18n.apply(null, Array.prototype.slice.call(arguments, 1)) },
        Qt: {
            md5: function (s) { return require("node:crypto").createHash("md5").update(String(s)).digest("hex") },
            resolvedUrl: function (u) { return u },
        },
        dbgprint: function () {},
        dbgprint2: function () {},
    }, globals || {})
    vm.createContext(ctx)
    vm.runInContext(src, ctx, { filename: full })
    return ctx
}

function fixture(name) {
    return JSON.parse(fs.readFileSync(path.resolve(__dirname, "../fixtures", name), "utf8"))
}

function fixtureText(name) {
    return fs.readFileSync(path.resolve(__dirname, "../fixtures", name), "utf8")
}

module.exports = { loadQmlJs, fixture, fixtureText, CODE_DIR }
