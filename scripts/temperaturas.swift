// limpiador-mac · lector de temperaturas (solo lee; sin administrador).
// Lee los sensores de temperatura que macOS publica por HID (chip, SSD, batería) en Macs con Apple Silicon.
// Imprime "nombre_del_sensor<TAB>grados" por línea. comun.sh lo compila una vez con swiftc si están
// las Command Line Tools; si no están, la skill sigue sin temperaturas de sensores.
import Foundation
import IOKit

@_silgen_name("IOHIDEventSystemClientCreate") func IOHIDEventSystemClientCreate(_ a: CFAllocator?) -> Unmanaged<AnyObject>?
@_silgen_name("IOHIDEventSystemClientSetMatching") func IOHIDEventSystemClientSetMatching(_ c: AnyObject, _ m: CFDictionary) -> Int32
@_silgen_name("IOHIDEventSystemClientCopyServices") func IOHIDEventSystemClientCopyServices(_ c: AnyObject) -> Unmanaged<CFArray>?
@_silgen_name("IOHIDServiceClientCopyProperty") func IOHIDServiceClientCopyProperty(_ s: AnyObject, _ k: CFString) -> Unmanaged<AnyObject>?
@_silgen_name("IOHIDServiceClientCopyEvent") func IOHIDServiceClientCopyEvent(_ s: AnyObject, _ t: Int64, _ o: Int32, _ ts: Int64) -> Unmanaged<AnyObject>?
@_silgen_name("IOHIDEventGetFloatValue") func IOHIDEventGetFloatValue(_ e: AnyObject, _ f: Int32) -> Double

let kTemperatura: Int64 = 15
guard let cliente = IOHIDEventSystemClientCreate(kCFAllocatorDefault)?.takeRetainedValue() else { exit(1) }
_ = IOHIDEventSystemClientSetMatching(cliente, ["PrimaryUsagePage": 0xff00, "PrimaryUsage": 5] as CFDictionary)
guard let servicios = IOHIDEventSystemClientCopyServices(cliente)?.takeRetainedValue() as? [AnyObject] else { exit(2) }
for s in servicios {
    let nombre = (IOHIDServiceClientCopyProperty(s, "Product" as CFString)?.takeRetainedValue() as? String) ?? "desconocido"
    guard let ev = IOHIDServiceClientCopyEvent(s, kTemperatura, 0, 0)?.takeRetainedValue() else { continue }
    let grados = IOHIDEventGetFloatValue(ev, Int32(kTemperatura << 16))
    if grados > 0 && grados < 130 { print("\(nombre)\t\(String(format: "%.1f", grados))") }
}
