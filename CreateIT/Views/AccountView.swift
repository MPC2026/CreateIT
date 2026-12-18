import SwiftUI

/// Sign-in / registration sheet for the CreateIT account.
struct AccountView: View {
    @EnvironmentObject private var account: AccountStore
    @Environment(\.dismiss) private var dismiss

    @State private var mode: Mode = .login
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var code = ""

    enum Mode { case login, register, confirmCode }

    private var canSubmit: Bool {
        let emailOK = email.contains("@") && email.contains(".")
        let passwordOK = password.count >= 8
        switch mode {
        case .login:
            return emailOK && passwordOK
        case .register:
            return !name.trimmingCharacters(in: .whitespaces).isEmpty && emailOK
        case .confirmCode:
            return code.count == 6 && passwordOK
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header

            if mode != .confirmCode {
                if account.isSignedIn {
                    // Already signed in — show the profile page instead of
                    // forcing a login/register form.
                    profileBody
                } else {
                    Picker("", selection: $mode) {
                        Text("Sign In").tag(Mode.login)
                        Text("Register").tag(Mode.register)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                if account.isSignedIn && mode != .confirmCode {
                    EmptyView()
                } else if mode == .register {
                    field("Name", text: $name, prompt: "Your name")
                    field("Email", text: $email, prompt: "you@example.com")
                } else if mode == .confirmCode {
                    // Pending-code step: show the email, ask for the code.
                    HStack(spacing: 6) {
                        Image(systemName: "envelope.badge")
                            .foregroundStyle(.tint)
                        Text("We sent a 6-digit code to \(email)")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }

                    // Big, obvious code entry — six boxes would be nicer but
                    // a large centered field reads clearly.
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Confirmation Code")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                        TextField("••••••", text: $code)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 22, weight: .bold, design: .monospaced))
                            .multilineTextAlignment(.center)
                            .frame(height: 44)
                            .onChange(of: code) { _, newValue in
                                // Keep only digits, max 6.
                                let digits = newValue.filter(\.isNumber)
                                if digits != newValue {
                                    code = String(digits.prefix(6))
                                }
                            }
                            .onSubmit { if canSubmit { submit() } }
                    }

                    Text("Check your inbox (and spam folder) for the code and " +
                         "enter it within 2 minutes. Then choose a password " +
                         "to create your account.")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)

                    field("Password", text: $password, prompt: "At least 8 characters", secure: true)
                    Button {
                        Task { await account.resendCode() }
                    } label: {
                        Label("Resend Code", systemImage: "arrow.clockwise")
                            .font(.system(size: 11))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                } else {
                    field("Email", text: $email, prompt: "you@example.com")
                    field("Password", text: $password, prompt: "At least 8 characters", secure: true)
                }
            }

            if let error = account.errorMessage {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(error)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
            }

            if !(account.isSignedIn && mode != .confirmCode) {
                Button {
                    submit()
                } label: {
                    HStack {
                        if account.isBusy {
                            ProgressView().controlSize(.small)
                        }
                        Text(submitTitle)
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!canSubmit || account.isBusy)

                Text("Your account syncs projects to the cloud so you can collaborate later. " +
                     "Everything works locally without an account.")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(20)
        .frame(minWidth: 420, idealWidth: 460, minHeight: 420, idealHeight: 480)
    }

    /// Profile body shown inside AccountView when already signed in —
    /// avoids bouncing a signed-in user back to the login form.
    private var profileBody: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "person.crop.circle.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(account.user?.name ?? "")
                        .font(.title3.weight(.bold))
                    Text(account.user?.email ?? "")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            Divider()

            HStack(spacing: 6) {
                Image(systemName: account.isEmailVerified
                      ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(account.isEmailVerified ? .green : .orange)
                Text(account.isEmailVerified ? "Email verified" : "Email not verified")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Text("Your account syncs projects to the cloud so you can collaborate. " +
                 "Everything works locally without an account.")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer()

            HStack {
                Button("Sign Out", role: .destructive) {
                    account.logout()
                    dismiss()
                }
                .buttonStyle(.bordered)
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    private var header: some View {
        HStack {
            Image(systemName: headerIcon)
                .font(.title2)
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(headerTitle)
                    .font(.title2.weight(.bold))
                if mode == .confirmCode {
                    Text("Enter the code from your email below to finish.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            // In the code step, allow going back to re-enter the email.
            if mode == .confirmCode {
                Button {
                    mode = .register
                } label: {
                    Label("Back", systemImage: "chevron.left")
                        .font(.system(size: 11))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            Button { dismiss() } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
    }

    private var headerIcon: String {
        mode == .confirmCode ? "envelope.open.fill" : "person.crop.circle.fill"
    }

    private var headerTitle: String {
        if account.isSignedIn && mode != .confirmCode { return "Profile" }
        switch mode {
        case .login: return "Account"
        case .register: return "Create Account"
        case .confirmCode: return "Check Your Email"
        }
    }

    private var submitTitle: String {
        switch mode {
        case .login: return "Sign In"
        case .register: return "Send Code"
        case .confirmCode: return "Create Account"
        }
    }

    private func field(_ label: String, text: Binding<String>, prompt: String, secure: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            Group {
                if secure {
                    SecureField(prompt, text: text)
                } else {
                    TextField(prompt, text: text)
                }
            }
            .textFieldStyle(.roundedBorder)
            .onSubmit { if canSubmit { submit() } }
        }
    }

    private func submit() {
        Task {
            let ok: Bool
            switch mode {
            case .login:
                ok = await account.login(email: email, password: password)
            case .register:
                ok = await account.startRegistration(name: name, email: email)
                if ok {
                    // Stay open on the verify page — do NOT dismiss. The
                    // writer enters the emailed code here, then sets a
                    // password to finish creating the account.
                    mode = .confirmCode
                    return
                }
            case .confirmCode:
                ok = await account.confirmRegistration(code: code, password: password)
            }
            if ok { dismiss() }
        }
    }
}

/// Shows the signed-in account state with a sign-out button.
struct AccountStatusView: View {
    @EnvironmentObject private var account: AccountStore
    @State private var showProfile = false

    var body: some View {
        if account.isSignedIn, let user = account.user {
            Menu {
                Text(user.name)
                Text(user.email)
                Divider()
                Button("Profile…") { showProfile = true }
                Button("Sign Out", role: .destructive) { account.logout() }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "person.crop.circle.fill")
                    Text(user.name)
                        .lineLimit(1)
                }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .sheet(isPresented: $showProfile) {
                ProfileView()
            }
        } else {
            Button {
                showProfile = true
            } label: {
                Image(systemName: "person.crop.circle")
            }
            .buttonStyle(.borderless)
            .help("Sign in or create an account")
            .sheet(isPresented: $showProfile) {
                AccountView()
            }
        }
    }
}

/// The signed-in user's profile page: name, email, account status, and
/// quick actions. Shown from the account menu's "Profile…" item.
struct ProfileView: View {
    @EnvironmentObject private var account: AccountStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "person.crop.circle.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(account.user?.name ?? "")
                        .font(.title2.weight(.bold))
                    Text(account.user?.email ?? "")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                profileRow("Status",
                           account.isEmailVerified ? "Verified" : "Not verified")
                profileRow("Projects sync",
                           "Pushed projects appear under CreateIT for collaboration.")
            }

            Divider()

            HStack {
                Button("Sign Out", role: .destructive) {
                    account.logout()
                    dismiss()
                }
                .buttonStyle(.bordered)
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(minWidth: 400, idealWidth: 440, minHeight: 300, idealHeight: 340)
    }

    private func profileRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 110, alignment: .leading)
            Text(value)
                .font(.system(size: 12))
            Spacer()
        }
    }
}

/// Icon-only account button for the top navbar — matches the other icon
/// buttons (Characters, AI, Settings). Signed-in shows a filled person
/// circle with a menu; signed-out shows an outline person circle.
struct AccountStatusIconButton: View {
    @EnvironmentObject private var account: AccountStore
    @State private var showAccount = false

    var body: some View {
        if account.isSignedIn, let user = account.user {
            Menu {
                Text(user.name)
                Text(user.email)
                if !account.isEmailVerified {
                    Text("⚠️ Email not verified")
                        .foregroundStyle(.orange)
                }
                Divider()
                Button("Account…") { showAccount = true }
                Button("Sign Out", role: .destructive) { account.logout() }
            } label: {
                Image(systemName: account.isEmailVerified
                      ? "person.crop.circle.fill"
                      : "person.crop.circle.badge.exclamationmark")
                    .font(.system(size: 16, weight: .medium))
                    .frame(width: 22, height: 22)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("\(user.name) — \(user.email)")
            .sheet(isPresented: $showAccount) {
                AccountView()
            }
        } else {
            Button {
                showAccount = true
            } label: {
                Image(systemName: "person.crop.circle")
                    .font(.system(size: 16, weight: .medium))
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)
            .help("Sign in or create an account")
            .sheet(isPresented: $showAccount) {
                AccountView()
            }
        }
    }
}