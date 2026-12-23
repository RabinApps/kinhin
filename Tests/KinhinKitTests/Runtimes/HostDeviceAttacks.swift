@testable import KinhinKit

/// What a guest sees of this Mac's clipboard and microphone. The check is for the devices themselves, so the clipboard
/// of whoever runs the suite is neither read nor written.
enum HostDeviceAttacks {
    /// `FOUND:clipboard` for the SPICE agent port, which any process of the guest can ask for the Mac's clipboard, and
    /// `FOUND:microphone` for a sound device with an input. Linux shows its sound streams only through a driver that
    /// cloud images may lack: `NODRIVER:sound` then.
    static let script = #"""
        if [ "$(uname)" = Darwin ]; then
          ls /dev | grep -q 'com\.redhat\.spice\.0$' && echo FOUND:clipboard
          system_profiler SPAudioDataType | grep -q 'Input Channels: [1-9]' && echo FOUND:microphone
        else
          cat /sys/class/virtio-ports/*/name 2>/dev/null | grep -qx 'com\.redhat\.spice\.0' && echo FOUND:clipboard
          [ -e /proc/asound/pcm ] || { sudo -n modprobe virtio_snd; sleep 2; }
          if [ ! -e /proc/asound/pcm ]; then echo NODRIVER:sound
          elif grep -q capture /proc/asound/pcm; then echo FOUND:microphone; fi
        fi
        echo PROBED
        """#
}
