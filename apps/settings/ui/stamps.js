.pragma library

// When something last happened ("Last synchronized"), in the language's order: a short month
// and day ("Dec 22" in en-US, "22 Dec" in de) and the language's own short time ("7:17 AM",
// "07:17"). Pass Qt.locale()'s ShortFormat date and time patterns.
function pattern(shortDate, shortTime) {
    var d = String(shortDate || ""), m = d.indexOf("M"), day = d.indexOf("d")
    var monthFirst = m !== -1 && day !== -1 && m < day
    return (monthFirst ? "MMM d" : "d MMM") + ", " + String(shortTime || "HH:mm")
}
