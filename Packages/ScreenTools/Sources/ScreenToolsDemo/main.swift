import AppKit
import ScreenTools
import ScreenToolsCore

// Démo : lance les raccourcis globaux et, au choix, un outil d'emblée.
// Usage : screen-tools-demo [--spotlight|--zoom|--draw] [--selfcheck] [--quit-after SECONDES]

let args = CommandLine.arguments

@MainActor func run() {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)

    let controller = ScreenToolsController()
    controller.onError = { fputs("erreur: \($0)\n", stderr) }
    controller.onActiveToolChange = { print("outil actif: \($0?.rawValue ?? "aucun")") }

    let results = controller.installHotkeys()
    for action in ScreenToolAction.allCases {
        let sc = controller.settings.hotkeys.bindings[action]?.displayString ?? "-"
        print("\(action.rawValue): \(sc) \(results[action] == true ? "enregistré" : "REFUSÉ")")
    }
    print("Dessin : Échap quitte, Cmd+Z annule, Cmd+Maj+Z rétablit, c ou Suppr efface, p/h/a/r outil, 1-6 couleur, [ ] épaisseur.")

    if args.contains("--spotlight") { controller.activate(.spotlight) }
    if args.contains("--zoom") { controller.activate(.zoom) }
    if args.contains("--draw") { controller.activate(.draw) }

    func schedule(_ seconds: Double, _ block: @escaping @MainActor () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { MainActor.assumeIsolated { block() } }
    }

    if args.contains("--sample") { controller.drawSampleStrokes() }

    if args.contains("--selfcheck") {
        controller.activate(.spotlight)
        print(controller.describe())
        schedule(0.5) { controller.activate(.draw); print(controller.describe()) }
        schedule(1.0) { controller.activate(.zoom); print(controller.describe()) }
        schedule(2.0) { controller.deactivate(); print(controller.describe()); NSApp.terminate(nil) }
    }

    if let i = args.firstIndex(of: "--quit-after"), i + 1 < args.count, let s = Double(args[i + 1]) {
        schedule(s) { NSApp.terminate(nil) }
    }


    app.run()
}

MainActor.assumeIsolated { run() }
