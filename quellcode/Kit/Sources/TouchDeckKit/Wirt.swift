/// Solange bearbeitet wird, verlässt kein Steuerbefehl das Programm.
/// Jede Funktion, die ein Gerät oder ein anderes Programm verstellt, fragt hier nach.
@MainActor
public enum Sperre {
    public static var aktiv = false
}

/// Was die App einem Plugin anbietet.
@MainActor
public enum Wirt {
    public static var freigabenZeigen: () -> Void = {}
}
