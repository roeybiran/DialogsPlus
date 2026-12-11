import AppKit

let app = NSApplication.shared

// Skip app startup when hosted by unit tests: faster tests, no side effects.
if NSClassFromString("XCTestCase") == nil {
  let appDelegate = AppDelegate()
  app.delegate = appDelegate
}

app.run()
