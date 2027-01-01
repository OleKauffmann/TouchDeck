import SwiftUI
// Aussehen, Listen und Mausrad liegen in TouchDeckKit, damit Plugins sie mitbenutzen.
@_exported import TouchDeckKit

extension EnvironmentValues {
    @Entry var fluggrenzen = Fluggrenzen()
    @Entry var wettertage = 7
    @Entry var drohnenwetter = true
    @Entry var moduleAus: Set<Modul> = []
}
