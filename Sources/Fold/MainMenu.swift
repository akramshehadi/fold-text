import AppKit

enum MainMenu {
  static func build(recent: NSMenu, services: NSMenu) -> NSMenu {
    let main = NSMenu()
    main.addItem(submenuItem(appMenu(services: services)))
    main.addItem(submenuItem(fileMenu(recent: recent)))
    main.addItem(submenuItem(editMenu()))
    main.addItem(submenuItem(viewMenu()))
    let window = windowMenu()
    main.addItem(submenuItem(window))
    let help = helpMenu()
    main.addItem(submenuItem(help))
    NSApp.windowsMenu = window
    NSApp.helpMenu = help
    NSApp.servicesMenu = services
    return main
  }

  private static func submenuItem(_ menu: NSMenu) -> NSMenuItem {
    let item = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
    item.submenu = menu
    return item
  }

  private static func item(_ title: String, _ action: Selector?, _ key: String = "", _ modifiers: NSEvent.ModifierFlags = [.command]) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
    if !key.isEmpty { item.keyEquivalentModifierMask = modifiers }
    return item
  }

  private static func appMenu(services: NSMenu) -> NSMenu {
    let menu = NSMenu(title: "Fold")
    menu.addItem(item("About Fold", #selector(AppDelegate.showAbout(_:))))
    menu.addItem(.separator())
    menu.addItem(item("Settings\u{2026}", #selector(AppDelegate.showSettings(_:)), ","))
    menu.addItem(.separator())
    let servicesItem = NSMenuItem(title: "Services", action: nil, keyEquivalent: "")
    servicesItem.submenu = services
    menu.addItem(servicesItem)
    menu.addItem(.separator())
    menu.addItem(item("Hide Fold", #selector(NSApplication.hide(_:)), "h"))
    menu.addItem(item("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]))
    menu.addItem(item("Show All", #selector(NSApplication.unhideAllApplications(_:))))
    menu.addItem(.separator())
    menu.addItem(item("Quit Fold", #selector(NSApplication.terminate(_:)), "q"))
    return menu
  }

  private static func fileMenu(recent: NSMenu) -> NSMenu {
    let menu = NSMenu(title: "File")
    menu.addItem(item("New Window", #selector(AppDelegate.newWindow(_:)), "n"))
    menu.addItem(item("Open\u{2026}", #selector(AppDelegate.openDocument(_:)), "o"))
    menu.addItem(item("Open Location\u{2026}", #selector(AppDelegate.openLocation(_:)), "l"))
    let recentItem = NSMenuItem(title: "Open Recent", action: nil, keyEquivalent: "")
    recentItem.submenu = recent
    menu.addItem(recentItem)
    menu.addItem(.separator())
    menu.addItem(item("Welcome to Fold", #selector(AppDelegate.openWelcome(_:))))
    menu.addItem(.separator())
    menu.addItem(item("Export Visible Text\u{2026}", #selector(ReaderWindowController.exportVisibleText(_:)), "e", [.command, .shift]))
    menu.addItem(.separator())
    menu.addItem(item("Close", #selector(NSWindow.performClose(_:)), "w"))
    return menu
  }

  private static func editMenu() -> NSMenu {
    let menu = NSMenu(title: "Edit")
    menu.addItem(item("Undo", #selector(ReaderWindowController.undo(_:)), "z"))
    menu.addItem(item("Redo", #selector(ReaderWindowController.redo(_:)), "z", [.command, .shift]))
    menu.addItem(.separator())
    menu.addItem(item("Copy", #selector(ReaderWindowController.copy(_:)), "c"))
    menu.addItem(item("Copy Everything", #selector(ReaderWindowController.copyEverything(_:)), "c", [.command, .shift]))
    menu.addItem(item("Paste", #selector(ReaderWindowController.paste(_:)), "v"))
    return menu
  }

  private static func viewMenu() -> NSMenu {
    let menu = NSMenu(title: "View")
    menu.addItem(item("Unfold a Step", #selector(ReaderWindowController.unfoldStep(_:)), "]"))
    menu.addItem(item("Fold a Step", #selector(ReaderWindowController.foldStep(_:)), "["))
    menu.addItem(.separator())
    menu.addItem(item("One Sentence", #selector(ReaderWindowController.showOneSentence(_:)), "1"))
    menu.addItem(item("The Gist", #selector(ReaderWindowController.showGist(_:)), "2"))
    menu.addItem(item("Everything", #selector(ReaderWindowController.showEverything(_:)), "3"))
    menu.addItem(.separator())
    menu.addItem(item("Next Page", #selector(ReaderWindowController.nextPage(_:))))
    menu.addItem(item("Previous Page", #selector(ReaderWindowController.previousPage(_:))))
    menu.addItem(.separator())
    menu.addItem(item("Fold Everything Back", #selector(ReaderWindowController.refoldEverything(_:)), "[", [.command, .option]))
    menu.addItem(.separator())
    menu.addItem(item("Bigger Text", #selector(AppDelegate.biggerText(_:)), "+"))
    menu.addItem(item("Smaller Text", #selector(AppDelegate.smallerText(_:)), "-"))
    menu.addItem(item("Actual Size", #selector(AppDelegate.actualSize(_:)), "0"))
    menu.addItem(.separator())
    menu.addItem(item("Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control]))
    return menu
  }

  private static func windowMenu() -> NSMenu {
    let menu = NSMenu(title: "Window")
    menu.addItem(item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"))
    menu.addItem(item("Zoom", #selector(NSWindow.performZoom(_:))))
    menu.addItem(.separator())
    menu.addItem(item("Bring All to Front", #selector(NSApplication.arrangeInFront(_:))))
    return menu
  }

  private static func helpMenu() -> NSMenu {
    let menu = NSMenu(title: "Help")
    menu.addItem(item("Fold Help", #selector(AppDelegate.openWelcome(_:)), "?"))
    return menu
  }
}
