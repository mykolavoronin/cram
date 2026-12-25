// Packages/CraCore (models and decisions with no AppKit or Chromium, tested by
// scripts/test.sh) is visible in every Cra file, as if its types lived here.
@_exported import CraCore

/// A tab's contents (CraCore), also in files that import SwiftUI, which has a TabContent of its own.
typealias TabContent = CraCore.TabContent
