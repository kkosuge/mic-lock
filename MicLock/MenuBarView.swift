import SwiftUI
import CoreAudio

struct MenuBarView: View {
    @ObservedObject var audioManager: AudioDeviceManager

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Lock status
            if audioManager.isLocked, let name = audioManager.lockedDeviceName {
                Label("ロック中: \(name)", systemImage: "lock.fill")
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
            } else {
                Label("ロック解除中", systemImage: "lock.open.fill")
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
            }

            if let message = audioManager.lastRestoredMessage {
                Text(message)
                    .font(.caption)
                    .foregroundColor(.green)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
            }

            Divider()

            // Section header
            Text("入力デバイス")
                .font(.caption)
                .foregroundColor(.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 4)

            // Device list
            ForEach(audioManager.inputDevices) { device in
                Button {
                    if audioManager.isLocked {
                        audioManager.lockDevice(device.id)
                    } else {
                        _ = audioManager.setDefaultInputDevice(device.id)
                    }
                } label: {
                    HStack {
                        let isCurrent = device.id == audioManager.currentDeviceID
                        let isLockedDevice = device.id == audioManager.lockedDeviceID && audioManager.isLocked

                        Image(systemName: isCurrent ? "checkmark" : "")
                            .frame(width: 16)
                        Text(device.name)
                        Spacer()
                        if isLockedDevice {
                            Image(systemName: "lock.fill")
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
            }

            Divider()

            // Lock toggle
            Button {
                audioManager.toggleLock()
            } label: {
                Label(
                    audioManager.isLocked ? "ロック解除" : "このデバイスをロック",
                    systemImage: audioManager.isLocked ? "lock.open.fill" : "lock.fill"
                )
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)

            Divider()

            // Quit
            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                Text("終了")
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
        .padding(.vertical, 4)
        .onAppear {
            audioManager.refreshDevices()
        }
    }
}
