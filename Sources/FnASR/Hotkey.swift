import ApplicationServices
import Foundation

final class Hotkey {
  var onToggle: (() -> Void)?
  var onCancel: (() -> Void)?
  var isActive: (() -> Bool)?

  private var tap: CFMachPort?
  private var source: CFRunLoopSource?
  private var held = false
  private var chorded = false

  private var rightCommandDown = false
  private var rightCommandChorded = false
  private var lastRightCommandTap: UInt64?
  private var rightCommandSuppressUntil: UInt64?
  private let doubleTapInterval: UInt64 = 400_000_000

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
    chorded = false
    rightCommandDown = false
    rightCommandChorded = false
    lastRightCommandTap = nil
    rightCommandSuppressUntil = nil
  }

  private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
      if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
      return Unmanaged.passUnretained(event)
    }

    let key = event.getIntegerValueField(.keyboardEventKeycode)

    if type == .flagsChanged {
      if key == 54 {
        handleRightCommandDown(!rightCommandDown, event: event)
        return Unmanaged.passUnretained(event)
      }
      if key == 63 {
        let down = event.flags.contains(.maskSecondaryFn)
        if down && !held {
          held = true
          chorded = false
        } else if !down && held {
          held = false
          let wasChord = chorded
          chorded = false
          if !wasChord {
            Log.hotkey.debug("Fn tapped")
            onToggle?()
          }
        }
        return Unmanaged.passUnretained(event)
      }
      if held {
        chorded = true
      }
      if rightCommandDown {
        rightCommandChorded = true
      }
      return Unmanaged.passUnretained(event)
    }

    if type == .keyDown {
      if key == 53, isActive?() == true {
        Log.hotkey.debug("Cancelled with Escape")
        onCancel?()
        return nil
      }
      if (key == 36 || key == 76), isActive?() == true {
        Log.hotkey.debug("Cancelled with Return — passing keystroke through")
        onCancel?()
        return Unmanaged.passUnretained(event)
      }
      if held {
        chorded = true
      }
      if rightCommandDown {
        rightCommandChorded = true
      }
    }
    return Unmanaged.passUnretained(event)
  }

  private func handleRightCommandDown(_ down: Bool, event: CGEvent) {
    rightCommandDown = down
    if down {
      let modifiers: CGEventFlags = [.maskShift, .maskControl, .maskAlternate, .maskSecondaryFn]
      rightCommandChorded = !event.flags.intersection(modifiers).isEmpty
      return
    }

    let modifiers: CGEventFlags = [.maskShift, .maskControl, .maskAlternate, .maskSecondaryFn]
    let wasChord = rightCommandChorded || !event.flags.intersection(modifiers).isEmpty
    rightCommandChorded = false
    guard !wasChord else {
      lastRightCommandTap = nil
      return
    }

    if let suppress = rightCommandSuppressUntil, event.timestamp < suppress {
      rightCommandSuppressUntil = nil
      lastRightCommandTap = nil
      Log.hotkey.debug("Right Command tap swallowed after cancel")
      return
    }
    rightCommandSuppressUntil = nil

    if isActive?() == true {
      lastRightCommandTap = nil
      rightCommandSuppressUntil = event.timestamp &+ doubleTapInterval
      Log.hotkey.debug("Cancelled with Right Command")
      onCancel?()
      return
    }

    if let last = lastRightCommandTap,
      event.timestamp >= last,
      event.timestamp - last <= doubleTapInterval
    {
      lastRightCommandTap = nil
      Log.hotkey.debug("Right Command double-tapped")
      onToggle?()
    } else {
      lastRightCommandTap = event.timestamp
    }
  }
}
