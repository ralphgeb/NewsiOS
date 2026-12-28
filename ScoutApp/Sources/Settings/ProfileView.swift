import PhotosUI
import StoreKit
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

/// Settings › your account: name, picture, Scout Plus, iCloud sync of everything else, and deleting it all.
struct ProfileView: View {
    @AppStorage(Plus.key) private var hasPlus = false
    @AppStorage(Plus.sinceKey) private var since = 0.0
    @AppStorage(Plus.sourceKey) private var plusSource = ""
    @State private var showPlus = false
    @ObservedObject private var plusStore = PlusStore.shared
    @ObservedObject private var profile = Profile.shared
    @ObservedObject private var cloud = CloudSync.shared
    @State private var pick: PhotosPickerItem?
    @State private var syncing = false
    @State private var confirmDelete = false
    @Environment(\.dismiss) private var dismiss

    /// Synced, or why not, in a few words under your name.
    private var status: (text: String, icon: String, on: Bool) {
        if !cloud.available { return (L("On this iPhone only"), "icloud.slash", false) }
        if !cloud.enabled { return (L("iCloud sync is off"), "icloud.slash", false) }
        return (L("Synced with iCloud"), "checkmark.icloud.fill", true)
    }

    private let travels: [(icon: String, title: String)] = [
        ("person.crop.circle", "Your name and picture"),
        ("clock.arrow.circlepath", "History"),
        ("bookmark", "Saved stories"),
        ("square.grid.2x2", "Topics, places and stocks"),
        ("paintpalette", "Look, language and every setting"),
    ]

    /// Scout Plus: what you have and how to manage it, or how to get it.
    private var plusSection: some View {
        Section {
            if hasPlus {
                HStack {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(Theme.accent)
                    Text("Scout Plus")
                    Spacer()
                    Text(verbatim: since > 0 ? F("Since %@", Date(timeIntervalSince1970: since).formatted(.dateTime.day().month(.abbreviated).locale(AppLanguage.current.locale))) : L("Active"))
                        .foregroundStyle(Theme.secondary)
                }
                if plusSource == "store" {
                    Button("Manage subscription") {
                        Task {
                            if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene {
                                try? await AppStore.showManageSubscriptions(in: scene)
                            }
                        }
                    }
                }
            } else {
                Button { showPlus = true } label: {
                    HStack {
                        Text("Get Scout Plus").foregroundStyle(Theme.text)
                        Spacer()
                        Text(verbatim: plusStore.trialDays.map { F("%d days free", $0) } ?? F("%@ a month", plusStore.price))
                            .foregroundStyle(plusStore.trialDays == nil ? Theme.secondary : Theme.accent)
                    }
                }
                Button("Restore purchases") { Task { await PlusStore.shared.restore() } }
            }
        } header: {
            Text("Scout Plus")
        }
        .listRowBackground(Theme.card)
    }

    var body: some View {
        Form {
            Section {
                VStack(spacing: 12) {
                    PhotosPicker(selection: $pick, matching: .images) {
                        ProfileAvatar(size: 104)
                            .overlay(alignment: .bottomTrailing) {
                                Image(systemName: "camera.fill")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 32, height: 32)
                                    .background(Theme.accent, in: Circle())
                                    .overlay(Circle().stroke(Theme.card, lineWidth: 3))
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Change picture"))
                    TextField("Your name", text: $profile.name)
                        .font(Theme.title(24, weight: .bold))
                        .multilineTextAlignment(.center)
                        .textContentType(.name)
                        .submitLabel(.done)
                        .padding(.top, 4)
                    Label { Text(verbatim: status.text) } icon: { Image(systemName: status.icon) }
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(status.on ? Theme.text.opacity(0.7) : Theme.secondary)
                    if profile.photo != nil {
                        Button("Remove picture", role: .destructive) { profile.setPhoto(nil) }
                            .font(.system(size: 13, weight: .medium))
                            .buttonStyle(.borderless)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
            }
            .listRowBackground(Theme.card)

            plusSection

            Section {
                Toggle(isOn: $cloud.enabled) {
                    Label { Text("Sync with iCloud") } icon: { Image(systemName: "icloud") }
                }
                .disabled(!cloud.available)
                if cloud.enabled && cloud.available {
                    Button {
                        syncing = true
                        cloud.syncNow()
                        Task { try? await Task.sleep(for: .seconds(1.5)); syncing = false }
                    } label: {
                        HStack {
                            Label { Text("Sync now") } icon: { Image(systemName: "arrow.triangle.2.circlepath") }
                            Spacer()
                            if syncing { ProgressView() }
                            else if let d = cloud.lastSync {
                                Text(d.formatted(.relative(presentation: .named).locale(AppLanguage.current.locale)))
                                    .font(.system(size: 14)).foregroundStyle(Theme.secondary)
                            }
                        }
                    }
                }
            } header: {
                Text("iCloud")
            } footer: {
                if !cloud.available {
                    Text("This iPhone isn't signed in to iCloud. Sign in from the Settings app to keep Scout the same on all your devices.")
                }
            }
            .listRowBackground(Theme.card)

            Section {
                ForEach(travels, id: \.title) { item in
                    HStack(spacing: 12) {
                        Image(systemName: item.icon)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(Theme.text)
                            .frame(width: 30, height: 30)
                            .background(Theme.track, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        Text(L(item.title)).font(.system(size: 15))
                        Spacer()
                        Image(systemName: status.on ? "checkmark" : "iphone")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(status.on ? Theme.accent : Theme.tertiary)
                    }
                }
            } header: {
                Text("What travels with you")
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
        .navigationTitle(Text("Your account"))
        .sheet(isPresented: $showPlus) { PlusSheet() }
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
