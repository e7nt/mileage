import MileageCore
import SwiftUI

/// Keep the provider's navigation inside one native sheet, including browser sign-in.
struct ProviderSheet: View {
    let store: UsageStore
    let provider: ProviderID
    let defaultKey: String
    @Environment(\.dismiss) private var dismiss
    @ViewState private var adding: AddAccountFlow?
    @ViewState private var editing: Account?
    @ViewState private var selection: UUID?
    @ViewState private var confirmRemoval = false
    @ViewState private var failure: String?

    init(store: UsageStore, provider: ProviderID, defaultKey: String) {
        self.store = store
        self.provider = provider
        self.defaultKey = defaultKey
        let needsAccount = store.states(for: provider).isEmpty
        _adding = ViewState(initialValue: needsAccount ? AddAccountFlow(provider: provider) : nil)
    }

    private var accounts: [UsageStore.AccountState] { store.states(for: provider) }
    private var selected: Account? {
        accounts.first { $0.id == selection }?.account ?? accounts.first?.account
    }

    var body: some View {
        Group {
            if let adding {
                AddAccountSheet(flow: adding, store: store, defaultKey: defaultKey) {
                    self.adding = nil
                    if accounts.isEmpty { dismiss() }
                }
            } else if let editing {
                EditAccountSheet(store: store, account: editing, defaultKey: defaultKey) {
                    self.editing = nil
                }
            } else {
                manager
            }
        }
    }

    private var manager: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(provider.displayName) accounts").sheetHeading()
            Text("Accounts").padding(.bottom, 14)
            ScrollView {
                VStack(spacing: 7) {
                    ForEach(accounts) { state in
                        accountRow(state)
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(149, max(0, CGFloat(accounts.count * 39 - 7))))
            if !provider.localOnly {
                Button("Add Account…") { adding = AddAccountFlow(provider: provider) }
                    .buttonStyle(SetupButton(width: 140))
                    .padding(.top, 18)
            } else {
                Text(provider == .antigravity
                     ? "Mileage reads your local agy usage report. Antigravity reports quota windows only."
                     : "Mileage checks Grok Bot every five minutes. A matching agent sign-in enables live usage and reset details.")
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 18)
            }
            Text(failure ?? "Select an account to edit or remove.")
                .foregroundStyle(failure == nil ? Color.primary : Formatting.Severity.critical.color)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 28)
            Spacer(minLength: 20)
            HStack {
                Button("Remove…") { confirmRemoval = true }
                    .buttonStyle(SetupButton())
                    .disabled(selected == nil)
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(SetupButton(primary: true))
                    .keyboardShortcut(.defaultAction)
            }
        }
        .accountSheet()
        .alert("Remove \(selected?.displayName ?? "account")?", isPresented: $confirmRemoval) {
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive, action: remove)
        } message: {
            Text(selected?.source == .cli
                 ? "Your local sign-in stays intact. Mileage may detect it again on launch."
                 : "Mileage will delete this account’s saved credentials from Keychain.")
        }
    }

    private func accountRow(_ state: UsageStore.AccountState) -> some View {
        let account = state.account
        let active = selected?.id == account.id
        return HStack(spacing: 8) {
            Button {
                selection = account.id
                failure = nil
            } label: {
                HStack(spacing: 6) {
                    Text(account.displayName).lineLimit(1)
                    Text("· \(account.menuBarKey ?? defaultKey)").fixedSize()
                    if account.source == .cli { Text(provider == .grok ? "Local" : "CLI").font(.caption).foregroundStyle(.secondary) }
                    if let error = state.errorText {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(Formatting.Severity.warning.color).help(error)
                    }
                    Spacer(minLength: 0)
                }
                .frame(height: 32)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(active ? .isSelected : [])
            if let snapshot = state.snapshot {
                TimelineView(.everyMinute) { _ in
                    let now = Date()
                    ResetDetails(snapshot: snapshot, now: now)
                }
            }
            Button {
                selection = account.id
                editing = account
                failure = nil
            } label: {
                Label("Edit", systemImage: "pencil")
            }
            .buttonStyle(.link)
            .accessibilityLabel("Edit \(account.displayName)")
        }
        .padding(.horizontal, 12)
        .background(active ? Color.adaptive(0xDCEBFF, 0x224971) : .adaptive(0xF4F4F5, 0x414144),
                    in: RoundedRectangle(cornerRadius: 6))
    }

    private func remove() {
        guard let selected else { return }
        do {
            try store.accountStore.remove(selected.id)
            store.syncStates()
            failure = nil
            selection = nil
            if accounts.isEmpty { dismiss() }
        } catch {
            failure = error.localizedDescription
        }
    }
}

struct EditAccountSheet: View {
    let store: UsageStore
    let account: Account
    let defaultKey: String
    let dismiss: () -> Void
    @ViewState private var name: String
    @ViewState private var key: String
    @ViewState private var failure: String?

    init(store: UsageStore, account: Account, defaultKey: String, dismiss: @escaping () -> Void) {
        self.store = store
        self.account = account
        self.defaultKey = defaultKey
        self.dismiss = dismiss
        _name = State(initialValue: account.label ?? "")
        _key = State(initialValue: account.menuBarKey ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Edit \(account.provider.displayName) account").sheetHeading()
            AccountFields(name: $name, key: $key, defaultKey: defaultKey, provider: account.provider)
            Text(failure ?? "A name helps distinguish \(account.provider.displayName) accounts.\nChanges apply to this account only.")
                .foregroundStyle(failure == nil ? Color.primary : Formatting.Severity.critical.color)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 20)
            HStack(spacing: 14) {
                Spacer()
                Button("Cancel", action: dismiss)
                    .buttonStyle(SetupButton(width: 84))
                    .keyboardShortcut(.cancelAction)
                Button("Save", action: save)
                    .buttonStyle(SetupButton(primary: true))
                    .keyboardShortcut(.defaultAction)
            }
        }
        .accountSheet()
    }

    private func save() {
        do {
            try store.accountStore.updateDisplay(account.id, label: name, menuBarKey: key)
            store.syncStates()
            dismiss()
        } catch {
            failure = error.localizedDescription
        }
    }
}
