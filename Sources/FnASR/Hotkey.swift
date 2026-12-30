import ApplicationServices
import Foundation

final class Hotkey {
  var onDown: (() -> Void)?
  var onUp: (() -> Void)?
  var onCancel: (() -> Void)?

  private var tap: CFMachPort?
  private var source: CFRunLoopSource?
  private var held = false
  private var dictating = false
  private var cancelled = false
  private var debounceToken = 0
  private let debounceDelay: TimeInterval = 0.1

  func start() -> Bool {
    stop()
    guard AXIsProcessTrustedWithOptions(nil) else { return false }
    let mask = CGEventMask(1 << CGEventType.flagsChanged.rawValue) | CGEventMask(1 << CGEventType.keyDown.rawValue)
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
    dictating = false
    cancelled = false
    debounceToken += 1
  }

  private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
      if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
      return Unmanaged.passUnretained(event)
    }

    let key = event.getIntegerValueField(.keyboardEventKeycode)

    if type == .flagsChanged {
      if key == 63 {
        let down = event.flags.contains(.maskSecondaryFn)
        if down && !held {
          held = true
          cancelled = false
          dictating = false
          debounceToken += 1
          let token = debounceToken
          DispatchQueue.main.asyncAfter(deadline: .now() + debounceDelay) { [weak self] in
            guard let self, self.held, !self.cancelled, !self.dictating,
                  self.debounceToken == token else { return }
            self.dictating = true
            Log.hotkey.debug("Fn held")
            self.onDown?()
          }
        } else if !down && held {
          held = false
          debounceToken += 1
          if dictating {
            dictating = false
            Log.hotkey.debug("Fn released")
            onUp?()
          } else {
            cancelled = false
          }
        }
        return Unmanaged.passUnretained(event)
      }
      if held {
        chord()
      }
      return Unmanaged.passUnretained(event)
    }

    if type == .keyDown, held {
      if key == 53, dictating {
        debounceToken += 1
        cancelled = true
        dictating = false
        Log.hotkey.debug("Cancelled with Escape")
        onCancel?()
        return nil
      }
      chord()
    }
    return Unmanaged.passUnretained(event)
  }

  private func chord() {
    debounceToken += 1
    cancelled = true
    if dictating {
      dictating = false
      Log.hotkey.debug("Fn chord cancelled dictation")
      onCancel?()
    }
  }
}
