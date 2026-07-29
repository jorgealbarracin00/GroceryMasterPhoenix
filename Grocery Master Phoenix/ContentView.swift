import SwiftUI
import Combine
import AudioToolbox

// MARK: - Demo domain

struct Shop: Identifiable, Hashable { let id, name, symbol: String; let color: Color }
struct HouseholdMember: Identifiable, Hashable { let id, name: String; let color: Color; let isOwner: Bool }
struct GroceryItem: Identifiable, Hashable {
    let id: UUID
    var name, category: String
    var shopID: String
    var quantity: Int
    var isDone, isNotUrgent, isOnSaleOnly, isFavourite, isBulkBuy: Bool
    var owner: HouseholdMember
    var createdAt: Date
}
struct PantryMagnet: Identifiable, Hashable { let id = UUID(); let name, emoji: String; var daysLeft: Int }
struct ShoppingSession: Identifiable, Hashable { let id = UUID(); let member: HouseholdMember; var shopName: String }

protocol ShoppingRepository: AnyObject {
    var items: [GroceryItem] { get }
    func add(name: String, shopID: String) -> GroceryItem?
    func update(_ item: GroceryItem)
    func delete(_ item: GroceryItem)
}
protocol PantryRepository: AnyObject { var magnets: [PantryMagnet] { get set } }

@MainActor final class MockShoppingRepository: ObservableObject, ShoppingRepository {
    @Published private(set) var items: [GroceryItem]
    let members: [HouseholdMember]
    init() {
        let luca = HouseholdMember(id: "luca", name: "Luca", color: .indigo, isOwner: true)
        let mila = HouseholdMember(id: "mila", name: "Mila", color: .pink, isOwner: false)
        let sam = HouseholdMember(id: "sam", name: "Sam", color: .orange, isOwner: false)
        members = [luca, mila, sam]
        items = [
            GroceryItem(id: UUID(), name: "Sourdough", category: "Bakery", shopID: "woolworths", quantity: 1, isDone: false, isNotUrgent: false, isOnSaleOnly: false, isFavourite: true, isBulkBuy: false, owner: luca, createdAt: .now.addingTimeInterval(-900)),
            GroceryItem(id: UUID(), name: "Avocados", category: "Fresh", shopID: "any", quantity: 4, isDone: false, isNotUrgent: false, isOnSaleOnly: true, isFavourite: false, isBulkBuy: false, owner: mila, createdAt: .now.addingTimeInterval(-3600)),
            GroceryItem(id: UUID(), name: "Oat milk", category: "Dairy & alternatives", shopID: "aldi", quantity: 2, isDone: false, isNotUrgent: true, isOnSaleOnly: false, isFavourite: false, isBulkBuy: false, owner: sam, createdAt: .now.addingTimeInterval(-7200)),
            GroceryItem(id: UUID(), name: "Rice", category: "Groceries", shopID: "coles", quantity: 1, isDone: false, isNotUrgent: false, isOnSaleOnly: false, isFavourite: false, isBulkBuy: true, owner: mila, createdAt: .now.addingTimeInterval(-8200)),
            GroceryItem(id: UUID(), name: "Dishwasher tablets", category: "Home", shopID: "coles", quantity: 1, isDone: true, isNotUrgent: false, isOnSaleOnly: false, isFavourite: false, isBulkBuy: true, owner: luca, createdAt: .now.addingTimeInterval(-86400))
        ]
    }
    func add(name: String, shopID: String) -> GroceryItem? {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }
        let words = Set(clean.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init))
        guard !items.contains(where: { !$0.isDone && !words.isDisjoint(with: Set($0.name.lowercased().split(separator: " ").map(String.init))) }) else { return nil }
        let category = clean.localizedCaseInsensitiveContains("milk") ? "Dairy & alternatives" : clean.localizedCaseInsensitiveContains("apple") ? "Fresh" : "Groceries"
        let new = GroceryItem(id: UUID(), name: clean, category: category, shopID: shopID, quantity: 1, isDone: false, isNotUrgent: false, isOnSaleOnly: false, isFavourite: false, isBulkBuy: false, owner: members[0], createdAt: .now)
        withAnimation(.snappy(duration: 0.12)) { items.insert(new, at: 0) }; return new
    }
    func update(_ item: GroceryItem) { guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }; let wasDone = items[index].isDone; withAnimation(.spring) { items[index] = item }; if !wasDone && item.isDone { AudioServicesPlaySystemSound(1057) } }
    func delete(_ item: GroceryItem) { withAnimation(.snappy) { items.removeAll { $0.id == item.id } } }
    func restore(_ item: GroceryItem) { guard !items.contains(where: { $0.id == item.id }) else { return }; withAnimation(.spring) { items.insert(item, at: 0) } }
}
@MainActor final class MockPantryRepository: ObservableObject, PantryRepository {
    @Published var magnets = [PantryMagnet(name: "Coffee beans", emoji: "☕️", daysLeft: 3), PantryMagnet(name: "Pasta", emoji: "🍝", daysLeft: -1), PantryMagnet(name: "Bananas", emoji: "🍌", daysLeft: 2)]
}
@MainActor final class DemoEnvironment: ObservableObject {
    let shopping = MockShoppingRepository(); let pantry = MockPantryRepository()
    @Published var selectedShopID = "any"
    @Published var sessions: [ShoppingSession] = []
    @Published var shops = [Shop(id: "any", name: "Any", symbol: "sparkles", color: .gray), Shop(id: "woolworths", name: "Woolworths", symbol: "leaf.fill", color: .green), Shop(id: "coles", name: "Coles", symbol: "c.circle.fill", color: .red), Shop(id: "aldi", name: "ALDI", symbol: "cart.fill", color: .blue)]
    init() { sessions = [ShoppingSession(member: shopping.members[1], shopName: "Woolworths")] }
    var selectedShop: Shop { shops.first(where: { $0.id == selectedShopID }) ?? shops[0] }
    func count(for shop: Shop) -> Int { shopping.items.filter { !$0.isDone && (shop.id == "any" ? true : $0.shopID == shop.id) }.count }
}

// MARK: - Root

struct ContentView: View {
    @StateObject private var demo = DemoEnvironment()
    var body: some View { PhoenixHomeView().environmentObject(demo).tint(.indigo) }
}

struct HomeView: View {
    @EnvironmentObject private var demo: DemoEnvironment
    @State private var showingAdd = false
    @State private var showingSettings = false
    @State private var showingHousehold = false
    @State private var showingPantry = false
    @State private var showingShopping = false
    private var openItems: [GroceryItem] { demo.shopping.items.filter { !$0.isDone } }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    shopRail
                    if !demo.sessions.isEmpty { LiveShoppingCard(sessions: demo.sessions) }
                    quickAdd
                    GroceryList(items: demo.shopping.items, selectedShopID: demo.selectedShopID, onUpdate: demo.shopping.update, onDelete: demo.shopping.delete)
                    pantryStrip
                    buyAgain
                }.padding(.horizontal, 20).padding(.bottom, 32)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationBarHidden(true)
            .sheet(isPresented: $showingAdd) { LiveShoppingCard.AddItemSheet(defaultShop: demo.selectedShop, onAdd: { name in if demo.shopping.add(name: name, shopID: demo.selectedShopID) == nil { return false }; return true }) }
            .sheet(isPresented: $showingPantry) { LiveShoppingCard.PantryView() }
            .sheet(isPresented: $showingHousehold) { LiveShoppingCard.PantryView.HouseholdView() }
            .sheet(isPresented: $showingSettings) { LiveShoppingCard.PantryView.HouseholdView.SettingsView() }
            .fullScreenCover(isPresented: $showingShopping) { LiveShoppingCard.ShoppingView() }
        }
    }
    private var header: some View { HStack(alignment: .center) { VStack(alignment: .leading, spacing: 4) { Text("Good afternoon").font(.subheadline).foregroundStyle(.secondary); Text("The Martins").font(.largeTitle.bold()) }; Spacer(); Button { showingHousehold = true } label: { Avatar(member: demo.shopping.members[0], size: 44).overlay(alignment: .bottomTrailing) { Circle().fill(.green).frame(width: 12).overlay(Circle().stroke(.white, lineWidth: 2)) } }.accessibilityLabel("Household"); Button { showingSettings = true } label: { Image(systemName: "gearshape").font(.title3).padding(11).background(.background, in: Circle()) }.accessibilityLabel("Settings") } }
    private var shopRail: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Where are we shopping?").font(.headline)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(demo.shops) { shop in
                        Button { withAnimation { demo.selectedShopID = shop.id } } label: {
                            VStack(spacing: 7) {
                                Image(systemName: shop.symbol).font(.title3)
                                Text(shop.name).font(.caption.weight(.semibold))
                                Text("\(demo.count(for: shop))").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                            }.frame(width: 80, height: 82)
                                .background(demo.selectedShopID == shop.id ? shop.color.opacity(0.18) : Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: 20))
                                .overlay(RoundedRectangle(cornerRadius: 20).stroke(demo.selectedShopID == shop.id ? shop.color : .clear, lineWidth: 1.5))
                                .foregroundStyle(shop.color)
                        }
                    }
                }
            }
        }
    }
    private var quickAdd: some View { Button { showingAdd = true } label: { HStack(spacing: 12) { Image(systemName: "plus").font(.headline).frame(width: 30, height: 30).background(.indigo, in: Circle()).foregroundStyle(.white); Text("Add to \(demo.selectedShop.name)").foregroundStyle(.primary); Spacer(); Image(systemName: "mic.fill").foregroundStyle(.secondary) }.padding(14).background(.background, in: RoundedRectangle(cornerRadius: 18)) }.buttonStyle(.plain) }
    private var pantryStrip: some View { VStack(alignment: .leading, spacing: 11) { HStack { Text("Pantry pulse").font(.headline); Spacer(); Button("See pantry") { showingPantry = true }.font(.subheadline.weight(.semibold)) }; ScrollView(.horizontal, showsIndicators: false) { HStack { ForEach(demo.pantry.magnets) { magnet in Button { _ = demo.shopping.add(name: magnet.name, shopID: demo.selectedShopID) } label: { HStack { Text(magnet.emoji); VStack(alignment: .leading) { Text(magnet.name).font(.subheadline.weight(.medium)); Text(magnet.daysLeft < 0 ? "Needs restock" : "~\(magnet.daysLeft)d left").font(.caption).foregroundStyle(magnet.daysLeft < 0 ? .orange : .secondary) }; Image(systemName: "plus.circle.fill") }.padding(12).background(.background, in: RoundedRectangle(cornerRadius: 16)) }.buttonStyle(.plain) } } } } }
    private var buyAgain: some View { VStack(alignment: .leading, spacing: 10) { Text("Buy again").font(.headline); HStack { ForEach([("🥛", "Oat milk"), ("🍋", "Lemons"), ("🧻", "Paper towel")], id: \.1) { emoji, name in Button { _ = demo.shopping.add(name: name, shopID: demo.selectedShopID) } label: { VStack(spacing: 8) { Text(emoji).font(.title2); Text(name).font(.caption.weight(.medium)).lineLimit(1); Image(systemName: "plus").font(.caption.bold()).foregroundStyle(.indigo) }.frame(maxWidth: .infinity).padding(.vertical, 12).background(.background, in: RoundedRectangle(cornerRadius: 16)) }.buttonStyle(.plain) } } } }
}

struct GroceryList: View {
    let items: [GroceryItem]; let selectedShopID: String; let onUpdate: (GroceryItem) -> Void; let onDelete: (GroceryItem) -> Void
    private var visible: [GroceryItem] { items.filter { selectedShopID == "any" || $0.shopID == "any" || $0.shopID == selectedShopID }.sorted { !$0.isDone && $1.isDone } }
    var body: some View { VStack(alignment: .leading, spacing: 10) { HStack { Text("Living list").font(.title2.bold()); Spacer(); Text("\(visible.filter { !$0.isDone }.count) to find").font(.subheadline).foregroundStyle(.secondary) }; if visible.isEmpty { ContentUnavailableView("Nothing here yet", systemImage: "basket", description: Text("Add something lovely to your list.")) } else { LazyVStack(spacing: 8) { ForEach(visible) { item in GroceryRow(item: item, onUpdate: onUpdate).contextMenu { Button(role: .destructive) { onDelete(item) } label: { Label("Delete", systemImage: "trash") } } } } } } }
}

struct GroceryRow: View {
    let item: GroceryItem; let onUpdate: (GroceryItem) -> Void
    var body: some View { HStack(spacing: 12) { Button { var changed = item; changed.isDone.toggle(); onUpdate(changed) } label: { Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(item.isDone ? .green : .secondary) }.buttonStyle(.plain).accessibilityLabel(item.isDone ? "Mark \(item.name) unbought" : "Mark \(item.name) bought")
        VStack(alignment: .leading, spacing: 4) { HStack { Text(item.name).strikethrough(item.isDone).font(.body.weight(.semibold)); if item.isFavourite { Image(systemName: "heart.fill").font(.caption).foregroundStyle(.pink) } }; HStack(spacing: 6) { Text(item.category); Text("•"); Text(item.isNotUrgent ? "Not urgent" : "Today") }.font(.caption).foregroundStyle(.secondary) }
        Spacer(); Stepper("Quantity", value: Binding(get: { item.quantity }, set: { qty in var changed = item; changed.quantity = qty; onUpdate(changed) }), in: 1...99).labelsHidden(); Avatar(member: item.owner, size: 25) }.padding(12).background(Color(uiColor: .systemBackground).opacity(item.isDone ? 0.58 : 1), in: RoundedRectangle(cornerRadius: 17)) }
}

struct Avatar: View { let member: HouseholdMember; let size: CGFloat; var body: some View { Text(String(member.name.prefix(1))).font(.system(size: size * 0.42, weight: .bold)).foregroundStyle(.white).frame(width: size, height: size).background(member.color.gradient, in: Circle()) } }
struct LiveShoppingCard: View { let sessions: [ShoppingSession]; var body: some View { HStack { Image(systemName: "dot.radiowaves.left.and.right").symbolEffect(.pulse).foregroundStyle(.white).padding(10).background(.indigo, in: Circle()); VStack(alignment: .leading) { Text("Shopping now").font(.caption.weight(.bold)).textCase(.uppercase).foregroundStyle(.indigo); Text(sessions.map { "\($0.member.name) at \($0.shopName)" }.joined(separator: " · ")).font(.subheadline.weight(.semibold)) }; Spacer() }.padding(14).background(.indigo.opacity(0.10), in: RoundedRectangle(cornerRadius: 18)) }

struct AddItemSheet: View { let defaultShop: Shop; let onAdd: (String) -> Bool; @Environment(\.dismiss) private var dismiss; @State private var name = ""; @State private var duplicate = false; var body: some View { NavigationStack { VStack(alignment: .leading, spacing: 20) { Text("A little thing, or the whole meal.").font(.title2.bold()); TextField("What do you need?", text: $name).textFieldStyle(.roundedBorder).font(.title3).submitLabel(.done).onSubmit(add); if duplicate { Label("That’s already on the unfinished list.", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange) }; Text("Suggestions").font(.headline); FlowLayout(items: ["Eggs", "Tomatoes", "Chicken", "Sparkling water"]) { suggestion in Button(suggestion) { name = suggestion }.buttonStyle(.bordered) }; Spacer() }.padding().navigationTitle("Add item").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Add", action: add).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty) }; ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } } } }; private func add() { if onAdd(name) { dismiss() } else { duplicate = true } } }

struct FlowLayout<Content: View>: View { let items: [String]; @ViewBuilder let content: (String) -> Content; var body: some View { LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 8)], alignment: .leading, spacing: 8) { ForEach(items, id: \.self, content: content) } } }

struct ShoppingView: View { @EnvironmentObject private var demo: DemoEnvironment; @Environment(\.dismiss) private var dismiss; @State private var grouping = true; @State private var adding = false; var body: some View { NavigationStack { VStack(spacing: 0) { if !demo.sessions.isEmpty { LiveShoppingCard(sessions: demo.sessions).padding() }; GroceryList(items: demo.shopping.items.filter { $0.shopID == demo.selectedShopID || $0.shopID == "any" }, selectedShopID: "any", onUpdate: demo.shopping.update, onDelete: demo.shopping.delete).padding(.horizontal); Spacer() }.navigationTitle(demo.selectedShop.name).toolbar { ToolbarItem(placement: .topBarLeading) { Button("Stop") { demo.sessions = []; dismiss() }.foregroundStyle(.red) }; ToolbarItemGroup(placement: .topBarTrailing) { Button { grouping.toggle() } label: { Image(systemName: grouping ? "square.grid.2x2" : "list.bullet") }; Button { adding = true } label: { Image(systemName: "plus") } } }.sheet(isPresented: $adding) { AddItemSheet(defaultShop: demo.selectedShop, onAdd: { demo.shopping.add(name: $0, shopID: demo.selectedShopID) != nil }) } }.onAppear { if demo.selectedShopID == "any" { demo.selectedShopID = "woolworths" }; if demo.sessions.isEmpty { demo.sessions = [ShoppingSession(member: demo.shopping.members[1], shopName: "Coles")] } } } }

struct PantryView: View { @EnvironmentObject private var demo: DemoEnvironment; @Environment(\.dismiss) private var dismiss; let catalogue = [("🥫", "Tinned tomatoes"), ("🧈", "Butter"), ("🧼", "Hand soap"), ("🍚", "Rice"), ("🫒", "Olive oil"), ("🧻", "Paper towel")]; var body: some View { NavigationStack { ScrollView { VStack(alignment: .leading, spacing: 22) { Text("A gentle nudge before things run out.").font(.title2.bold()); ForEach(demo.pantry.magnets) { magnet in HStack { Text(magnet.emoji).font(.title2); VStack(alignment: .leading) { Text(magnet.name).fontWeight(.semibold); Text(magnet.daysLeft < 0 ? "Needs restock" : "About \(magnet.daysLeft) days left").font(.caption).foregroundStyle(magnet.daysLeft < 0 ? .orange : .secondary) }; Spacer(); Button { _ = demo.shopping.add(name: magnet.name, shopID: demo.selectedShopID) } label: { Image(systemName: "plus.circle.fill").font(.title2) } }.padding().background(.background, in: RoundedRectangle(cornerRadius: 18)) }; Text("Add a pantry staple").font(.headline); LazyVGrid(columns: [GridItem(.adaptive(minimum: 150))]) { ForEach(catalogue, id: \.1) { emoji, name in Button { if !demo.pantry.magnets.contains(where: { $0.name == name }) { demo.pantry.magnets.append(PantryMagnet(name: name, emoji: emoji, daysLeft: 7)) } } label: { Label(name, systemImage: "plus").frame(maxWidth: .infinity).padding().background(.background, in: RoundedRectangle(cornerRadius: 15)) }.buttonStyle(.plain) } } }.padding() }.background(Color(uiColor: .systemGroupedBackground)).navigationTitle("Pantry").toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } } } }

struct HouseholdView: View { @EnvironmentObject private var demo: DemoEnvironment; @Environment(\.dismiss) private var dismiss; var body: some View { NavigationStack { List { Section { HStack { Image(systemName: "house.fill").foregroundStyle(.indigo).frame(width: 36); VStack(alignment: .leading) { Text("The Martins").fontWeight(.semibold); Text("Home group · Trial day 6 of 14").font(.caption).foregroundStyle(.secondary) } }; Label("Invite code: MARTINS24", systemImage: "qrcode") } header: { Text("Your household") }; Section("People") { ForEach(demo.shopping.members) { member in HStack { Avatar(member: member, size: 40); Text(member.name); Spacer(); if member.isOwner { Text("Owner").font(.caption.weight(.semibold)).foregroundStyle(.secondary) } } } }; Section { Button("Join another household", systemImage: "person.badge.plus") {}; Button("Manage HOME+", systemImage: "sparkles") {} } }.navigationTitle("Household").toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } } } }

struct SettingsView: View { @EnvironmentObject private var demo: DemoEnvironment; @Environment(\.dismiss) private var dismiss; var body: some View { NavigationStack { List { Section("Household") { NavigationLink("Shops") { ShopsView() }; LabeledContent("Country", value: "Australia") }; Section("Demo environment") { Label("Mock data only", systemImage: "testtube.2").foregroundStyle(.indigo); Text("Changes live only for this preview session and are never sent anywhere.").font(.footnote).foregroundStyle(.secondary) }; Section("About") { Link("Privacy", destination: URL(string: "https://example.com")!); Text("Grocery Master Phoenix · Demo") } }.navigationTitle("Settings").toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } } } }
struct ShopsView: View { @EnvironmentObject private var demo: DemoEnvironment; var body: some View { List { Section("Always available") { Label("Any", systemImage: "sparkles") }; Section("Australian shops") { ForEach(demo.shops.dropFirst()) { shop in HStack { Image(systemName: shop.symbol).foregroundStyle(shop.color); Text(shop.name); Spacer(); Text("\(demo.count(for: shop))").foregroundStyle(.secondary) } } }; Section { Button("Add custom shop", systemImage: "plus") {} } }.navigationTitle("Shops") } }

}
}
}
}
