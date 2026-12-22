// The designs' day-first date patterns follow a month-first language (en-US) and stay as
// written in a day-first one.
import { test } from "node:test"
import assert from "node:assert/strict"
import { loadQmlJs } from "../../../tests/lib/qml-js.mjs"

const D = loadQmlJs(new URL("../DateOrder.js", import.meta.url))

test("month first comes from the short date format", () => {
    assert.equal(D.monthFirst("M/d/yy"), true)       // en-US
    assert.equal(D.monthFirst("yyyy/MM/dd"), true)   // ja
    assert.equal(D.monthFirst("dd/MM/yyyy"), false)  // en-GB
    assert.equal(D.monthFirst("dd.MM.yy"), false)    // de
    assert.equal(D.monthFirst(""), false)
})

test("a month-first language turns the designs' patterns around", () => {
    const cases = {
        "ddd d MMM": "ddd, MMM d",
        "dddd d MMMM": "dddd, MMMM d",
        "dddd, d MMMM": "dddd, MMMM d",
        "dddd, d MMMM yyyy": "dddd, MMMM d, yyyy",
        "dddd d MMMM yyyy": "dddd, MMMM d, yyyy",
        "d MMMM yyyy": "MMMM d, yyyy",
        "dddd  ·  d MMMM": "dddd  ·  MMMM d",
        "ddd d MMM HH:mm": "ddd, MMM d HH:mm",
        "dddd d MMMM  ·  HH:mm": "dddd, MMMM d  ·  HH:mm",
    }
    for (const [given, want] of Object.entries(cases)) assert.equal(D.localize(given, true), want, given)
})

test("patterns with no day before a month stay as written", () => {
    for (const p of ["dddd", "ddd", "MMMM", "MMMM yyyy", "HH:mm", "AP"]) assert.equal(D.localize(p, true), p)
})

test("a day-first language keeps every pattern", () => {
    for (const p of ["ddd d MMM", "dddd, d MMMM yyyy"]) assert.equal(D.localize(p, false), p)
})
