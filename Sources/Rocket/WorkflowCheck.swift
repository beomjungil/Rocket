#if DEBUG
  import AppKit
  extension Controller {
    // Background visual check. The disposable layout is never saved.
    func runSmokeTest() {
      b.layout = b.library.scan()
      let sample = Array(b.library.catalog.keys.sorted().prefix(34))
      guard let screen = NSScreen.main, b.layout.pages.count > 1, sample.count == 34 else {
        NSApp.terminate(nil)
        return
      }
      let folder = Tile(group: "Test folder", items: sample)
      b.layout.pages[1][0] = folder
      resize(screen)
      b.page = 1
      b.entrance.spread = 0
      panel.level = NSWindow.Level(rawValue: -10)
      panel.ignoresMouseEvents = true
      panel.alphaValue = 1
      panel.orderBack(nil)
      let events: [(Double, () -> Void)] = [
        (0.25, { self.b.organize(true) }),
        (
          0.65,
          {
            print("editing", self.b.organizing, self.b.page)
            self.b.organize(false)
          }
        ),
        (0.9, { self.b.configure() }),
        (1.5, { self.b.configure() }),
        (1.9, { self.b.pending = Tile(CommandLine.arguments.last!, "Rocket Fixture") }),
        (2.55, { self.b.back() }),
        (
          3.0,
          {
            print("returned", self.b.page)
            self.b.open(folder)
          }
        ),
        (3.6, { self.b.go(3) }),
        (
          4.25,
          {
            print("folder", self.b.page, self.b.sub)
            self.b.back()
          }
        ),
        (
          5.05,
          {
            print("done", self.b.page, self.b.sub, self.b.group as Any)
            NSApp.terminate(nil)
          }
        ),
      ]
      print("window", panel.windowNumber)
      for (time, action) in events {
        DispatchQueue.main.asyncAfter(deadline: .now() + time, execute: { action() })
      }
    }
  }
#endif
