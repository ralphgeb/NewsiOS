import PhotosUI
import SwiftUI

/// The round picture (or initials) used for your profile.
struct ProfileAvatar: View {
    @ObservedObject var profile = Profile.shared
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            Circle().fill(Theme.track)
            if let photo = profile.photo {
                Image(uiImage: photo).resizable().scaledToFill()
            } else if !profile.initials.isEmpty {
                Text(verbatim: profile.initials)
                    .font(.system(size: size * 0.38, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.text)
            } else {
                Image(systemName: "person.fill")
                    .font(.system(size: size * 0.42))
                    .foregroundStyle(Theme.tertiary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}

/// Settings › your profile: name, picture, and iCloud sync of everything else.
struct ProfileView: View {
    @ObservedObject private var profile = Profile.shared
    @ObservedObject private var cloud = CloudSync.shared
    @State private var pick: PhotosPickerItem?
    @State private var syncing = false
    @State private var confirmDelete = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            Section {
                VStack(spacing: 14) {
                    PhotosPicker(selection: $pick, matching: .images) {
                        ProfileAvatar(size: 96)
                            .overlay(alignment: .bottomTrailing) {
                                Image(systemName: "camera.fill")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 30, height: 30)
                                    .background(Theme.accent, in: Circle())
                                    .overlay(Circle().stroke(Theme.card, lineWidth: 3))
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Change picture"))
                    if profile.photo != nil {
                        Button("Remove picture", role: .destructive) { profile.setPhoto(nil) }
                            .font(.system(size: 14))
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                TextField("Your name", text: $profile.name)
                    .textContentType(.name)
                    .submitLabel(.done)
            }
            .listRowBackground(Theme.card)

            Section {
                Toggle("Sync with iCloud", isOn: $cloud.enabled)
                if cloud.enabled {
                    Button {
                        syncing = true
                        cloud.syncNow()
                        Task { try? await Task.sleep(for: .seconds(1.5)); syncing = false }
                    } label: {
                        HStack {
                            Text("Sync now")
                            Spacer()
                            if syncing { ProgressView() }
                            else if let d = cloud.lastSync {
                                Text(d.formatted(.relative(presentation: .named))).foregroundStyle(Theme.secondary)
                            }
                        }
                    }
                    .disabled(!cloud.available)
                }
            } header: {
                Text("iCloud")
            } footer: {
                if !cloud.available {
                    Text("This iPhone isn't signed in to iCloud. Sign in from the Settings app to keep Scout the same on all your devices.")
                } else {
                    Text("Your profile, History, Saved stories, topics, places, stocks, look, language and every other setting follow your iCloud account, on every iPhone you use. Nothing is kept on Scout's servers.")
                }
            }
            .listRowBackground(Theme.card)

            Section {
                Button(role: .destructive) { confirmDelete = true } label: {
                    Label("Delete my data", systemImage: "trash")
                }
            } footer: {
                Text("Removes your profile, History, Saved stories and settings from this iPhone and from iCloud, and starts Scout afresh. Scout Plus stays with your Apple account.")
            }
            .listRowBackground(Theme.card)
        }
        .confirmationDialog("Delete everything Scout keeps about you?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete my data", role: .destructive) {
                CloudSync.shared.deleteEverything()
                dismiss()
            }
        } message: {
            Text("This can't be undone.")
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(Text("Profile"))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: pick) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                    profile.setPhoto(img)
                }
                pick = nil
            }
        }
    }
}
