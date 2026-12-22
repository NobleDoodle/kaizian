import QtQuick

// Logs each service it is handed: the facade, never the service itself.
Item {
  property var shell: null
  property var service: null
  onServiceChanged: console.log("test-auth overlay: service " + (service ? (service.word || service.secret || "?") : "null"))
  function open(payloadJson) {}
  function close() {}
}
