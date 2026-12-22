.pragma library

// Number helpers shared by the shell and plugins: import qs.Commons, then
// Numbers.format, Numbers.clamp, Numbers.formatBytes.

// A number written with a language's decimal separator and digits from the
// registry, ungrouped: format(13.14, 1, ",", "0") is "13,1". Without
// decimals the value is written as it is. default/i18n/plural.jq's
// localize_number does the same for kaizian-i18n.
function format(value, decimals, decimal, zeroDigit) {
  var number = Number(value)
  if (!isFinite(number)) return String(value)
  var text = decimals === undefined ? String(number) : number.toFixed(decimals)
  if (decimal && decimal !== ".") text = text.replace(".", decimal)
  if (zeroDigit && zeroDigit !== "0") {
    var zero = zeroDigit.charCodeAt(0)
    text = text.replace(/[0-9]/g, function(digit) { return String.fromCharCode(zero + digit.charCodeAt(0) - 48) })
  }
  return text
}

// A number kept between min and max; anything that isn't a number is min.
function clamp(value, min, max) {
  var n = Number(value)
  if (!isFinite(n)) return min
  return Math.max(min, Math.min(max, n))
}

// A size in bytes as people read one: decimal units (1 KB is 1000 B), one
// decimal under 100 and none from 100 on ("255 GB", not "255.23 GB"). The
// number is written by formatNumber(value, decimals) when given, such as
// I18n.formatNumber, for the language's separator and digits.
function formatBytes(bytes, formatNumber) {
  var write = typeof formatNumber === "function" ? formatNumber
    : function(value, decimals) { return Number(value).toFixed(decimals || 0) }
  var n = Number(bytes)
  if (!isFinite(n) || n < 0) n = 0
  var units = ["B", "KB", "MB", "GB", "TB", "PB"]
  var unit = 0
  while (n >= 1000 && unit < units.length - 1) {
    n = n / 1000
    unit++
  }
  if (unit === 0) return write(Math.round(n), 0) + " B"
  // Written from the rounded number, so "1.0" reads 1.
  var rounded = Number(n.toFixed(n < 100 ? 1 : 0))
  return write(rounded, rounded % 1 === 0 ? 0 : 1) + " " + units[unit]
}
