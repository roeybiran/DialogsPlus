import ApplicationServices
import Testing
@testable import DialogsPlus

@MainActor
struct DialogClassifierTests {
  @Test
  func `classifies native open-panel identifier`() {
    let snapshot = AXElementSnapshot(
      role: kAXWindowRole,
      subrole: kAXDialogSubrole,
      identifier: "open-panel",
      title: "Open",
      buttonTitles: [],
      hasFileListControl: false,
    )
    #expect(DialogClassifier.classify(snapshot) == .open)
  }

  @Test
  func `classifies native save-panel identifier`() {
    let snapshot = AXElementSnapshot(
      role: kAXSheetRole,
      subrole: nil,
      identifier: "save-panel",
      title: "Save",
      buttonTitles: [],
      hasFileListControl: false,
    )
    #expect(DialogClassifier.classify(snapshot) == .save)
  }

  @Test
  func `classifies sheet without identifier using file list and buttons`() {
    let snapshot = AXElementSnapshot(
      role: kAXSheetRole,
      subrole: nil,
      identifier: nil,
      title: nil,
      buttonTitles: ["Cancel", "Export"],
      hasFileListControl: true,
    )
    #expect(DialogClassifier.classify(snapshot) == .save)
  }

  @Test
  func `ignores regular application window`() {
    let snapshot = AXElementSnapshot(
      role: kAXWindowRole,
      subrole: kAXStandardWindowSubrole,
      identifier: "main-window",
      title: "DialogsPlus",
      buttonTitles: ["Save", "Cancel"],
      hasFileListControl: false,
    )
    #expect(DialogClassifier.classify(snapshot) == nil)
  }

  @Test
  func `ignores alert sheet without file list`() {
    let snapshot = AXElementSnapshot(
      role: kAXSheetRole,
      subrole: kAXDialogSubrole,
      identifier: nil,
      title: "Do you want to save?",
      buttonTitles: ["Save", "Cancel", "Don't Save"],
      hasFileListControl: false,
    )
    #expect(DialogClassifier.classify(snapshot) == nil)
  }
}
