// "Last synchronized" and the like follow the language's order and clock.
import { test } from "node:test"
import assert from "node:assert/strict"
import { loadQmlJs } from "./lib/qml-js.mjs"

const S = loadQmlJs(new URL("../apps/settings/ui/stamps.js", import.meta.url))

test("month first and a 12-hour clock in en-US", () => assert.equal(S.pattern("M/d/yy", "h:mm AP"), "MMM d, h:mm AP"))
test("day first and a 24-hour clock in en-GB", () => assert.equal(S.pattern("dd/MM/yyyy", "HH:mm"), "d MMM, HH:mm"))
test("day first in de", () => assert.equal(S.pattern("dd.MM.yy", "HH:mm"), "d MMM, HH:mm"))
test("no formats at all still give a usable pattern", () => assert.equal(S.pattern("", ""), "d MMM, HH:mm"))
