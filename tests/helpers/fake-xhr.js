"use strict"
// Minimal XMLHttpRequest stand-in for the QML JS code under test.
// Route handlers decide each response: (method, url, body) => {status, body}
// or {timeout: true} / {error: true}. Requests to "./db/*.csv" are served
// from the widget's bundled databases unless a route matches first.
const fs = require("node:fs")
const path = require("node:path")
const { CODE_DIR } = require("./load-qml-js")

function makeFakeXhr(routes, log) {
    log = log || []
    function FakeXHR() {
        this.readyState = 0
        this.status = 0
        this.responseText = ""
        this.headers = {}
        this.timeout = 0
        this.aborted = false
    }
    FakeXHR.DONE = 4
    FakeXHR.prototype.open = function (method, url) {
        this.method = method
        this.url = String(url)
        this.readyState = 1
    }
    FakeXHR.prototype.setRequestHeader = function (k, v) { this.headers[k] = v }
    FakeXHR.prototype.abort = function () {
        this.aborted = true
        this.readyState = 4
        this.status = 0
        if (this.onreadystatechange) this.onreadystatechange()
    }
    FakeXHR.prototype.send = function (body) {
        const self = this
        log.push({ method: self.method, url: self.url, body: body, headers: self.headers })
        let res = null
        for (const r of routes || []) {
            if (r.match.test(self.url)) {
                res = r.respond(self.method, self.url, body)
                break
            }
        }
        if (!res) {
            const m = self.url.match(/(?:^|\/)db\/([A-Z]{2})\.csv$/)
            if (m) {
                const f = path.join(CODE_DIR, "db", m[1] + ".csv")
                res = fs.existsSync(f) ? { status: 200, body: fs.readFileSync(f, "utf8") } : { status: 404, body: "" }
            } else {
                res = { status: 404, body: "" }
            }
        }
        // Deliver asynchronously, like the real thing.
        setImmediate(function () {
            if (self.aborted) return
            if (res.timeout) {
                if (self.ontimeout) self.ontimeout()
                return
            }
            if (res.error) {
                if (self.onerror) self.onerror()
                return
            }
            self.status = res.status
            self.responseText = res.body
            self.readyState = 4
            if (self.onreadystatechange) self.onreadystatechange()
            if (self.onload) self.onload()
        })
    }
    return FakeXHR
}

module.exports = { makeFakeXhr }
