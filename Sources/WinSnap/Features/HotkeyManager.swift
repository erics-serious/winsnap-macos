import Carbon.HIToolbox
import Foundation

/// System-wide keyboard shortcuts.
///
/// Uses the Carbon `RegisterEventHotKey` API: it is still the official way to
/// register global hotkeys, costs nothing while idle (the system dispatches the
/// event to us) and — unlike a keyboard event tap — needs no extra permission.
final class HotkeyManager {

    private var hotKeyRefs: [EventHotKeyRef] = []
    private var actions: [UInt32: () -> Void] = [:]
    private var eventHandler: EventHandlerRef?
    private var nextID: UInt32 = 1

    /// Four-character code identifying our hotkeys ('WSnp').
    private static let signature: OSType = 0x5753_6E70

    /// Registers `keyCode` + `modifiers` (Carbon flags such as `controlKey | optionKey`).
    func register(keyCode: Int, modifiers: Int, action: @escaping () -> Void) {
        installHandlerIfNeeded()

        let id = nextID
        nextID += 1
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            UInt32(keyCode),
            UInt32(modifiers),
            EventHotKeyID(signature: Self.signature, id: id),
            GetApplicationEventTarget(),
            0,
            &ref
        )
        guard status == noErr, let ref else {
            // Usually means another app already owns this shortcut.
            NSLog("WinSnap: could not register hotkey \(keyCode) (error \(status))")
            return
        }
        hotKeyRefs.append(ref)
        actions[id] = action
    }

    func unregisterAll() {
        hotKeyRefs.forEach { UnregisterEventHotKey($0) }
        hotKeyRefs.removeAll()
        actions.removeAll()
    }

    fileprivate func perform(id: UInt32) {
        actions[id]?()
    }

    /// Installs (once) the Carbon callback that receives every hotkey press.
    private func installHandlerIfNeeded() {
        guard eventHandler == nil else { return }
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))

        // The callback is a C function pointer and cannot capture context, so
        // `self` travels through the `userData` pointer. The manager lives as long
        // as the app, so an unretained reference is safe.
        let userData = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData -> OSStatus in
            guard let event, let userData else { return OSStatus(eventNotHandledErr) }
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            guard status == noErr else { return status }
            Unmanaged<HotkeyManager>.fromOpaque(userData).takeUnretainedValue().perform(id: hotKeyID.id)
            return noErr
        }, 1, &eventType, userData, &eventHandler)
    }
}
