/// Décide si la touche Tab doit basculer la barre d'outils ou rester à l'application / au champ de texte.
public enum TabKeyPolicy {
    public static let tabKeyCode: UInt16 = 48

    /// `hasModifiers` : ⌘, ⌃, ⌥ ou ⇧ enfoncés (Tab seul uniquement).
    public static func shouldToggleToolbar(keyCode: UInt16, hasModifiers: Bool, isEditingText: Bool) -> Bool {
        keyCode == tabKeyCode && !hasModifiers && !isEditingText
    }
}
