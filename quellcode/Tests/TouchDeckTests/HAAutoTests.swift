import Foundation
import Testing
@testable import HomeAssistantPlugin

private func verzeichnis() -> HAVerzeichnis {
    var v = HAVerzeichnis()
    v.lesen(HAVerzeichnis.befehle[2], [["id": "auto", "name": "XC40"]])
    let eintraege = [("sensor.xc40_battery", "battery_charge_level"), ("sensor.xc40_range", "distance_to_empty_battery"),
                     ("sensor.xc40_charging", "charging_status"), ("sensor.xc40_time", "estimated_charging_time"),
                     ("lock.xc40_lock", "lock"), ("binary_sensor.xc40_tail", "tailgate"),
                     ("binary_sensor.xc40_tire", "tire_front_left"), ("button.xc40_start", "climatization_start")]
    v.lesen(HAVerzeichnis.befehle[3], ["entities": eintraege.map { ["ei": $0.0, "tk": $0.1, "pl": "volvo", "di": "auto"] }])
    return v
}

@Test func autoAusDenVolvoWerten() throws {
    let zustaende: [String: HAZustand] = [
        "sensor.xc40_battery": HAZustand(wert: "64"), "sensor.xc40_range": HAZustand(wert: "231", einheit: "km"),
        "sensor.xc40_charging": HAZustand(wert: "charging"), "sensor.xc40_time": HAZustand(wert: "80", einheit: "min"),
        "lock.xc40_lock": HAZustand(wert: "unlocked"), "binary_sensor.xc40_tail": HAZustand(wert: "on"),
        "binary_sensor.xc40_tire": HAZustand(wert: "off"),
    ]
    let a = try #require(HAAuto(geraet: "", verzeichnis(), zustaende))
    #expect(a.name == "XC40" && a.ladung == 64 && a.reichweite?.text == "231 km")
    #expect(a.ladeText == "lädt · noch 1 Std 20 Min")
    #expect(a.verriegelt == false && a.schloss == "lock.xc40_lock" && a.klimaAn == "button.xc40_start" && a.klimaAus == nil)
    #expect(a.offen == ["Heckklappe"] && a.warnungen.isEmpty && a.tankReichweite == nil)
}

@Test func ohneVolvoKeinAuto() {
    #expect(HAAuto(geraet: "", HAVerzeichnis(), [:]) == nil)
}
