import SwiftUI
import Combine

enum HouseholdRole: String, CaseIterable, Identifiable { case owner, adult, minor, guest; var id: String { rawValue }; var title: String { rawValue.capitalized } }
enum HouseholdCapability: String, CaseIterable, Identifiable { case viewList, addItems, editOwnItems, editAllItems, completeItems, startShopping, managePantry, inviteMembers, manageHousehold, manageSubscription; var id: String { rawValue } }
struct HouseholdProfile: Identifiable, Hashable {
    let id: String; var name: String; var role: HouseholdRole; var color: Color; var ageGroup: String?; var temporary: Bool
    var capabilities: Set<HouseholdCapability>
}
protocol AuthenticationProviding { func mockAuthenticate() }
protocol HouseholdProviding { var profiles: [HouseholdProfile] { get set } }
protocol ProfileSessionProviding { var activeProfile: HouseholdProfile? { get set }; func select(_ profile: HouseholdProfile) }
protocol PermissionProviding { func allows(_ capability: HouseholdCapability) -> Bool }

@MainActor final class MockProfileSessionProvider: ObservableObject, AuthenticationProviding, HouseholdProviding, ProfileSessionProviding, PermissionProviding {
    @Published var isAuthenticated = false
    @Published var activeProfile: HouseholdProfile?
    @Published var selectedLanguage = "English"
    @Published var pendingMinorNames = ["Mateo"]
    @Published var profiles: [HouseholdProfile] = [
        HouseholdProfile(id: "laura", name: "Laura", role: .owner, color: .indigo, ageGroup: nil, temporary: false, capabilities: Set(HouseholdCapability.allCases)),
        HouseholdProfile(id: "michael", name: "Michael", role: .adult, color: .teal, ageGroup: nil, temporary: false, capabilities: [.viewList,.addItems,.editOwnItems,.editAllItems,.completeItems,.startShopping,.managePantry,.inviteMembers]),
        HouseholdProfile(id: "sofia", name: "Sofia", role: .minor, color: .pink, ageGroup: "9–12", temporary: false, capabilities: [.viewList,.addItems,.editOwnItems,.completeItems,.startShopping]),
        HouseholdProfile(id: "grandma", name: "Grandma", role: .guest, color: .orange, ageGroup: nil, temporary: true, capabilities: [.viewList,.addItems,.completeItems])
    ]
    func mockAuthenticate() { isAuthenticated = true; activeProfile = profiles.first(where: { $0.role == .owner }) }
    func select(_ profile: HouseholdProfile) { activeProfile = profile }
    func allows(_ capability: HouseholdCapability) -> Bool { activeProfile?.capabilities.contains(capability) ?? false }
    func add(name: String, role: HouseholdRole, color: Color, ageGroup: String? = nil) {
        let capabilities: Set<HouseholdCapability> = role == .minor ? [.viewList,.addItems,.editOwnItems,.completeItems] : [.viewList,.addItems,.completeItems]
        profiles.append(HouseholdProfile(id: UUID().uuidString, name: name, role: role, color: color, ageGroup: ageGroup, temporary: role == .guest, capabilities: capabilities))
    }
    func remove(_ profile: HouseholdProfile) { profiles.removeAll { $0.id == profile.id } }
}

struct PhoenixAppRoot: View {
    @StateObject private var session = MockProfileSessionProvider()
    @StateObject private var demo = DemoEnvironment()
    @State private var showingSplash = true
    var body: some View {
        ZStack {
            if !session.isAuthenticated { WelcomeFlow() }
            else if session.activeProfile == nil { ProfilePicker() }
            else { PhoenixHomeView().environmentObject(demo) }
            if showingSplash { BrandedSplash().transition(.opacity) }
        }
        .environmentObject(session)
        .tint(.indigo)
        .task { try? await Task.sleep(for: .seconds(1.7)); withAnimation(.easeOut(duration: 0.45)) { showingSplash = false } }
    }
}

private struct WelcomeFlow: View {
    @EnvironmentObject private var session: MockProfileSessionProvider
    @State private var gateway = false
    @State private var appeared = false
    var body: some View {
        ZStack {
            KitchenBackground(.welcome).ignoresSafeArea()
            VStack(spacing: 22) {
                Spacer()
                BrandMascot().frame(width: 112, height: 112)
                Text("Grocery Master").font(.system(.largeTitle, design: .rounded, weight: .bold)).foregroundStyle(.primary)
                Text("Shopping works better together.").font(.title3).foregroundStyle(.secondary)
                Spacer()
                Button("Continue") { gateway = true }.buttonStyle(.borderedProminent).controlSize(.large)
                Button("I already use Grocery Master") { gateway = true }.foregroundStyle(.primary).padding(.bottom, 34)
            }.padding().opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 16)
        }.onAppear { withAnimation(.smooth(duration: 0.7)) { appeared = true } }
            .sheet(isPresented: $gateway) { MockGateway() }
    }
}

private struct MockGateway: View {
    @EnvironmentObject private var session: MockProfileSessionProvider
    var body: some View {
        NavigationStack { ZStack { KitchenBackground(.welcome); VStack(spacing: 18) {
            Spacer(); Image(systemName: "person.2.fill").font(.system(size: 44)).foregroundStyle(.indigo)
            Text("Welcome in").font(.largeTitle.bold()); Text("A local demo of the future GAMA account gateway. Nothing leaves this device.").multilineTextAlignment(.center).foregroundStyle(.secondary)
            VStack(spacing: 10) {
                Button("Continue with Apple") { session.mockAuthenticate() }.buttonStyle(.borderedProminent)
                Button("Continue with Email") { session.mockAuthenticate() }.buttonStyle(.bordered)
                Button("Join a household") { session.mockAuthenticate() }.buttonStyle(.bordered)
                Button("Use a household profile") { session.mockAuthenticate() }.buttonStyle(.bordered)
            }.controlSize(.large); Spacer()
        }.padding().navigationTitle("Mock sign in").navigationBarTitleDisplayMode(.inline) } }
    }
}

private struct ProfilePicker: View {
    @EnvironmentObject private var session: MockProfileSessionProvider
    var body: some View {
        NavigationStack { List {
            Section { Text("Who is using Grocery Master?").font(.title2.bold()).listRowBackground(Color.clear); Text("Profiles are managed by an adult in this demo.").foregroundStyle(.secondary).listRowBackground(Color.clear) }
            Section { ForEach(session.profiles) { profile in Button { session.select(profile) } label: { HStack { Circle().fill(profile.color).frame(width: 42, height: 42).overlay(Text(String(profile.name.prefix(1))).foregroundStyle(.white).bold()); VStack(alignment: .leading) { Text(profile.name).foregroundStyle(.primary); Text(profile.role.title + (profile.temporary ? " · Temporary" : "")).font(.caption).foregroundStyle(.secondary) }; Spacer(); Image(systemName: "chevron.right").foregroundStyle(.tertiary) } } } }
        }.scrollContentBackground(.hidden).background(KitchenBackground(.pantry)).navigationTitle("Choose profile").toolbar { ToolbarItem(placement: .topBarTrailing) { Menu("Demo") { ForEach(session.profiles) { p in Button("Use \(p.name)") { session.select(p) } } } } } }
    }
}

enum KitchenBackgroundVariation { case home, pantry, welcome }
struct KitchenBackground: View {
    @Environment(\.colorScheme) private var colorScheme
    let variation: KitchenBackgroundVariation
    init(_ variation: KitchenBackgroundVariation = .home) { self.variation = variation }
    var body: some View {
        ZStack {
            Color(uiColor: colorScheme == .dark ? .systemBackground : .systemGroupedBackground)
            if let url = Bundle.main.url(forResource: assetName, withExtension: "png"),
               let image = UIImage(contentsOfFile: url.path) {
                Image(uiImage: image).resizable().scaledToFill().opacity(colorScheme == .dark ? 0.80 : 0.90)
                    .overlay(colorScheme == .dark ? Color.black.opacity(0.34) : Color.white.opacity(0.18))
            }
        }
        .accessibilityHidden(true)
    }
    private var assetName: String { switch variation { case .home: "kitchen-home"; case .pantry: "kitchen-pantry"; case .welcome: "kitchen-welcome" } }
}

private struct BrandMascot: View {
    var body: some View {
        Group {
            if let url = Bundle.main.url(forResource: "grocery-ninja-mascot", withExtension: "png"),
               let image = UIImage(contentsOfFile: url.path) { Image(uiImage: image).resizable().scaledToFit() }
        }
    }
}

private struct BrandedSplash: View {
    @State private var appeared = false
    var body: some View {
        ZStack {
            KitchenBackground(.welcome).ignoresSafeArea()
            VStack(spacing: 12) {
                BrandMascot().frame(width: 132, height: 132)
                Text("Grocery Master").font(.system(.largeTitle, design: .rounded, weight: .bold))
                Text("Shop together. Live better.").font(.subheadline).foregroundStyle(.secondary)
            }.scaleEffect(appeared ? 1 : 0.92).opacity(appeared ? 1 : 0)
        }.onAppear { withAnimation(.smooth(duration: 0.6)) { appeared = true } }
    }
}

private struct GamaDynamicsLogo: View {
    var body: some View {
        Group {
            if let url = Bundle.main.url(forResource: "gama-dynamics-logo", withExtension: "png"),
               let image = UIImage(contentsOfFile: url.path) {
                Image(uiImage: image).resizable().scaledToFit()
            }
        }
        .accessibilityLabel("GAMA Dynamics")
    }
}

struct HouseholdManagementView: View {
    @EnvironmentObject private var session: MockProfileSessionProvider
    @Environment(\.dismiss) private var dismiss
    @State private var showingInvite = false
    @State private var showingLanguage = false
    var canManage: Bool { session.allows(.manageHousehold) }
    var body: some View {
        NavigationStack {
            List {
                Section("Active profile") {
                    if let profile = session.activeProfile {
                        LabeledContent(profile.name, value: profile.role.title)
                        Button("Switch profile", systemImage: "person.crop.circle.badge.arrow.clockwise") { session.activeProfile = nil }
                    }
                }
                if canManage {
                    Section("Household members") {
                        ForEach(session.profiles) { profile in
                            HStack {
                                Circle().fill(profile.color).frame(width: 32, height: 32).overlay(Text(String(profile.name.prefix(1))).font(.caption.bold()).foregroundStyle(.white))
                                VStack(alignment: .leading) { Text(profile.name); Text(profile.role.title + (profile.temporary ? " · Temporary" : "")).font(.caption).foregroundStyle(.secondary) }
                                Spacer()
                                if profile.role == .minor { Text(profile.ageGroup ?? "Minor").font(.caption).foregroundStyle(.secondary) }
                            }
                            .swipeActions { if profile.role != .owner { Button(role: .destructive) { session.remove(profile) } label: { Label("Remove", systemImage: "trash") } } }
                        }
                    }
                    Section("Invite to household") {
                        Button("Show invite code and QR", systemImage: "qrcode") { showingInvite = true }
                        Text("Adults join using a household invite. Minor requests always wait for owner approval.").font(.footnote).foregroundStyle(.secondary)
                    }
                    if !session.pendingMinorNames.isEmpty {
                        Section("Pending minor approval") {
                            ForEach(session.pendingMinorNames, id: \.self) { name in
                                HStack { Label(name, systemImage: "figure.and.child.holdinghands"); Spacer(); Button("Approve") { session.add(name: name, role: .minor, color: .pink, ageGroup: "9–12"); session.pendingMinorNames.removeAll { $0 == name } }.buttonStyle(.borderedProminent) }
                            }
                        }
                    }
                    Section("Privacy") { Text("Minor profiles have no email or account identifier. Adult confirmation and secure switching are demo-only placeholders until real authentication is connected.").font(.footnote).foregroundStyle(.secondary) }
                } else {
                    Section("Household") { Label("Household administration is managed by an adult.", systemImage: "lock.fill").foregroundStyle(.secondary) }
                }
                Section("Language") {
                    Button { showingLanguage = true } label: { LabeledContent("App language", value: session.selectedLanguage) }
                }
                Section("App information") {
                    Link("Privacy Policy", destination: URL(string: "https://gamadynamics.com.au/privacy")!)
                    Link("Terms of Use", destination: URL(string: "https://gamadynamics.com.au/terms")!)
                    Link("Support", destination: URL(string: "https://gamadynamics.com.au/support")!)
                    Link("Open-source licenses", destination: URL(string: "https://gamadynamics.com.au/licenses")!)
                    LabeledContent("Version", value: "Phoenix Demo 1.0")
                }
                Section {
                    Button("Log out", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                        session.activeProfile = nil
                        session.isAuthenticated = false
                    }
                }
                Section {
                    Link(destination: URL(string: "https://gamadynamics.com.au")!) {
                        VStack(spacing: 9) {
                            GamaDynamicsLogo().frame(maxWidth: 240).frame(height: 72)
                            Text("Made by GAMA Dynamics").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                            Label("gamadynamics.com.au", systemImage: "safari").font(.caption.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(KitchenBackground(.pantry))
            .navigationTitle("Settings")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
            .sheet(isPresented: $showingInvite) { HouseholdInviteView() }
            .confirmationDialog("App language", isPresented: $showingLanguage, titleVisibility: .visible) {
                ForEach(["English", "Español", "Français", "Deutsch", "Italiano"], id: \.self) { language in
                    Button(language + (language == session.selectedLanguage ? " ✓" : "")) { session.selectedLanguage = language }
                }
            }
        }
    }
}

struct HouseholdDetailView: View {
    @EnvironmentObject private var session: MockProfileSessionProvider
    @Environment(\.dismiss) private var dismiss
    @State private var showingInvite = false
    var isOwner: Bool { session.activeProfile?.role == .owner }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack { Image(systemName: "house.fill").foregroundStyle(.indigo); VStack(alignment: .leading) { Text("The Martins").font(.headline); Text(isOwner ? "You own this household" : "Joined household").font(.caption).foregroundStyle(.secondary) } }
                    if isOwner { Button("Change household name", systemImage: "pencil") {} }
                } header: { Text("Household") }
                Section("Membership") {
                    ForEach(session.profiles) { profile in
                        HStack {
                            Circle().fill(profile.color).frame(width: 34, height: 34).overlay(Text(String(profile.name.prefix(1))).font(.caption.bold()).foregroundStyle(.white))
                            VStack(alignment: .leading) { Text(profile.name); Text(profile.role.title + (profile.temporary ? " · Temporary" : "")).font(.caption).foregroundStyle(.secondary) }
                            Spacer()
                            if isOwner && profile.role != .owner { Button(role: .destructive) { session.remove(profile) } label: { Image(systemName: "person.badge.minus") } }
                        }
                    }
                    if !session.pendingMinorNames.isEmpty && isOwner {
                        ForEach(session.pendingMinorNames, id: \.self) { name in
                            HStack { Label("\(name) requests to join", systemImage: "figure.and.child.holdinghands"); Spacer(); Button("Accept") { session.add(name: name, role: .minor, color: .pink, ageGroup: "9–12"); session.pendingMinorNames.removeAll { $0 == name } }.buttonStyle(.borderedProminent) }
                        }
                    }
                }
                Section("Subscription") {
                    if isOwner {
                        LabeledContent("HOME+", value: "Active")
                        LabeledContent("Renews", value: "18 August 2026")
                        Button("Manage subscription", systemImage: "creditcard") {}
                    } else {
                        Text("This household is sponsored by Laura’s HOME+ subscription.").foregroundStyle(.secondary)
                    }
                }
                Section("Invite") {
                    if isOwner { Button("Show invite code and QR", systemImage: "qrcode") { showingInvite = true } }
                    else { Button("Leave household", role: .destructive) { session.activeProfile = session.profiles.first(where: { $0.role == .owner }) } }
                }
            }
            .scrollContentBackground(.hidden).background(KitchenBackground(.pantry))
            .navigationTitle("Household")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
            .sheet(isPresented: $showingInvite) { HouseholdInviteView() }
        }
    }
}

struct PhoenixSettingsView: View {
    @EnvironmentObject private var session: MockProfileSessionProvider
    @Environment(\.dismiss) private var dismiss
    @State private var showingLanguage = false
    var body: some View {
        NavigationStack {
            List {
                Section("Preferences") { Button { showingLanguage = true } label: { LabeledContent("App language", value: session.selectedLanguage) } }
                Section("Privacy & support") {
                    Link("Privacy Policy", destination: URL(string: "https://gamadynamics.com.au/privacy")!)
                    Link("Terms of Use", destination: URL(string: "https://gamadynamics.com.au/terms")!)
                    Link("Support", destination: URL(string: "https://gamadynamics.com.au/support")!)
                    Link("Open-source licenses", destination: URL(string: "https://gamadynamics.com.au/licenses")!)
                }
                Section { Button("Log out", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) { session.activeProfile = nil; session.isAuthenticated = false } }
                Section { Link(destination: URL(string: "https://gamadynamics.com.au")!) { VStack(spacing: 8) { GamaDynamicsLogo().frame(maxWidth: 230).frame(height: 70); Text("gamadynamics.com.au").font(.caption.weight(.semibold)) }.frame(maxWidth: .infinity) } }
            }
            .scrollContentBackground(.hidden).background(KitchenBackground(.pantry))
            .navigationTitle("Settings")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
            .confirmationDialog("App language", isPresented: $showingLanguage) { ForEach(["English", "Español", "Français", "Deutsch", "Italiano"], id: \.self) { language in Button(language + (language == session.selectedLanguage ? " ✓" : "")) { session.selectedLanguage = language } } }
        }
    }
}

private struct HouseholdInviteView: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack { VStack(spacing: 22) {
            Text("Invite to The Martins").font(.title2.bold())
            Image(systemName: "qrcode").font(.system(size: 148, weight: .light)).padding(24).background(.white, in: RoundedRectangle(cornerRadius: 24))
            Text("mango-harbour").font(.title3.monospaced().weight(.bold))
            Text("Share this code or QR with an adult. Minor profiles require owner approval before they can access the household.").multilineTextAlignment(.center).foregroundStyle(.secondary)
            Button("Copy invite code", systemImage: "doc.on.doc") {}.buttonStyle(.bordered)
            Spacer()
        }.padding(24).background(KitchenBackground(.pantry).ignoresSafeArea()).navigationTitle("Invite").toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } } }
    }
}

private struct ProfileEditor: View {
    let role: HouseholdRole
    @EnvironmentObject private var session: MockProfileSessionProvider
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var ageGroup = "9–12"
    @State private var color: Color = .pink
    var body: some View {
        NavigationStack { Form {
            Section { TextField("Display name", text: $name); ColorPicker("Avatar colour", selection: $color); if role == .minor { Picker("Age group", selection: $ageGroup) { Text("Under 9").tag("Under 9"); Text("9–12").tag("9–12"); Text("13–15").tag("13–15") } } }
            Section { Text(role == .minor ? "A parent-managed local profile. No email or Apple Account is collected." : "A temporary local household profile. Access can be removed at any time.").font(.footnote).foregroundStyle(.secondary) }
        }.navigationTitle("Add \(role.title)").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Create") { session.add(name: name.isEmpty ? role.title : name, role: role, color: color, ageGroup: role == .minor ? ageGroup : nil); dismiss() } }; ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } } }
    }
}
