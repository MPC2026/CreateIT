import SwiftUI

/// Sign-in / registration sheet for the CreateIT account.
struct AccountView: View {
    @EnvironmentObject private var account: AccountStore
    @Environment(\.dismiss) private var dismiss

    @State private var mode: Mode = .login
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var confirmPassword = ""

    enum Mode { case login, register }

    private var canSubmit: Bool {
        let emailOK = email.contains("@") && email.contains(".")
        let passwordOK = password.count >= 8
        switch mode {
        case .login:
            return emailOK && passwordOK
        case .register:
            return !name.trimmingCharacters(in: .whitespaces).isEmpty
                && emailOK && passwordOK && password == confirmPassword
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header

            Picker("", selection: $mode) {
                Text("Sign In").tag(Mode.login)
                Text("Register").tag(Mode.register)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            VStack(alignment: .leading, spacing: 10) {
                if mode == .register {
                    field("Name", text: $name, prompt: "Your name")
                }
                field("Email", text: $email, prompt: "you@example.com")
                field("Password", text: $password, prompt: "At least 8 characters", secure: true)
                if mode == .register {
                    field("Confirm Password", text: $confirmPassword, prompt: "Repeat the password", secure: true)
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

            // Verification banner — shown when signed in but not yet verified.
            if account.isSignedIn && !account.isEmailVerified {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "envelope.badge.shield.half.filled")
                            .foregroundStyle(.orange)
                        Text("Check your email")
                            .font(.system(size: 12, weight: .semibold))
                        Spacer()
                    }
                    Text("We sent a confirmation link to \(account.user?.email ?? "your email"). " +
                         "Click it to verify your account.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        Task { await account.resendVerification() }
                    } label: {
                        Label("Resend Email", systemImage: "arrow.clockwise")
                            .font(.system(size: 11))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.orange.opacity(0.10)))
            }

            Button {
                submit()
            } label: {
                HStack {
                    if account.isBusy {
                        ProgressView().controlSize(.small)
                    }
                    Text(mode == .login ? "Sign In" : "Create Account")
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(!canSubmit || account.isBusy)

            Text("Your account syncs projects to the cloud so you can collaborate later.")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .frame(minWidth: 420, idealWidth: 460, minHeight: 420, idealHeight: 480)
    }

    private var header: some View {
        HStack {
            Image(systemName: "person.crop.circle.fill")
                .font(.title2)
                .foregroundStyle(.tint)
            Text(mode == .login ? "Account" : "Create Account")
                .font(.title2.weight(.bold))
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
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
                ok = await account.register(
                    name: name, email: email, password: password)
            }
            if ok { dismiss() }
        }
    }
}

/// Shows the signed-in account state with a sign-out button.
struct AccountStatusView: View {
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
                HStack(spacing: 5) {
                    Image(systemName: account.isEmailVerified
                          ? "person.crop.circle.fill"
                          : "person.crop.circle.badge.exclamationmark")
                    Text(user.name)
                        .lineLimit(1)
                }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .sheet(isPresented: $showAccount) {
                AccountView()
            }
        } else {
            Button {
                showAccount = true
            } label: {
                Image(systemName: "person.crop.circle")
            }
            .buttonStyle(.borderless)
            .help("Sign in or create an account")
            .sheet(isPresented: $showAccount) {
                AccountView()
            }
        }
    }
}