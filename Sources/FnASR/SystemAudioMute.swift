import CoreAudio
import Foundation

final class SystemAudioMute {
  private var mutedDevice = AudioObjectID(kAudioObjectUnknown)
  private var previousMute: UInt32 = 0
  private var didMute = false

  func mute() {
    restore()
    let device = Self.defaultOutputDevice()
    guard device != AudioObjectID(kAudioObjectUnknown) else {
      Log.audio.info("No default output device to mute")
      return
    }
    var address = Self.muteAddress()
    guard AudioObjectHasProperty(device, &address) else {
      Log.audio.info("Default output device does not support mute")
      return
    }
    var current: UInt32 = 0
    var size = UInt32(MemoryLayout<UInt32>.size)
    let getStatus = AudioObjectGetPropertyData(device, &address, 0, nil, &size, &current)
    guard getStatus == noErr, current == 0 else {
      Log.audio.info("Output already muted or mute state unreadable")
      return
    }
    var value: UInt32 = 1
    let setStatus = AudioObjectSetPropertyData(device, &address, 0, nil, size, &value)
    guard setStatus == noErr else {
      Log.audio.error("Could not mute output device: \(setStatus)")
      return
    }
    mutedDevice = device
    previousMute = current
    didMute = true
    Log.audio.info("System audio muted while dictating")
  }

  func restore() {
    guard didMute, mutedDevice != AudioObjectID(kAudioObjectUnknown) else { return }
    var address = Self.muteAddress()
    var value = previousMute
    let size = UInt32(MemoryLayout<UInt32>.size)
    let status = AudioObjectSetPropertyData(mutedDevice, &address, 0, nil, size, &value)
    if status == noErr {
      Log.audio.info("System audio restore complete")
    } else {
      Log.audio.error("Could not restore output mute state: \(status)")
    }
    didMute = false
    mutedDevice = AudioObjectID(kAudioObjectUnknown)
  }

  deinit {
    restore()
  }

  private static func defaultOutputDevice() -> AudioObjectID {
    var address = AudioObjectPropertyAddress(
      mSelector: kAudioHardwarePropertyDefaultOutputDevice,
      mScope: kAudioObjectPropertyScopeGlobal,
      mElement: kAudioObjectPropertyElementMain
    )
    var device = AudioObjectID(kAudioObjectUnknown)
    var size = UInt32(MemoryLayout<AudioObjectID>.size)
    let status = AudioObjectGetPropertyData(
      AudioObjectID(kAudioObjectSystemObject),
      &address,
      0,
      nil,
      &size,
      &device
    )
    return status == noErr ? device : AudioObjectID(kAudioObjectUnknown)
  }

  private static func muteAddress() -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(
      mSelector: kAudioDevicePropertyMute,
      mScope: kAudioObjectPropertyScopeOutput,
      mElement: kAudioObjectPropertyElementMain
    )
  }
}
