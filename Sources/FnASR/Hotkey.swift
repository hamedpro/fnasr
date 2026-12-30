import ApplicationServices
import Foundation

final class Hotkey {
  var onDown: (() -> Void)?
  var onUp: (() -> Void)?
  private var tap: CFMachPort?
  private var source: CFRunLoopSource?
  private var held = false

  func start() -> Bool {
    stop()
    let mask = CGEventMask(1 << CGEventType.flagsChanged.rawValue)
    let info = Unmanaged.passUnretained(self).toOpaque()
    guard let tap = CGEvent.tapCreate(
      tap: .cgSessionEventTap,
      place: .headInsertEventTap,
      options: .defaultTap,
      eventsOfInterest: mask,
      callback: { _, type, event, info in
        guard let info else { return Unmanaged.passUnretained(event) }
        let hotkey = Unmanaged<Hotkey>.fromOpaque(info).takeUnretainedValue()
        return hotkey.handle(type: type, event: event)
      },
      userInfo: info
    ) else { return false }
    self.tap = tap
    source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
    CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    CGEvent.tapEnable(tap: tap, enable: true)
    return true
  }

  func stop() {
    if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
    if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
    tap = nil
    source = nil
    held = false
  }

  private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
      if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
      return Unmanaged.passUnretained(event)
    }
    let key = event.getIntegerValueField(.keyboardEventKeycode)
    guard key == 63 else { return Unmanaged.passUnretained(event) }
    let down = event.flags.contains(.maskSecondaryFn)
    if down && !held {
      held = true
      DispatchQueue.main.async { self.onDown?() }
    } else if !down && held {
      held = false
      DispatchQueue.main.async { self.onUp?() }
    }
    return nil
  }
}
