.pragma library

// The designs write their dates day first ("ddd d MMM", "dddd d MMMM yyyy"). In a language
// that writes the month first (its short date format has M before d, as en-US's "M/d/yy"),
// those patterns are turned around: "Tue, Dec 22", "Tuesday, December 22, 2026".

function monthFirst(shortFormat) {
    var s = String(shortFormat || "")
    var m = s.indexOf("M"), d = s.indexOf("d")
    return m !== -1 && d !== -1 && m < d
}

function localize(pattern, isMonthFirst) {
    var s = String(pattern)
    if (!isMonthFirst) return s
    // A day of the month before a month name: the month goes first, and a year after them
    // takes a comma. "dd"/"d" only where they aren't part of "ddd"/"dddd".
    s = s.replace(/(^|[^d])(dd?) (MMMM|MMM)( yyyy)?/g, function(all, before, day, month, year) {
        return before + month + " " + day + (year ? ", yyyy" : "")
    })
    // A weekday name right before the month it now leads into takes a comma.
    s = s.replace(/(dddd|ddd) +(MMMM|MMM)/g, "$1, $2")
    return s
}
