import QtQuick

// Does not parse, on purpose: tests/shell-load.sh must report it.
Item {
  property string broken "no colon"
}
