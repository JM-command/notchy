//
//  SessionFocus.swift
//  Notchy
//
//  Clic sur une session : active l'app qui l'héberge (terminal, éditeur, app Claude),
//  sélectionne l'onglet exact par TTY pour Terminal et iTerm2, sinon ouvre le dossier du projet.
//

import AppKit
import SessionCore

enum SessionFocus {
    /// Renvoie true si une app ou un dossier a été ouvert (la notch peut se fermer).
    @MainActor
    @discardableResult
    static func focus(_ session: Session) -> Bool {
        if focusCmux(session) { return true }
        if let pid = session.hookParentPid,
           let host = HostResolver.resolve(pid: pid, table: SystemProcessTable(), appInfo: guiBundle),
           let app = NSRunningApplication(processIdentifier: host.appPid) {
            app.activate()
            if let tty = host.ttyPath, let script = selectTabScript(bundleId: host.bundleId, tty: tty) {
                runAppleScript(script)
            }
            return true
        }
        return openProjectFolder(session.cwd)
    }

    /// cmux : sélectionne l'espace de travail et le panneau exacts via AppleScript.
    /// La CLI de cmux refuse les appels venant d'un process qui n'est pas lancé dans cmux (socket « cmux only »).
    @MainActor
    private static func focusCmux(_ session: Session) -> Bool {
        guard let ws = session.cmuxWorkspaceId, let surface = session.cmuxSurfaceId,
              let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.cmuxterm.app").first
        else { return false }
        app.activate()
        runAppleScript(cmuxFocusScript(workspace: ws, surface: surface))
        return true
    }

    static func cmuxFocusScript(workspace: String, surface: String) -> String {
        let ws = workspace.replacingOccurrences(of: "\"", with: "")
        let sf = surface.replacingOccurrences(of: "\"", with: "")
        return """
        tell application id "com.cmuxterm.app"
          repeat with w in windows
            repeat with t in tabs of w
              if id of t is "\(ws)" then
                select tab t
                try
                  focus (first terminal of t whose id is "\(sf)")
                on error
                  activate window w
                end try
                return
              end if
            end repeat
          end repeat
        end tell
        """
    }

    /// Bundle id si `pid` est une app graphique normale (pas un helper Electron ni un daemon).
    private static func guiBundle(_ pid: Int32) -> String?? {
        guard let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular else { return .none }
        return .some(app.bundleIdentifier)
    }

    private static func openProjectFolder(_ cwd: String?) -> Bool {
        guard let cwd, !cwd.isEmpty, FileManager.default.fileExists(atPath: cwd) else { return false }
        let url = URL(fileURLWithPath: cwd, isDirectory: true)
        if let terminal = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") {
            NSWorkspace.shared.open([url], withApplicationAt: terminal, configuration: NSWorkspace.OpenConfiguration())
        } else {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
        return true
    }

    static func selectTabScript(bundleId: String?, tty: String) -> String? {
        let t = tty.replacingOccurrences(of: "\"", with: "")
        switch bundleId {
        case "com.apple.Terminal":
            return """
            tell application "Terminal"
              repeat with w in windows
                repeat with t in tabs of w
                  if tty of t is "\(t)" then
                    set selected of t to true
                    set index of w to 1
                    return
                  end if
                end repeat
              end repeat
            end tell
            """
        case "com.googlecode.iterm2":
            return """
            tell application "iTerm2"
              repeat with w in windows
                repeat with t in tabs of w
                  repeat with s in sessions of t
                    if tty of s is "\(t)" then
                      select w
                      select t
                      select s
                      return
                    end if
                  end repeat
                end repeat
              end repeat
            end tell
            """
        default:
            return nil
        }
    }

    /// Hors du thread principal : un refus de permission (-1743) ne doit ni bloquer ni planter, l'app reste simplement activée.
    private static func runAppleScript(_ source: String) {
        DispatchQueue.global(qos: .userInitiated).async {
            var error: NSDictionary?
            NSAppleScript(source: source)?.executeAndReturnError(&error)
            if let error { NSLog("Notchy: AppleScript refusé ou en échec : \(error)") }
        }
    }
}
