import AppKit
import Carbon.HIToolbox
import ScreenToolsCore

/// Raccourcis globaux via Carbon RegisterEventHotKey (aucune permission requise).
@MainActor
final class Hotkeys {
    private struct Entry { let numericID: UInt32; var ref: EventHotKeyRef? }
    private var handlers: [UInt32: () -> Void] = [:]
    private var entries: [String: Entry] = [:]
    private var nextID: UInt32 = 1
    private var handlerRef: EventHandlerRef?

    init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            // Ne consomme que nos propres raccourcis : l'app peut en enregistrer d'autres (KeyboardShortcuts).
            guard let userData, hk.signature == OSType(0x53544C53) else { return OSStatus(eventNotHandledErr) }
            let me = Unmanaged<Hotkeys>.fromOpaque(userData).takeUnretainedValue()
            let handled = MainActor.assumeIsolated { () -> Bool in
                guard let handler = me.handlers[hk.id] else { return false }
                handler()
                return true
            }
            return handled ? noErr : OSStatus(eventNotHandledErr)
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handlerRef)
    }

    /// Enregistre (ou remplace) le raccourci `id`. Retourne false si le système refuse (déjà pris).
    @discardableResult
    func set(_ id: String, _ shortcut: Shortcut, action: @escaping () -> Void) -> Bool {
        remove(id)
        let numeric = nextID; nextID += 1
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers,
                                         EventHotKeyID(signature: OSType(0x53544C53), id: numeric),
                                         GetApplicationEventTarget(), 0, &ref)
        guard status == noErr else { return false }
        handlers[numeric] = action
        entries[id] = Entry(numericID: numeric, ref: ref)
        return true
    }

    func remove(_ id: String) {
        guard let e = entries.removeValue(forKey: id) else { return }
        if let ref = e.ref { UnregisterEventHotKey(ref) }
        handlers[e.numericID] = nil
    }

    func removeAll() { Array(entries.keys).forEach(remove) }
}
