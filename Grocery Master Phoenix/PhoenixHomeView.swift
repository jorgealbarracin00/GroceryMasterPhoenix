import SwiftUI

struct PhoenixHomeView: View {
    private enum ExpandedDrawer { case pantry, buyAgain }
    @EnvironmentObject private var demo: DemoEnvironment
    @State private var showingAdd = false
    @State private var showingPantry = false
    @State private var showingHousehold = false
    @State private var ninjaVisible = false
    @State private var ninjaOffsetX: CGFloat = -110
    @State private var ninjaOffsetY: CGFloat = 0
    @State private var ninjaTravelWidth: CGFloat = 500
    @State private var choosingShop = false
    @State private var shoppingMode = false
    @State private var editingShops = false
    @State private var addingPantryMagnetIDs: Set<UUID> = []
    @State private var expandedDrawer: ExpandedDrawer?

    var body: some View {
        NavigationStack {
            ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        PhoenixHomeHeader(showingHousehold: $showingHousehold)
                        if !demo.sessions.isEmpty { ShoppingNowBanner(session: demo.sessions[0]) }
                        shopSelector
                    kitchenDrawers
                    livingList
                    startShopping
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 42)
            }
            .background(KitchenBackground().ignoresSafeArea())
            .sheet(isPresented: $showingAdd) {
                LiveShoppingCard.AddItemSheet(defaultShop: demo.selectedShop) {
                    demo.shopping.add(name: $0, shopID: demo.selectedShopID) != nil
                }
            }
            .sheet(isPresented: $showingPantry) {
                PhoenixPantryView()
                    .presentationBackground { KitchenBackground(.pantry) }
            }
            .sheet(isPresented: $showingHousehold) {
                HouseholdDetailView()
                    .presentationBackground { KitchenBackground(.pantry) }
            }
            .confirmationDialog("Where are you shopping today?", isPresented: $choosingShop, titleVisibility: .visible) {
                ForEach(demo.shops) { shop in
                    Button(shop.name) {
                        demo.selectedShopID = shop.id == "any" ? "woolworths" : shop.id
                        demo.sessions = [ShoppingSession(member: demo.shopping.members[0], shopName: shop.name)]
                        shoppingMode = true
                    }
                }
            } message: { Text("Your household will see where you are shopping.") }
            .fullScreenCover(isPresented: $shoppingMode) { FocusedShoppingMode() }
            .sheet(isPresented: $editingShops) { ShopEditorView() }
            .task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(14))
                    guard !Task.isCancelled else { return }
                    await runNinja()
                }
            }
            .overlay {
                GeometryReader { proxy in
                    Color.clear.onAppear { ninjaTravelWidth = proxy.size.width + 110 }
                        .onChange(of: proxy.size.width) { _, width in ninjaTravelWidth = width + 110 }
                    if ninjaVisible { NinjaCameo().offset(x: ninjaOffsetX, y: ninjaOffsetY).allowsHitTesting(false).accessibilityHidden(true) }
                }
                .allowsHitTesting(false)
            }
            .safeAreaInset(edge: .bottom) {
                QuickAddField(shop: demo.selectedShop) { showingAdd = true }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .background(.ultraThinMaterial)
            }
        }
    }

    @MainActor private func runNinja() async {
        ninjaOffsetX = -110
        ninjaOffsetY = CGFloat.random(in: -150...150)
        ninjaVisible = true
        try? await Task.sleep(for: .milliseconds(80))
        withAnimation(.linear(duration: 3.4)) {
            ninjaOffsetX = ninjaTravelWidth
            ninjaOffsetY += CGFloat.random(in: -75...75)
        }
        try? await Task.sleep(for: .seconds(3.5))
        ninjaVisible = false
    }

    private var shopSelector: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Where are we shopping?").font(.headline)
                Spacer()
                Button("Edit shops") { editingShops = true }.font(.caption.weight(.semibold))
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(demo.shops) { shop in
                        ShopCard(shop: shop, count: demo.count(for: shop), isSelected: demo.selectedShopID == shop.id) {
                            withAnimation(.smooth(duration: 0.22)) { demo.selectedShopID = shop.id }
                        }
                    }
                }
                .padding(.vertical, 1)
            }
        }
    }

    private var kitchenDrawers: some View {
        VStack(spacing: 12) {
            KitchenDrawer(title: "Pantry", icon: "archivebox", tint: .green, badge: visibleMagnets.count, expanded: expandedDrawer == .pantry) {
                PantryDrawerContent(magnets: visibleMagnets) { magnet in
                    withAnimation(.linear(duration: 0.01)) { addingPantryMagnetIDs.insert(magnet.id) }
                    _ = demo.shopping.add(name: magnet.name, shopID: demo.selectedShopID)
                }
            } action: { toggle(.pantry) }
            KitchenDrawer(title: "Buy Again", icon: "arrow.clockwise", tint: .indigo, badge: nil, expanded: expandedDrawer == .buyAgain) {
                BuyAgainDrawerContent { name in _ = demo.shopping.add(name: name, shopID: demo.selectedShopID) }
            } action: { toggle(.buyAgain) }
        }
    }

    private var livingList: some View {
        VStack(alignment: .leading, spacing: 12) {
            PhoenixSectionHeader(
                title: "Living list",
                detail: "\(demo.shopping.items.filter { !$0.isDone }.count) to find"
            )
            LazyVStack(spacing: 7) {
                ForEach(visibleItems) { item in
                    PhoenixGroceryRow(item: item, onUpdate: demo.shopping.update, onDelete: demo.shopping.delete, onRestore: demo.shopping.restore)
                        .transition(.asymmetric(insertion: .opacity.combined(with: .move(edge: .top)), removal: .opacity.combined(with: .scale(scale: 0.96))))
                }
            }
            .animation(.snappy(duration: 0.28), value: visibleItems)
        }
    }

    private var visibleItems: [GroceryItem] {
        demo.shopping.items
            .filter { demo.selectedShopID == "any" || $0.shopID == "any" || $0.shopID == demo.selectedShopID }
            .sorted { !$0.isDone && $1.isDone }
    }
    private var visibleMagnets: [PantryMagnet] { demo.pantry.magnets.filter { magnet in !addingPantryMagnetIDs.contains(magnet.id) && !demo.shopping.items.contains(where: { !$0.isDone && $0.name.localizedCaseInsensitiveCompare(magnet.name) == .orderedSame }) } }
    private func toggle(_ drawer: ExpandedDrawer) { withAnimation(.easeInOut(duration: 0.25)) { expandedDrawer = expandedDrawer == drawer ? nil : drawer } }

    private var pantryPulse: some View {
        VStack(alignment: .leading, spacing: 12) {
            PhoenixSectionHeader(title: "Pantry pulse", detail: "A little ahead of empty") {
                Button("See all") { showingPantry = true }
                    .font(.subheadline.weight(.semibold))
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(demo.pantry.magnets.filter { magnet in !addingPantryMagnetIDs.contains(magnet.id) && !demo.shopping.items.contains(where: { !$0.isDone && $0.name.localizedCaseInsensitiveCompare(magnet.name) == .orderedSame }) }) { magnet in
                        PantryCard(magnet: magnet) {
                            withAnimation(.snappy(duration: 0.18)) { addingPantryMagnetIDs.insert(magnet.id) }
                            _ = demo.shopping.add(name: magnet.name, shopID: demo.selectedShopID)
                        }
                    }
                }
            }
        }
    }

    private var buyAgain: some View {
        VStack(alignment: .leading, spacing: 12) {
            PhoenixSectionHeader(title: "Buy again", detail: "Your regulars")
            HStack(spacing: 10) {
                ForEach([("🥛", "Oat milk", "2 weeks ago"), ("🍋", "Lemons", "Last week"), ("🧻", "Paper towel", "Often")], id: \.1) { item in
                    BuyAgainCard(emoji: item.0, name: item.1, note: item.2) {
                        _ = demo.shopping.add(name: item.1, shopID: demo.selectedShopID)
                    }
                }
            }
        }
    }

    private var startShopping: some View {
        Button {
            if demo.selectedShopID == "any" { choosingShop = true }
            else {
                demo.sessions = [ShoppingSession(member: demo.shopping.members[0], shopName: demo.selectedShop.name)]
                shoppingMode = true
            }
        } label: {
            Label("Start shopping", systemImage: "cart.fill")
                .font(.headline.weight(.bold))
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .foregroundStyle(.white)
                .background(PhoenixPalette.accent, in: Capsule())
                .shadow(color: PhoenixPalette.accent.opacity(0.28), radius: 10, y: 6)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Start shopping")
    }
}

private enum PhoenixPalette {
    static let canvas = Color(uiColor: .systemGroupedBackground)
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
    static let accent = Color.indigo
}

private struct ShoppingNowBanner: View {
    let session: ShoppingSession
    @State private var pulsing = false
    @State private var beaconOffset: CGFloat = -80
    var body: some View {
        ZStack {
            LinearGradient(colors: [.clear, .orange.opacity(0.34), .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: 120).offset(x: beaconOffset).blur(radius: 7)
            HStack(spacing: 10) {
                AvatarBadge(member: session.member, size: 30, online: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(session.member.name) is shopping at \(session.shopName)")
                        .font(.subheadline.weight(.bold))
                    Text("Live household shopping").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "dot.radiowaves.left.and.right").foregroundStyle(.orange).symbolEffect(.pulse, options: .repeating)
            }
        }
        .padding(11)
        .background(Color.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.orange.opacity(pulsing ? 0.75 : 0.25), lineWidth: pulsing ? 1.5 : 1))
        .shadow(color: .orange.opacity(pulsing ? 0.34 : 0.08), radius: pulsing ? 13 : 3)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onAppear {
            withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { pulsing = true }
            withAnimation(.linear(duration: 1.4).repeatForever(autoreverses: false)) { beaconOffset = 360 }
        }
        .accessibilityLabel("\(session.member.name) is shopping at \(session.shopName)")
    }
}

private struct KitchenDrawer<Content: View>: View {
    let title, icon: String; let tint: Color; let badge: Int?; let expanded: Bool
    @ViewBuilder let content: () -> Content; let action: () -> Void
    var body: some View {
        VStack(spacing: 0) {
            Button(action: action) {
                VStack(spacing: 4) {
                    HStack(spacing: 11) {
                        Image(systemName: icon).font(.title3.weight(.semibold))
                        Text(title).font(.headline.weight(.semibold))
                        if let badge, badge > 0 { Text("\(badge)").font(.caption.bold()).foregroundStyle(.white).frame(width: 22, height: 22).background(tint, in: Circle()) }
                        Spacer()
                        Image(systemName: expanded ? "chevron.down" : "chevron.right").font(.caption.weight(.bold))
                    }
                    Capsule().fill(tint.opacity(0.28)).frame(width: 47, height: 4)
                }
                .foregroundStyle(tint).padding(.horizontal, 17).frame(maxWidth: .infinity).frame(height: 64)
                .contentShape(Rectangle())
            }.buttonStyle(.plain)
            if expanded {
                VStack(spacing: 8) { content() }
                    .padding(.horizontal, 14).padding(.bottom, 12)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .background(tint.opacity(expanded ? 0.16 : 0.11), in: RoundedRectangle(cornerRadius: 19, style: .continuous))
        .overlay(alignment: .top) { RoundedRectangle(cornerRadius: 19).stroke(.white.opacity(0.75), lineWidth: 1) }
        .shadow(color: tint.opacity(expanded ? 0.20 : 0.12), radius: expanded ? 8 : 4, y: expanded ? 5 : 3)
        .animation(.easeInOut(duration: 0.25), value: expanded)
    }
}

private struct PantryDrawerContent: View {
    let magnets: [PantryMagnet]; let add: (PantryMagnet) -> Void
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 9) {
                ForEach(magnets) { magnet in
                    Button { add(magnet) } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(magnet.emoji).font(.title3)
                            Text(magnet.name).foregroundStyle(.primary).font(.caption.weight(.semibold)).lineLimit(1)
                            Text(magnet.daysLeft < 0 ? "Restock" : "\(magnet.daysLeft)d left").font(.caption2).foregroundStyle(magnet.daysLeft < 0 ? .orange : .secondary)
                        }
                        .frame(width: 92, alignment: .leading).padding(9)
                        .background(.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 13))
                    }.buttonStyle(.plain)
                }
            }
        }
        Text("See all Pantry →").font(.caption.weight(.semibold)).foregroundStyle(.green).frame(maxWidth: .infinity, alignment: .trailing).padding(.top, 2)
    }
}

private struct BuyAgainDrawerContent: View {
    let add: (String) -> Void
    @State private var names = ["Oat milk", "Paper towels", "Eggs", "Lemons"]
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 9) {
                ForEach(names, id: \.self) { name in
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) { names.removeAll { $0 == name }; add(name) }
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(icon(for: name)).font(.title3)
                            Text(name).font(.caption.weight(.semibold)).foregroundStyle(.primary).lineLimit(1)
                            Text(lastBought(for: name)).font(.caption2).foregroundStyle(.secondary)
                        }
                        .frame(width: 98, alignment: .leading).padding(9)
                        .background(.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 13))
                    }.buttonStyle(.plain).accessibilityLabel("Add \(name)")
                }
            }
        }
        Text("See all Buy Again →").font(.caption.weight(.semibold)).foregroundStyle(.indigo).frame(maxWidth: .infinity, alignment: .trailing).padding(.top, 2)
    }
    private func icon(for name: String) -> String { switch name { case "Oat milk": "🥛"; case "Eggs": "🥚"; case "Lemons": "🍋"; default: "🧻" } }
    private func lastBought(for name: String) -> String { name == "Eggs" ? "Last week" : name == "Lemons" ? "2 weeks ago" : "Recently" }
}

private struct PhoenixHomeHeader: View {
    @EnvironmentObject private var demo: DemoEnvironment
    @Binding var showingHousehold: Bool
    @State private var showingSettings = false

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Good afternoon")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text("The Martins")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .tracking(-0.5)
            }
            Spacer()
            Button { showingHousehold = true } label: {
                HStack(spacing: -7) {
                    ForEach(demo.shopping.members.prefix(3)) { member in
                        AvatarBadge(member: member, size: 34, online: member.id != "sam")
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open household")
            .padding(.trailing, 8)
            Button { showingSettings = true } label: {
                Image(systemName: "gearshape")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 40, height: 40)
                    .background(PhoenixPalette.card, in: Circle())
            }
            .accessibilityLabel("Settings and household management")
        }
        .sheet(isPresented: $showingSettings) {
            PhoenixSettingsView()
        }
    }
}

private struct PhoenixSectionHeader<Trailing: View>: View {
    let title: String
    let detail: String
    @ViewBuilder let trailing: () -> Trailing
    init(title: String, detail: String, @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }) {
        self.title = title; self.detail = detail; self.trailing = trailing
    }
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.title3.weight(.bold))
            Spacer()
            Text(detail).font(.subheadline).foregroundStyle(.secondary)
            trailing()
        }
    }
}

private struct ShopCard: View {
    let shop: Shop; let count: Int; let isSelected: Bool; let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: shop.symbol).font(.subheadline.weight(.bold))
                    Spacer()
                    Text("\(count)").font(.caption2.weight(.bold)).monospacedDigit()
                        .frame(minWidth: 18, minHeight: 18)
                        .background(isSelected ? shop.color.opacity(0.18) : .black.opacity(0.05), in: Capsule())
                }
                Text(shop.name).font(.subheadline.weight(.semibold)).lineLimit(1)
            }
            .foregroundStyle(isSelected ? shop.color : .primary)
            .frame(width: 90, height: 54, alignment: .leading)
            .padding(.horizontal, 11)
            .background(shop.color.opacity(isSelected ? 0.26 : 0.14), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(isSelected ? shop.color.opacity(0.65) : .clear, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(shop.name), \(count) items")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct QuickAddField: View {
    let shop: Shop; let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: "plus").font(.body.weight(.bold)).foregroundStyle(.white)
                    .frame(width: 32, height: 32).background(PhoenixPalette.accent, in: Circle())
                Text("Add to \(shop.name)").font(.body.weight(.medium)).foregroundStyle(.primary)
                Spacer()
                Image(systemName: "mic.fill").font(.subheadline).foregroundStyle(.tertiary)
                    .frame(width: 36, height: 36)
            }
            .padding(.leading, 12).padding(.trailing, 6).frame(height: 58)
            .background(PhoenixPalette.card, in: RoundedRectangle(cornerRadius: 19, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Add a grocery item")
    }
}

private struct PhoenixGroceryRow: View {
    @EnvironmentObject private var demo: DemoEnvironment
    let item: GroceryItem; let onUpdate: (GroceryItem) -> Void; let onDelete: (GroceryItem) -> Void; let onRestore: (GroceryItem) -> Void
    @State private var showingActions = false
    @State private var showingMove = false
    @State private var showingLabel = false
    @State private var showingEdit = false
    @State private var undoMessage: String?
    private var activeLabel: GroceryItemLabel? {
        if item.isFavourite { return .favourite }
        if item.isNotUrgent { return .nonUrgent }
        if item.isOnSaleOnly { return .onSaleOnly }
        if item.isBulkBuy { return .bulkBuy }
        return nil
    }
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    Text(item.name).font(.body.weight(.semibold)).strikethrough(item.isDone, color: .secondary)
                }
                if let activeLabel { GroceryLabelPill(label: activeLabel).transition(.opacity.combined(with: .scale(scale: 0.9))) }
                HStack(spacing: 5) {
                    Text(item.category); Circle().frame(width: 3, height: 3); Text(activeLabel == .nonUrgent ? "Later" : "Today")
                }
                .font(.caption).foregroundStyle(item.isDone ? .tertiary : .secondary)
            }
            .opacity(item.isDone ? 0.55 : 1)
            Spacer(minLength: 4)
            QuantityControl(quantity: item.quantity) { amount in
                var changed = item; changed.quantity = amount; onUpdate(changed)
            }
            Button { showingActions = true } label: { Image(systemName: "ellipsis").font(.caption.weight(.bold)).frame(width: 28, height: 30).foregroundStyle(.secondary) }
                .accessibilityLabel("More actions for \(item.name)")
            AvatarBadge(member: item.owner, size: 26, online: false)
        }
        .padding(.horizontal, 13).padding(.vertical, 12)
        .background(PhoenixPalette.card.opacity(item.isDone ? 0.72 : 1), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button { showingActions = true } label: { Label("More", systemImage: "ellipsis.circle") }.tint(.gray)
            Button { showingMove = true } label: { Label("Move", systemImage: "arrow.right.circle") }.tint(.indigo)
        }
        .contextMenu {
            Button { showingLabel = true } label: { Label("Set label", systemImage: "tag") }
            Button { showingMove = true } label: { Label("Move to another shop", systemImage: "arrow.right.circle") }
            Button { showingEdit = true } label: { Label("Edit item", systemImage: "pencil") }
            Button(role: .destructive) { delete() } label: { Label("Delete item", systemImage: "trash") }
        }
        .confirmationDialog(item.name, isPresented: $showingActions, titleVisibility: .visible) {
            Button("Set label") { showingLabel = true }
            Button("Move to another shop") { showingMove = true }
            Button("Edit item") { showingEdit = true }
            Button("Delete item", role: .destructive) { delete() }
        }
        .confirmationDialog("Set label", isPresented: $showingLabel, titleVisibility: .visible) {
            ForEach(GroceryItemLabel.allCases) { label in
                Button(label.title + (activeLabel == label ? " ✓" : "")) { setLabel(label) }
            }
            Button("Remove label", role: .destructive) { setLabel(nil) }
        }
        .confirmationDialog("Move \(item.name) to another shop", isPresented: $showingMove, titleVisibility: .visible) {
            ForEach(demo.shops.filter { $0.id != item.shopID }) { shop in
                Button(shop.name) { move(to: shop) }
            }
        } message: { Text("Currently in \(demo.shops.first(where: { $0.id == item.shopID })?.name ?? "Any")") }
        .sheet(isPresented: $showingEdit) { GroceryItemEditor(item: item, onSave: onUpdate) }
        .overlay(alignment: .bottom) {
            if let undoMessage { HStack { Text(undoMessage).font(.caption.weight(.semibold)); Button("Undo") { undo() }.font(.caption.weight(.bold)) }.padding(9).background(.black.opacity(0.82), in: Capsule()).foregroundStyle(.white).offset(y: 38).transition(.opacity) }
        }
    }
    private func setLabel(_ label: GroceryItemLabel?) { var changed = item; changed.isFavourite = label == .favourite; changed.isNotUrgent = label == .nonUrgent; changed.isOnSaleOnly = label == .onSaleOnly; changed.isBulkBuy = label == .bulkBuy; onUpdate(changed) }
    private func move(to shop: Shop) { var changed = item; changed.shopID = shop.id; onUpdate(changed); showUndo("Moved \(item.name) to \(shop.name)") }
    private func delete() { onDelete(item); showUndo("Deleted \(item.name)") }
    private func showUndo(_ text: String) { withAnimation { undoMessage = text }; Task { try? await Task.sleep(for: .seconds(4)); withAnimation { undoMessage = nil } } }
    private func undo() { if undoMessage?.hasPrefix("Deleted") == true { onRestore(item) } else { onUpdate(item) }; withAnimation { undoMessage = nil } }
}

private enum GroceryItemLabel: String, CaseIterable, Identifiable { case favourite, nonUrgent, onSaleOnly, bulkBuy; var id: String { rawValue }; var title: String { switch self { case .favourite: "Favourite"; case .nonUrgent: "Non-urgent"; case .onSaleOnly: "On sale only"; case .bulkBuy: "Bulk buy" } } }
private struct GroceryLabelPill: View { let label: GroceryItemLabel; var body: some View { Text(label.title).font(.caption2.weight(.semibold)).lineLimit(1).padding(.horizontal, 7).padding(.vertical, 3).foregroundStyle(tint).background(tint.opacity(0.12), in: Capsule()).accessibilityLabel(label.title) }; private var tint: Color { switch label { case .favourite: .pink; case .nonUrgent: .orange; case .onSaleOnly: .teal; case .bulkBuy: .indigo } } }
private struct GroceryItemEditor: View { let item: GroceryItem; let onSave: (GroceryItem) -> Void; @Environment(\.dismiss) private var dismiss; @State private var name = ""; var body: some View { NavigationStack { Form { TextField("Item name", text: $name) }.onAppear { name = item.name }.navigationTitle("Edit item").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Save") { var changed = item; changed.name = name.trimmingCharacters(in: .whitespacesAndNewlines); onSave(changed); dismiss() } }; ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } } } } }

private struct QuantityControl: View {
    let quantity: Int; let onChange: (Int) -> Void
    var body: some View {
        HStack(spacing: 7) {
            Button { onChange(max(1, quantity - 1)) } label: { Image(systemName: "minus").font(.caption.weight(.bold)) }
            Text("\(quantity)").font(.caption.weight(.bold)).monospacedDigit().frame(minWidth: 11)
            Button { onChange(quantity + 1) } label: { Image(systemName: "plus").font(.caption.weight(.bold)) }
        }
        .foregroundStyle(.secondary).padding(.horizontal, 8).frame(height: 30)
        .background(.black.opacity(0.045), in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Quantity \(quantity)")
        .accessibilityAdjustableAction { direction in onChange(direction == .increment ? quantity + 1 : max(1, quantity - 1)) }
    }
}

private struct AvatarBadge: View {
    let member: HouseholdMember; let size: CGFloat; let online: Bool
    var body: some View {
        Text(String(member.name.prefix(1))).font(.system(size: size * 0.42, weight: .bold))
            .foregroundStyle(.white).frame(width: size, height: size).background(member.color.gradient, in: Circle())
            .overlay(alignment: .bottomTrailing) {
                if online { Circle().fill(.green).frame(width: 9, height: 9).overlay(Circle().stroke(PhoenixPalette.canvas, lineWidth: 1.5)) }
            }
            .overlay(Circle().stroke(PhoenixPalette.canvas, lineWidth: 2))
    }
}

private struct PantryCard: View {
    let magnet: PantryMagnet; let action: () -> Void
    private var urgent: Bool { magnet.daysLeft < 0 }
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 3) {
                Circle().fill(urgent ? Color.orange : Color.teal).frame(width: 7, height: 7).frame(maxWidth: .infinity, alignment: .top)
                Text(magnet.emoji).font(.title3)
                Text(magnet.name).font(.subheadline.weight(.semibold)).foregroundStyle(.primary).lineLimit(1)
                Text(urgent ? "Needs restock" : "About \(magnet.daysLeft) days left")
                    .font(.caption.weight(.medium)).foregroundStyle(urgent ? .orange : .secondary)
            }
            .frame(width: 104, alignment: .leading).padding(8)
            .background((urgent ? Color.orange : Color.teal).opacity(0.10), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .rotationEffect(.degrees(urgent ? -2 : 2))
        }.buttonStyle(.plain)
    }
}

private struct FocusedShoppingMode: View {
    @EnvironmentObject private var demo: DemoEnvironment
    @Environment(\.dismiss) private var dismiss
    @State private var purchased: Set<UUID> = []
    var shopItems: [GroceryItem] { demo.shopping.items.filter { !$0.isDone && $0.shopID == demo.selectedShopID } }
    var anyItems: [GroceryItem] { demo.shopping.items.filter { !$0.isDone && $0.shopID == "any" } }
    var shoppingShops: [Shop] { demo.shops.filter { $0.id != "any" } }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    LiveShoppingCard(sessions: demo.sessions).padding(.bottom, 4)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 9) {
                            ForEach(shoppingShops) { shop in
                                Button {
                                    withAnimation(.smooth(duration: 0.2)) {
                                        demo.selectedShopID = shop.id
                                        demo.sessions = [ShoppingSession(member: demo.shopping.members[0], shopName: shop.name)]
                                    }
                                } label: {
                                    Label(shop.name, systemImage: shop.symbol)
                                        .font(.subheadline.weight(.semibold))
                                        .padding(.horizontal, 13).frame(height: 38)
                                        .foregroundStyle(shop.color)
                                        .background(demo.selectedShopID == shop.id ? shop.color.opacity(0.16) : Color(uiColor: .systemBackground).opacity(0.8), in: Capsule())
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                    Text("\(shopItems.count + anyItems.count) items to find").font(.headline).foregroundStyle(.secondary)
                    ForEach(shopItems) { item in shoppingRow(item) }
                    if !anyItems.isEmpty {
                        HStack { Text("Any shop").font(.headline); Spacer(); Text("Pick these up here if you can").font(.caption).foregroundStyle(.secondary) }.padding(.top, 10)
                        ForEach(anyItems) { item in shoppingRow(item) }
                    }
                    if shopItems.isEmpty && anyItems.isEmpty {
                        ContentUnavailableView("All set", systemImage: "checkmark.circle", description: Text("Nothing left for this shop."))
                    }
                }.padding(20)
            }
            .background(KitchenBackground(.pantry).ignoresSafeArea())
            .navigationTitle(demo.selectedShop.name)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Stop shopping") { demo.sessions = []; dismiss() }.foregroundStyle(.red) } }
        }
    }
    @ViewBuilder private func shoppingRow(_ item: GroceryItem) -> some View {
                        HStack(spacing: 16) {
                            Button { purchase(item) } label: {
                                Image(systemName: purchased.contains(item.id) ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 38, weight: .medium)).foregroundStyle(purchased.contains(item.id) ? .green : .secondary)
                            }.buttonStyle(.plain).accessibilityLabel("Mark \(item.name) as purchased")
                            VStack(alignment: .leading, spacing: 4) { Text(item.name).font(.title3.weight(.bold)); Text("\(item.quantity) · \(item.category)").font(.subheadline).foregroundStyle(.secondary) }
                            Spacer()
                        }
                        .padding(16).background(.background.opacity(0.92), in: RoundedRectangle(cornerRadius: 20))
                        .opacity(purchased.contains(item.id) ? 0.45 : 1)
    }
    private func purchase(_ item: GroceryItem) {
        if purchased.contains(item.id) {
            withAnimation(.snappy) { purchased.remove(item.id) }
            return
        }
        withAnimation(.snappy) { purchased.insert(item.id) }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        Task {
            try? await Task.sleep(for: .seconds(5))
            guard purchased.contains(item.id) else { return }
            var changed = item; changed.isDone = true; demo.shopping.update(changed)
        }
    }
}

private struct BuyAgainCard: View {
    let emoji, name, note: String; let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                Text(emoji).font(.title3)
                Text(name).font(.caption.weight(.semibold)).foregroundStyle(.primary).lineLimit(1)
                HStack { Text(note).font(.caption2).foregroundStyle(.secondary); Spacer(); Image(systemName: "plus").font(.caption.bold()).foregroundStyle(PhoenixPalette.accent) }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(9)
            .background(PhoenixPalette.card, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        }.buttonStyle(.plain)
    }
}

private struct ShopEditorView: View {
    @EnvironmentObject private var demo: DemoEnvironment
    @Environment(\.dismiss) private var dismiss
    @State private var customName = ""
    private let australianCatalogue = [
        Shop(id: "woolworths", name: "Woolworths", symbol: "leaf.fill", color: .green),
        Shop(id: "coles", name: "Coles", symbol: "c.circle.fill", color: .red),
        Shop(id: "aldi", name: "ALDI", symbol: "cart.fill", color: .blue),
        Shop(id: "costco", name: "Costco", symbol: "cart.fill", color: .red),
        Shop(id: "iga", name: "IGA", symbol: "basket.fill", color: .orange)
    ]
    var body: some View {
        NavigationStack {
            List {
                Section("Available everywhere") { Label("Any", systemImage: "sparkles").foregroundStyle(.secondary) }
                Section("Australia") {
                    ForEach(australianCatalogue) { shop in
                        Toggle(isOn: binding(for: shop)) {
                            Label(shop.name, systemImage: shop.symbol).foregroundStyle(shop.color)
                        }
                    }
                }
                Section("Add a custom shop") {
                    HStack {
                        TextField("Shop name", text: $customName)
                        Button("Add") { addCustom() }.disabled(customName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                Section { Text("In this demo, shop choices are shared immediately with the household. The country catalogue is local mock data and can expand later.").font(.footnote).foregroundStyle(.secondary) }
            }
            .scrollContentBackground(.hidden).background(KitchenBackground(.pantry))
            .navigationTitle("Edit shops")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
    private func binding(for shop: Shop) -> Binding<Bool> {
        Binding(get: { demo.shops.contains(where: { $0.id == shop.id }) }, set: { enabled in
            if enabled { if !demo.shops.contains(where: { $0.id == shop.id }) { demo.shops.append(shop) } }
            else { demo.shops.removeAll { $0.id == shop.id }; if demo.selectedShopID == shop.id { demo.selectedShopID = "any" } }
        })
    }
    private func addCustom() {
        let name = customName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        demo.shops.append(Shop(id: "custom-\(UUID().uuidString)", name: name, symbol: "storefront.fill", color: .purple))
        customName = ""
    }
}

private struct PhoenixPantryView: View {
    @EnvironmentObject private var demo: DemoEnvironment
    @Environment(\.dismiss) private var dismiss
    private let sections: [(String, [(String, String)])] = [
        ("Fresh", [("🥛", "Oat milk"), ("🍌", "Bananas"), ("🥚", "Eggs"), ("🧀", "Cheese")]),
        ("Cupboard", [("🍚", "Rice"), ("🍝", "Pasta"), ("🥫", "Tomatoes"), ("🫒", "Olive oil")]),
        ("Home", [("🧻", "Paper towel"), ("🧼", "Hand soap"), ("☕️", "Coffee beans"), ("🧽", "Dish soap")])
    ]
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text("Keep a gentle eye on the things that run out.").font(.subheadline).foregroundStyle(.secondary)
                    if !demo.pantry.magnets.isEmpty {
                        PhoenixSectionHeader(title: "Active magnets", detail: "\(demo.pantry.magnets.count)")
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(demo.pantry.magnets) { magnet in
                                    PantryCard(magnet: magnet) { _ = demo.shopping.add(name: magnet.name, shopID: demo.selectedShopID) }
                                }
                            }
                        }
                    }
                    ForEach(sections, id: \.0) { section in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(section.0).font(.headline)
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 10)], spacing: 10) {
                                ForEach(section.1, id: \.1) { item in
                                    Button {
                                        if !demo.pantry.magnets.contains(where: { $0.name == item.1 }) {
                                            demo.pantry.magnets.insert(PantryMagnet(name: item.1, emoji: item.0, daysLeft: 7), at: 0)
                                        }
                                    } label: {
                                        VStack(spacing: 7) {
                                            Text(item.0).font(.title2)
                                            Text(item.1).font(.caption.weight(.semibold)).foregroundStyle(.primary).lineLimit(2).multilineTextAlignment(.center)
                                        }
                                        .frame(maxWidth: .infinity, minHeight: 82)
                                        .background(PhoenixPalette.card.opacity(0.92), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                    }.buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }.padding(20)
            }
            .background(KitchenBackground(.pantry).ignoresSafeArea())
            .navigationTitle("Pantry")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
        }
    }
}

private struct NinjaCameo: View {
    var body: some View {
        MascotImage()
            .frame(width: 74, height: 74)
            .rotationEffect(.degrees(-3))
            .shadow(color: .black.opacity(0.14), radius: 7, y: 4)
            .accessibilityHidden(true)
    }
}

private struct MascotImage: View {
    var body: some View {
        Group {
            if let url = Bundle.main.url(forResource: "grocery-ninja-mascot", withExtension: "png"),
               let image = UIImage(contentsOfFile: url.path) {
                Image(uiImage: image).resizable().scaledToFit()
            }
        }
    }
}
