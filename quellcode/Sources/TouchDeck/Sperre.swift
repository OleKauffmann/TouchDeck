/// Solange bearbeitet wird, verlässt kein Steuerbefehl das Programm.
/// Jede Funktion, die ein Gerät oder ein anderes Programm verstellt, fragt hier nach.
@MainActor
enum Sperre {
    static var aktiv = false
}
